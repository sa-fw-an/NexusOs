// The assistant does nothing before a yes, and does exactly what was shown (services/Ai.qml, StringUtils.qml, AssistantText.qml, services/assistant/Assistant.qml).
import { read, eq, ok, end } from "./lib.mjs";
const ai = read("nexus/services/Ai.qml");
// a function of a QML file, without its type names
function fn(src, name) {
    const from = src.indexOf(`function ${name}(`);
    if (from < 0) return `function ${name}() { throw new Error("there is no ${name}"); }`;
    const i = src.indexOf("{", from), to = from + src.slice(from).search(/\n    \}\n/) + 6;
    const head = src.slice(from, i).replace(/(\w+): \w+/g, "$1").replace(/\): \w+/, ")");
    return head + src.slice(i, to);
}
function world(model, policy = 1) {
    const w = { set: [], sent: [], requests: 0, shown: [] };
    const options = { lock: { launchOnStartup: true }, policies: { ai: policy }, apps: { network: "nm" } };
    const Config = { options, setNestedValue: (k, v) => w.set.push([k, v]) };
    const Translation = { tr: s => ({ arg(v) { return Translation.tr(s.replace(/%\d/, () => String(v))); }, toString: () => s, valueOf: () => s, trim: () => s.trim() }) };
    const root = { models: { m: model }, messageIDs: [], messageByID: {}, interfaceRole: "interface", addMessage: t => w.shown.push(String(t)), append: m => { root.messageByID[1] = m; root.messageIDs.push(1); } };
    const body = ["isLocal", "onlineRefused", "askUser", "rejectCommand", "approveCommand", "handleFunctionCall"].map(n => fn(ai, n)).join("\n");
    const proc = { running: false };
    Object.assign(w, { proc, root, options }, new Function("root", "Config", "Translation", "requester", "commandExecutionProc", "CF", "addFunctionOutputMessage", "createFunctionOutputMessage", "idForMessage", "Persistent",
        `${body}\nObject.assign(root, { isLocal });\nreturn { isLocal, onlineRefused, askUser, rejectCommand, approveCommand, handleFunctionCall };`)(
        root, Config, Translation, { makeRequest: () => w.requests++ }, proc, { ObjectUtils: { toPlainObject: o => o } },
        (n, t) => w.sent.push(String(t)), () => ({ content: "" }), () => 1, {}));
    return w;
}
const online = { name: "Online", endpoint: "https://api.example.org/v1" }, here = { name: "Here", endpoint: "http://localhost:11434/v1/chat/completions" };
const message = () => ({ model: "m", content: "", rawContent: "", functionPending: false });

let w = world(online), m = message();
w.handleFunctionCall("set_shell_config", { key: "lock.launchOnStartup", value: "false" }, m);
eq("a setting is not changed before a yes", w.set, []);
ok("it is asked", m.functionPending);
ok("old and new value are shown", m.request?.text.includes("true") && m.request.text.includes("false") && m.request.text.includes("lock.launchOnStartup"));
w.approveCommand(m); w.approveCommand(m);
eq("after the yes it is changed once", w.set, [["lock.launchOnStartup", "false"]]);

w = world(online); m = message();
w.handleFunctionCall("set_shell_config", { key: "lock.launchOnStartup", value: false }, m); w.rejectCommand(m); w.approveCommand(m);
eq("after a no it is not changed", w.set, []);

w = world(online); m = message();
w.handleFunctionCall("get_shell_config", {}, m);
eq("the settings are not sent online before a yes", w.sent, []);
w = world(here); w.handleFunctionCall("get_shell_config", {}, message());
eq("a model on this computer reads them at once", w.sent.length, 1);

w = world(online); m = message();
const command = "echo one\n```\n\necho two";
w.handleFunctionCall("run_shell_command", { command }, m);
eq("the whole command is shown", m.request?.text, command);
m.functionCall = { name: "run_shell_command", args: { command: "echo other" } }; // a second call in the same answer
w.approveCommand(m);
eq("what was shown is what runs", w.proc.shellCommand, command);
w = world(online); m = message(); w.handleFunctionCall("run_shell_command", { command: ["a", "b"] }, m);
ok("a command that is no text is refused", !m.functionPending);

for (const [url, want] of [["http://localhost:11434/v1", true], ["http://127.0.0.1/x", true], ["https://localhost.example.org/v1", false], ["https://example.org/?localhost", false], ["http://localhost@example.org/", false]])
    eq(`on this computer: ${url}`, world(online).isLocal({ endpoint: url }), want);
ok("local only refuses an online model that was chosen before", world(online, 2).onlineRefused(online));
ok("makeRequest asks for that", /function makeRequest[\s\S]*?onlineRefused\(model\)\) return/.test(ai));
ok("a key that is shown is not saved with the chat", /API key:[^\n]*interfaceRole, false\)/.test(ai) && /filter\(id => root\.messageByID\[id\]\.saved\)/.test(ai));
ok("the chat is not an argument of curl", !/ --data '/.test(ai));

const visible = new Function(fn(read("nexus/modules/common/functions/StringUtils.qml"), "visible") + "\nreturn visible;")();
eq("signs that are not drawn are shown", visible("a\u202Eb\u200Bc\td\ne\u{E0041}"), "a\uFFFDb\uFFFDc\td\ne\uFFFD");
eq("ordinary text stays", visible("ls -la 'Zoë/日本' | grep 😀"), "ls -la 'Zoë/日本' | grep 😀");

const md = new Function(fn(read("nexus/modules/common/functions/StringUtils.qml"), "safeMarkdown") + "\nreturn safeMarkdown;")(), safe = t => md(t, "/c/latex");
const drawn = `![latex](/c/latex/${"a".repeat(32)}.svg)`;
eq("a picture becomes a link", safe("x ![p](https://e.org/a.png?q=1)"), "x [p](https://e.org/a.png?q=1)");
eq("raw HTML is text", safe('<img src="https://e.org/a">'), '&lt;img src="https://e.org/a">');
eq("a formula drawn here stays", safe(drawn), drawn);
eq("a formula from elsewhere does not", safe(drawn.replace("/c/latex", "/etc")), drawn.replace("/c/latex", "/etc").slice(1));
eq("code and plain tags stay", safe("`<img>` <b>x</b> 1 < 2 <https://e.org>"), "`<img>` <b>x</b> 1 < 2 <https://e.org>");
const pic = "![p](https://e.org/a.png)", tag = '<img src="https://e.org/a">';
for (const t of ["\\`" + pic + "\\`", "``" + pic + "`", "`a\nb` " + pic + " `c`", "`a\nb` " + tag + " `c`", "<https://e.org/`>" + pic + "`", "a | ` | " + pic + " `", "[x]\n\n![x]\n\n[x]: https://e.org/a.png"])
    ok("no way round it: " + JSON.stringify(t), !/!\[|<img/.test(safe(t)));
eq("code with a picture's signs stays", safe("use `vec![1, 2]` or `![x](y)`"), "use `vec![1, 2]` or `![x](y)`");

// the assistant on this computer: the question shows everything that belongs to it
function asks(params, agent = {}) {
    let shown; const src = read("nexus/services/assistant/Assistant.qml");
    const root = { agent, shown: true, flush() {}, settleText() {}, plain: t => t, matches: (m, t) => new RegExp(m).test(t), add: (k, e) => shown = e };
    new Function("root", "StringUtils", "Translation", "Quickshell", fn(src, "addApproval") + "\nreturn addApproval;")(root, { visible }, {}, {})(1, params);
    return shown;
}
eq("the words of a command stay apart", asks({ toolCall: { rawInput: { command: ["rm", "a b"] } } }).detail, 'rm "a b"');
const more = asks({ toolCall: { rawInput: { command: "ls", cwd: "/etc", description: "List" } } }, { approvals: [{ match: "^ls$", text: "Look?" }] });
eq("the folder is shown as well", more.detail, 'ls\ncwd: "/etc"');
eq("the plain words still fit", more.text, "Look?");
end();
