import QtQuick

QtObject {
    function buildEndpoint(model: AiModel): string { throw new Error("Not implemented") }
    function buildRequestData(model: AiModel, messages, systemPrompt: string, temperature: real, tools: list<var>, filePath: string) { throw new Error("Not implemented") }
    function buildAuthorizationHeader(apiKeyEnvVarName: string): string { throw new Error("Not implemented") }
    function parseResponseLine(line: string, message: AiMessageData) { throw new Error("Not implemented") }
    function onRequestFinished(message: AiMessageData): var { return {} } // Default: no special handling
    function reset() { } // Reset any internal state if needed

    // ---- for the services that answer line by line, as OpenAI does
    property bool isReasoning: false
    property string pending: "" // an error comes as JSON over several lines
    function readLine(line: string): var { // the JSON object, "[DONE]", or null when there is nothing to do yet
        let text = line.trim();
        if (text.startsWith("data:")) text = text.slice(5).trim();
        else if (!pending && (!text || /^(:|(event|id|retry):)/.test(text))) return null; // the other fields of an event stream
        else text = pending + text;
        if (!text || text === "[DONE]") return text || null;
        try {
            const data = JSON.parse(text);
            pending = "";
            return Array.isArray(data) ? data[0] : data;
        } catch (e) {
            pending = text + "\n";
            return null;
        }
    }
    function errorIn(data: var): string { // "" = none. Mistral has no field `error`
        const e = data.error ?? (data.choices ? null : typeof data.message === "string" || data.object === "error" ? data.message : data.detail);
        return e ? `**Error**: ${typeof e === "string" ? e : e.message || JSON.stringify(e)}` : "";
    }
    function say(message: var, text: string) {
        message.rawContent += text;
        message.content += text;
    }
    function endThinking(message: var) {
        if (!isReasoning) return;
        isReasoning = false;
        say(message, "\n\n</think>\n\n");
    }
    // Mistral's thinking models send a list: [{ type: "thinking", thinking: [{ text }] }, { type: "text", text }]
    function textIn(content: var): string { return typeof content === "string" ? content : Array.isArray(content) ? content.map(c => c?.text ?? "").join("") : ""; }
    function thoughtIn(content: var): string { return Array.isArray(content) ? content.map(c => textIn(c?.thinking)).join("") : ""; }
    function sayDelta(message: var, text: string, reasoning: string) {
        if (text) { endThinking(message); say(message, text); }
        else if (reasoning) {
            if (!isReasoning) { isReasoning = true; say(message, "\n\n<think>\n\n"); }
            say(message, reasoning);
        }
    }
    function endLines(message: var) {
        endThinking(message);
        if (pending) say(message, pending); // not JSON at all: better than silence
        pending = "";
    }
    function resetLines() { isReasoning = false; pending = ""; }
    function tokensIn(data: var): var {
        return data.usage ? { input: data.usage.prompt_tokens ?? -1, output: data.usage.completion_tokens ?? -1, total: data.usage.total_tokens ?? -1 } : undefined;
    }

    property bool takesFiles: false
    function buildScriptFileSetup(filePath) { return "" } // Default: no setup
    function finalizeScriptContent(scriptContent: string): string { return scriptContent } // Optionally modify/finalize script
}
