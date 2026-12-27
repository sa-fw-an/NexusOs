// The icon table is from caelestia-dots/shell, utils/Icons.qml (GPL-3.0).
import QtQuick
import Quickshell
import qs.modules.common.widgets

// A symbol for what kind of app a window belongs to
MaterialSymbol {
    id: root
    property string appClass: ""
    readonly property var kinds: ({
        WebBrowser: "web", Printing: "print", Security: "security", Network: "chat", Archiving: "archive", Compression: "archive",
        Development: "code", IDE: "code", TextEditor: "edit_note", Audio: "music_note", Music: "music_note", Player: "music_note",
        Recorder: "mic", Game: "sports_esports", FileTools: "files", FileManager: "files", Filesystem: "files", FileTransfer: "files",
        Settings: "settings", DesktopSettings: "settings", HardwareSettings: "settings", TerminalEmulator: "terminal", ConsoleOnly: "terminal",
        Utility: "build", Monitor: "monitor_heart", Midi: "graphic_eq", Mixer: "graphic_eq", AudioVideoEditing: "video_settings",
        AudioVideo: "music_video", Video: "videocam", Building: "construction", Graphics: "photo_library", "2DGraphics": "photo_library",
        RasterGraphics: "photo_library", TV: "tv", System: "host", Office: "content_paste"
    })
    text: {
        if (root.appClass === "") return "desktop_windows";
        const has = DesktopEntries.heuristicLookup(root.appClass)?.categories ?? [];
        for (const [kind, icon] of Object.entries(root.kinds)) if (has.includes(kind)) return icon;
        return "web_asset";
    }
}
