import QtQuick

ApiStrategy {
    property var call: null // what the model asks for: its arguments arrive in pieces

    function buildEndpoint(model: AiModel): string {
        return model.endpoint;
    }

    function buildRequestData(model: AiModel, messages, systemPrompt: string, temperature: real, tools: list<var>, filePath: string) {
        let baseData = {
            "model": model.model,
            "messages": [
                {role: "system", content: systemPrompt},
                ...messages.map(message => {
                    return {
                        "role": message.role,
                        "content": message.rawContent,
                    }
                }),
            ],
            "stream": true,
            "temperature": temperature,
        };
        if (tools?.length > 0) baseData.tools = tools; // an empty list is an error for OpenAI
        return model.extraParams ? Object.assign({}, baseData, model.extraParams) : baseData;
    }

    function buildAuthorizationHeader(apiKeyEnvVarName: string): string {
        return `-H @<(printf 'Authorization: Bearer %s\\n' "\$${apiKeyEnvVarName}")`;
    }

    function takeCall(message): var {
        const name = call.name;
        let args = {};
        try { args = JSON.parse(call.args) ?? {}; } catch (e) {}
        call = null;
        message.functionName = name;
        message.functionCall = { name: name, args: args };
        say(message, `\n\n[[ Function: ${name}(${JSON.stringify(args, null, 2)}) ]]\n`);
        return { name: name, args: args };
    }

    function parseResponseLine(line, message) {
        const data = readLine(line);
        if (!data) return {};
        if (data === "[DONE]") {
            endThinking(message);
            return call ? { functionCall: takeCall(message), finished: true } : { finished: true };
        }
        const error = errorIn(data);
        if (error) {
            endThinking(message);
            say(message, error);
            return { finished: true };
        }

        const choice = data.choices?.[0];
        sayDelta(message, textIn(choice?.delta?.content || data.message?.content), choice?.delta?.reasoning || choice?.delta?.reasoning_content || thoughtIn(choice?.delta?.content));
        for (const part of choice?.delta?.tool_calls ?? []) {
            if ((part.index ?? 0) !== (call?.index ?? part.index ?? 0)) continue; // one request at a time
            if (!call) call = { index: part.index ?? 0, name: "", args: "" };
            call.name += part.function?.name ?? "";
            const args = part.function?.arguments ?? "";
            call.args += typeof args === "string" ? args : JSON.stringify(args);
        }
        const result = { tokenUsage: tokensIn(data), finished: !!data.done };
        if (choice?.finish_reason && call) {
            endThinking(message);
            result.functionCall = takeCall(message);
        }
        return result;
    }

    function onRequestFinished(message) {
        endLines(message);
        return {};
    }

    function reset() {
        resetLines();
        call = null;
    }
}
