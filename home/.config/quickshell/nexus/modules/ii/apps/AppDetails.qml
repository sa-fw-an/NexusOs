pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.request
import qs.modules.common.widgets
import qs.modules.common.widgets.surface

// One program: what it is, what it takes, and the button that installs it
FocusScope {
    id: root
    required property string app
    property var row: null              // what the list knows already
    property list<string> catalog
    property string lang: ""
    signal back()

    property var info: root.row
    property var cost: null             // a sentence, or null when the package lists do not know it
    property bool asked: false          // the cost has been answered
    readonly property bool installed: root.info?.installed ?? false

    // the installation: one file of nexus-open, as in modules/ii/openWith. It goes on without this window.
    readonly property string helper: Quickshell.env("HOME") + "/.local/bin/nexus-open"
    property string number: ""
    property var work: null
    readonly property bool busy: start.busy || (root.work?.busy ?? false)

    function fill(t: var): string {
        if (!t || !t.length) return "";
        return Translation.tr(t[0]).replace(/%([1-9])/g, (whole, n) => t[Number(n)] ?? whole);
    }
    function install(): void {
        if (root.busy || root.installed || !root.cost) return;
        root.work = null;
        root.number = "";
        start.ask([root.helper, "get", root.info.package]);
    }
    function look(): void { show.ask(root.catalog.concat(["show", root.app, root.lang])); }

    focus: true
    Component.onCompleted: {
        root.look();
        scroll.forceActiveFocus();
    }
    Component.onDestruction: if (root.number && root.work) Quickshell.execDetached([root.helper, "close", root.number])

    Request {
        id: show
        onAnswered: text => {
            try { root.info = JSON.parse(text) ?? root.info; } catch (e) { console.warn("[Apps] no details"); }
            if (root.installed) { (root.info.desktop ? openButton : backButton).forceActiveFocus(); return; }
            if (!root.asked) price.ask(root.catalog.concat(["cost", root.info.package]));
        }
    }
    Request {
        id: price
        onAnswered: text => {
            try { root.cost = JSON.parse(text); } catch (e) {}
            root.asked = true;
            if (root.cost) installButton.forceActiveFocus();
        }
    }
    Request {
        id: start
        onAnswered: text => {
            if (/^[0-9a-f]{12}\s*$/.test(text)) root.number = text.trim();
            else root.work = { busy: false, note: ["The installation could not start."], detail: "" };
        }
    }
    FileView {
        id: file
        path: root.number ? `${Quickshell.env("XDG_RUNTIME_DIR")}/nexus-open/${root.number}.json` : ""
        watchChanges: true
        printErrors: false
        onFileChanged: file.reload()
        onLoaded: { try { root.work = JSON.parse(file.text()); } catch (e) {} }
        onLoadFailed: { // taken away: it is done
            if (!root.number) return;
            root.number = "";
            root.work = null;
            root.look();
        }
    }

    StyledFlickable {
        id: scroll
        anchors.fill: parent
        contentHeight: page.implicitHeight
        clip: true
        Keys.onUpPressed: scroll.contentY = Math.max(0, scroll.contentY - 60)
        Keys.onDownPressed: scroll.contentY = Math.max(0, Math.min(scroll.contentHeight - scroll.height, scroll.contentY + 60))

        ColumnLayout {
            id: page
            width: parent.width
            spacing: Appearance.spacing.l

            SettingsButton {
                id: backButton
                label: Translation.tr("Back")
                onClicked: root.back()
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: Appearance.spacing.l
                AppPicture { Layout.alignment: Qt.AlignTop; side: 88; file: root.info?.icon ?? "" }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Appearance.spacing.xxs
                    StyledText {
                        Layout.fillWidth: true
                        text: root.info?.name ?? ""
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
                        text: root.info?.text ?? ""
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colOnLayer0
                    }
                    StyledText {
                        Layout.fillWidth: true
                        visible: text.length > 0
                        text: root.info?.by ?? ""
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        color: Appearance.colors.colSubtext
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: Appearance.spacing.m
                SettingsButton {
                    id: installButton
                    visible: !root.installed
                    enabled: !root.busy && !!root.cost
                    suggested: true
                    label: root.busy ? Translation.tr("Installing") : Translation.tr("Install")
                    onClicked: root.install()
                }
                SettingsButton {
                    id: openButton
                    visible: root.installed && !!root.info?.desktop
                    suggested: true
                    label: Translation.tr("Open")
                    onClicked: Quickshell.execDetached(["gtk-launch", root.info.desktop])
                }
                StyledText {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    textFormat: Text.PlainText
                    text: root.installed ? Translation.tr("Installed")
                        : root.work?.note ? root.fill(root.work.note)
                        : start.busy ? Translation.tr("Waiting for your password…")
                        : root.cost ? root.fill(root.cost)
                        : root.asked ? Translation.tr("The program list of this computer does not have it. Install the updates first, then try again.")
                        : Translation.tr("Looking…")
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: Appearance.colors.colSubtext
                }
                SettingsButton {
                    visible: !root.busy && (root.work?.detail ?? "").length > 0
                    label: Translation.tr("Copy details")
                    onClicked: Quickshell.clipboardText = root.work.detail
                }
            }
            StyledText {
                Layout.fillWidth: true
                Layout.maximumWidth: 640
                visible: text.length > 0
                text: root.info?.long ?? ""
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                lineHeight: 1.15
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colOnLayer0
            }
            SettingsGroup {
                visible: !!root.info?.web || !!root.info?.licence
                SettingsRow {
                    visible: /^https?:\/\//.test(root.info?.web ?? "")
                    icon: "public"
                    title: Translation.tr("Website")
                    subtitle: root.info?.web ?? ""
                    clickable: true
                    showChevron: true
                    onClicked: Qt.openUrlExternally(root.info.web)
                }
                SettingsRow {
                    visible: !!root.info?.licence
                    icon: "balance"
                    title: Translation.tr("Licence")
                    subtitle: root.info?.licence ?? ""
                }
            }
        }
    }
}
