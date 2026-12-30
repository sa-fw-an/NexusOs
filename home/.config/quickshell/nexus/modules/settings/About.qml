import qs.services
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings.components

SettingsPage {
    id: page
    title: Translation.tr("About")

    property var info: ({})

    // One shot of system facts, as KEY=VALUE lines
    Process {
        running: true
        command: ["bash", "-c", [
            "echo \"vendor=$(cat /sys/class/dmi/id/sys_vendor 2>/dev/null)\"",
            "echo \"model=$(cat /sys/class/dmi/id/product_name 2>/dev/null)\"",
            "echo \"cpu=$(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2- | sed 's/(R)//g; s/(TM)//g; s/ CPU//; s/  */ /g; s/^ //')\"",
            "echo \"cores=$(nproc)\"",
            "echo \"mem=$(awk '/MemTotal/ {printf \"%.1f\", $2/1048576}' /proc/meminfo)\"",
            "echo \"gpu=$(lspci 2>/dev/null | grep -m1 -i -e ' vga[^:]* controller: ' -e ' 3d controller: ' -e ' display controller: ' | sed -E 's/^[^ ]+ [^:]*: //; s/ \\(rev [^)]*\\)$//; s/.*\\[([^]]*)\\]$/\\1/')\"",
            "echo \"disk=$(df -B1 --output=size,used / | tail -1)\"",
            "echo \"kernel=$(uname -r)\"",
            "echo \"hyprland=$(hyprctl version -j 2>/dev/null | sed -n 's/.*\"tag\": *\"\\([^\"]*\\)\".*/\\1/p' | head -1)\"",
            "echo \"hostname=$(cat /etc/hostname 2>/dev/null)\"",
            "echo \"os=$(. /etc/os-release; echo $PRETTY_NAME)\""
        ].join("; ")]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = {};
                for (const line of text.split("\n")) {
                    const i = line.indexOf("=");
                    if (i > 0) out[line.slice(0, i)] = line.slice(i + 1).trim();
                }
                page.info = out;
            }
        }
    }

    function bytes(n) {
        const gb = n / 1e9;
        return gb >= 1000 ? `${(gb / 1000).toFixed(1)} TB` : `${Math.round(gb)} GB`;
    }
    readonly property var diskParts: (page.info.disk ?? "").split(/\s+/).map(Number)
    property bool copied: false
    Timer {
        id: copiedTimer
        interval: 1500
        onTriggered: page.copied = false
    }
    readonly property var hardwareRows: [
        { label: Translation.tr("Model"), value: [page.info.vendor, page.info.model].filter(Boolean).join(" ") },
        { label: Translation.tr("Processor"), value: page.info.cpu ? `${page.info.cpu} × ${page.info.cores}` : "" },
        { label: Translation.tr("Memory"), value: page.info.mem ? `${page.info.mem} GB` : "" },
        { label: Translation.tr("Graphics"), value: page.info.gpu ?? "" },
        { label: Translation.tr("Disk capacity"), value: page.diskParts.length === 2 && page.diskParts[0] > 0
            ? Translation.tr("%1 (%2 used)").arg(page.bytes(page.diskParts[0])).arg(page.bytes(page.diskParts[1])) : "" }
    ]
    readonly property var softwareRows: [
        { label: Translation.tr("Operating system"), value: "NexusOS" },
        { label: Translation.tr("Base system"), value: page.info.os ?? "" },
        { label: Translation.tr("Kernel"), value: page.info.kernel ?? "" },
        { label: Translation.tr("Compositor"), value: page.info.hyprland ? `Hyprland ${page.info.hyprland.replace(/^v/, "")}` : "Hyprland" },
        // GNOME About lists the windowing system
        { label: Translation.tr("Windowing system"), value: "Wayland" }
    ]

    ColumnLayout {
        Layout.fillWidth: true
        Layout.topMargin: Appearance.spacing.s
        Layout.bottomMargin: Appearance.spacing.s
        spacing: Appearance.spacing.s
        MaterialSymbol {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: "laptop_chromebook"
            iconSize: 72
            color: Appearance.colors.colOnLayer1
        }
        StyledText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: Translation.tr("NexusOS")
            font.family: Appearance.font.family.title
            font.pixelSize: Appearance.font.pixelSize.title
            font.variableAxes: Appearance.font.variableAxes.title
            color: Appearance.colors.colOnLayer0
        }
        StyledText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: page.info.os ? Translation.tr("Built on %1").arg(page.info.os) : ""
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: Appearance.colors.colSubtext
        }
    }

    SettingsGroup {
        SettingsRow { // GNOME About renames the device here; ours lives in Sharing, so link to it
            title: Translation.tr("Device name")
            clickable: true
            showChevron: true
            onClicked: HyprSettings.navigateTo("Sharing")
            StyledText {
                text: page.info.hostname || "—"
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
            }
        }
    }

    SettingsGroup {
        title: Translation.tr("Hardware")
        // GNOME 46 About › System details has a Copy button for bug reports and forums
        headerSuffix: SettingsButton {
            label: page.copied ? Translation.tr("Copied") : Translation.tr("Copy details")
            onClicked: {
                const rows = page.hardwareRows.concat(page.softwareRows);
                Quickshell.clipboardText = [`${Translation.tr("Device name")}: ${page.info.hostname ?? ""}`]
                    .concat(rows.map(r => `${r.label}: ${r.value || "—"}`)).join("\n");
                page.copied = true;
                copiedTimer.restart();
            }
        }
        Repeater {
            model: page.hardwareRows
            delegate: SettingsRow {
                required property var modelData
                title: modelData.label
                StyledText {
                    Layout.maximumWidth: 360
                    horizontalAlignment: Text.AlignRight
                    elide: Text.ElideRight
                    text: modelData.value || "—"
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colSubtext
                }
            }
        }
    }

    SettingsGroup {
        title: Translation.tr("Software")
        Repeater {
            model: page.softwareRows
            delegate: SettingsRow {
                required property var modelData
                title: modelData.label
                StyledText {
                    text: modelData.value || "—"
                    Layout.maximumWidth: 360 // same cap + elision as the Hardware rows (long kernel / build strings)
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colSubtext
                }
            }
        }
    }

    SettingsGroup {
        SettingsRow {
            title: Translation.tr("Guide book")
            subtitle: Translation.tr("What everything does, and every shortcut")
            clickable: true
            showChevron: true
            onClicked: Quickshell.execDetached(["qs", "-c", "nexus", "ipc", "call", "guide", "open"])
        }
        SettingsRow {
            title: Translation.tr("Legal notices")
            subtitle: Translation.tr("Open-source licenses for the software in NexusOS.")
            clickable: true
            showChevron: true
            onClicked: noticeDialog.open()
        }
    }

    FileView {
        id: noticeFile
        path: Quickshell.shellPath("NOTICE")
    }

    SettingsDialog {
        id: noticeDialog
        title: Translation.tr("Legal notices")
        width: 560
        onOpened: noticeFlick.forceActiveFocus()
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 300
            radius: Appearance.rounding.verysmall
            color: Appearance.m3colors.m3surfaceContainer
            clip: true
            Flickable {
                id: noticeFlick
                anchors.fill: parent
                anchors.margins: Appearance.spacing.m
                contentHeight: noticeText.implicitHeight
                activeFocusOnTab: true
                Accessible.role: Accessible.StaticText
                Accessible.name: noticeText.text
                Keys.onPressed: event => {
                    const by = { [Qt.Key_Down]: 40, [Qt.Key_Up]: -40, [Qt.Key_PageDown]: height - 40, [Qt.Key_PageUp]: 40 - height, [Qt.Key_Home]: -contentHeight, [Qt.Key_End]: contentHeight }[event.key];
                    if (by === undefined) return;
                    contentY = Math.max(0, Math.min(contentHeight - height, contentY + by));
                    event.accepted = true;
                }
                boundsBehavior: Flickable.StopAtBounds
                StyledText {
                    id: noticeText
                    width: noticeFlick.width
                    wrapMode: Text.Wrap
                    text: noticeFile.text()
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: Appearance.colors.colOnLayer1
                }
            }
        }
        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton {
                label: Translation.tr("Close")
                suggested: true
                onClicked: noticeDialog.close()
            }
        ]
    }
}
