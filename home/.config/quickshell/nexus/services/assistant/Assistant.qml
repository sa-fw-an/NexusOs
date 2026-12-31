pragma Singleton
pragma ComponentBehavior: Bound

import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common.store

/**
 * Chat with a local agent that speaks the Agent Client Protocol (`<agent> acp`, `--acp` and the like).
 * Agents come from `ai.agents` in the user's config; without one, nothing of this shows or runs.
 *
 * { "id": "helper", "name": "Helper", "icon": "smart_toy", "command": ["helper", "acp"], "cwd": "~",
 *   "idleMinutes": 5,                                      // stop it this long after the last use
 *   "hideOptions": ["allow_always"],                       // permission answers not to offer (option ids)
 *   "prompts": [{ "icon": "today", "text": "Plan my day", "service": "notes" }],
 *   "approvals": [{ "match": "^regex on the request", "text": "Delete a note", "button": "Delete it once" }],
 *   "messages": [{ "match": "regex", "text": "Plain words", "button": "Fix", "send": "/fix $1", "again": true }],
 *                                                          // for its errors; "again" repeats the question after the fix, "button": "" offers none
 *   "services": [{ "id": "notes", "name": "Notes", "icon": "note",  // something it needs, with a visible switch
 *       "start": [...], "stop": [...], "status": [...],    // status: exit code 0 = on
 *       "restartsAgent": true,                             // the agent sees it only after a restart
 *       "ask": "regex on the question", "tools": "regex on its steps",
 *       "links": [{ "match": "regex on its steps", "label": "Open notes", "url": "http://127.0.0.1:9000" }] }] }
 *
 * IPC: qs -c nexus ipc call assistant open|close|toggle|status
 */
Singleton {
    id: root

    readonly property var agents: (Config.options?.ai?.agents ?? []).filter(a => a?.name && a?.command?.length > 0)
    readonly property bool available: (Config.options?.sidebar?.left?.enable ?? false) && root.agents.length > 0
    property string agentId: ""
    readonly property var agent: root.agents.find(a => root.idOf(a) === root.agentId) ?? root.agents[0] ?? null
    readonly property string name: root.agent?.name ?? ""
    readonly property bool shown: GlobalStates.sidebarLeftOpen

    property list<var> entries: []
    property var chats: [] // [{ sessionId, title, updatedAt }], newest first
    property bool chatsLoading: false
    property string sessionId: ""
    property string title: ""

    property bool turn: false // from sending a question to the end of its answer
    property bool stopping: false
    property string stage: "" // while nothing has arrived yet: what is being waited for
    readonly property bool running: link.running
    readonly property bool approvalWaiting: root.entries.some(e => e.kind === "approval" && e.status === "waiting")
    property bool ping: false // something happened while the sidebar was closed

    property string attached: ""    // the session this link has open
    property bool replaying: false  // session/load repeats the old messages
    property bool keepReplay: false // show them (a chat from the list) or not (it is on screen already)
    property int turnSerial: 0      // answers to an older question are ignored
    property var turnSteps: []
    property string followUp: ""    // the question to repeat once a fix went well
    property var onReady: []
    property string pendingText: "" // answer text that waits for the next flush
    property string pendingKind: ""
    property string pendingId: ""

    property var serviceOn: ({})      // id -> true/false
    property string serviceBusy: ""   // id being switched
    property string serviceError: ""
    property var serviceOurs: ({})    // switched on from here, so it is switched off when the agent goes idle
    property bool loaded: false

    signal added()

    function idOf(a) { return a?.id ?? a?.name ?? ""; }
    function expand(list) { return (list ?? []).map(s => String(s).replace(/^~(?=\/|$)/, Quickshell.env("HOME"))); }
    function matches(pattern, text) {
        if (!pattern) return null;
        try { return new RegExp(pattern, "i").exec(text); } catch (e) { console.warn("[Assistant] bad pattern in ai.agents:", pattern); return null; }
    }
    // Direction marks and invisible characters could make a command read differently from what runs.
    function plain(text) { return String(text ?? "").replace(/[\u200B-\u200F\u202A-\u202E\u2060-\u2069\uFEFF]/g, "\uFFFD"); }

    // ---- entries
    Component { id: entryComponent; ChatEntry {} }
    function add(kind, values) {
        const entry = entryComponent.createObject(root, Object.assign({ kind: kind }, values ?? {}));
        root.entries = [...root.entries, entry];
        root.added();
        return entry;
    }
    function clearEntries() {
        const old = root.entries;
        root.entries = [];
        root.pendingText = "";
        old.forEach(e => e.destroy(1000)); // delegates let go first
    }
    function settleText() { root.entries.forEach(e => { if (e.live) e.live = false; }); }
    function flush() {
        flushTimer.stop();
        if (!root.pendingText) return;
        const last = root.entries[root.entries.length - 1];
        if (last && last.kind === root.pendingKind && last.live && last.messageId === root.pendingId) last.text += root.pendingText;
        else if (root.pendingText.trim()) {
            root.settleText();
            root.add(root.pendingKind, { text: root.pendingText.replace(/^\s+/, ""), messageId: root.pendingId, live: true });
        }
        root.pendingText = "";
    }
    function append(kind, id, text) {
        if (root.pendingText && (root.pendingKind !== kind || root.pendingId !== id)) root.flush();
        root.pendingKind = kind;
        root.pendingId = id;
        root.pendingText += text;
        if (!flushTimer.running) flushTimer.start();
    }
    Timer { id: flushTimer; interval: 120; onTriggered: root.flush() } // Markdown is laid out again on every change

    // ---- asking
    function ask(text) {
        text = text.trim();
        if (!text || root.turn || root.serviceBusy || !root.agent) return false;
        root.dropOffers();
        const service = (root.agent.services ?? []).find(s => !root.serviceOn[s.id] && root.matches(s.ask, text));
        if (service) {
            root.add("offer", { text: text, detail: service.id, status: "waiting" });
            return true;
        }
        root.submit(text);
        return true;
    }
    function drop(gone) {
        if (gone.length === 0) return;
        root.entries = root.entries.filter(e => !gone.includes(e));
        gone.forEach(e => e.destroy(1000)); // delegates let go first
    }
    function dropOffers() { root.drop(root.entries.filter(e => e.kind === "offer" && e.status === "waiting")); }
    function answerOffer(entry, turnOn) {
        if (entry.status !== "waiting" || root.turn || root.serviceBusy) return;
        const text = entry.text, id = entry.detail;
        entry.status = "done";
        root.dropOffers();
        root.drop([entry]);
        if (turnOn) root.askWith(id, text);
        else root.submit(text);
    }
    // a quick prompt that names a service switches it on first
    function askWith(id, text) {
        if (root.turn || root.serviceBusy) return;
        root.dropOffers();
        if (!id || root.serviceOn[id]) { root.submit(text); return; }
        root.setService(id, true, ok => { if (ok) root.submit(text); else root.add("notice", { text: root.serviceError, action: { label: Translation.tr("Ask without it"), send: text, plain: true } }); });
    }
    function submit(text, shownText) {
        const serial = ++root.turnSerial;
        root.add("user", { text: shownText ?? text, detail: text });
        root.turn = true;
        root.stopping = false;
        root.turnSteps = [];
        root.stage = root.running ? "" : Translation.tr("Starting %1").arg(root.name);
        root.save();
        startTimer.restart();
        root.withSession(serial, () => {
            root.stage = Translation.tr("Waiting for an answer");
            startTimer.stop();
            link.request("session/prompt", { sessionId: root.sessionId, prompt: [{ type: "text", text: text }] }, (error, result) => {
                if (serial !== root.turnSerial) return;
                root.endTurn(error, result?.stopReason ?? "");
            });
        });
    }
    function endTurn(error, reason) {
        if (!root.turn) return;
        root.flush();
        const answered = root.answeredSinceQuestion();
        root.settleText();
        root.turn = false;
        root.stage = "";
        startTimer.stop();
        stopTimer.stop();
        root.entries.forEach(e => {
            if (e.kind === "step" && e.status === "running") e.status = "failed";
            if (e.kind === "approval" && e.status === "waiting") e.status = "expired";
        });
        if (root.stopping || reason === "cancelled") root.add("notice", { text: Translation.tr("Stopped."), detail: root.takeInterrupted() });
        else if (error) root.fail(error.ours ? error.detail ?? "" : root.errorText(error), error.ours);
        else if (reason === "refusal") root.add("notice", { text: Translation.tr("%1 declined to answer this.").arg(root.name) });
        else if (reason === "max_tokens" || reason === "max_turn_requests") root.add("notice", { text: Translation.tr("The answer reached its length limit."), action: { label: Translation.tr("Continue"), send: Translation.tr("Continue") } });
        else if (root.errorSentAsAnswer()) root.fail("");
        else if (!answered) root.fail("", Translation.tr("%1 finished without an answer. Try again.").arg(root.name));
        root.stopping = false;
        root.addLinks();
        root.save();
        const next = root.followUp;
        root.followUp = "";
        if (next && !error && answered && reason === "end_turn") { root.submit(next); return; }
        if (!root.shown) root.ping = true;
    }
    function answeredSinceQuestion() {
        for (let i = root.entries.length - 1; i >= 0 && root.entries[i].kind !== "user"; i--)
            if (root.entries[i].kind === "answer") return true;
        return false;
    }
    function errorText(error) {
        const data = error?.data;
        return String((typeof data === "string" ? data : data?.details ?? data?.message) ?? error?.message ?? "");
    }
    // What providers say when they cannot answer: the one sentence that is true, and what helps. The first match counts,
    // the text itself stays under "Details". `net` = it did not get through: then this computer's own connection is looked at.
    readonly property var commonErrors: [
        { match: "\\b402\\b|insufficient.{0,3}(credit|balance|funds|quota)|payment required", text: Translation.tr("The account of the AI service has no credit left. Add some there, or choose a free model in the setup of %1.").arg(root.name) },
        { match: "\\b429\\b|rate.?limit|too many requests|quota|overloaded|\\b529\\b", text: Translation.tr("The AI service has no room for more questions now. Wait a few minutes, then try again.") },
        { match: "\\b401\\b|unauthori[sz]ed|(invalid|incorrect|expired).{0,20}key|no.{0,12}api.?key|authentication", text: Translation.tr("The AI service did not accept the key of this computer. Enter a valid key in the setup of %1, then try again.").arg(root.name) },
        { match: "\\b404\\b|no endpoints found|model.{0,60}(not found|does not exist|deprecated|no longer)", text: Translation.tr("The AI model is not offered any more. Choose another one in the setup of %1, then try again.").arg(root.name) },
        { match: "(127\\.0\\.0\\.1|localhost|\\[::1\\]).{0,120}(refused|connect)|(refused|connect).{0,120}(127\\.0\\.0\\.1|localhost|\\[::1\\])", text: Translation.tr("A part of %1 is not running on this computer. Try again; if that does not help, restart the computer.").arg(root.name) },
        { match: "could not resolve|name resolution|getaddrinfo|network is unreachable|no route to host|connection.{0,12}(refused|reset|error|failed)|failed to connect|ENOTFOUND|EAI_AGAIN|offline", net: true, text: Translation.tr("The AI service cannot be reached, although this computer is connected. Try again in a few minutes.") },
        { match: "timed? ?out|timeout|\\b50[0234]\\b|bad gateway|service unavailable|internal server error", net: true, text: Translation.tr("The AI service has a fault or did not answer in time. Try again in a few minutes.") },
        { match: "\\b403\\b|forbidden", text: Translation.tr("The AI service refused this question. Ask it in another way, or try again.") }
    ]
    readonly property bool offline: Network.known && Network.available && !Network.ethernet && Network.wifiStatus !== "connected" && (Network.networkName === "" || Network.wifiStatus === "limited")
    function cause(raw) {
        const known = root.commonErrors.find(m => root.matches(m.match, raw));
        return root.offline && (!known || known.net) ? { text: Translation.tr("This computer is not connected to the internet. Connect it, then try again.") } : known;
    }
    // Some agents send the provider's error as an answer and end the turn with a second one that says less:
    // the first one is the reason. It must look like an error, an answer about errors is left alone.
    function looksLikeError(text) {
        return text.length <= 1500 && (/provider said|rate-limited every|\bAPI (call|request|connection) (failed|error)|\bHTTP[ :]*[45]\d\d\b|error code: ?[45]\d\d/i.test(text)
            || text.length < 400 && /^\W*((api|connection|provider|authentication|model) )?(error|failed)\b/i.test(text) && root.commonErrors.some(m => root.matches(m.match, text)));
    }
    function errorSentAsAnswer() {
        const last = root.entries[root.entries.length - 1];
        return last?.kind === "answer" && root.looksLikeError(last.text) ? last : null;
    }
    // A chat from the list repeats such errors as answers, too: the same plain words there, without a button.
    function explainOld() {
        root.entries.filter(e => e.kind === "answer").forEach(e => {
            const stopped = e.text.length <= 400 && /^\W*operation interrupted/i.test(e.text);
            if (!stopped && !root.looksLikeError(e.text)) return;
            const known = root.commonErrors.find(m => root.matches(m.match, e.text));
            e.detail = root.plain(e.text).trim();
            e.text = stopped ? Translation.tr("Stopped.") : known && !known.net ? known.text : Translation.tr("%1 could not answer this at that time.").arg(root.name);
            e.kind = "notice";
        });
    }
    // After Stop some agents send what they were doing as an answer ("Operation interrupted: retrying API call ..."): it goes under "Details".
    function takeInterrupted() {
        const last = root.entries[root.entries.length - 1];
        if (last?.kind !== "answer" || last.text.length > 400 || !/^\W*operation interrupted/i.test(last.text)) return "";
        root.drop([last]);
        return root.plain(last.text).trim();
    }
    // One notice for a failed answer: what is true, what helps, "Try again"; what the agent really said is under "Details".
    // First the agent's own errors that have a fix of their own (config), then the known causes, then the config's other words.
    // `ours`: a sentence from here, already plain; raw is then only for the details.
    function fail(raw, ours) {
        const sent = root.errorSentAsAnswer();
        if (sent) {
            raw = raw && raw !== sent.text ? `${sent.text}\n${raw}` : sent.text;
            root.drop([sent]);
        }
        const detail = root.plain(raw).trim(), retry = { label: Translation.tr("Try again"), retry: true };
        const own = (root.agent?.messages ?? []).map(m => ({ m: m, hit: root.matches(m.match, raw) })).filter(o => o.hit);
        const special = own.find(o => o.m.send || o.m.button === "");
        const known = special ? null : root.cause(raw);
        if (special || (own.length > 0 && !known && !ours)) {
            const m = (special ?? own[0]).m, hit = (special ?? own[0]).hit;
            // some agents also send the error as an answer: the notice replaces it
            const last = root.entries[root.entries.length - 1];
            if (last?.kind === "answer" && root.matches(m.match, last.text)) root.drop([last]);
            const question = root.entries.filter(e => e.kind === "user").pop();
            const action = m.button === "" ? null : m.send ? { again: m.again ? question?.detail || question?.text || "" : "", label: m.button ?? Translation.tr("Fix"), send: m.send.replace(/\$(\d)/g, (_, n) => hit[Number(n)] ?? "") } : retry;
            root.add("notice", { text: m.text, action: action, detail: detail });
            return;
        }
        root.add("notice", { text: known?.text ?? ours ?? Translation.tr("%1 could not finish this answer. Try again.").arg(root.name), detail: detail, action: retry });
    }
    function runAction(entry) {
        if (root.turn || root.serviceBusy || !entry.action) return;
        const action = entry.action;
        entry.action = null;
        if (action.reload) { root.openChat({ sessionId: root.sessionId, title: root.title }); return; }
        if (action.send) { root.followUp = action.again ?? ""; root.submit(action.send, action.plain ? action.send : action.label); return; }
        const last = root.entries.filter(e => e.kind === "user").pop();
        if (last) root.submit(last.detail || last.text, last.text);
    }
    function stop() {
        if (!root.turn || root.stopping) return;
        root.stopping = true;
        root.refuseAll();
        if (startTimer.running) { // the question has not been sent yet
            root.turnSerial++;
            root.onReady = [];
            root.endTurn(null, "cancelled");
            return;
        }
        root.stage = Translation.tr("Stopping");
        link.notify("session/cancel", { sessionId: root.sessionId });
        stopTimer.restart();
    }
    function refuseAll() {
        root.entries.forEach(e => {
            if (e.kind !== "approval" || e.status !== "waiting") return;
            e.status = "refused";
            link.answerPermission(e.requestId, "");
        });
    }
    Timer { // free models may need a minute: say that it is not stuck, and how to end it
        interval: 12000
        running: root.turn && root.stage === Translation.tr("Waiting for an answer")
        onTriggered: root.stage = Translation.tr("Still waiting. Free models can take a minute; Stop ends it.")
    }
    Timer { // an agent that does not react to Stop is let go; the next question starts it again
        id: stopTimer
        interval: 20000
        onTriggered: { root.turnSerial++; root.endTurn(null, "cancelled"); link.stop(); }
    }
    Timer {
        id: startTimer
        interval: 120000
        onTriggered: { root.turnSerial++; root.onReady = []; root.endTurn({ ours: Translation.tr("%1 did not start in time. Try again; if that does not help, restart the computer.").arg(root.name) }, ""); link.stop(); }
    }

    // ---- connection and session
    function withAgent(callback) {
        if (link.ready) { callback(); return; }
        root.onReady = [...root.onReady, callback];
        if (!link.running) link.start(); // one that is still closing starts again in onClosed
    }
    function withSession(serial, callback) {
        root.withAgent(() => {
            if (serial !== root.turnSerial) return;
            if (root.sessionId && root.attached === root.sessionId) { callback(); return; }
            root.stage = Translation.tr("Opening the chat");
            const cwd = root.expand([root.agent.cwd ?? "~"])[0];
            const create = () => link.request("session/new", { cwd: cwd, mcpServers: [] }, (error, result) => {
                if (serial !== root.turnSerial) return;
                if (error || !result.sessionId) { root.endTurn(error ?? { message: "" }, ""); return; }
                root.sessionId = root.attached = result.sessionId;
                root.save();
                callback();
            });
            if (!root.sessionId) { create(); return; }
            root.load(root.sessionId, false, error => {
                if (serial !== root.turnSerial) return;
                if (!error) { callback(); return; }
                root.sessionId = "";
                root.add("notice", { text: Translation.tr("%1 no longer has this chat, so it starts a new one without the earlier messages.").arg(root.name) });
                create();
            });
        });
    }
    function load(id, keep, callback) {
        root.replaying = true;
        root.keepReplay = keep;
        link.request("session/load", { sessionId: id, cwd: root.expand([root.agent.cwd ?? "~"])[0], mcpServers: [] }, error => {
            root.flush();
            root.replaying = false;
            if (keep) root.settleText();
            if (!error) root.attached = id;
            callback(error);
        });
    }
    function newChat() {
        if (root.turn) return;
        root.clearEntries();
        root.sessionId = root.title = "";
        root.save();
    }
    function openChat(chat) {
        if (root.turn || root.serviceBusy) return;
        const serial = ++root.turnSerial;
        root.clearEntries();
        root.sessionId = chat.sessionId;
        root.title = chat.title ?? "";
        root.turn = true;
        root.stage = Translation.tr("Opening the chat");
        startTimer.restart();
        root.withAgent(() => {
            if (serial !== root.turnSerial) return;
            root.load(chat.sessionId, true, error => {
                if (serial !== root.turnSerial) return;
                startTimer.stop();
                root.turn = false;
                root.stage = "";
                if (error) root.fail(root.errorText(error));
                else root.explainOld();
                root.save();
            });
        });
    }
    function listChats() {
        if (root.chatsLoading || root.serviceBusy) return;
        root.chatsLoading = true;
        listTimer.restart();
        root.withAgent(() => link.request("session/list", {}, (error, result) => {
            root.chatsLoading = false;
            listTimer.stop();
            if (!error) root.chats = result.sessions ?? [];
        }));
        if (root.idle) idleTimer.restart(); // never during an answer: it would end the agent in the middle of a long one
    }
    Timer { id: listTimer; interval: 30000; onTriggered: root.chatsLoading = false }
    function selectAgent(id) {
        if (root.turn || root.serviceBusy || id === root.agentId) return;
        link.stop();
        root.agentId = id;
        root.attached = "";
        root.chats = [];
        root.clearEntries();
        root.sessionId = root.title = "";
        root.save();
        root.checkServices();
    }

    AgentLink {
        id: link
        command: root.expand(root.agent?.command)
        workDir: ""
        onConnected: {
            const queue = root.onReady;
            root.onReady = [];
            queue.forEach(callback => callback());
        }
        onUpdate: (session, data) => {
            if (session === root.sessionId) root.receive(data);
        }
        onPermission: (requestId, params) => {
            if (params.sessionId !== root.sessionId || root.stopping) { link.answerPermission(requestId, ""); return; }
            root.addApproval(requestId, params);
        }
        onClosed: (expected, detail) => {
            root.attached = "";
            root.replaying = false;
            root.chatsLoading = false;
            if (expected && root.onReady.length > 0) { Qt.callLater(link.start); return; }
            root.onReady = [];
            if (!root.turn) return;
            const early = startTimer.running;
            root.turnSerial++;
            if (detail) console.warn("[Assistant]", root.name, "ended:", detail.split("\n").pop());
            root.endTurn({ detail: detail, ours: early ? Translation.tr("%1 did not start on this computer. Try again; if that does not help, restart the computer.").arg(root.name)
                : Translation.tr("%1 stopped in the middle of the answer. The chat is kept. Try again starts it anew.").arg(root.name) }, "");
        }
    }

    // ---- what the agent sends
    function receive(u) {
        const kind = u.sessionUpdate;
        if (kind === "session_info_update") { if (u.title) root.title = u.title; return; }
        if (root.replaying && !root.keepReplay) return;
        if (kind === "agent_message_chunk" || kind === "agent_thought_chunk") {
            const text = u.content?.text ?? "";
            if (text) root.append(kind === "agent_message_chunk" ? "answer" : "thought", u.messageId ?? "", text);
            if (text && root.turn && !root.stopping) root.stage = "";
        } else if (kind === "user_message_chunk") {
            root.flush();
            if (root.replaying) { root.settleText(); root.add("user", { text: u.content?.text ?? "" }); }
        } else if (kind === "tool_call" || kind === "tool_call_update") root.receiveStep(u);
    }
    function receiveStep(u) {
        root.flush();
        const approval = root.entries.find(e => e.kind === "approval" && e.messageId === u.toolCallId);
        if (approval) { // settled without us: it timed out or was answered elsewhere
            if (approval.status === "waiting" && (u.status === "failed" || u.status === "completed")) approval.status = "expired";
            return;
        }
        let entry = root.entries.filter(e => e.kind === "step" && e.messageId === u.toolCallId).pop();
        if (!entry) {
            if (u.sessionUpdate !== "tool_call") return;
            root.settleText();
            entry = root.add("step", { messageId: u.toolCallId, status: "running", live: false });
        }
        if (u.title) { entry.text = root.stepTitle(u.title); root.turnSteps = [...root.turnSteps, u.title]; }
        if (u.kind) entry.stepKind = u.kind;
        const detail = (u.content ?? []).map(c => c.type === "diff" ? `${c.path}\n${c.newText}` : c.content?.text ?? "").filter(t => t).join("\n");
        if (detail) entry.detail = root.plain(entry.detail && detail !== entry.detail ? `${entry.detail}\n${detail}` : detail).slice(0, 6000);
        if (u.status === "completed") entry.status = "done";
        else if (u.status === "failed") entry.status = "failed";
        if (root.turn && !root.stopping) root.stage = entry.status === "running" ? "" : Translation.tr("Waiting for an answer");
    }
    // "mcp__notes__list_all: x" reads as "list all: x"
    function stepTitle(raw) { return root.plain(raw).replace(/^mcp__.+?__([a-z0-9_]+)/i, (_, tool) => tool.replace(/_/g, " ")).replace(/\s+/g, " "); }

    function addApproval(requestId, params) {
        root.flush();
        root.settleText();
        const call = params.toolCall ?? {}, input = call.rawInput ?? {};
        const content = (call.content ?? []).map(c => c.type === "diff" ? `${c.path}\n${c.newText}` : c.content?.text ?? "").filter(t => t).join("\n");
        // the words of a list are told apart: "a b" is not a b
        const command = typeof input.command === "string" ? input.command : Array.isArray(input.command) ? input.command.map(w => /^[\w@%+=:,.\/-]+$/.test(w) ? w : JSON.stringify(w)).join(" ") : "";
        // what else belongs to the request (folder, environment, limits) is shown as well
        const rest = Object.keys(input).filter(k => k !== "command" && k !== "description" && input[k] !== null && input[k] !== "");
        const hidden = root.agent.hideOptions ?? [];
        const options = (params.options ?? []).filter(o => !hidden.includes(o.optionId));
        const asked = StringUtils.visible(command || content || call.title || JSON.stringify(input, null, 2));
        const raw = command ? [asked, ...rest.map(k => StringUtils.visible(`${k}: ${JSON.stringify(input[k])}`))].join("\n") : asked;
        // plain words from the config; what the agent really asked is always shown under them
        const words = (root.agent.approvals ?? []).find(a => root.matches(a.match, asked));
        root.stage = "";
        root.add("approval", {
            messageId: call.toolCallId ?? "", requestId: requestId, status: "waiting", detail: raw,
            text: words?.text ?? root.plain(input.description || (command ? "" : call.title) || ""),
            options: (options.length > 0 ? options : params.options ?? []).map(o => words?.button && o.kind === "allow_once" ? Object.assign({}, o, { name: words.button }) : o)
        });
        if (!root.shown) {
            root.ping = true;
            Quickshell.execDetached(["notify-send", "-a", root.name, "-i", "dialog-question", Translation.tr("%1 asks for permission").arg(root.name), Translation.tr("Open the assistant to answer.")]);
        }
    }
    function answerApproval(entry, option) {
        if (entry.status !== "waiting" || !link.ready) return;
        entry.status = String(option.kind).startsWith("allow") ? "allowed" : "refused";
        entry.options = [option];
        link.answerPermission(entry.requestId, option.optionId);
        root.stage = Translation.tr("Waiting for an answer");
    }

    // ---- links to a service's own page
    function addLinks() {
        const steps = root.turnSteps.join("\n");
        if (!steps) return;
        for (const s of root.agent?.services ?? []) {
            if (!root.serviceOn[s.id] || !root.matches(s.tools, steps)) continue;
            const l = (s.links ?? []).find(x => !x.match || root.matches(x.match, steps));
            if (l) root.add("link", { text: l.label, url: l.url, detail: s.id });
        }
    }
    function openUrl(url, serviceId) {
        if (!/^(https?|mailto):/i.test(url)) return; // an answer may name any address
        if (serviceId) root.setOurs(serviceId, false); // the page is in use now: leave it running
        Qt.openUrlExternally(url);
        GlobalStates.sidebarLeftOpen = false;
    }

    // ---- services the agent needs
    // of this agent first; one that was switched on for another agent has to go off as well
    function service(id) { return [root.agent, ...root.agents].reduce((found, a) => found ?? (a?.services ?? []).find(s => s.id === id), undefined); }
    function setOurs(id, ours) { root.serviceOurs = Object.assign({}, root.serviceOurs, { [id]: ours }); root.save(); }
    function setService(id, on, callback) {
        const s = root.service(id);
        if (!s || root.turn || root.serviceBusy) return;
        root.serviceBusy = id;
        root.serviceError = "";
        if (s.restartsAgent && on) link.stop();
        serviceProc.serviceId = id;
        serviceProc.turningOn = on;
        serviceProc.callback = callback ?? null;
        serviceProc.output = "";
        serviceProc.command = root.expand(on ? s.start : s.stop);
        serviceProc.running = true;
    }
    Process {
        id: serviceProc
        property string serviceId
        property bool turningOn
        property var callback
        property string output
        property int code: -1
        stdout: SplitParser { onRead: line => serviceProc.output = line }
        stderr: SplitParser { onRead: line => serviceProc.output = line }
        onStarted: serviceProc.code = -1
        onExited: exitCode => serviceProc.code = exitCode
        onRunningChanged: {
            if (serviceProc.running) return;
            const ok = serviceProc.code === 0, id = serviceProc.serviceId;
            root.serviceBusy = "";
            if (ok) {
                root.serviceOn = Object.assign({}, root.serviceOn, { [id]: serviceProc.turningOn });
                root.setOurs(id, serviceProc.turningOn);
            } else root.serviceError = serviceProc.output || Translation.tr("%1 could not be switched.").arg(root.service(id)?.name ?? "");
            serviceProc.code = -1;
            const callback = serviceProc.callback;
            serviceProc.callback = null;
            if (callback) callback(ok);
        }
    }
    Timer { // a command that never ends would keep every question back
        running: serviceProc.running
        interval: 300000
        onTriggered: serviceProc.running = false
    }
    Instantiator { // is it on already?
        id: statusProcs
        model: []
        delegate: Process {
            required property var modelData
            running: true
            command: root.expand(modelData.status)
            onExited: code => root.serviceOn = Object.assign({}, root.serviceOn, { [modelData.id]: code === 0 })
        }
    }
    function checkServices() {
        if (root.serviceBusy) return;
        statusProcs.model = [];
        statusProcs.model = (root.agent?.services ?? []).filter(s => s.status?.length > 0);
    }

    // ---- rest: nothing runs a few minutes after the last use
    readonly property bool idle: !root.turn && !root.serviceBusy && (link.running || Object.values(root.serviceOurs).some(v => v))
    onIdleChanged: if (root.idle) idleTimer.restart(); else idleTimer.stop();
    Timer {
        id: idleTimer
        interval: (root.agent?.idleMinutes ?? 5) * 60000 * (root.shown ? 3 : 1)
        onTriggered: {
            link.stop();
            const id = Object.keys(root.serviceOurs).find(k => root.serviceOurs[k]);
            if (id && root.service(id)) root.setService(id, false, null);
        }
    }
    onShownChanged: {
        if (!root.shown) return;
        root.ping = false;
        root.restore();
        root.checkServices();
    }

    // ---- the chat on screen survives a restart of the shell
    readonly property string folder: FileUtils.trimFileProtocol(`${Directories.state}/user/ai/agents`)
    SafeFile {
        history: false // cleared means gone
        id: file
        label: "last chat with the assistant"
        path: root.available ? `${root.folder}/last.json` : ""
    }
    Process { id: makeFolder; command: ["mkdir", "-p", "-m", "700", root.folder]; onExited: root.save() }
    property bool folderReady: false
    function save() {
        if (!root.loaded) return;
        if (!root.folderReady) { root.folderReady = true; makeFolder.running = true; return; }
        if (makeFolder.running) return;
        file.setText(JSON.stringify({
            agent: root.idOf(root.agent), sessionId: root.sessionId, title: root.title, turn: root.turn, ours: root.serviceOurs,
            entries: root.entries.filter(e => e.kind !== "offer").slice(-200).map(e => ({ kind: e.kind, text: e.text, detail: e.detail, stepKind: e.stepKind, url: e.url,
                status: e.status === "running" ? "failed" : e.status === "waiting" ? "expired" : e.status, options: e.options }))
        }));
    }
    // a service that was on when the shell restarted still goes off when idle, also when the sidebar stays closed
    onAvailableChanged: if (root.available) Qt.callLater(root.restoreOurs)
    Component.onCompleted: if (root.available) Qt.callLater(root.restoreOurs)
    function restoreOurs() {
        if (root.loaded) return;
        try {
            const saved = JSON.parse(file.text());
            if (!Object.values(saved.ours ?? {}).some(v => v)) return;
        } catch (e) { return; }
        root.restore();
    }
    function restore() {
        if (root.loaded) return;
        root.loaded = true;
        let saved;
        try { saved = JSON.parse(file.text()); } catch (e) { return; }
        root.agentId = saved.agent ?? "";
        root.serviceOurs = saved.ours ?? {};
        root.sessionId = saved.sessionId ?? "";
        root.title = saved.title ?? "";
        for (const e of Array.isArray(saved.entries) ? saved.entries : []) { // one damaged entry and the rest of the chat was gone
            if (!e) continue;
            const texts = {};
            for (const k of ["text", "detail", "stepKind", "url", "status"]) texts[k] = typeof e[k] === "string" ? e[k] : e[k] == null ? "" : JSON.stringify(e[k]);
            root.add(`${e.kind ?? "notice"}`, Object.assign(texts, { options: Array.isArray(e.options) ? e.options : [] }));
        }
        if (!saved.turn) return;
        // The shell restarted in the middle of an answer. The agent has the whole chat.
        if (root.sessionId) root.add("notice", { text: Translation.tr("The desktop restarted during this answer."), action: { label: Translation.tr("Load the chat again"), reload: true } });
        else root.add("notice", { text: Translation.tr("The desktop restarted before this was sent."), action: { label: Translation.tr("Try again"), retry: true } });
    }

    IpcHandler {
        target: "assistant"
        function open(): void { if (root.available) GlobalStates.sidebarLeftOpen = true; }
        function close(): void { GlobalStates.sidebarLeftOpen = false; }
        function toggle(): void { if (root.available) GlobalStates.sidebarLeftOpen = !GlobalStates.sidebarLeftOpen; }
        function status(): string {
            return JSON.stringify({ available: root.available, running: root.running, turn: root.turn, stage: root.stage, entries: root.entries.length, services: root.serviceOn });
        }
    }
}
