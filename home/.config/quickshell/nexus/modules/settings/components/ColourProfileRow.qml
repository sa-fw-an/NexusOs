import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.request
import qs.modules.common.widgets

// The colour profile (ICC) of a screen: files in ~/.local/share/icc, where GNOME and colord keep them too
SettingsRow {
    id: root
    property string current: ""
    signal selected(string path)
    property var files: []
    property bool bad: false
    readonly property string folder: `${Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share"}/icc`

    title: Translation.tr("Colour profile")
    subtitle: root.bad ? Translation.tr("That file is not a colour profile for a screen.") : Translation.tr("A file (.icc or .icm) from the maker of the screen or from a measuring device.")
    SettingsButton {
        label: Translation.tr("Add…")
        onClicked: picker.open()
    }
    SettingsComboBox {
        visible: root.files.length > 0 || root.current !== ""
        implicitWidth: 200
        options: [{ label: Translation.tr("None"), value: "" }].concat([...new Set(root.files.concat(root.current || []))].map(f => ({ label: FileUtils.fileNameForPath(f).replace(/\.ic[cm]$/i, ""), value: f })))
        current: root.current
        onSelected: v => root.selected(v)
    }

    readonly property FilePicker _picker: FilePicker {
        id: picker
        title: Translation.tr("Choose a colour profile")
        filters: [`${Translation.tr("Colour profiles")}:*.icc;*.icm;*.ICC;*.ICM`]
        folder: FileUtils.trimFileProtocol(Directories.downloads)
        onAccepted: path => { root.bad = false; adder.ask(["python3", "-c", adder.code, path, root.folder]); }
    }
    // a profile says in its head what it is for: "mntr" a screen, "RGB " its colours, "acsp" that it is one at all
    readonly property Request _adder: Request {
        id: adder
        readonly property string code: `import os, sys
src, to = sys.argv[1:]
with open(src, "rb") as f: data = f.read(32 << 20)
if data[12:20] != b"mntrRGB " or data[36:40] != b"acsp" or int.from_bytes(data[:4], "big") > len(data): sys.exit(1)
os.makedirs(to, exist_ok=True)
name, end = os.path.splitext(os.path.basename(src)); out = f"{to}/{name}{end.lower()}"; n = 2
while os.path.exists(out) and open(out, "rb").read() != data: out = f"{to}/{name} {n}{end.lower()}"; n += 1
if not os.path.exists(out):
    with open(out, "wb") as f: f.write(data)
print(out)`
        onAnswered: (text, code) => {
            root.bad = code !== 0;
            if (code === 0) { lister.running = true; root.selected(text.trim()); }
        }
    }
    readonly property Process _lister: Process {
        id: lister
        running: true
        command: ["find", root.folder, "-maxdepth", "1", "-type", "f", "-iname", "*.ic[cm]"]
        stdout: StdioCollector { onStreamFinished: root.files = text.split("\n").filter(f => f !== "").sort() }
    }
}
