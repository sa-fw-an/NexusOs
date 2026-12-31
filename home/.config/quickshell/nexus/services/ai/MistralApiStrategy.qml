import QtQuick

ApiStrategy {
    function buildEndpoint(model: AiModel): string {
        return model.endpoint;
    }

    function buildRequestData(model: AiModel, messages, systemPrompt: string, temperature: real, tools: list<var>, filePath: string) {
        let baseData = {
            "model": model.model,
            "messages": [
                {role: "system", content: systemPrompt},
                ...messages.map(message => {
                    const hasFunctionCall = message.functionCall != undefined && message.functionName.length > 0
                    let messageData = {
                        "role": message.role,
                        "content": message.rawContent,
                    }
                    if (hasFunctionCall) {
                        if (message.functionResponse?.length > 0) {
                            messageData.name = message.functionName; // The API asks for the name next to the output of a function
                            messageData.role = "tool";
                            messageData.content = message.functionResponse;
                            messageData.tool_call_id = message.functionCall.id
                        }
                    }
                    return messageData
                }),
            ],
            "stream": true,
            "temperature": temperature,
        };
        if (tools?.length > 0) baseData.tools = tools;
        return model.extraParams ? Object.assign({}, baseData, model.extraParams) : baseData;
    }

    function buildAuthorizationHeader(apiKeyEnvVarName: string): string {
        return `-H @<(printf 'Authorization: Bearer %s\\n' "\$${apiKeyEnvVarName}")`;
    }

    function parseResponseLine(line, message) {
        const data = readLine(line);
        if (!data) return {};
        if (data === "[DONE]") {
            endThinking(message);
            return { finished: true };
        }
        const error = errorIn(data);
        if (error) {
            endThinking(message);
            say(message, error);
            return { finished: true };
        }

        const delta = data.choices?.[0]?.delta;
        const wanted = delta?.tool_calls?.[0]?.function;
        if (wanted) {
            let args = {};
            try { args = JSON.parse(wanted.arguments) ?? {}; } catch (e) {} // The arguments arrive as a JSON string
            endThinking(message);
            say(message, `\n\n[[ Function: ${wanted.name}(${JSON.stringify(args, null, 2)}) ]]\n`);
            message.functionName = wanted.name;
            message.functionCall = wanted.name;
            return { functionCall: { name: wanted.name, args: args, id: delta.tool_calls[0].id }, tokenUsage: tokensIn(data) };
        }
        sayDelta(message, textIn(delta?.content || data.message?.content), delta?.reasoning || delta?.reasoning_content || thoughtIn(delta?.content));
        return { tokenUsage: tokensIn(data) };
    }

    function onRequestFinished(message) {
        endLines(message);
        return {};
    }

    function reset() {
        resetLines();
    }
}
