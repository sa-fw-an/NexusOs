pragma Singleton
pragma ComponentBehavior: Bound
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    property string filePath: Directories.shellConfigPath
    property alias options: configOptionsJsonAdapter
    property bool ready: false
    property bool broken: false // config.json did not parse at the last load (see onLoaded)
    property int readWriteDelay: 50 // milliseconds
    property bool blockWrites: false

    function setNestedValue(nestedKey, value) {
        let keys = nestedKey.split(".");
        let obj = root.options;
        let parents = [obj];

        // Traverse and collect parent objects
        for (let i = 0; i < keys.length - 1; ++i) {
            if (!obj[keys[i]] || typeof obj[keys[i]] !== "object") {
                obj[keys[i]] = {};
            }
            obj = obj[keys[i]];
            parents.push(obj);
        }

        // Convert value to correct type using JSON.parse when safe
        let convertedValue = value;
        if (typeof value === "string") {
            let trimmed = value.trim();
            if (trimmed === "true" || trimmed === "false" || !isNaN(Number(trimmed))) {
                try {
                    convertedValue = JSON.parse(trimmed);
                } catch (e) {
                    convertedValue = value;
                }
            }
        }

        obj[keys[keys.length - 1]] = convertedValue;
    }

    Timer {
        id: fileReloadTimer
        interval: root.readWriteDelay
        repeat: false
        onTriggered: {
            configFileView.reload()
        }
    }

    Timer {
        id: fileWriteTimer
        interval: root.readWriteDelay
        repeat: false
        onTriggered: {
            if (brokenCopy.running) { fileWriteTimer.restart(); return; }
            configFileView.writeAdapter()
        }
    }

    Process {
        id: brokenCopy
        command: ["sh", "-c", 'cp -f "$1" "$1.broken-$(date +%Y%m%d-%H%M%S)"; ls -1t "$1".broken-* 2>/dev/null | tail -n +6 | xargs -r rm -f', "sh", root.filePath]
    }

    FileView {
        id: configFileView
        path: root.filePath
        watchChanges: true
        blockWrites: root.blockWrites
        onFileChanged: fileReloadTimer.restart()
        onAdapterUpdated: fileWriteTimer.restart()
        // A malformed config.json (a half-saved hand edit) must not cost the user their settings: JsonAdapter
        // keeps the values it had (defaults at startup) and the next settings write would replace the file.
        // Keep a copy of the broken file first (config.json.broken-<time>, newest 5 kept) and say so in the log.
        onLoaded: {
            const t = configFileView.text();
            let ok = true;
            try { JSON.parse(t); } catch (e) { ok = false; }
            if (!ok && t.trim().length > 0) {
                console.warn(`[Config] ${root.filePath} is not valid JSON; using the last good settings (defaults at startup). A copy is kept as ${root.filePath}.broken-<time>`);
                brokenCopy.running = true; // settings writes wait for the copy (fileWriteTimer)
            }
            root.broken = !ok;
            root.ready = true;
        }
        onLoadFailed: error => {
            if (error == FileViewError.FileNotFound) {
                writeAdapter();
            }
        }

        JsonAdapter {
            id: configOptionsJsonAdapter

            property JsonObject policies: JsonObject {
                property int ai: 1 // 0: No | 1: Yes | 2: Local
            }

            property JsonObject ai: JsonObject {
                property string systemPrompt: "## Style\n- Use casual tone, don't be formal!\n- Always be brief and to the point, unless asked otherwise\n- Don't repeat the user's question\n- Be approachable: Avoid using overly complicated, domain-specific terms and provide analogies when asked to explain a concept\n\n## Context (ignore when irrelevant)\n- You are a helpful and inspiring sidebar assistant on a {DISTRO} Linux system\n- Desktop environment: {DE}\n- Current date & time: {DATETIME}\n- Focused app: {WINDOWCLASS}\n\n## Presentation\n- Use Markdown features in your response: \n  - **Bold** text to **highlight keywords** in your response\n  - **Split long information into small sections** with h2 headers and a relevant emoji at the start of it (for example `## 🐧 Linux`). Bullet points are preferred over long paragraphs, unless you're offering writing support or instructed otherwise by the user.\n- Asked to compare different options? You should firstly use a table to compare the main aspects, then elaborate or include relevant comments from online forums *after* the table. Make sure to provide a final recommendation for the user's use case!\n- Use LaTeX formatting for mathematical and scientific notations whenever appropriate. Enclose all LaTeX '$$' delimiters. NEVER generate LaTeX code in a latex block unless the user explicitly asks for it. DO NOT use LaTeX for regular documents (resumes, letters, essays, CVs, etc.).\n\nThanks!\n"
                property string tool: "functions" // search, functions, or none
                property list<var> agents: [] // local agents for the left sidebar; the fields are described in services/assistant/Assistant.qml
                property list<var> extraModels: [
                    {
                        "api_format": "openai", // Most of the time you want "openai". Use "gemini" for Google's models
                        "description": "This is a custom model. Edit the config to add more! | Anyway, this is DeepSeek R1 Distill LLaMA 70B",
                        "endpoint": "https://openrouter.ai/api/v1/chat/completions",
                        "homepage": "https://openrouter.ai/deepseek/deepseek-r1-distill-llama-70b:free", // Not mandatory
                        "icon": "spark-symbolic", // Not mandatory
                        "key_get_link": "https://openrouter.ai/settings/keys", // Not mandatory
                        "key_id": "openrouter",
                        "model": "deepseek/deepseek-r1-distill-llama-70b:free",
                        "name": "Custom: DS R1 Dstl. LLaMA 70B",
                        "requires_key": true
                    }
                ]
            }

            property JsonObject appearance: JsonObject {
                property real fontScale: 1 // shell text size (Accessibility > Large text sets 1.25)
                property bool extraBackgroundTint: true
                property int fakeScreenRounding: 2 // 0: None | 1: Always | 2: When not fullscreen
                property JsonObject fonts: JsonObject {
                    property string main: "Google Sans Flex"
                    property string numbers: "Google Sans Flex"
                    property string title: "Google Sans Flex"
                    property string iconNerd: "JetBrains Mono NF"
                    property string monospace: "JetBrains Mono NF"
                    property string reading: "Readex Pro"
                    property string expressive: "Space Grotesk"
                }
                property JsonObject transparency: JsonObject {
                    property bool enable: false
                    property bool automatic: true
                    property real backgroundTransparency: 0.11
                    property real contentTransparency: 0.57
                }
                property JsonObject wallpaperTheming: JsonObject {
                    property bool enableAppsAndShell: true
                    property bool enableQtApps: true
                    property bool enableTerminal: true
                    property JsonObject terminalGenerationProps: JsonObject {
                        property real harmony: 0.6
                        property real harmonizeThreshold: 100
                        property real termFgBoost: 0.35
                        property bool forceDarkMode: false
                    }
                }
                property JsonObject palette: JsonObject {
                    property string type: "auto" // Allowed: auto, scheme-content, scheme-expressive, scheme-fidelity, scheme-fruit-salad, scheme-monochrome, scheme-neutral, scheme-rainbow, scheme-tonal-spot
                    property string accentColor: ""
                    // where colours come from: "auto" (wallpaper), "accent" (accentColor), "preset" (preset id
                    // from scripts/colors/presets.json). Only "auto" follows the wallpaper. Set via switchwall.sh
                    // --auto / --color <hex> / --preset <id> (Settings > Theme & colours).
                    property string source: "auto"
                    property string preset: ""
                }
                // how desktop widgets and bar cards draw their background.
                //   "base"      = neutral surfaces (m3surfaceContainer*), accent only for icons/values
                //   "colourful" = tinted cards (primary/secondary/tertiary containers + their on-colours)
                // Read it as Config.options.appearance.widgetStyle; set in Settings > Theme & colours > Widget style.
                property string widgetStyle: "base"
                // automatic light/dark (services/MaterialThemeLoader.qml). schedule "sun" = sunset to sunrise
                // at the time zone's location, "custom" = lightTime / darkTime (HH:MM, 24 h).
                property JsonObject autoDarkMode: JsonObject {
                    property bool enable: false
                    property string schedule: "sun"
                    property string lightTime: "07:00"
                    property string darkTime: "19:00"
                }
                // motion (Appearance.motionScale). scale multiplies animation durations (0.5 fast .. 2 slow);
                // reduce = no shell animations (Settings > Typography & motion, Accessibility > Reduce animation).
                property JsonObject motion: JsonObject {
                    property real scale: 1
                    property bool reduce: false
                }
            }

            property JsonObject audio: JsonObject {
                // Values in %
                property JsonObject protection: JsonObject {
                    // Prevent sudden bangs
                    property bool enable: false
                    property real maxAllowedIncrease: 10
                    property real maxAllowed: 99
                }
                property bool overAmplify: false // Sound › Over-amplification (GNOME); off = volume caps at 100 %
            }

            property JsonObject apps: JsonObject {
                property string bluetooth: "kcmshell6 kcm_bluetooth"
                property string changePassword: "kitty -1 --hold=yes fish -i -c 'passwd'"
                property string network: "kcmshell6 kcm_networkmanagement"
                property string networkEthernet: "kcmshell6 kcm_networkmanagement"
                property string taskManager: "plasma-systemmonitor --page-name Processes"
                property string terminal: "kitty -1" // This is only for shell actions
                property string update: "kitty -1 --hold=yes fish -i -c '~/.local/bin/nexus-pkg upgrade --gui'"
                property string volumeMixer: `~/.config/hypr/hyprland/scripts/launch_first_available.sh "pavucontrol-qt" "pavucontrol"`
            }

            property JsonObject background: JsonObject {
                // opt-in for desktop widgets on Remote Desktop screens (read by Background.qml)
                property bool remoteWidgets: false
                property JsonObject widgets: JsonObject {
                    property JsonObject clock: JsonObject {
                        property bool enable: true
                        property bool showOnlyWhenLocked: false
                        property string placementStrategy: "leastBusy" // "free", "leastBusy", "mostBusy"
                        property real x: 100
                        property real y: 100
                        property string style: "cookie"        // Options: "cookie", "digital"
                        property string styleLocked: "cookie"  // Options: "cookie", "digital"
                        property JsonObject cookie: JsonObject {
                            property bool aiStyling: false
                            property int sides: 14
                            property string dialNumberStyle: "full"   // Options: "dots" , "numbers", "full" , "none"
                            property string hourHandStyle: "fill"     // Options: "classic", "fill", "hollow", "hide"
                            property string minuteHandStyle: "medium" // Options "classic", "thin", "medium", "bold", "hide"
                            property string secondHandStyle: "dot"    // Options: "dot", "line", "classic", "hide"
                            property string dateStyle: "bubble"       // Options: "border", "rect", "bubble" , "hide"
                            property bool timeIndicators: true
                            property bool hourMarks: false
                            property bool constantlyRotate: false
                            property bool useSineCookie: false
                        }
                        property JsonObject digital: JsonObject {
                            property bool adaptiveAlignment: true
                            property bool showDate: true
                            property bool animateChange: true
                            property bool vertical: false
                            property JsonObject font: JsonObject {
                                property string family: "Google Sans Flex"
                                property real weight: 350
                                property real width: 100
                                property real size: 90
                                property real roundness: 0
                            }
                        }
                        property JsonObject quote: JsonObject {
                            property bool enable: false
                            property string text: ""
                        }
                    }
                    property JsonObject weather: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free" // "free", "leastBusy", "mostBusy"
                        property real x: 400
                        property real y: 100
                    }
                    property string skin: "flat" // desktop widget style: "flat" (the Settings card) | "ink" (paper and ink) | "cookie" (shapes like the clock)
                    // Placed widget instances (WidgetRegistry.qml): { uid, type, x, y, size: "s"|"m"|"l", skin: ""|"flat"|"ink"|"cookie" }
                    property list<var> instances: []
                    property bool cookiePulse: true // cookie widgets breathe with the bass while music plays
                    property bool dedupeBar: true // hide bar resources / weather while a widget on the desktop shows them (WidgetRegistry.shows(kind))
                    property bool instancesMigrated: false // serverStatus / network / audioBars below were migrated into instances
                    property JsonObject serverStatus: JsonObject {
                        property bool enable: true
                        property string skin: "" // "" = follow background.widgets.skin
                        property string placementStrategy: "free" // "free", "leastBusy", "mostBusy"
                        property real x: 1588
                        property real y: 60
                    }
                    property JsonObject network: JsonObject {
                        property bool enable: true
                        property string skin: ""
                        property string placementStrategy: "free" // "free", "leastBusy", "mostBusy"
                        property real x: 1588
                        property real y: 440
                        property string tunnelHostname: "" // shown only, never contacted
                    }
                    property JsonObject audioBars: JsonObject {
                        property bool enable: false
                        property string skin: ""
                        property string placementStrategy: "free"
                        property real x: 1268
                        property real y: 60
                    }
                }
                // Living desktop (widgets/living/LivingDesktop.qml): weather particles + music bloom
                property JsonObject living: JsonObject {
                    property bool particles: true  // rain / snow from the weather
                    property bool bloom: true      // soft light that breathes with music
                }
                property string wallpaperPath: ""
                property string thumbnailPath: ""
                property bool hideWhenFullscreen: true
                property JsonObject parallax: JsonObject {
                    property bool vertical: false
                    property bool autoVertical: false
                    property bool enableWorkspace: false
                    property real workspaceZoom: 1.07 // Relative to wallpaper size
                    property bool enableSidebar: false
                    property real widgetsFactor: 1.2
                }
            }

            property JsonObject bar: JsonObject {
                property JsonObject autoHide: JsonObject {
                    property bool enable: false
                    property int hoverRegionWidth: 2
                    property bool pushWindows: false
                    property JsonObject showWhenPressingSuper: JsonObject {
                        property bool enable: true
                        property int delay: 140
                    }
                }
                property bool bottom: false // Instead of top
                property int cornerStyle: 0 // 0: Hug | 1: Float | 2: Plain rectangle
                property bool floatStyleShadow: true // Show shadow behind bar when cornerStyle == 1 (Float)
                property bool borderless: false // true for no grouping of items
                property string topLeftIcon: "spark" // Options: "distro" or any icon name in ~/.config/quickshell/ii/assets/icons
                property bool showBackground: true
                property bool verbose: true
                property bool vertical: false
                property JsonObject resources: JsonObject {
                    property bool alwaysShowSwap: false // false: swap joins the bar only while it is high
                    property bool alwaysShowCpu: true
                    property int memoryWarningThreshold: 95
                    property int swapWarningThreshold: 85
                    property int cpuWarningThreshold: 90
                }
                property list<string> screenList: [] // List of names, like "eDP-1", find out with 'hyprctl monitors' command
                property JsonObject utilButtons: JsonObject {
                    property bool showScreenSnip: true
                    property bool showColorPicker: false
                    property bool showMicToggle: false
                    property bool showKeyboardToggle: true
                    property bool showDarkModeToggle: true
                    property bool showPerformanceProfileToggle: false
                    property bool showScreenRecord: false
                }
                property JsonObject workspaces: JsonObject {
                    property bool monochromeIcons: true
                    property int shown: 10
                    property bool showAppIcons: true
                    property bool alwaysShowNumbers: false
                    property list<string> numberMap: ["1", "2"] // Characters to show instead of numbers on workspace indicator
                    property bool useNerdFont: false
                }
                property JsonObject weather: JsonObject {
                    property bool enable: false
                    property bool enableGPS: true // gps based location
                    property string city: "" // When 'enableGPS' is false
                    property bool useUSCS: false // Instead of metric (SI) units
                    property int fetchInterval: 10 // minutes
                }
                property JsonObject indicators: JsonObject {
                    property JsonObject notifications: JsonObject {
                        property bool showUnreadCount: false
                    }
                }
                property JsonObject tooltips: JsonObject {
                    property bool clickToShow: false
                }
            }

            property JsonObject battery: JsonObject {
                property int low: 20
                property int critical: 5
                property int full: 101
                property bool automaticSuspend: true
                property int suspend: 3
                property bool lowPowerEffects: true // LowPower.qml: no blur/shadows/window animations on battery or Power Saver
                property bool autoPowerSaver: true // Battery.qml turns Power Saver on at the low level (GNOME)
            }

            property JsonObject calendar: JsonObject {
                property string locale: "auto" // first day of the week and day names; "auto" = the system's
            }

            property JsonObject conflictKiller: JsonObject {
                property bool autoKillNotificationDaemons: false
                property bool autoKillTrays: false
            }

            property JsonObject crosshair: JsonObject {
                // Valorant crosshair format. Use https://www.vcrdb.net/builder
                property string code: "0;P;d;1;0l;10;0o;2;1b;0"
            }

            property JsonObject dock: JsonObject {
                property bool enable: false
                property bool monochromeIcons: true
                property real height: 60
                property real hoverRegionHeight: 2
                property real magnification: 1 // Max icon scale under the cursor (1 = off: calm hover, a flat box only)
                property bool smartHide: true // While visible by default (pinnedOnStartup), slide away when a window overlaps the dock or is maximized/fullscreen
                property bool pinnedOnStartup: false
                property bool hoverToReveal: true // When false, only reveals on empty workspace
                property bool showDesktop: true // "Show desktop" next to the Trash
                property string showOn: "all" // "all" = every display (incl. remote desktop), "primary" = primary display only (Settings → Displays)
                property list<string> pinnedApps: [ // IDs of pinned entries
                    "org.gnome.Nautilus", "kitty",]
                property list<string> ignoredAppRegexes: []
            }

            property JsonObject interactions: JsonObject {
                property JsonObject scrolling: JsonObject {
                    property bool fasterTouchpadScroll: false // Enable faster scrolling with touchpad
                    property int mouseScrollDeltaThreshold: 120 // delta >= this then it gets detected as mouse scroll rather than touchpad
                    property int mouseScrollFactor: 120
                    property int touchpadScrollFactor: 450
                }
                property JsonObject deadPixelWorkaround: JsonObject { // Hyprland leaves out 1 pixel on the right for interactions
                    property bool enable: false
                }
            }

            property JsonObject language: JsonObject {
                property string ui: "auto" // UI language. "auto" for system locale, or specific language code like "zh_CN", "en_US"
                property JsonObject translator: JsonObject {
                    property string engine: "auto" // Run `trans -list-engines` for available engines. auto should use google
                    property string targetLanguage: "auto" // Run `trans -list-all` for available languages
                    property string sourceLanguage: "auto"
                }
            }

            property JsonObject launcher: JsonObject {
                property list<string> pinnedApps: [ "org.gnome.Nautilus", "kitty"]
            }

            property JsonObject light: JsonObject {
                property JsonObject night: JsonObject {
                    property bool automatic: true
                    property string from: "19:00" // Format: "HH:mm", 24-hour time
                    property string to: "06:30"   // Format: "HH:mm", 24-hour time
                    property int colorTemperature: 5000
                    property string schedule: "custom" // "custom" (from/to) | "sun" (sunset to sunrise)
                }
                property JsonObject antiFlashbang: JsonObject {
                    property bool enable: false
                }
            }

            property JsonObject lock: JsonObject {
                property bool useHyprlock: false
                property bool launchOnStartup: false
                property JsonObject blur: JsonObject {
                    property bool enable: true
                    property real radius: 100
                    property real extraZoom: 1.1
                }
                property bool centerClock: true
                property bool showLockedText: true
                property JsonObject security: JsonObject {
                    property bool unlockKeyring: true
                    property bool requirePasswordToPower: false
                }
                // Settings › Fingerprint
                property JsonObject fingerprint: JsonObject {
                    property bool unlock: true // scan for a finger while the screen is locked
                }
                property bool materialShapeChars: true
                // NexusOS lock screen (modules/ii/lock): motion + glanceable, privacy-aware extras
                property bool animations: true    // rise-in on lock, scale/fade up and away on unlock
                property bool showWordmark: true  // small pixel "NexusOS" above the clock
                property JsonObject widgets: JsonObject {
                    property bool media: true               // now playing (title/artist, play-pause, next)
                    property bool weather: true             // temperature + condition (only once the Weather service has data)
                    property bool notifications: true       // count of notifications
                    property bool notificationContent: false // also the latest 3 (app + summary): off for privacy
                    property bool remoteSessions: true      // "Remote Desktop connected" / "SSH session active"
                    property bool battery: true             // battery / charging in the right toolbar
                }
            }

            // NexusOS Living desktop grade (modules/ii/livingGrade)
            property JsonObject livingGrade: JsonObject {
                property bool enable: true   // warm at sunset, cool at night, neutral by day
                property real strength: 1.0  // 1.0 = at most 8 % tint
            }

            // NexusOS Night server mode (modules/ii/nightServer)
            property JsonObject nightServer: JsonObject {
                property bool enable: true          // calm server scene when the lid is closed / at night with no input
                property int lidIdleSeconds: 300    // lid closed: quiet time before the scene shows
            }

            // NexusOS Focus mode (modules/ii/focusMode)
            property JsonObject focusMode: JsonObject {
                property real dim: 0.5        // scrim strength over everything but the focused window
                property bool dnd: true       // notifications Do Not Disturb while on
                property bool pomodoro: true  // start the pomodoro (paused again on exit if Focus mode started it)
            }

            property JsonObject media: JsonObject {
                // Attempt to remove dupes (the aggregator playerctl one and browsers' native ones when there's plasma browser integration)
                property bool filterDuplicatePlayers: true
            }

            property JsonObject sharing: JsonObject {
                property string rdpTunnelHostname: "" // the Cloudflare host name for Remote Desktop: Settings → Sharing shows its command
            }

            property JsonObject networking: JsonObject {
                property string userAgent: "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/123.0.0.0 Safari/537.36"
            }

            property JsonObject dashboard: JsonObject {
                property list<string> tiles: ["wifi", "bluetooth", "night", "awake"] // quick toggles shown, in order (names: TileCatalog.qml)
            }

            property JsonObject notifications: JsonObject {
                property int timeout: 7000
                property list<string> mutedApps: [] // apps whose notifications don't pop up (Settings > Notifications)
                property list<var> mutedUntil: [] // timed mutes, [{ app, until }] (epoch ms); removed when they end
                property real dndUntil: 0 // Do Not Disturb turns itself off at this time (epoch ms); 0 = no end
                property JsonObject schedule: JsonObject { // Do Not Disturb on a schedule
                    property bool enable: false
                    property string from: "22:00"
                    property string to: "07:00"
                    property string days: "every" // "every" | "weekdays" | "weekends" (the night counts for the day it starts)
                }
                property JsonObject monitor: JsonObject {
                    property bool enable: false
                    property string name: "" // Name of the monitor to show notifications on, like "eDP-1". Find out with 'hyprctl monitors' command
                }
            }

            property JsonObject osd: JsonObject {
                property int timeout: 1000
            }

            property JsonObject osk: JsonObject {
                property string layout: "qwerty_full"
                property bool pinnedOnStartup: false
            }

            property JsonObject overlay: JsonObject {
                property bool openingZoomAnimation: true
                property bool darkenScreen: true
                property real clickthroughOpacity: 0.8
                property JsonObject floatingImage: JsonObject {
                    property string imageSource: "https://media.tenor.com/H5U5bJzj3oAAAAAi/kukuru.gif"
                    property real scale: 0.5
                }
            }

            property JsonObject regionSelector: JsonObject {
                property JsonObject targetRegions: JsonObject {
                    property bool windows: true
                    property bool layers: false
                    property bool content: true
                    property bool showLabel: false
                    property real opacity: 0.3
                    property real contentRegionOpacity: 0.8
                    property int selectionPadding: 5
                }
                property JsonObject rect: JsonObject {
                    property bool showAimLines: true
                }
                property JsonObject circle: JsonObject {
                    property int strokeWidth: 6
                    property int padding: Appearance.spacing.s
                }
                property JsonObject annotation: JsonObject {
                    property bool useSatty: false
                }
            }

            property JsonObject resources: JsonObject {
                property int updateInterval: 3000
                property int historyLength: 60
            }

            property JsonObject tray: JsonObject {
                property bool monochromeIcons: true
                property bool showItemId: false
                property bool invertPinnedItems: true // Makes the below a whitelist for the tray and blacklist for the pinned area
                property list<var> pinnedItems: [ "Fcitx" ]
                property bool filterPassive: true
            }

            property JsonObject musicRecognition: JsonObject {
                property int timeout: 16
                property int interval: 4
            }

            property JsonObject search: JsonObject {
                property string engineBaseUrl: "https://www.google.com/search?q="
                property list<string> excludedSites: ["quora.com", "facebook.com"]
                property JsonObject imageSearch: JsonObject {
                    property string imageSearchEngineBaseUrl: "https://lens.google.com/uploadbyurl?url="
                    property bool useCircleSelection: false
                }
            }

            property JsonObject sidebar: JsonObject {
                property bool keepRightSidebarLoaded: true
                // the old ii sidebars are off; the Dashboard (bar clock, SUPER+N, SUPER+A) covers
                // toggles, sliders, notifications and calendar. Set true to load them again.
                property JsonObject right: JsonObject { property bool enable: false } // quick settings, notifications, wifi/bt lists, pomodoro, todo, mixer
                property JsonObject left: JsonObject { // AI chat, local agents, translator
                    property bool enable: false
                    property bool replacesDashboard: true // screen corners, SUPER+A and SUPER+B open it; false: they stay with the Dashboard
                }
                property JsonObject translator: JsonObject {
                    property bool enable: false
                    property int delay: 300 // Delay before sending request. Reduces (potential) rate limits and lag.
                }
                property JsonObject ai: JsonObject {
                    property bool textFadeIn: false
                }
                property JsonObject cornerOpen: JsonObject {
                    property bool enable: true
                    property bool bottom: false
                    property bool valueScroll: true
                    property bool clickless: false
                    property int cornerRegionWidth: 23 // the rounded corner itself
                    property int cornerRegionHeight: 5
                    property bool visualize: false
                    property bool clicklessCornerEnd: false // true: touching the very corner opens it without a click
                    property int clicklessCornerVerticalOffset: 1
                }

                property JsonObject quickToggles: JsonObject {
                    property string style: "android" // Options: classic, android
                    property JsonObject android: JsonObject {
                        property int columns: 5
                        property list<var> toggles: [
                            { "size": 2, "type": "network" },
                            { "size": 2, "type": "bluetooth"  },
                            { "size": 1, "type": "idleInhibitor" },
                            { "size": 1, "type": "mic" },
                            { "size": 2, "type": "audio" },
                            { "size": 2, "type": "nightLight" }
                        ]
                    }
                }

                property JsonObject quickSliders: JsonObject {
                    property bool enable: false
                    property bool showMic: false
                    property bool showVolume: true
                    property bool showBrightness: true
                }
            }

            property JsonObject screenRecord: JsonObject {
                property string savePath: Directories.videos.replace("file://","") // strip "file://"
            }

            property JsonObject screenSnip: JsonObject {
                property string savePath: "" // only copy to clipboard when empty
            }

            property JsonObject sounds: JsonObject {
                property bool battery: false
                property bool pomodoro: false
                property string theme: "freedesktop"
            }

            property JsonObject time: JsonObject {
                // https://doc.qt.io/qt-6/qtime.html#toString
                property string format: "hh:mm"
                property string shortDateFormat: "dd/MM"
                property string dateWithYearFormat: "dd/MM/yyyy"
                property string dateFormat: "ddd, dd/MM"
                property JsonObject pomodoro: JsonObject {
                    property int breakTime: 300
                    property int cyclesBeforeLongBreak: 4
                    property int focus: 1500
                    property int longBreak: 900
                }
                property bool secondPrecision: false
            }

            property JsonObject updates: JsonObject {
                property bool enableCheck: true
                property int checkInterval: 120 // minutes
            }
            
            property JsonObject wallpaperSelector: JsonObject {
                property bool useSystemFileDialog: false
            }
            
            property JsonObject windows: JsonObject {
                property bool showTitlebar: true // Client-side decoration for shell apps
                property bool centerTitle: true
                property bool switcherCurrentDesktop: false // Alt+Tab (mission shell) lists only the windows of this desktop
            }

            property JsonObject hacks: JsonObject {
                property int arbitraryRaceConditionDelay: 20 // milliseconds
            }

            property JsonObject workSafety: JsonObject {
                property JsonObject enable: JsonObject {
                    property bool wallpaper: false
                }
                property JsonObject triggerCondition: JsonObject {
                    property list<string> networkNameKeywords: ["airport", "cafe", "college", "company", "eduroam", "free", "guest", "public", "school", "university"]
                    property list<string> fileKeywords: ["nsfw", "spoiler"]
                }
            }
        }
    }
}
