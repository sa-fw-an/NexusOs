pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common.functions as CF
import qs.modules.common
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs.services.ai
import qs.modules.common.store

/**
 * Basic service to handle LLM chats. Supports Google's and OpenAI's API formats.
 * Supports Gemini and OpenAI models.
 * Limitations:
 * - For now functions only work with Gemini API format
 */
Singleton {
    id: root

    property Component aiMessageComponent: AiMessageData {}
    property Component aiModelComponent: AiModel {}
    property Component geminiApiStrategy: GeminiApiStrategy {}
    property Component openaiApiStrategy: OpenAiApiStrategy {}
    property Component mistralApiStrategy: MistralApiStrategy {}
    readonly property string interfaceRole: "interface"
    readonly property string apiKeyEnvVarName: "API_KEY"

    signal responseFinished()

    // made when a question is sent: as a binding it was worked out again every minute and with every window that got the focus
    function systemPrompt(): string {
        let prompt = Config.options?.ai?.systemPrompt ?? "";
        const words = root.promptSubstitutions();
        for (let key in words) {
            // QML/JS doesn't support replaceAll, so use split/join
            prompt = prompt.split(key).join(words[key]);
        }
        return prompt;
    }
    property var messageIDs: []
    property var messageByID: ({})
    readonly property var apiKeys: KeyringStorage.keyringData?.apiKeys ?? {}
    readonly property var apiKeysLoaded: KeyringStorage.loaded
    readonly property bool currentModelHasApiKey: {
        const model = models[currentModelId];
        if (!model || !model.requires_key) return true;
        if (!apiKeysLoaded) return false;
        const key = apiKeys[model.key_id];
        return (key?.length > 0);
    }
    property var postResponseHook
    property real temperature: Persistent.states?.ai?.temperature ?? 0.5
    property QtObject tokenCount: QtObject {
        property int input: -1
        property int output: -1
        property int total: -1
    }

    function idForMessage(message) {
        // Generate a unique ID using timestamp and random value
        return Date.now().toString(36) + Math.random().toString(36).substr(2, 8);
    }

    function safeModelName(modelName) {
        return modelName.replace(/:/g, "_").replace(/ /g, "-").replace(/\//g, "-")
    }

    property list<var> defaultPrompts: []
    property list<var> userPrompts: []
    property list<var> promptFiles: [...defaultPrompts, ...userPrompts]
    property list<var> savedChats: []

    function promptSubstitutions(): var {
        return {
            "{DISTRO}": SystemInfo.distroName,
            "{DATETIME}": `${DateTime.time}, ${DateTime.collapsedCalendarFormat}`,
            "{WINDOWCLASS}": ToplevelManager.activeToplevel?.appId ?? "Unknown",
            "{DE}": `${SystemInfo.desktopEnvironment} (${SystemInfo.windowingSystem})`
        };
    }

    // Gemini: https://ai.google.dev/gemini-api/docs/function-calling
    // OpenAI: https://platform.openai.com/docs/guides/function-calling
    property string toolForNow: "" // for one answer, before the chosen one
    property string currentTool: root.toolForNow || (Config?.options.ai.tool ?? "search")
    property var tools: {
        "gemini": {
            "functions": [{"functionDeclarations": [
                {
                    "name": "switch_to_search_mode",
                    "description": "Search the web",
                },
                {
                    "name": "get_shell_config",
                    "description": "Get the desktop shell config file contents",
                },
                {
                    "name": "set_shell_config",
                    "description": "Set a field in the desktop graphical shell config file. Must only be used after `get_shell_config`.",
                    "parameters": {
                        "type": "object",
                        "properties": {
                            "key": {
                                "type": "string",
                                "description": "The key to set, e.g. `bar.borderless`. MUST NOT BE GUESSED, use `get_shell_config` to see what keys are available before setting.",
                            },
                            "value": {
                                "type": "string",
                                "description": "The value to set, e.g. `true`"
                            }
                        },
                        "required": ["key", "value"]
                    }
                },
                {
                    "name": "run_shell_command",
                    "description": "Run a shell command in bash and get its output. Use this only for quick commands that don't require user interaction. For commands that require interaction, ask the user to run manually instead.",
                    "parameters": {
                        "type": "object",
                        "properties": {
                            "command": {
                                "type": "string",
                                "description": "The bash command to run",
                            },
                        },
                        "required": ["command"]
                    }
                },
            ]}],
            "search": [{
                "google_search": {}
            }],
            "none": []
        },
        "openai": {
            "functions": [
                {
                    "type": "function",
                    "function": {
                        "name": "get_shell_config",
                        "description": "Get the desktop shell config file contents",
                        "parameters": {}
                    },
                },
                {
                    "type": "function",
                    "function": {
                        "name": "set_shell_config",
                        "description": "Set a field in the desktop graphical shell config file. Must only be used after `get_shell_config`.",
                        "parameters": {
                            "type": "object",
                            "properties": {
                                "key": {
                                    "type": "string",
                                    "description": "The key to set, e.g. `bar.borderless`. MUST NOT BE GUESSED, use `get_shell_config` to see what keys are available before setting.",
                                },
                                "value": {
                                    "type": "string",
                                    "description": "The value to set, e.g. `true`"
                                }
                            },
                            "required": ["key", "value"]
                        }
                    }
                },
                {
                    "type": "function",
                    "function": {
                        "name": "run_shell_command",
                        "description": "Run a shell command in bash and get its output. Use this only for quick commands that don't require user interaction. For commands that require interaction, ask the user to run manually instead.",
                        "parameters": {
                            "type": "object",
                            "properties": {
                                "command": {
                                    "type": "string",
                                    "description": "The bash command to run",
                                },
                            },
                            "required": ["command"]
                        }
                    },
                },
            ],
            "search": [],
            "none": [],
        },
        "mistral": {
            "functions": [
                {
                    "type": "function",
                    "function": {
                        "name": "get_shell_config",
                        "description": "Get the desktop shell config file contents",
                        "parameters": {}
                    },
                },
                {
                    "type": "function",
                    "function": {
                        "name": "set_shell_config",
                        "description": "Set a field in the desktop graphical shell config file. Must only be used after `get_shell_config`.",
                        "parameters": {
                            "type": "object",
                            "properties": {
                                "key": {
                                    "type": "string",
                                    "description": "The key to set, e.g. `bar.borderless`. MUST NOT BE GUESSED, use `get_shell_config` to see what keys are available before setting.",
                                },
                                "value": {
                                    "type": "string",
                                    "description": "The value to set, e.g. `true`"
                                }
                            },
                            "required": ["key", "value"]
                        }
                    }
                },
                {
                    "type": "function",
                    "function": {
                        "name": "run_shell_command",
                        "description": "Run a shell command in bash and get its output. Use this only for quick commands that don't require user interaction. For commands that require interaction, ask the user to run manually instead.",
                        "parameters": {
                            "type": "object",
                            "properties": {
                                "command": {
                                    "type": "string",
                                    "description": "The bash command to run",
                                },
                            },
                            "required": ["command"]
                        }
                    },
                },
            ],
            "search": [],
            "none": [],
        }
    }
    property list<var> availableTools: Object.keys(root.tools[models[currentModelId]?.api_format] ?? {})
    property var toolDescriptions: {
        "functions": Translation.tr("Commands, edit configs, search.\nTakes an extra turn to switch to search mode if that's needed"),
        "search": Translation.tr("Gives the model search capabilities (immediately)"),
        "none": Translation.tr("Disable tools")
    }

    // Model properties:
    // - name: Name of the model
    // - icon: Icon name of the model
    // - description: Description of the model
    // - endpoint: Endpoint of the model
    // - model: Model name of the model
    // - requires_key: Whether the model requires an API key
    // - key_id: The identifier of the API key. Use the same identifier for models that can be accessed with the same key.
    // - key_get_link: Link to get an API key
    // - key_get_description: Description of pricing and how to get an API key
    // - api_format: The API format of the model. Can be "openai" or "gemini". Default is "openai".
    // - extraParams: Extra parameters to be passed to the model. This is a JSON object.
    readonly property var onlineModels: Config.options.policies.ai === 2 ? {} : {
        "gemini-2.5-flash": aiModelComponent.createObject(this, {
            "name": "Gemini 2.5 Flash",
            "icon": "google-gemini-symbolic",
            "description": Translation.tr("Online | Google's model\nNewer model that's slower than its predecessor but should deliver higher quality answers"),
            "homepage": "https://aistudio.google.com",
            "endpoint": "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:streamGenerateContent",
            "model": "gemini-2.5-flash",
            "requires_key": true,
            "key_id": "gemini",
            "key_get_link": "https://aistudio.google.com/app/apikey",
            "key_get_description": Translation.tr("**Pricing**: free. Data used for training.\n\n**Instructions**: Log into Google account, allow AI Studio to create a Google Cloud project, go back and click Get API key"),
            "api_format": "gemini",
        }),
        "gemini-3-flash": aiModelComponent.createObject(this, {
            "name": "Gemini 3 Flash",
            "icon": "google-gemini-symbolic",
            "description": Translation.tr("Online | Google's model\nPro-level intelligence at the speed and pricing of Flash."),
            "homepage": "https://aistudio.google.com",
            "endpoint": "https://generativelanguage.googleapis.com/v1beta/models/gemini-3-flash-preview:streamGenerateContent",
            "model": "gemini-3-flash-preview",
            "requires_key": true,
            "key_id": "gemini",
            "key_get_link": "https://aistudio.google.com/app/apikey",
            "key_get_description": Translation.tr("**Pricing**: free. Data used for training.\n\n**Instructions**: Log into Google account, allow AI Studio to create a Google Cloud project, go back and click Get API key"),
            "api_format": "gemini",
        }),
        "mistral-medium-3": aiModelComponent.createObject(this, {
            "name": "Mistral Medium 3",
            "icon": "mistral-symbolic",
            "description": Translation.tr("Online | %1's model | Delivers fast, responsive and well-formatted answers. Disadvantages: uses tools less readily; may call functions that do not exist").arg("Mistral"),
            "homepage": "https://mistral.ai/news/mistral-medium-3",
            "endpoint": "https://api.mistral.ai/v1/chat/completions",
            "model": "mistral-medium-2505",
            "requires_key": true,
            "key_id": "mistral",
            "key_get_link": "https://console.mistral.ai/api-keys",
            "key_get_description": Translation.tr("**Instructions**: Log into Mistral account, go to Keys on the sidebar, click Create new key"),
            "api_format": "mistral",
        }),
    }
    property var addedModels: ({}) // from Ollama and from the config
    property var models: Object.assign({}, root.onlineModels, root.addedModels)
    property var modelList: Object.keys(root.models)
    property var currentModelId: Persistent.states?.ai?.model || modelList[0]

    property var apiStrategies: {
        "openai": openaiApiStrategy.createObject(this),
        "gemini": geminiApiStrategy.createObject(this),
        "mistral": mistralApiStrategy.createObject(this),
    }
    property ApiStrategy currentApiStrategy: apiStrategies[models[currentModelId]?.api_format || "openai"]

    function addUserModels() {
        (Config?.options.ai?.extraModels ?? []).forEach(model => {
            if (typeof model?.model !== "string") { console.warn("[AI] an entry of ai.extraModels has no `model`"); return; } // the others still count
            const safeModelName = root.safeModelName(model["model"]);
            root.addModel(safeModelName, model)
        });
    }

    Connections {
        target: Config
        function onReadyChanged() {
            if (!Config.ready) return;
            root.addUserModels()
        }
    }

    property string requestScriptFilePath: `${Directories.temp}/ai/request.sh`
    property string pendingFilePath: ""

    Component.onCompleted: {
        setModel(currentModelId, false, false); // Do necessary setup for model
        root.addUserModels() // Config onReadyChanged above might not fire if config is loaded before this service
    }

    function guessModelLogo(model) {
        if (model.includes("llama")) return "ollama-symbolic";
        if (model.includes("gemma")) return "google-gemini-symbolic";
        if (model.includes("deepseek")) return "deepseek-symbolic";
        if (/^phi\d*:/i.test(model)) return "microsoft-symbolic";
        return "ollama-symbolic";
    }

    function guessModelName(model) {
        const replaced = model.replace(/-/g, ' ').replace(/:/g, ' ');
        let words = replaced.split(' ');
        words[words.length - 1] = words[words.length - 1].replace(/(\d+)b$/, (_, num) => `${num}B`)
        words = words.map((word) => {
            return (word.charAt(0).toUpperCase() + word.slice(1))
        });
        if (words[words.length - 1] === "Latest") words.pop();
        else words[words.length - 1] = `(${words[words.length - 1]})`; // Surround the last word with square brackets
        const result = words.join(' ');
        return result;
    }

    function addModel(modelName, data) {
        const before = root.addedModels[modelName];
        root.addedModels = Object.assign({}, root.addedModels, {
            [modelName]: aiModelComponent.createObject(this, data)
        });
        before?.destroy(1000);
    }

    Process {
        id: getOllamaModels
        running: true
        command: ["bash", "-c", `${Directories.scriptPath}/ai/show-installed-ollama-models.sh`.replace(/file:\/\//, "")]
        stdout: SplitParser {
            onRead: data => {
                try {
                    if (data.length === 0) return;
                    const dataJson = JSON.parse(data);
                    dataJson.forEach(model => {
                        const safeModelName = root.safeModelName(model);
                        root.addModel(safeModelName, {
                            "name": guessModelName(model),
                            "icon": guessModelLogo(model),
                            "description": Translation.tr("Local Ollama model | %1").arg(model),
                            "homepage": `https://ollama.com/library/${model}`,
                            "endpoint": "http://localhost:11434/v1/chat/completions",
                            "model": model,
                            "requires_key": false,
                        })
                    });
                } catch (e) {
                    console.log("Could not fetch Ollama models:", e);
                }
            }
        }
    }

    Process {
        id: getDefaultPrompts
        running: true
        command: ["ls", "-1", Directories.defaultAiPrompts]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.length === 0) return;
                root.defaultPrompts = text.split("\n")
                    .filter(fileName => fileName.endsWith(".md") || fileName.endsWith(".txt"))
                    .map(fileName => `${Directories.defaultAiPrompts}/${fileName}`)
            }
        }
    }

    Process {
        id: getUserPrompts
        running: true
        command: ["ls", "-1", Directories.userAiPrompts]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.length === 0) return;
                root.userPrompts = text.split("\n")
                    .filter(fileName => fileName.endsWith(".md") || fileName.endsWith(".txt"))
                    .map(fileName => `${Directories.userAiPrompts}/${fileName}`)
            }
        }
    }

    Process {
        id: getSavedChats
        running: true
        // a chat that was deleted leaves no good copy behind (SafeFile names it after the path below the home folder)
        command: ["sh", "-c", `d=$1; [ -d "$d" ] || exit 0; p="$2/$(printf %s "\${d#"$HOME"/}" | sed 's,^[./]*,,; s,/,_,g')_"; for g in "$p"*.json; do n=\${g#"$p"}; [ ! -f "$g" ] || [ -e "$d/$n" ] || rm -f -- "$g"; done; ls -1 -- "$d"`,
            "sh", Directories.aiChats, `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/nexus/good`]
        stdout: StdioCollector {
            onStreamFinished: {
                root.savedChats = text.split("\n")
                    .filter(fileName => fileName.endsWith(".json"))
                    .map(fileName => `${Directories.aiChats}/${fileName}`)
            }
        }
    }

    FileView {
        id: promptLoader
        watchChanges: false;
        property bool asked: false
        onLoadFailed: {
            if (!promptLoader.asked) return;
            promptLoader.asked = false;
            root.addMessage(Translation.tr("The prompt file %1 can't be read.").arg(`\`${CF.FileUtils.trimFileProtocol(promptLoader.path)}\``), root.interfaceRole);
        }
        onLoadedChanged: {
            if (!promptLoader.loaded) return;
            promptLoader.asked = false;
            Config.options.ai.systemPrompt = promptLoader.text();
            root.addMessage(Translation.tr("Loaded the following system prompt\n\n---\n\n%1").arg(Config.options.ai.systemPrompt), root.interfaceRole);
        }
    }

    function printPrompt() {
        root.addMessage(Translation.tr("The current system prompt is\n\n---\n\n%1").arg(Config.options.ai.systemPrompt), root.interfaceRole);
    }

    function loadPrompt(filePath) {
        promptLoader.path = "" // Unload
        promptLoader.asked = true;
        promptLoader.path = CF.FileUtils.expandHome(filePath); // Load
        promptLoader.reload();
    }

    function addMessage(message, role, saved = true) {
        if (message.length === 0) return;
        const aiMessage = aiMessageComponent.createObject(root, {
            "role": role,
            "content": message,
            "rawContent": message,
            "thinking": false,
            "done": true,
            "saved": saved,
        });
        root.append(aiMessage);
    }
    function append(message) { // the message first: the list on screen looks it up as soon as its id is there
        const id = idForMessage(message);
        root.messageByID[id] = message;
        root.messageIDs = [...root.messageIDs, id];
    }
    function inChat(message): bool { return root.messageIDs.some(id => root.messageByID[id] === message); }
    // A message that left the chat is let go. One that a program still writes into goes when that has ended.
    function release(message) {
        if (!message || message === requester.message && requester.running || message === commandExecutionProc.message && commandExecutionProc.running) return;
        message.destroy(2000); // its row is still going away
    }

    function removeMessage(index) {
        if (index < 0 || index >= messageIDs.length) return;
        const id = root.messageIDs[index], message = root.messageByID[id];
        root.messageIDs.splice(index, 1);
        root.messageIDs = [...root.messageIDs];
        delete root.messageByID[id];
        // the question that waits for the key was taken back
        if (message?.role === "user" && !root.messageIDs.slice(index).some(i => root.messageByID[i]?.role === "user")) requester.waitsForKey = false;
        if (message && message === requester.message && requester.running && !message.done) requester.running = false; // nobody waits for the rest
        root.release(message);
    }

    function addApiKeyAdvice(model) {
        root.addMessage(
            Translation.tr('To set an API key, pass it with the %4 command\n\nTo view the key, pass "get" with the command<br/>\n\n### For %1:\n\n**Link**: %2\n\n%3')
                .arg(model.name).arg(model.key_get_link).arg(model.key_get_description ?? Translation.tr("<i>No further instruction provided</i>")).arg("/key"), 
            Ai.interfaceRole
        );
    }

    function getModel() {
        return models[currentModelId];
    }

    // on this computer: nothing is sent to anybody
    function isLocal(model) {
        return /^https?:\/\/(localhost|127\.0\.0\.1|\[::1\])(:\d+)?(\/|$)/i.test(model?.endpoint ?? "");
    }
    function onlineRefused(model) {
        if (Config.options.policies.ai !== 2 || root.isLocal(model)) return false;
        root.addMessage(Translation.tr("Online models disallowed\n\nControlled by `policies.ai` config option"), root.interfaceRole);
        return true;
    }

    function setModel(modelId, feedback = true, setPersistentState = true) {
        const wanted = (modelId || "").toLowerCase();
        modelId = modelList.find(m => m.toLowerCase() === wanted) ?? ""; // names keep their capitals (Qwen/Qwen3-32B)
        if (modelId !== "") {
            const model = models[modelId]
            // See if policy prevents online models
            if (root.onlineRefused(model)) return;
            if (setPersistentState) Persistent.states.ai.model = modelId;
            if (feedback) root.addMessage(Translation.tr("Model set to %1").arg(model.name), root.interfaceRole);
            if (model.requires_key) {
                // If key not there show advice
                if (root.apiKeysLoaded && (!root.apiKeys[model.key_id] || root.apiKeys[model.key_id].length === 0)) {
                    root.addApiKeyAdvice(model)
                }
            }
        } else {
            if (feedback) root.addMessage(Translation.tr("Invalid model. Supported: \n```\n") + modelList.join("\n```\n```\n") + "\n```", Ai.interfaceRole)
        }
    }

    function setTool(tool) {
        if (!root.tools[models[currentModelId]?.api_format] || !(tool in root.tools[models[currentModelId]?.api_format])) {
            root.addMessage(Translation.tr("Invalid tool. Supported tools:\n- %1").arg(root.availableTools.join("\n- ")), root.interfaceRole);
            return false;
        }
        Config.options.ai.tool = tool;
        return true;
    }
    
    function setTemperature(value) {
        if (isNaN(value) || value < 0 || value > 2) {
            root.addMessage(Translation.tr("Temperature must be between 0 and 2"), Ai.interfaceRole);
            return;
        }
        Persistent.states.ai.temperature = value;
        root.temperature = value;
        root.addMessage(Translation.tr("Temperature set to %1").arg(value), Ai.interfaceRole);
    }

    // The chosen model can go away: removed from Ollama or from the config, or online models were switched off
    function sayModelMissing() {
        getOllamaModels.running = true; // it may only have been started after the desktop: then the next try finds it
        root.addMessage(root.modelList.length === 0 ? Translation.tr("There is no model to ask. Add one in Ollama, or allow online models in Settings.")
            : Translation.tr("The model %1 is not available any more. Choose another one with the %2 command.").arg(`\`${root.currentModelId}\``).arg("/model"), Ai.interfaceRole);
    }

    function setApiKey(key) {
        const model = models[currentModelId];
        if (!model) { root.sayModelMissing(); return; }
        if (!model.requires_key) {
            root.addMessage(Translation.tr("%1 does not require an API key").arg(model.name), Ai.interfaceRole);
            return;
        }
        if (!key || key.length === 0) {
            const model = models[currentModelId];
            root.addApiKeyAdvice(model)
            return;
        }
        KeyringStorage.setNestedField(["apiKeys", model.key_id], key.trim());
        root.addMessage(Translation.tr("API key set for %1").arg(model.name), Ai.interfaceRole);
    }

    function printApiKey() {
        const model = models[currentModelId];
        if (!model) { root.sayModelMissing(); return; }
        if (model.requires_key) {
            const key = root.apiKeys[model.key_id];
            if (key) {
                root.addMessage(Translation.tr("API key:\n\n```txt\n%1\n```").arg(key), Ai.interfaceRole, false); // keys are kept in the keyring only
            } else {
                root.addMessage(Translation.tr("No API key set for %1").arg(model.name), Ai.interfaceRole);
            }
        } else {
            root.addMessage(Translation.tr("%1 does not require an API key").arg(model.name), Ai.interfaceRole);
        }
    }

    function printTemperature() {
        root.addMessage(Translation.tr("Temperature: %1").arg(root.temperature), Ai.interfaceRole);
    }

    function clearMessages() {
        requester.again = requester.waitsForKey = false; // the question that waits is gone too
        root.toolForNow = "";
        root.postResponseHook = null;
        const gone = root.messageIDs.map(id => root.messageByID[id]);
        root.messageIDs = [];
        root.messageByID = ({});
        if (requester.running) requester.running = false; // nobody waits for this answer any more
        gone.forEach(root.release);
        root.tokenCount.input = -1;
        root.tokenCount.output = -1;
        root.tokenCount.total = -1;
    }

    FileView {
        id: requesterScriptFile
        blockWrites: true // the request starts right after: it must not run the one before
    }

    Process {
        id: requester
        property list<string> baseCommand: ["bash"]
        property AiMessageData message
        property ApiStrategy currentStrategy
        property bool again: false // a question that came while this answer was still arriving
        property bool waitsForKey: false // a question that came before the keyring was read

        function markDone() {
            requester.message.done = true;
            requester.message.thinking = false; // also when nothing came
            if (root.postResponseHook && !requester.again) { // it belongs to the request that waits
                root.postResponseHook();
                root.postResponseHook = null; // Reset hook after use
            }
            root.saveChat("lastSession")
            root.responseFinished()
        }

        function makeRequest() {
            // the rest of the running answer belongs to its own message: ask when it is complete
            if (requester.running) { requester.again = true; return; }
            requester.again = false;
            const model = models[currentModelId];
            if (!model) { root.sayModelMissing(); return; }
            if (root.onlineRefused(model)) return; // also a model that was chosen earlier
            if (!root.tools[model.api_format]) {
                root.addMessage(Translation.tr("The model %1 has an unknown API format: %2").arg(model.name).arg(`\`${model.api_format}\``), root.interfaceRole);
                return;
            }

            // Without the key the question would only be refused: it is sent when the keyring has answered
            if (model.requires_key && !KeyringStorage.loaded) {
                if (!requester.waitsForKey) {
                    requester.waitsForKey = true;
                    KeyringStorage.fetchKeyringData();
                }
                return;
            }
            requester.waitsForKey = false;

            requester.currentStrategy = root.currentApiStrategy;
            requester.currentStrategy.reset(); // Reset strategy state

            /* Put API key in environment variable */
            requester.environment[`${root.apiKeyEnvVarName}`] = model.requires_key ? root.apiKeys?.[model.key_id] ?? "" : "" // a model without one must not get the key of the last service

            /* Build endpoint, request data */
            const endpoint = root.currentApiStrategy.buildEndpoint(model);
            const messageArray = root.messageIDs.map(id => root.messageByID[id]);
            const filteredMessageArray = messageArray.filter(message => message.role !== Ai.interfaceRole);
            const data = root.currentApiStrategy.buildRequestData(model, filteredMessageArray, root.systemPrompt(), root.temperature, root.tools[model.api_format][root.currentTool], root.pendingFilePath);

            let requestHeaders = {
                "Content-Type": "application/json",
            }
            
            if (root.pendingFilePath !== "" && !requester.currentStrategy.takesFiles) {
                root.pendingFilePath = "";
                root.addMessage(Translation.tr("The file was not sent: that only works with Gemini."), root.interfaceRole);
            }

            /* Create local message object */
            requester.message = root.aiMessageComponent.createObject(root, {
                "role": "assistant",
                "model": currentModelId,
                "content": "",
                "rawContent": "",
                "thinking": true,
                "done": false,
            });
            root.append(requester.message);

            /* Build header string for curl */ 
            let headerString = Object.entries(requestHeaders)
                .filter(([k, v]) => v && v.length > 0)
                .map(([k, v]) => `-H '${k}: ${v}'`)
                .join(' ');


            /* Get authorization header from strategy */
            const authHeader = requester.currentStrategy.buildAuthorizationHeader(root.apiKeyEnvVarName);
            
            /* Script shebang */
            const scriptShebang = "#!/usr/bin/env bash\n";

            /* Create extra setup when there's an attached file */
            let scriptFileSetupContent = ""
            if (root.pendingFilePath && root.pendingFilePath.length > 0) {
                requester.message.localFilePath = root.pendingFilePath;
                scriptFileSetupContent = requester.currentStrategy.buildScriptFileSetup(root.pendingFilePath);
                root.pendingFilePath = ""
            }

            /* Create command string */
            let scriptRequestContent = ""
            scriptRequestContent += `exec curl --no-buffer --connect-timeout 15 --speed-limit 1 --speed-time 600 "${endpoint}"` // a model may think for minutes before the first word. exec: stopping the script stops it too
                + ` ${headerString}`
                + (authHeader ? ` ${authHeader}` : "")
                + ` --data-binary @<(printf %s '${CF.StringUtils.shellSingleQuoteEscape(JSON.stringify(data))}')` // not as an argument: every user can read those, and 128 KB is their limit
                + "\n"
            
            /* Send the request */
            const scriptContent = requester.currentStrategy.finalizeScriptContent(scriptShebang + scriptFileSetupContent + scriptRequestContent)
            const shellScriptPath = CF.FileUtils.trimFileProtocol(root.requestScriptFilePath)
            requesterScriptFile.path = Qt.resolvedUrl(shellScriptPath)
            requesterScriptFile.setText(scriptContent)
            requester.command = baseCommand.concat([shellScriptPath]);
            requester.running = true
        }

        stdout: SplitParser {
            onRead: data => {
                if (data.length === 0 || !root.inChat(requester.message)) return;
                if (requester.message.thinking) requester.message.thinking = false;

                // Handle response line
                try {
                    const result = requester.currentStrategy.parseResponseLine(data, requester.message);

                    if (result.functionCall && requester.message.requestState === "waiting") { // the question on screen stays what it is
                        const more = "\n\n" + Translation.tr("Only one request at a time: this one was not done.") + "\n";
                        requester.message.rawContent += more;
                        requester.message.content += more;
                    } else if (result.functionCall) {
                        requester.message.functionCall = result.functionCall;
                        root.handleFunctionCall(result.functionCall.name, result.functionCall.args, requester.message);
                    }
                    if (result.tokenUsage) {
                        root.tokenCount.input = result.tokenUsage.input;
                        root.tokenCount.output = result.tokenUsage.output;
                        root.tokenCount.total = result.tokenUsage.total;
                    }
                    if (result.finished) {
                        requester.markDone();
                    }
                    
                } catch (e) {
                    console.log("[AI] Could not parse response: ", e);
                    requester.message.rawContent += data;
                    requester.message.content += data;
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            const message = requester.message;
            if (!root.inChat(message)) { // removed or cleared meanwhile
                message.destroy(2000);
                if (requester.again) Qt.callLater(() => { if (requester.again) requester.makeRequest(); });
                return;
            }
            const result = requester.currentStrategy.onRequestFinished(message);
            if (exitCode !== 0 && requester.message.content === "") {
                requester.message.content = requester.message.rawContent = Translation.tr("%1 could not be reached. Check the connection and try again.")
                    .arg(root.models[requester.message.model]?.name ?? requester.message.model);
            }
            if (result.finished) {
                requester.markDone();
            } else if (!requester.message.done) {
                requester.markDone();
            }

            // Handle error responses
            if (requester.message.content.includes("API key not valid")) {
                root.addApiKeyAdvice(models[requester.message.model]);
            }
            if (requester.again) Qt.callLater(() => { if (requester.again) requester.makeRequest(); });
        }
    }

    Connections {
        target: KeyringStorage
        function onLoadedChanged() { if (KeyringStorage.loaded && requester.waitsForKey) Qt.callLater(() => { if (requester.waitsForKey) requester.makeRequest(); }); }
        function onUnread() {
            if (!requester.waitsForKey || KeyringStorage.loaded) return;
            requester.waitsForKey = false;
            root.addMessage(Translation.tr("The API key can't be read: the keyring is locked or does not answer. Unlock it and ask again."), root.interfaceRole);
        }
    }

    function sendUserMessage(message) {
        if (message.length === 0) return;
        root.addMessage(message, "user");
        requester.makeRequest();
    }

    function attachFile(filePath: string) {
        const path = CF.FileUtils.trimFileProtocol(filePath);
        root.pendingFilePath = path.startsWith("~") ? CF.FileUtils.expandHome(path) : path;
    }

    function regenerate(messageIndex) {
        if (messageIndex < 0 || messageIndex >= messageIDs.length) return;
        const id = root.messageIDs[messageIndex];
        const message = root.messageByID[id];
        if (message.role !== "assistant") return;
        // Remove all messages after this one
        for (let i = root.messageIDs.length - 1; i >= messageIndex; i--) {
            root.removeMessage(i);
        }
        if (requester.running && !requester.message.done) requester.running = false; // its answer was just removed
        requester.makeRequest();
    }

    function createFunctionOutputMessage(name, output, includeOutputInChat = true) {
        return aiMessageComponent.createObject(root, {
            "role": "user",
            "content": `[[ Output of ${name} ]]${includeOutputInChat ? ("\n\n<think>\n" + output + "\n</think>") : ""}`,
            "rawContent": `[[ Output of ${name} ]]${includeOutputInChat ? ("\n\n<think>\n" + output + "\n</think>") : ""}`,
            "functionName": name,
            "functionResponse": output,
            "thinking": false,
            "done": true,
        });
    }

    function addFunctionOutputMessage(name, output) {
        root.append(createFunctionOutputMessage(name, output));
    }

    // Nothing the model asks for is done before the user allowed it. The request is kept apart from the text of the answer:
    // AiRequest.qml shows it, and exactly that is done.
    function askUser(message: AiMessageData, request) {
        message.request = request;
        message.requestState = "waiting";
        message.functionPending = true;
    }

    function rejectCommand(message: AiMessageData) {
        if (!message.functionPending) return;
        message.functionPending = false; // User decided, no more "thinking"
        message.requestState = "refused";
        addFunctionOutputMessage(message.request.name, Translation.tr("Command rejected by user"))
    }

    function approveCommand(message: AiMessageData) {
        if (!message.functionPending) return;
        const request = message.request;
        if (request.name === "run_shell_command" && commandExecutionProc.running) { // one at a time: its output goes to its own message
            root.addMessage(Translation.tr("Another command is still running. Approve this one when it has ended."), root.interfaceRole);
            return;
        }
        message.functionPending = false; // User decided, no more "thinking"
        message.requestState = "allowed";

        if (request.name === "get_shell_config") {
            addFunctionOutputMessage(request.name, JSON.stringify(CF.ObjectUtils.toPlainObject(Config.options)));
            requester.makeRequest();
            return;
        }
        if (request.name === "set_shell_config") {
            let answer = Translation.tr("%1 is set to %2").arg(request.key).arg(typeof request.value === "object" ? JSON.stringify(request.value) : request.value);
            try { Config.setNestedValue(request.key, request.value); } catch (e) { answer = `${e}`; }
            addFunctionOutputMessage(request.name, answer);
            requester.makeRequest();
            return;
        }

        const responseMessage = createFunctionOutputMessage(request.name, "", false);
        root.append(responseMessage);

        commandExecutionProc.message = responseMessage;
        commandExecutionProc.lines = [];
        commandExecutionProc.size = 0;
        commandExecutionProc.cut = false;
        commandExecutionProc.baseMessageContent = responseMessage.content;
        commandExecutionProc.shellCommand = request.command;
        commandExecutionProc.running = true; // Start the command execution
    }

    Process {
        id: commandExecutionProc
        property string shellCommand: ""
        property AiMessageData message
        property string baseMessageContent: ""
        command: ["bash", "-c", `exec 2>&1 </dev/null\n${shellCommand}`] // what went wrong is said on stderr; nobody can answer a question on its input
        // A command that never stops talking (yes, journalctl -f) is ended: its output would fill the memory of the desktop
        readonly property int most: 200000
        property var lines: []
        property int size: 0
        property bool cut: false
        function showOutput() {
            message.functionResponse = lines.map(line => line + "\n\n").join("");
            const updatedContent = baseMessageContent + `\n\n<think>\n<tt>${message.functionResponse}</tt>\n</think>`;
            message.rawContent = updatedContent;
            message.content = updatedContent;
        }
        stdout: SplitParser {
            onRead: (output) => {
                if (commandExecutionProc.cut) return;
                commandExecutionProc.lines.push(output);
                commandExecutionProc.size += output.length;
                if (commandExecutionProc.size > commandExecutionProc.most) {
                    commandExecutionProc.cut = true;
                    commandExecutionProc.running = false;
                }
                if (!outputSoon.running) outputSoon.start(); // not for each line: the whole text is put together again
            }
        }
        onExited: (exitCode, exitStatus) => {
            outputSoon.stop();
            if (commandExecutionProc.lines.length > 0) commandExecutionProc.showOutput();
            if (commandExecutionProc.cut) {
                const much = Translation.tr("The command was stopped: it printed more than %1 characters.").arg(commandExecutionProc.most);
                commandExecutionProc.message.functionResponse += `[[ ${much} ]]\n`;
                commandExecutionProc.message.content += `\n\n${much}`;
                commandExecutionProc.message.rawContent += `\n\n${much}`;
            }
            commandExecutionProc.message.functionResponse += `[[ Command exited with code ${exitCode} (${exitStatus}) ]]\n`;
            if (exitCode !== 0 && !commandExecutionProc.cut) {
                const failed = Translation.tr("The command failed (exit code %1).").arg(exitCode);
                commandExecutionProc.message.content += `\n\n${failed}`;
                commandExecutionProc.message.rawContent += `\n\n${failed}`;
            }
            // the chat may have been cleared meanwhile: then nobody waits for an answer
            if (root.inChat(commandExecutionProc.message)) requester.makeRequest();
            else commandExecutionProc.message.destroy(2000);
        }
    }
    Timer { id: outputSoon; interval: 100; onTriggered: commandExecutionProc.showOutput() }

    function handleFunctionCall(name, args: var, message: AiMessageData) {
        if (name === "switch_to_search_mode") {
            const modelId = root.currentModelId;
            root.toolForNow = "search"
            root.postResponseHook = () => { root.toolForNow = "" }
            addFunctionOutputMessage(name, Translation.tr("Switched to search mode. Continue with the user's request."))
            requester.makeRequest();
        } else if (name === "get_shell_config") {
            const model = root.models[message.model];
            if (root.isLocal(model)) {
                addFunctionOutputMessage(name, JSON.stringify(CF.ObjectUtils.toPlainObject(Config.options)));
                requester.makeRequest();
                return;
            }
            askUser(message, { name: name, title: Translation.tr("Read all desktop settings?"), text: "",
                note: Translation.tr("They are sent to the online service of %1.").arg(model?.name ?? message.model) });
        } else if (name === "set_shell_config") {
            if (typeof args?.key !== "string" || args.key === "" || args.value === undefined || args.value === null) {
                addFunctionOutputMessage(name, Translation.tr("Invalid arguments. Must provide `key` and `value`."));
                requester.makeRequest();
                return;
            }
            let value = args.value;
            const now = args.key.split(".").reduce((o, k) => o?.[k], Config.options);
            if (now === undefined) {
                addFunctionOutputMessage(name, Translation.tr("There is no setting with the name %1.").arg(args.key));
                requester.makeRequest();
                return;
            }
            if (now !== null && typeof now === "object") { // a list comes as text, too; a whole section is not one setting
                if (typeof value === "string") try { value = JSON.parse(value); } catch (e) {}
                if (typeof now.length !== "number" || !Array.isArray(value)) {
                    addFunctionOutputMessage(name, typeof now.length === "number" ? Translation.tr("%1 is a list: give the whole list as JSON.").arg(args.key) : Translation.tr("There is no setting with the name %1.").arg(args.key));
                    requester.makeRequest();
                    return;
                }
            } else if (typeof value === "object") value = JSON.stringify(value);
            askUser(message, { name: name, title: Translation.tr("Change this setting?"), key: args.key, value: value, note: "",
                text: `${args.key}\n${Translation.tr("Now: %1").arg(JSON.stringify(now))}\n${Translation.tr("New: %1").arg(typeof value === "string" ? value : JSON.stringify(value))}` });
        } else if (name === "run_shell_command") {
            if (typeof args?.command !== "string" || args.command.trim().length === 0) {
                addFunctionOutputMessage(name, Translation.tr("Invalid arguments. Must provide `command`."));
                requester.makeRequest();
                return;
            }
            const model = root.models[message.model];
            askUser(message, { name: name, title: Translation.tr("Run this command?"), text: args.command, command: args.command,
                note: root.isLocal(model) ? "" : Translation.tr("What it prints is sent to the online service of %1.").arg(model?.name ?? message.model) });
        }
        else root.addMessage(Translation.tr("Unknown function call: %1").arg(name), "assistant");
    }

    // The fields of a saved message. One that the file does not have (an older version, edited by hand) keeps its default:
    // createObject() makes no message at all when a text gets `undefined`. What does not fit stays in `extra` and is saved again as it was.
    readonly property var savedFields: ({ role: "string", rawContent: "string", fileMimeType: "string", fileUri: "string", localFilePath: "string",
        model: "string", thinking: "boolean", done: "boolean", annotations: "any", annotationSources: "any", functionName: "string",
        functionCall: "any", functionResponse: "string", visibleToUser: "boolean" })
    function messageFromJson(message) {
        const whole = message !== null && typeof message === "object" && !Array.isArray(message);
        const have = { role: "assistant", thinking: false, done: true }, extra = {};
        if (whole) for (const k of Object.keys(message)) {
            const type = Object.prototype.hasOwnProperty.call(root.savedFields, k) ? root.savedFields[k] : "";
            if (type === "any" || type !== "" && typeof message[k] === type) have[k] = message[k];
            else extra[k] = message[k];
        }
        else have.rawContent = typeof message === "string" ? message : JSON.stringify(message);
        have.content = have.rawContent ?? "";
        have.extra = extra;
        return root.aiMessageComponent.createObject(root, have);
    }

    function chatToJson() {
        return root.messageIDs.filter(id => root.messageByID[id].saved).map(id => {
            const message = root.messageByID[id]
            return Object.assign({
                "role": message.role,
                "rawContent": message.rawContent,
                "fileMimeType": message.fileMimeType,
                "fileUri": message.fileUri,
                "localFilePath": message.localFilePath,
                "model": message.model,
                "thinking": false,
                "done": true,
                "annotations": message.annotations,
                "annotationSources": message.annotationSources,
                "functionName": message.functionName,
                "functionCall": message.functionCall,
                "functionResponse": message.functionResponse,
                "visibleToUser": message.visibleToUser,
            }, message.extra)
        })
    }

    SafeFile {
        history: false // cleared means gone
        id: chatSaveFile
        label: "saved chat"
        kind: "array"
        property string chatName: ""
        path: chatName.length > 0 ? `${Directories.aiChats}/${chatName}.json` : ""
    }

    /**
     * Saves chat to a JSON list of message objects.
     * @param chatName name of the chat
     */
    function saveChat(chatName) {
        chatSaveFile.chatName = chatName.trim()
        const saveContent = JSON.stringify(root.chatToJson())
        chatSaveFile.setText(saveContent)
        getSavedChats.running = true;
    }

    /**
     * Loads chat from a JSON list of message objects.
     * @param chatName name of the chat
     */
    function loadChat(chatName) {
        try {
            chatSaveFile.chatName = chatName.trim()
            chatSaveFile.reload()
            const saveContent = chatSaveFile.text()
            const saveData = JSON.parse(saveContent)
            if (!Array.isArray(saveData)) throw new Error("not a list of messages")
            root.clearMessages()
            const all = {}, ids = []
            for (const saved of saveData) { // ids of their own: with 0, 1, 2 the rows of the chat before stayed
                const message = root.messageFromJson(saved), id = root.idForMessage(message)
                all[id] = message
                ids.push(id)
            }
            root.messageByID = all
            root.messageIDs = ids
        } catch (e) {
            console.log("[AI] Could not load chat: ", e);
            root.addMessage(Translation.tr("There is no saved chat with the name %1, or it cannot be read.").arg(`\`${chatName.trim()}\``), root.interfaceRole);
        } finally {
            getSavedChats.running = true;
        }
    }
}
