pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings.components

SettingsPage {
    id: page
    title: Translation.tr("Keyboard")
    Component.onCompleted: HyprSettings.refreshLive() // a mouse or keyboard plugged in since

    readonly property var hs: HyprSettings

    // ---------------------------------------------------------------- input sources
    readonly property var layoutCodes: (hs.value("input.kb_layout", "us") || "us").split(",").map(s => s.trim())
    readonly property var variantCodes: {
        const v = (hs.value("input.kb_variant", "") || "").split(",").map(s => s.trim());
        return page.layoutCodes.map((_, i) => v[i] ?? "");
    }
    readonly property var sources: page.layoutCodes.map((l, i) => ({ layout: l, variant: page.variantCodes[i] }))

    property var xkbLayouts: ({})     // code -> name
    property var xkbVariants: []      // { layout, variant, name }
    property var allSources: []       // every layout and variant, for the picker

    FileView {
        path: "/usr/share/X11/xkb/rules/evdev.lst"
        onLoaded: {
            const layouts = {};
            const variants = [];
            let section = "";
            for (const line of text().split("\n")) {
                if (line.startsWith("! ")) {
                    section = line.slice(2).trim();
                    continue;
                }
                const m = line.match(/^\s+(\S+)\s+(.*)$/);
                if (!m) continue;
                if (section === "layout") layouts[m[1]] = m[2].trim();
                else if (section === "variant") {
                    const vm = m[2].match(/^(\S+):\s*(.*)$/);
                    if (vm) variants.push({ layout: vm[1], variant: m[1], name: vm[2].trim() });
                }
            }
            page.xkbLayouts = layouts;
            page.xkbVariants = variants;
            const all = Object.keys(layouts).map(code => ({ layout: code, variant: "", name: layouts[code] }));
            page.allSources = all.concat(variants).sort((a, b) => a.name.localeCompare(b.name));
        }
    }

    function sourceName(src) {
        if (src.variant) {
            const v = page.xkbVariants.find(x => x.layout === src.layout && x.variant === src.variant);
            if (v) return v.name;
        }
        return page.xkbLayouts[src.layout] ?? src.layout;
    }

    function setSources(list) {
        if (list.length === 0) return;
        const entries = {
            "input.kb_layout": list.map(s => s.layout).join(","),
            "input.kb_variant": list.some(s => s.variant) ? list.map(s => s.variant).join(",") : ""
        };
        // with one layout left the switching row is hidden, but its xkb option stayed: a Caps Lock
        // switcher kept swallowing Caps Lock with no way to change it. Drop it with the second layout.
        if (list.length === 1 && page.currentOption(["grp:"]))
            entries["input.kb_options"] = page.optionWith(["grp:"]).join(",");
        hs.setMany(entries);
    }

    // ---------------------------------------------------------------- xkb options
    readonly property var kbOptions: (hs.value("input.kb_options", "") || "").split(",").map(s => s.trim()).filter(s => s.length > 0)

    function optionWith(prefixes, value) {
        return page.kbOptions.filter(o => !prefixes.some(p => o.startsWith(p)));
    }
    function currentOption(prefixes) {
        return page.kbOptions.find(o => prefixes.some(p => o.startsWith(p))) ?? "";
    }
    function setOption(prefixes, value) {
        const list = page.optionWith(prefixes);
        if (value) list.push(value);
        hs.set("input.kb_options", list.join(","));
    }

    // ---------------------------------------------------------------- UI
    SettingsGroup {
        title: Translation.tr("Input sources")
        description: Translation.tr("Keyboard layouts you can type with. The first one is used by default.")

        Repeater {
            model: page.sources
            delegate: SettingsRow {
                id: srcRow
                required property var modelData
                required property int index
                title: page.sourceName(modelData)
                subtitle: srcRow.index === 0 ? Translation.tr("Default") : ""
                SettingsButton {
                    visible: srcRow.index > 0
                    label: Translation.tr("Move up")
                    onClicked: {
                        const list = page.sources.slice();
                        const [item] = list.splice(srcRow.index, 1);
                        list.splice(srcRow.index - 1, 0, item);
                        page.setSources(list);
                    }
                }
                SettingsButton {
                    visible: page.sources.length > 1
                    label: Translation.tr("Remove")
                    onClicked: {
                        const list = page.sources.slice();
                        list.splice(srcRow.index, 1);
                        page.setSources(list);
                    }
                }
            }
        }
        SettingsRow {
            title: Translation.tr("Add input source…")
            subtitle: enabled ? "" : Translation.tr("Four are the most a keyboard can switch between.")
            enabled: page.sources.length < 4 // xkb drops the fifth
            clickable: true
            showChevron: true
            onClicked: addSourceDialog.open()
        }
    }

    SettingsGroup {
        title: Translation.tr("Input source switching")
        visible: page.sources.length > 1
        SettingsRow {
            title: Translation.tr("Switch input sources with")
            SettingsComboBox {
                options: [
                    { label: Translation.tr("Alt+Shift"), value: "grp:alt_shift_toggle" },
                    { label: Translation.tr("Ctrl+Shift"), value: "grp:ctrl_shift_toggle" },
                    { label: Translation.tr("Alt+Space"), value: "grp:alt_space_toggle" },
                    { label: Translation.tr("Caps Lock"), value: "grp:caps_toggle" },
                    { label: Translation.tr("Off"), value: "" }
                ]
                current: page.currentOption(["grp:"])
                onSelected: v => page.setOption(["grp:"], v)
            }
        }
    }

    SettingsGroup {
        title: Translation.tr("Typing")
        Timer { // Hyprland gives a new repeat delay to the keyboards only together with another keyboard value
            id: repeatNow
            interval: 400
            Component.onDestruction: if (running) triggered() // the page is left
            onTriggered: Quickshell.execDetached(["hyprctl", "eval", `hl.config({ input = { repeat_delay = ${Math.round(page.hs.value("input.repeat_delay", 400))}, repeat_rate = ${Math.round(page.hs.value("input.repeat_rate", 35))} } })`])
        }
        SettingsSliderRow {
            title: Translation.tr("Repeat delay")
            subtitle: Translation.tr("How long to hold a key before it repeats.")
            from: 150; to: 1000; stepSize: 10; defaultValue: 400
            fromLabel: Translation.tr("Short"); toLabel: Translation.tr("Long")
            formatValue: v => `${Math.round(v)} ms`
            value: page.hs.value("input.repeat_delay", 400)
            onMoved: v => { page.hs.set("input.repeat_delay", Math.round(v)); repeatNow.restart(); }
        }
        SettingsSliderRow {
            title: Translation.tr("Repeat speed")
            from: 10; to: 80; stepSize: 1; defaultValue: 35
            fromLabel: Translation.tr("Slow"); toLabel: Translation.tr("Fast")
            formatValue: v => Translation.tr("%1 per second").arg(Math.round(v))
            value: page.hs.value("input.repeat_rate", 35)
            onMoved: v => page.hs.set("input.repeat_rate", Math.round(v))
        }
        SettingsRow {
            belowContent: SettingsTextField {
                Layout.fillWidth: true
                placeholderText: Translation.tr("Type here to test")
                wrapMode: TextEdit.NoWrap
            }
        }
        SettingsSwitchRow {
            title: Translation.tr("Num Lock on startup")
            subtitle: Translation.tr("On a laptop without a number pad, Num Lock turns letters into number keys.")
            checked: page.hs.value("input.numlock_by_default", false)
            onToggled: v => page.hs.set("input.numlock_by_default", v)
        }
    }

    SettingsGroup {
        title: Translation.tr("Special keys")
        SettingsRow {
            title: Translation.tr("Caps Lock key")
            SettingsComboBox {
                options: [
                    { label: Translation.tr("Caps Lock"), value: "" },
                    { label: Translation.tr("Ctrl"), value: "caps:ctrl_modifier" },
                    { label: Translation.tr("Escape"), value: "caps:escape" },
                    { label: Translation.tr("Swap with Escape"), value: "caps:swapescape" },
                    { label: Translation.tr("Disabled"), value: "caps:none" }
                ]
                current: page.currentOption(["caps:"])
                onSelected: v => page.setOption(["caps:"], v)
            }
        }
        SettingsRow {
            title: Translation.tr("Compose key")
            subtitle: Translation.tr("Type special characters by pressing it followed by two keys, like ' and e for é.")
            SettingsComboBox {
                options: [
                    { label: Translation.tr("Off"), value: "" },
                    { label: Translation.tr("Right Alt"), value: "compose:ralt" },
                    { label: Translation.tr("Right Ctrl"), value: "compose:rctrl" },
                    { label: Translation.tr("Menu"), value: "compose:menu" },
                    { label: Translation.tr("Caps Lock"), value: "compose:caps" }
                ]
                current: page.currentOption(["compose:"])
                onSelected: v => page.setOption(["compose:"], v)
            }
        }
        SettingsRow {
            title: Translation.tr("Alternate characters key")
            subtitle: Translation.tr("Hold it to type characters printed on the keys' third level.")
            SettingsComboBox {
                options: [
                    { label: Translation.tr("Layout default"), value: "" },
                    { label: Translation.tr("Right Alt"), value: "lv3:ralt_switch" },
                    { label: Translation.tr("Menu"), value: "lv3:menu_switch" },
                    { label: Translation.tr("Right Ctrl"), value: "lv3:switch" }
                ]
                current: page.currentOption(["lv3:"])
                onSelected: v => page.setOption(["lv3:"], v)
            }
        }
    }

    SettingsGroup {
        title: Translation.tr("Keyboard shortcuts")
        SettingsRow {
            title: Translation.tr("View and customise shortcuts")
            clickable: true
            showChevron: true
            onClicked: page.hs.navigateTo("Shortcuts")
        }
    }

    // ---------------------------------------------------------------- add source dialog
    SettingsDialog {
        id: addSourceDialog
        title: Translation.tr("Add input source")
        width: 480
        onOpened: {
            searchField.text = "";
            searchField.forceActiveFocus();
        }

        SettingsTextField {
            id: searchField
            Layout.fillWidth: true
            placeholderText: Translation.tr("Search languages and layouts")
            wrapMode: TextEdit.NoWrap
            // Enter adds the first match that isn't added yet
            onAccepted: {
                if (!searchField.text.trim()) return;
                const m = sourceList.model.find(s => !page.sources.some(x => x.layout === s.layout && x.variant === s.variant));
                if (!m) return;
                page.setSources(page.sources.concat([{ layout: m.layout, variant: m.variant }]));
                addSourceDialog.close();
            }
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 320
            radius: Appearance.rounding.verysmall
            color: Appearance.m3colors.m3surfaceContainer
            clip: true
            StyledText { // empty state
                anchors.centerIn: parent
                visible: sourceList.count === 0 && page.allSources.length > 0
                text: Translation.tr("No layouts match “%1”").arg(searchField.text.trim())
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
            }
            ListView {
                id: sourceList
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
                model: {
                    const q = searchField.text.trim().toLowerCase();
                    return q.length === 0 ? page.allSources : page.allSources.filter(s =>
                        s.name.toLowerCase().includes(q) || s.layout === q || s.variant.toLowerCase() === q);
                }
                delegate: Rectangle {
                    id: srcItem
                    function press() { itemMouse.press(); }
                    required property var modelData
                    width: ListView.view.width
                    height: 40
                    radius: Appearance.rounding.verysmall - 2
                    readonly property bool added: page.sources.some(s => s.layout === modelData.layout && s.variant === modelData.variant)
                    color: itemMouse.containsMouse && !added ? Appearance.colors.colLayer1Hover : "transparent"
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: Appearance.spacing.m
                        anchors.rightMargin: Appearance.spacing.m
                        text: srcItem.modelData.name + (srcItem.added ? "  " + Translation.tr("(added)") : "")
                        elide: Text.ElideRight
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: srcItem.added ? Appearance.colors.colSubtext : Appearance.colors.colOnLayer1
                    }
                    KeyMouseArea {
                        id: itemMouse
                        stop: false
                        label: srcItem.modelData.name
                        ring: srcItem.ListView.isCurrentItem && srcItem.ListView.view.activeFocus
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: !srcItem.added
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            page.setSources(page.sources.concat([{ layout: srcItem.modelData.layout, variant: srcItem.modelData.variant }]));
                            addSourceDialog.close();
                        }
                    }
                }
            }
        }
        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton {
                label: Translation.tr("Cancel")
                onClicked: addSourceDialog.close()
            }
        ]
    }
}
