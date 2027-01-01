pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common.store

Singleton {
    id: root
    property alias states: persistentStatesJsonAdapter
    property string fileDir: Directories.state
    property string fileName: "states.json"
    property string filePath: `${root.fileDir}/${root.fileName}`

    property bool ready: false
    property string previousHyprlandInstanceSignature: ""
    property bool isNewHyprlandInstance: previousHyprlandInstanceSignature !== states.hyprlandInstanceSignature

    onReadyChanged: {
        root.previousHyprlandInstanceSignature = root.states.hyprlandInstanceSignature
        root.states.hyprlandInstanceSignature = Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || ""
    }

    SafeStore {
        id: store
        path: root.filePath.replace(/^file:\/\//, "")
        label: "desktop state"
        writeDelay: 100
        onReadyChanged: root.ready = store.ready

        JsonAdapter {
            id: persistentStatesJsonAdapter

            property string hyprlandInstanceSignature: ""
            property bool screenLocked: false // re-lock if the shell restarts while locked
            property int lockFingerFailures: 0 // wrong fingers on that lock: a restart doesn't give new tries

            property JsonObject ai: JsonObject {
                property string model: "gemini-2.5-flash"
                property real temperature: 0.5
            }

            property JsonObject battery: JsonObject { // what Battery.qml changed off the charger, and the way back
                property string modeSet: ""
                property string modeBefore: ""
                property real dimSet: 0
                property real dimBefore: 0
                property bool resting: false // Performance waits for the screen
            }

            property JsonObject cheatsheet: JsonObject {
                property int tabIndex: 0
            }

            property JsonObject sidebar: JsonObject {
                property JsonObject bottomGroup: JsonObject {
                    property bool collapsed: false
                    property int tab: 0
                }
            }

            property JsonObject idle: JsonObject {
                property bool inhibit: false
            }

            property JsonObject nightLight: JsonObject { // switched by hand, against the schedule
                property bool on: false
                property real at: 0 // when, in ms; 0 = not
            }

            property JsonObject autoDark: JsonObject { // what the light/dark schedule asked for last, and when
                property string mode: ""
                property real at: 0
            }

            property JsonObject clock: JsonObject {
                property string presetFor: "" // the kind of wallpaper the clock got its style for
            }

            property JsonObject overlay: JsonObject {
                property list<string> open: ["crosshair", "recorder", "volumeMixer", "resources"]
                property JsonObject crosshair: JsonObject {
                    property bool pinned: false
                    property bool clickthrough: true
                    property real x: -1 // the middle
                    property real y: -1
                    property real width: 250
                    property real height: 100
                }
                property JsonObject floatingImage: JsonObject {
                    property bool pinned: false
                    property bool clickthrough: false
                    property real x: 1650
                    property real y: 390
                    property real width: 0
                    property real height: 0
                }
                property JsonObject fpsLimiter: JsonObject {
                    property bool pinned: false
                    property bool clickthrough: false
                    property real x: 1570
                    property real y: 615
                    property real width: 280
                    property real height: 80
                }
                property JsonObject recorder: JsonObject {
                    property bool pinned: false
                    property bool clickthrough: false
                    property real x: 80
                    property real y: 80
                    property real width: 350
                    property real height: 130
                }
                property JsonObject resources: JsonObject {
                    property bool pinned: false
                    property bool clickthrough: true
                    property real x: 1500
                    property real y: 770
                    property real width: 350
                    property real height: 200
                    property int tabIndex: 0
                }
                property JsonObject volumeMixer: JsonObject {
                    property bool pinned: false
                    property bool clickthrough: false
                    property real x: 80
                    property real y: 280
                    property real width: 350
                    property real height: 600
                    property int tabIndex: 0
                }
                property JsonObject notes: JsonObject {
                    property bool pinned: false
                    property bool clickthrough: true
                    property real x: 1400
                    property real y: 42
                    property real width: 460
                    property real height: 330
                }
            }

            property JsonObject notifications: JsonObject {
                property bool silent: false // Do Not Disturb until it is turned off
            }

            property JsonObject timer: JsonObject {
                property JsonObject pomodoro: JsonObject {
                    property bool running: false
                    property bool byFocus: false // started by Focus mode, which ends it
                    property int start: 0
                    property bool isBreak: false
                    property int cycle: 0
                    property int left: 0 // seconds of a paused lap, 0 = the whole lap
                }
                property JsonObject stopwatch: JsonObject {
                    property bool running: false
                    property real start: 0
                    property list<var> laps: []
                    property real time: 0 // of a paused stopwatch, in 10 ms
                }
            }
        }
    }
}
