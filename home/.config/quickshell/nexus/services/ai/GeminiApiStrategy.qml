import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.functions as CF

ApiStrategy {
    takesFiles: true
    readonly property string apiKeyEnvVarName: "API_KEY"
    readonly property string fileUriVarName: "file_uri"
    readonly property string fileMimeTypeVarName: "MIME_TYPE"
    readonly property string fileUriSubstitutionString: "{{ fileUriVarName }}"
    readonly property string fileMimeTypeSubstitutionString: "{{ fileMimeTypeVarName }}"
    property string buffer: ""
    
    function buildEndpoint(model: AiModel): string {
        return model.endpoint;
    }

    function buildRequestData(model: AiModel, messages, systemPrompt: string, temperature: real, tools: list<var>, filePath: string) {
        // Gemini takes a call only with its answer right behind it, and Gemini 3 only with the signature it came with
        const isCall = i => typeof messages[i]?.functionCall === "object" && messages[i].functionCall !== null
            && (messages[i].functionCall.signature || !/gemini-([3-9]|\d\d)/.test(model.model))
            && messages[i + 1]?.functionName === messages[i].functionName && messages[i + 1].functionResponse.length > 0;
        let contents = messages.map((message, i) => {
            const geminiApiRoleName = (message.role === "assistant") ? "model" : message.role;
            const usingSearch = tools[0]?.google_search !== undefined
            if (!usingSearch && isCall(i)) {
                const asked = message.functionCall, said = message.rawContent.split("\n\n[[ Function: ")[0];
                return {
                    "role": geminiApiRoleName,
                    "parts": [
                        ...(said.trim() ? [{ text: said }] : []),
                        Object.assign({ functionCall: { "name": asked.name, "args": asked.args ?? {} } }, asked.signature ? { thoughtSignature: asked.signature } : {})
                    ]
                }
            }
            if (!usingSearch && isCall(i - 1)) {
                return {
                    "role": geminiApiRoleName,
                    "parts": [{ 
                        functionResponse: {
                            "name": message.functionName,
                            "response": { "content": message.functionResponse }
                        }
                    }]
                }
            }
            return {
                "role": geminiApiRoleName,
                "parts": [
                    { text: message.rawContent },
                    ...(message.fileUri && message.fileUri.length > 0 ? [{ 
                        "file_data": {
                            "mime_type": message.fileMimeType,
                            "file_uri": message.fileUri
                        }
                    }] : [])
                ]
            }
        })
        if (filePath && filePath.length > 0) {
            const trimmedFilePath = CF.FileUtils.trimFileProtocol(filePath);
            // Add file_data part to the last message's parts array
            contents[contents.length - 1].parts.unshift({
                file_data: {
                    mime_type: fileMimeTypeSubstitutionString,
                    file_uri: fileUriSubstitutionString
                }
            });
        }
        let baseData = {
            "contents": contents,
            "tools": tools,
            "system_instruction": {
                "parts": [{ text: systemPrompt }]
            },
            "generationConfig": {
                "temperature": temperature,
            },
        };
        return model.extraParams ? Object.assign({}, baseData, model.extraParams) : baseData;
    }

    function buildAuthorizationHeader(apiKeyEnvVarName: string): string {
        return `-H @<(printf 'x-goog-api-key: %s\\n' "\$${apiKeyEnvVarName}")`; // not as an argument: every user can read those
    }

    function parseResponseLine(line, message) {
        if (line.startsWith("[")) {
            buffer += line.slice(1).trim();
        } else if (line === "]") {
            buffer += line.slice(0, -1).trim();
            return parseBuffer(message);
        } else if (line.startsWith(",")) {
            return parseBuffer(message);
        } else {
            buffer += line.trim();
        }
        return {};
    }

    function parseBuffer(message) {
        let finished = false;
        try {
            if (buffer.length === 0) return {};
            const dataJson = JSON.parse(buffer);

            // Uploaded file
            if (dataJson.uploadedFile) {
                message.fileUri = dataJson.uploadedFile.uri;
                message.fileMimeType = dataJson.uploadedFile.mimeType;
                return ({})
            }

            // Error response handling
            if (dataJson.error) {
                const errorMsg = `**Error ${dataJson.error.code}**: ${dataJson.error.message}`;
                message.rawContent += errorMsg;
                message.content += errorMsg;
                return { finished: true };
            }

            // The question itself was refused
            if (dataJson.promptFeedback?.blockReason && !dataJson.candidates) {
                const blocked = Translation.tr("Gemini did not answer this question (%1).").arg(dataJson.promptFeedback.blockReason);
                message.rawContent += blocked;
                message.content += blocked;
                return { finished: true };
            }

            // Nothing to read in this part
            if (!dataJson.candidates) return {};
            
            // The answer is complete
            if (dataJson.candidates[0]?.finishReason) {
                finished = true;
            }
            
            // One piece of the answer may hold several parts: text, and what the model asks for
            const parts = (dataJson.candidates[0]?.content?.parts ?? []).filter(part => !part.thought);
            const responseContent = parts.map(part => part.text ?? "").join(""); // the last piece may hold no text, only why the answer ended
            message.rawContent += responseContent;
            message.content += responseContent;
            const usage = dataJson.usageMetadata ? {
                input: dataJson.usageMetadata.promptTokenCount ?? -1,
                output: dataJson.usageMetadata.candidatesTokenCount ?? -1,
                total: dataJson.usageMetadata.totalTokenCount ?? -1
            } : undefined;
            const asking = parts.find(part => part.functionCall);
            if (asking) {
                const functionCall = asking.functionCall;
                message.functionName = functionCall.name;
                message.functionCall = { name: functionCall.name, args: functionCall.args ?? {}, signature: asking.thoughtSignature ?? "" };
                const newContent = `\n\n[[ Function: ${functionCall.name}(${JSON.stringify(functionCall.args, null, 2)}) ]]\n`
                message.rawContent += newContent;
                message.content += newContent;
                return { functionCall: message.functionCall, tokenUsage: usage, finished: finished };
            }
            const reason = dataJson.candidates[0]?.finishReason;
            if (message.content === "" && reason && reason !== "STOP") message.content = message.rawContent = Translation.tr("Gemini stopped without an answer (%1).").arg(reason);
            
            // Handle annotations and metadata
            const annotationSources = dataJson.candidates[0]?.groundingMetadata?.groundingChunks?.map(chunk => {
                return {
                    "type": "url_citation",
                    "text": chunk?.web?.title,
                    "url": chunk?.web?.uri,
                }
            }) ?? [];

            const annotations = dataJson.candidates[0]?.groundingMetadata?.groundingSupports?.map(citation => {
                return {
                    "type": "url_citation",
                    "start_index": citation.segment?.startIndex,
                    "end_index": citation.segment?.endIndex,
                    "text": citation.segment?.text,
                    "url": annotationSources[citation.groundingChunkIndices?.[0]]?.url, // left out when no source fits
                    "sources": citation.groundingChunkIndices
                }
            });
            message.annotationSources = annotationSources;
            message.annotations = annotations;
            message.searchQueries = dataJson.candidates[0]?.groundingMetadata?.webSearchQueries ?? [];

            if (usage) return { tokenUsage: usage, finished: finished };

        } catch (e) {
            console.log("[AI] Gemini: Could not parse buffer: ", e);
            message.rawContent += buffer;
            message.content += buffer;
        } finally {
            buffer = "";
        }
        return { finished: finished };
    }

    function onRequestFinished(message) {
        return parseBuffer(message);
    }
    
    function reset() {
        buffer = "";
    }

    function buildScriptFileSetup(filePath) {
        const trimmedFilePath = CF.FileUtils.trimFileProtocol(filePath);
        let content = ""

        // bash alone would end and leave the upload running when the question is stopped
        content += `trap 'kill "$upload" 2>/dev/null; exit 143' TERM\n`;
        content += `IMAGE_PATH='${CF.StringUtils.shellSingleQuoteEscape(trimmedFilePath)}'\n`;
        content += `${fileMimeTypeVarName}=$(file -b --mime-type "$IMAGE_PATH")\n`;
        content += 'NUM_BYTES=$(wc -c < "${IMAGE_PATH}")\n';
        content += `tmp_header_file="${Directories.temp}/ai/upload-header.tmp"\n`;
        content += `tmp_file_info_file="${Directories.temp}/ai/file-info.json.tmp"\n`;

        // Initial resumable request defining metadata.
        // The upload url is in the response headers: dump them to a file.
        content += 'curl --connect-timeout 15 --max-time 60 "https://generativelanguage.googleapis.com/upload/v1beta/files"'
            + ` -H @<(printf 'x-goog-api-key: %s\\n' "\$${apiKeyEnvVarName}")`
            + ' -D $tmp_header_file'
            + ' -H "X-Goog-Upload-Protocol: resumable"'
            + ' -H "X-Goog-Upload-Command: start"'
            + ' -H "X-Goog-Upload-Header-Content-Length: ${NUM_BYTES}"'
            + ` -H "X-Goog-Upload-Header-Content-Type: \${${fileMimeTypeVarName}}"`
            + ' -H "Content-Type: application/json"'
            + ` -d "{'file': {'display_name': 'Image'}}" 2> /dev/null &`
            + '\nupload=$!; wait "$upload"; upload=\n';

        // Get file upload header
        content += 'upload_url=$(grep -i "x-goog-upload-url: " "${tmp_header_file}" | cut -d" " -f2 | tr -d "\r")\n';
        content += 'rm "${tmp_header_file}"\n';

        // Upload the actual file
        content += 'curl --connect-timeout 15 --speed-limit 100 --speed-time 60 "${upload_url}"'
            + ` -H @<(printf 'x-goog-api-key: %s\\n' "\$${apiKeyEnvVarName}")`
            + ' -H "Content-Length: ${NUM_BYTES}"'
            + ' -H "X-Goog-Upload-Offset: 0"'
            + ' -H "X-Goog-Upload-Command: upload, finalize"'
            + ' --data-binary "@${IMAGE_PATH}" 2> /dev/null > "${tmp_file_info_file}" &'
            + '\nupload=$!; wait "$upload"; upload=\n';

        content += `${fileUriVarName}=$(jq -r ".file.uri" "$tmp_file_info_file")\n`
        content += `printf "{\\"uploadedFile\\": {\\"uri\\": \\"$${fileUriVarName}\\", \\"mimeType\\": \\"$${fileMimeTypeVarName}\\"}}\\n,\\n"\n`

        return content
    }

    function finalizeScriptContent(scriptContent: string): string {
        return scriptContent.replace(fileMimeTypeSubstitutionString, `'"\$${fileMimeTypeVarName}"'`)
                            .replace(fileUriSubstitutionString, `'"\$${fileUriVarName}"'`);
    }
}
