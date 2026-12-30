import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings.components
import qs.modules.common.widgets.surface
import qs.modules.common.widgets.states

// Typography & motion: font families, screen corners and animations.
SettingsPage {
    id: page
    title: Translation.tr("Typography & motion")

    readonly property var hs: HyprSettings
    Runner { id: runner }
    // verify: opens the font picker for one font key (main, title, numbers, monospace, reading, expressive, iconNerd) so
    // automated checks can capture it without input injection: `qs -c nexus ipc call settings pageCall openFontPicker '"main"'`
    function openFontPicker(k) {
        const labels = { main: "Interface", title: "Titles", numbers: "Numbers", monospace: "Monospace", reading: "Reading", expressive: "Decorative", iconNerd: "Icon font" };
        const key = labels[k] ? k : "main";
        fontDialog.openFor(key, Translation.tr(labels[key]));
        return key;
    }
    // For tests over IPC (`qs -c nexus ipc call settings pageCall motionState ""`)
    function motionState() {
        return { scale: Appearance.motionScale, elementMove: Appearance.animation.elementMove.duration,
                 fontMain: Appearance.font.family.main, fontNumbers: Appearance.font.family.numbers };
    }

    SettingsGroup {
        title: Translation.tr("Fonts")
        description: Translation.tr("Changes apply right away, in the shell and in apps (window title bars, GTK, Qt, kitty).")
        Repeater {
            model: [
                { key: "main", label: Translation.tr("Interface") }, { key: "title", label: Translation.tr("Titles") }, { key: "numbers", label: Translation.tr("Numbers") },
                { key: "monospace", label: Translation.tr("Monospace") }, { key: "reading", label: Translation.tr("Reading") },
                { key: "expressive", label: Translation.tr("Decorative") }, { key: "iconNerd", label: Translation.tr("Icon font") }
            ]
            delegate: SettingsRow {
                id: fontRow
                required property var modelData
                title: modelData.label
                // pick from the installed families (each shown in its own face); typing a name stays possible
                clickable: true
                onClicked: fontDialog.openFor(fontRow.modelData.key, fontRow.modelData.label)
                StyledText {
                    text: Config.options.appearance.fonts[fontRow.modelData.key]
                    font.family: text
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colSubtext
                    elide: Text.ElideRight
                    Layout.maximumWidth: 240
                }
                SettingsButton {
                    label: Translation.tr("Change…")
                    activeFocusOnTab: false // the row does the same: one Tab stop
                    onClicked: fontDialog.openFor(fontRow.modelData.key, fontRow.modelData.label)
                }
            }
        }
    }

    SettingsGroup {
        title: Translation.tr("Motion")
        description: Translation.tr("Animations of the shell, windows and desktops: panels, menus, Settings, the theme wipe.")
        SettingsSliderRow {
            title: Translation.tr("Animation speed")
            enabled: !(Config.options.appearance.motion?.reduce ?? false)
            from: 0.5; to: 2; stepSize: 0.25
            defaultValue: 1
            fromLabel: Translation.tr("Faster")
            toLabel: Translation.tr("Slower")
            // plain words: a duration in % under a speed title reads backwards
            formatValue: v => Math.abs(v - 1) < 0.01 ? Translation.tr("Normal")
                : v < 1 ? Translation.tr("%1× faster").arg(Number((1 / v).toFixed(1))) : Translation.tr("%1× slower").arg(Number(v.toFixed(2)))
            value: Config.options.appearance.motion?.scale ?? 1
            onMoved: v => page.hs.setAnimationScale(v) // shell + Hyprland (windows, workspaces) at one tempo
        }
        SettingsSwitchRow {
            title: Translation.tr("Reduce motion")
            subtitle: Translation.tr("Removes movement in the shell, windows and apps; short fades stay. Same as Accessibility › Reduce motion.")
            checked: Config.options.appearance.motion?.reduce ?? false
            onToggled: v => page.hs.setReduceMotion(v) // one source (Config), pushed to Hyprland + GNOME
        }
    }
    // (DMS Fonts.selectableFamilies: Qt.fontFamilies() without hidden "." families, sorted): searchable list of
    // installed families, each name in the UI font with a sample in its own face; a typed name that isn't installed can still be used.
    SettingsDialog {
        id: fontDialog
        property string key: ""
        property string label: ""
        property var families: []
        width: 480
        title: Translation.tr("Font: %1").arg(fontDialog.label)
        function openFor(k, l) {
            fontDialog.key = k;
            fontDialog.label = l;
            if (fontDialog.families.length === 0)
                fontDialog.families = Qt.fontFamilies().filter(f => !f.startsWith(".")).sort((a, b) => a.localeCompare(b));
            fontSearch.text = "";
            fontDialog.open();
            fontSearch.forceActiveFocus();
        }
        function apply(name) {
            const typed = (name ?? "").trim();
            const n = fontDialog.families.find(f => f.toLowerCase() === typed.toLowerCase()) ?? typed; // "inter" is Inter
            if (n.length > 0 && n !== Config.options.appearance.fonts[fontDialog.key]) {
                Config.options.appearance.fonts[fontDialog.key] = n;
                // one font change reaches every app (GTK, Qt, hyprbars, kitty); after config.json is written
                Quickshell.execDetached(["bash", "-c", "sleep 1; exec ~/.local/bin/nexus-font-apply"]);
            }
            fontDialog.close();
        }
        readonly property string query: fontSearch.text.trim()
        readonly property var shown: {
            const q = fontDialog.query.toLowerCase();
            return q ? fontDialog.families.filter(f => f.toLowerCase().includes(q)) : fontDialog.families;
        }
        readonly property bool exact: fontDialog.families.some(f => f.toLowerCase() === fontDialog.query.toLowerCase())
        SearchField {
            id: fontSearch
            Layout.fillWidth: true
            placeholderText: Translation.tr("Search installed fonts")
            Keys.onReturnPressed: fontDialog.apply(fontDialog.shown.length > 0 && !fontDialog.exact ? fontDialog.shown[0] : fontDialog.query)
            Keys.onEnterPressed: fontDialog.apply(fontDialog.shown.length > 0 && !fontDialog.exact ? fontDialog.shown[0] : fontDialog.query)
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 320
            radius: Appearance.rounding.verysmall
            color: Appearance.m3colors.m3surfaceContainer
            clip: true
            ListView {
                id: fontList
                anchors.fill: parent
                anchors.margins: Appearance.spacing.xs
                boundsBehavior: Flickable.StopAtBounds
                activeFocusOnTab: true
                keyNavigationEnabled: true
                Keys.onPressed: event => {
                    if (event.key !== Qt.Key_Space && event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter) return;
                    currentItem?.press();
                    event.accepted = true;
                }
                model: fontDialog.shown
                delegate: Rectangle {
                    id: famItem
                    function press() { famMouse.press(); }
                    required property string modelData
                    readonly property bool current: modelData === Config.options.appearance.fonts[fontDialog.key]
                    width: ListView.view.width
                    height: 40
                    radius: Appearance.rounding.verysmall - 2
                    color: famItem.current ? Appearance.colors.colCurrent : "transparent"
                    HoverLayer { hovered: famMouse.containsMouse; pressed: famMouse.pressed }
                    // the name is always in the UI font (a symbol font such as Dingbats would draw its own name as
                    // unreadable glyphs); a short sample on the right previews the face itself
                    StyledText {
                        anchors.left: parent.left
                        anchors.right: famSample.left
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: Appearance.spacing.m
                        anchors.rightMargin: Appearance.spacing.s
                        text: famItem.modelData
                        font.pixelSize: Appearance.font.pixelSize.small
                        elide: Text.ElideRight
                        font.weight: famItem.current ? Font.Medium : Font.Normal
                        color: famItem.current ? Appearance.colors.colOnCurrent : Appearance.colors.colOnLayer1
                    }
                    Text {
                        id: famSample
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.rightMargin: Appearance.spacing.m
                        width: Math.min(implicitWidth, 120)
                        clip: true
                        text: "Aa 123"
                        font.family: famItem.modelData
                        font.pixelSize: Appearance.font.pixelSize.normal
                        color: famItem.current ? Appearance.colors.colOnCurrent : Appearance.colors.colSubtext
                    }
                    KeyMouseArea {
                        id: famMouse
                        stop: false
                        label: famItem.modelData
                        ring: fontList.activeFocus && famItem.ListView.isCurrentItem
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: fontDialog.apply(famItem.modelData)
                    }
                }
            }
            StyledText {
                anchors.centerIn: parent
                visible: fontDialog.shown.length === 0
                text: Translation.tr("No installed font matches")
                color: Appearance.colors.colSubtext
                font.pixelSize: Appearance.font.pixelSize.smallie
            }
        }
        buttons: [
            SettingsButton { // "Other…": a family name that is not in the list (e.g. installed later)
                visible: fontDialog.query.length > 0 && !fontDialog.exact
                label: Translation.tr("Use “%1”").arg(fontDialog.query)
                onClicked: fontDialog.apply(fontDialog.query)
            },
            Item { Layout.fillWidth: true },
            SettingsButton { label: Translation.tr("Cancel"); onClicked: fontDialog.close() }
        ]
    }
}
