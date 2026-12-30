pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.surface

// One question of nexus-open: a sentence, a few facts, and the buttons the helper offers.
FloatingWindow {
    id: root
    required property string requestId
    signal gone()

    readonly property string helper: Quickshell.env("HOME") + "/.local/bin/nexus-open"
    property var req: null
    property bool closing: false

    // ["Text with %1", "value"]: only the text is translated; values come from files and stay plain text
    function fill(t: var): string {
        if (!t || !t.length) return "";
        return Translation.tr(t[0]).replace(/%([1-9])/g, (whole, n) => t[Number(n)] ?? whole); // in one go: a file may be called "%2"
    }
    function press(button: string): void {
        Quickshell.execDetached([root.helper, "act", root.requestId, button]);
    }
    function pressMain(): void {
        const b = root.req?.busy ? null : root.req?.buttons?.find(x => x.main);
        if (b) root.press(b.id);
    }
    function dismiss(): void {
        if (root.closing) return;
        root.closing = true;
        Quickshell.execDetached([root.helper, "close", root.requestId]);
        root.gone();
    }
    function raise(): void {
        Hyprland.dispatch(`hl.dsp.focus({ window = "title:^(${root.title.replace(/[^A-Za-z0-9 ]/g, ".")})$" })`);
        Hyprland.dispatch("hl.dsp.window.bring_to_top()");
    }

    title: Translation.tr("Open")
    implicitWidth: 500
    implicitHeight: Math.min(620, Math.max(140, content.implicitHeight + 2 * Appearance.spacing.xl))
    minimumSize: Qt.size(root.implicitWidth, root.implicitHeight) // one size: the window manager lets it float
    maximumSize: Qt.size(root.implicitWidth, root.implicitHeight)
    color: Appearance.m3colors.m3background
    visible: root.req !== null
    onVisibleChanged: if (!root.visible && root.req !== null) root.dismiss()

    FileView {
        id: file
        path: `${Quickshell.env("XDG_RUNTIME_DIR")}/nexus-open/${root.requestId}.json`
        watchChanges: true
        printErrors: false
        onFileChanged: file.reload()
        onLoaded: {
            try { root.req = JSON.parse(file.text()); } catch (e) { console.warn("[OpenWith] unreadable request"); }
        }
        onLoadFailed: { // the helper took it away: answered
            root.closing = true;
            root.gone();
        }
    }

    Item {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: root.dismiss()
        Keys.onReturnPressed: event => { if (!event.isAutoRepeat) root.pressMain(); } // a button reached with Tab takes the key first
        Keys.onEnterPressed: event => { if (!event.isAutoRepeat) root.pressMain(); }

        ColumnLayout {
            id: content
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Appearance.spacing.xl }
            spacing: Appearance.spacing.l

            RowLayout {
                Layout.fillWidth: true
                spacing: Appearance.spacing.m
                MaterialSymbol {
                    Layout.alignment: Qt.AlignTop
                    text: root.req?.icon ?? "help"
                    iconSize: 28
                    color: Appearance.colors.colPrimary
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Appearance.spacing.xs
                    StyledText {
                        Layout.fillWidth: true
                        text: root.fill(root.req?.title)
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        font.family: Appearance.font.family.title
                        font.pixelSize: Appearance.font.pixelSize.title
                        font.variableAxes: Appearance.font.variableAxes.title
                        color: Appearance.colors.colOnLayer0
                    }
                    StyledText {
                        Layout.fillWidth: true
                        visible: text.length > 0
                        text: root.fill(root.req?.text)
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colOnLayer0
                    }
                    StyledText {
                        Layout.fillWidth: true
                        visible: text.length > 0 && !(root.req?.busy ?? false)
                        text: root.fill(root.req?.note)
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        color: Appearance.colors.colSubtext
                    }
                }
            }

            StyledFlickable { // facts and the text of a mail or event
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(320, facts.implicitHeight)
                visible: facts.implicitHeight > 0
                contentHeight: facts.implicitHeight
                clip: true
                ColumnLayout {
                    id: facts
                    width: parent.width
                    spacing: Appearance.spacing.m
                    SettingsGroup {
                        visible: (root.req?.rows?.length ?? 0) > 0
                        Repeater {
                            model: root.req?.rows ?? []
                            delegate: SettingsRow {
                                id: fact
                                required property var modelData
                                title: root.fill(fact.modelData[0])
                                subtitle: root.fill(fact.modelData[1])
                                wrapTitle: true
                                minHeight: 48
                            }
                        }
                    }
                    SettingsGroup {
                        visible: (root.req?.choices?.length ?? 0) > 0
                        Repeater {
                            model: root.req?.choices ?? []
                            delegate: SettingsRow {
                                id: choice
                                required property var modelData
                                title: root.fill(choice.modelData[1])
                                clickable: true
                                showChevron: true
                                minHeight: 48
                                onClicked: root.press(choice.modelData[0])
                            }
                        }
                    }
                    StyledText {
                        Layout.fillWidth: true
                        visible: text.length > 0
                        text: root.req?.body ?? ""
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        color: Appearance.colors.colOnLayer0
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Appearance.spacing.s
                StyledText {
                    Layout.fillWidth: true
                    text: root.req?.busy ? root.fill(root.req.note) : ""
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: Appearance.colors.colSubtext
                }
                Repeater {
                    model: root.req?.busy ? [] : (root.req?.buttons ?? [])
                    delegate: SettingsButton {
                        id: btn
                        required property var modelData
                        label: root.fill(btn.modelData.label)
                        suggested: btn.modelData.main
                        onClicked: root.press(btn.modelData.id)
                    }
                }
                SettingsButton { // what the program said: for someone who helps, not for the window
                    visible: !(root.req?.busy ?? false) && (root.req?.detail ?? "").length > 0
                    property string copied: "" // the window may bring other details later
                    label: copied === root.req?.detail ? Translation.tr("Copied") : Translation.tr("Copy details")
                    onClicked: { copied = root.req.detail; Quickshell.clipboardText = copied; }
                }
                SettingsButton { // the installation goes on without the window
                    visible: root.req?.busy ?? false
                    label: Translation.tr("Continue in the background")
                    onClicked: root.dismiss()
                }
            }
        }
    }
}
