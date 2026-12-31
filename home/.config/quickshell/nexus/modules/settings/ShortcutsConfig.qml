import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings.components
import qs.modules.common.shortcuts
import "components/keyutil.js" as KeyUtil
import qs.modules.common.themeicons

SettingsPage {
    id: page
    title: Translation.tr("Keyboard shortcuts")

    readonly property var hs: HyprSettings
    readonly property var overrides: hs.bindOverrides
    property bool showOther: false

    Component.onCompleted: hs.refreshBinds()

    function changeFirstMatch(query) {
        const q = query.toLowerCase();
        const r = page.rows.find(r => r.title.toLowerCase().includes(q));
        if (!r) return false;
        if (r.custom) { addDialog.openFor(r.index); return true; }
        const k = r.keys.find(k => !k.readOnly);
        if (!k) return false;
        captureDialog.start(r.title, k.norm, key => page.changeKey(k, key));
        return true;
    }
    Timer { // deep link: wait until shortcuts are loaded
        interval: 200
        repeat: true
        running: page.hs.pendingShortcutQuery.length > 0
        onTriggered: {
            if (!page.hs.bindsLoaded) return;
            page.changeFirstMatch(page.hs.pendingShortcutQuery);
            page.hs.pendingShortcutQuery = "";
        }
    }

    // ---------------------------------------------------------------- model
    function keyState(norm) {
        for (const o of page.overrides) {
            if (o.op === "move" && KeyUtil.norm(o.from) === norm) return { state: "changed", current: o.to };
            if (o.op === "disable" && KeyUtil.norm(o.key) === norm) return { state: "disabled", current: "" };
        }
        for (const o of page.overrides) {
            if ((o.op === "move" && KeyUtil.norm(o.to) === norm) || (o.op === "add" && KeyUtil.norm(o.key) === norm))
                return { state: "replaced", current: "" };
        }
        return { state: "default", current: "" };
    }

    // read again at every visit: the list is only made anew when something in it is different
    readonly property string bindText: JSON.stringify(hs.bindDump.binds ?? [])
    readonly property var binds: JSON.parse(page.bindText)
    readonly property var rows: {
        const binds = page.binds.filter(b => !b.transparent && !b.norm.startsWith("switch:"));
        // group entries by key
        const byKey = [];
        const keyIndex = {};
        for (const b of binds) {
            if (keyIndex[b.norm] === undefined) {
                keyIndex[b.norm] = byKey.length;
                byKey.push({ key: b.key, norm: b.norm, entries: [] });
            }
            byKey[keyIndex[b.norm]].entries.push(b);
        }
        const rows = [];
        const byTitle = {};
        const byAction = {};
        const makeKey = k => {
            const s = page.keyState(k.norm);
            return { orig: k.key, norm: k.norm, state: s.state, current: s.current, readOnly: KeyUtil.readOnly(k.key) };
        };
        // described shortcuts
        for (const k of byKey) {
            const described = k.entries.find(e => e.description.length > 0);
            if (!described) continue;
            const c = KeyUtil.category(described.description, described.kind);
            const id = `${c.category}|${c.title}`;
            if (!byTitle[id]) {
                // titles from the shared map, so they match the Cheatsheet
                byTitle[id] = { title: ShortcutNames.label(described.description), category: c.category, keys: [], kind: described.kind, arg: described.arg, custom: false };
                rows.push(byTitle[id]);
            }
            byTitle[id].keys.push(makeKey(k));
            if (described.kind !== "lua" && described.arg.length > 0) byAction[`${described.kind}|${described.arg}`] = byTitle[id];
        }
        // undescribed: alternate keys of a described action, or "Other"
        for (const k of byKey) {
            if (k.entries.some(e => e.description.length > 0)) continue;
            const e = k.entries[0];
            const twin = byAction[`${e.kind}|${e.arg}`];
            if (twin) {
                twin.keys.push(makeKey(k));
                continue;
            }
            if (e.kind === "lua" && k.norm.includes("code:")) continue; // keypad aliases of number shortcuts
            rows.push({ title: KeyUtil.describe(e), category: "Other", keys: [makeKey(k)], kind: e.kind, arg: e.arg, custom: false });
        }
        // shortcuts added in Settings
        page.overrides.forEach((o, i) => {
            if (o.op !== "add") return;
            rows.push({ title: o.name || o.cmd, category: "Custom", custom: true, index: i, kind: "exec_cmd", arg: o.cmd,
                keys: [{ orig: o.key, norm: KeyUtil.norm(o.key), state: "custom", current: "", readOnly: false }] });
        });
        return rows;
    }

    // every key combo currently in effect -> what it does
    readonly property var activeKeys: {
        const map = {};
        for (const r of page.rows) {
            for (const k of r.keys) {
                if (k.state === "default" || k.state === "custom") map[k.norm] = { row: r, key: k };
                else if (k.state === "changed") map[KeyUtil.norm(k.current)] = { row: r, key: k };
            }
        }
        // the keypad's zoom and desktop keys have no row of their own, but they are taken too
        for (const b of page.binds)
            if (!b.transparent && b.norm.includes("code:") && !map[b.norm] && page.keyState(b.norm).state === "default")
                map[b.norm] = { row: { title: KeyUtil.describe(b) }, key: { orig: b.key, norm: b.norm, state: "default" } };
        // shortcuts made by other config without a row (transparent helpers) are ignored on purpose
        return map;
    }

    function effectiveKey(k) {
        return k.state === "changed" ? k.current : k.orig;
    }

    property string query: ""
    readonly property var filteredRows: {
        const q = page.query.trim().toLowerCase(), joined = t => t.toLowerCase().replace(/\s*\+\s*/g, "+"); // "Super+Q" as in the guide
        if (!q) return page.rows;
        return page.rows.filter(r => r.title.toLowerCase().includes(q) || r.category.toLowerCase().includes(q)
            || r.keys.some(k => joined(KeyUtil.text(page.effectiveKey(k))).includes(joined(q))));
    }
    readonly property var categories: {
        const present = [...new Set(page.filteredRows.map(r => r.category))];
        return KeyUtil.CATEGORY_ORDER.filter(c => present.includes(c)).concat(present.filter(c => !KeyUtil.CATEGORY_ORDER.includes(c)));
    }

    // ---------------------------------------------------------------- operations
    function withoutKey(list, norm) {
        return list.filter(o => !((o.op === "move" && KeyUtil.norm(o.from) === norm) || (o.op === "disable" && KeyUtil.norm(o.key) === norm)));
    }

    // Free `newKey` from whatever override currently puts something on it
    function releaseTarget(list, newNorm) {
        const out = [];
        for (const o of list) {
            if (o.op === "move" && KeyUtil.norm(o.to) === newNorm) out.push({ op: "disable", key: o.from });
            else if (o.op === "add" && KeyUtil.norm(o.key) === newNorm) continue;
            else out.push(o);
        }
        return out;
    }

    function changeKey(k, newKey) {
        let list = page.releaseTarget(page.overrides, KeyUtil.norm(newKey));
        list = page.withoutKey(list, k.norm);
        if (KeyUtil.norm(newKey) !== k.norm) list.push({ op: "move", from: k.orig, to: newKey });
        hs.setBindOverrides(list);
    }
    function disableKey(k) {
        const list = page.withoutKey(page.overrides, k.norm);
        list.push({ op: "disable", key: k.orig });
        hs.setBindOverrides(list);
    }
    function resetKey(k) {
        hs.setBindOverrides(page.withoutKey(page.overrides, k.norm));
    }
    function setCustom(index, entry) {
        let list = page.overrides.slice();
        if (index >= 0) list.splice(index, 1);
        if (entry) {
            list = page.releaseTarget(list, KeyUtil.norm(entry.key));
            list.push(entry);
        }
        hs.setBindOverrides(list);
    }
    function resetAll() {
        hs.setBindOverrides([]);
    }

    // ---------------------------------------------------------------- UI
    RowLayout {
        Layout.fillWidth: true
        spacing: Appearance.spacing.s
        SettingsTextField {
            id: searchField
            Layout.fillWidth: true
            placeholderText: Translation.tr("Search shortcuts")
            wrapMode: TextEdit.NoWrap
            onTextChanged: page.query = text
        }
        SettingsButton {
            label: Translation.tr("Add shortcut")
            onClicked: addDialog.openFor(-1)
        }
    }

    SettingsGroup {
        visible: !page.hs.bindsLoaded
        SettingsRow { title: Translation.tr("Loading shortcuts…") }
    }
    SettingsGroup {
        visible: page.hs.bindsLoaded && page.filteredRows.length === 0
        SettingsRow {
            title: Translation.tr("No shortcuts found")
            subtitle: Translation.tr("Try a different search.")
        }
    }

    // The list is long: the first group comes at once and the others in small steps, so that opening the page does not
    // hold up the shell. After that a change replaces them all at once, and the page stays where it is scrolled to.
    property bool filled: false
    Timer { running: page.hs.bindsLoaded; interval: 1500; onTriggered: page.filled = true }
    Repeater {
        model: page.categories
        delegate: LaterGroup {
            id: catGroup
            required property string modelData
            required property int index
            readonly property bool collapsible: modelData === "Other" && page.query.length === 0
            readonly property var catRows: page.filteredRows.filter(r => r.category === catGroup.modelData)
            asynchronous: catGroup.index > 0 && !page.filled && page.query.length === 0
            SettingsGroup {
                title: catGroup.modelData === "Other" ? Translation.tr("Other shortcuts") : Translation.tr(catGroup.modelData)
                // the page's instruction lives in the first group's description (no page subtitles)
                description: catGroup.modelData === "Other" ? Translation.tr("Shortcuts defined without a name.")
                    : catGroup.index === 0 ? Translation.tr("Click a shortcut to change or disable it.") : ""

                Repeater {
                    model: catGroup.collapsible && !page.showOther ? [] : catGroup.catRows
                    delegate: ShortcutRow {}
                }
                SettingsRow {
                    visible: catGroup.collapsible
                    title: page.showOther ? Translation.tr("Hide") : Translation.tr("Show %1 more").arg(catGroup.catRows.length)
                    clickable: true
                    onClicked: page.showOther = !page.showOther
                }
            }
        }
    }

    SettingsGroup {
        visible: page.overrides.length > 0
        SettingsRow {
            title: Translation.tr("Reset all shortcuts")
            subtitle: Translation.tr("Undo every change made here, including added shortcuts.")
            SettingsButton {
                label: Translation.tr("Reset all")
                destructive: true
                onClicked: confirmResetAll.open() // added shortcuts can't be brought back
            }
        }
    }

    SettingsDialog { // GNOME Keyboard Shortcuts: "Reset All Shortcuts?"
        id: confirmResetAll
        title: Translation.tr("Reset all shortcuts?")
        description: page.overrides.some(o => o.op === "add")
            ? Translation.tr("Every changed shortcut goes back to its default, and the shortcuts you added are removed.")
            : Translation.tr("Every changed shortcut goes back to its default.")
        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton { label: Translation.tr("Cancel"); onClicked: confirmResetAll.close() },
            SettingsButton {
                label: Translation.tr("Reset all")
                destructive: true
                onClicked: {
                    page.resetAll();
                    confirmResetAll.close();
                }
            }
        ]
    }

    component ShortcutRow: SettingsRow {
        id: sRow
        required property var modelData
        readonly property var primary: modelData.keys.find(k => k.state !== "disabled" && k.state !== "replaced") ?? null
        title: modelData.title
        subtitle: {
            if (!sRow.primary) {
                const r = modelData.keys.find(k => k.state === "replaced");
                return r ? `${KeyUtil.text(r.orig)} is now used by another shortcut` : "";
            }
            if (sRow.primary.state === "changed") return Translation.tr("Changed from %1").arg(KeyUtil.text(sRow.primary.orig));
            return "";
        }
        clickable: true
        onClicked: editDialog.openFor(modelData)

        Keycaps {
            visible: sRow.primary !== null
            keys: sRow.primary ? KeyUtil.caps(page.effectiveKey(sRow.primary)) : []
        }
        StyledText {
            visible: sRow.primary === null
            text: Translation.tr("Disabled")
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: Appearance.colors.colSubtext
        }
        StyledText {
            readonly property int extra: sRow.modelData.keys.filter(k => k.norm !== sRow.primary?.norm && (k.state === "default" || k.state === "changed")).length
            visible: extra > 0
            text: `+${extra}`
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: Appearance.colors.colSubtext
        }
    }

    // ---------------------------------------------------------------- edit dialog
    SettingsDialog {
        id: editDialog
        property var row: null
        // re-resolve the row after every change so states stay current
        readonly property var liveRow: row ? (page.rows.find(r => r.title === row.title && r.category === row.category) ?? row) : null
        title: liveRow?.title ?? ""
        description: {
            if (!liveRow) return "";
            if (liveRow.kind === "exec_cmd") return `Runs: ${liveRow.arg}`;
            return liveRow.category;
        }
        width: 520

        function openFor(r) {
            if (r.custom) {
                addDialog.openFor(r.index);
                return;
            }
            editDialog.row = r;
            editDialog.open();
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: keyColumn.implicitHeight
            radius: Appearance.rounding.verysmall
            color: Appearance.m3colors.m3surfaceContainer
            ColumnLayout {
                id: keyColumn
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: 0
                Repeater {
                    model: editDialog.liveRow?.keys ?? []
                    delegate: SettingsRow {
                        id: kRow
                        required property var modelData
                        minHeight: 56
                        ColumnLayout {
                            spacing: Appearance.spacing.xs
                            Keycaps {
                                muted: kRow.modelData.state === "disabled" || kRow.modelData.state === "replaced"
                                keys: KeyUtil.caps(page.effectiveKey(kRow.modelData))
                            }
                            StyledText {
                                readonly property string note: {
                                    switch (kRow.modelData.state) {
                                    case "changed": return `Default: ${KeyUtil.text(kRow.modelData.orig)}`;
                                    case "disabled": return "Disabled";
                                    case "replaced": return Translation.tr("Used by another shortcut");
                                    default: return kRow.modelData.readOnly ? Translation.tr("Can't be changed here") : "";
                                    }
                                }
                                visible: note.length > 0
                                text: note
                                font.pixelSize: Appearance.font.pixelSize.smallie
                                color: Appearance.colors.colSubtext
                            }
                        }
                        Item { Layout.fillWidth: true }
                        SettingsButton {
                            visible: !kRow.modelData.readOnly
                            label: Translation.tr("Change…")
                            onClicked: captureDialog.start(editDialog.liveRow.title, kRow.modelData.norm, key => page.changeKey(kRow.modelData, key))
                        }
                        SettingsButton {
                            visible: !kRow.modelData.readOnly && kRow.modelData.state !== "disabled" && kRow.modelData.state !== "replaced"
                            label: Translation.tr("Disable")
                            onClicked: page.disableKey(kRow.modelData)
                        }
                        SettingsButton {
                            visible: kRow.modelData.state === "changed" || kRow.modelData.state === "disabled"
                            label: Translation.tr("Reset")
                            onClicked: page.resetKey(kRow.modelData)
                        }
                    }
                }
            }
        }
        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton {
                label: Translation.tr("Done")
                suggested: true
                onClicked: editDialog.close()
            }
        ]
    }

    // ---------------------------------------------------------------- capture dialog
    // the window can go while the dialog waits for keys: every shortcut would stay off
    onOnScreenChanged: if (!page.onScreen && captureDialog.visible) { page.hs.setCapture(false); captureDialog.close(); }
    Component.onDestruction: if (captureDialog.visible) page.hs.setCapture(false)
    SettingsDialog {
        id: captureDialog
        property string actionName: ""
        property string ownNorm: ""
        property var onDone: null
        property string captured: ""
        readonly property var conflict: {
            if (!captured) return null;
            const hit = page.activeKeys[KeyUtil.norm(captured)];
            if (!hit) return null;
            if (KeyUtil.norm(page.effectiveKey(hit.key)) === ownNorm || hit.key.norm === ownNorm) return null;
            return hit;
        }
        readonly property bool invalid: captured.length > 0 && KeyUtil.needsModifier(captured)
        title: Translation.tr("Set shortcut")
        description: Translation.tr("Press the new keys for “%1”.").arg(actionName)
        closePolicy: catcher.activeFocus ? Popup.NoAutoClose : Popup.CloseOnEscape

        function start(name, norm, cb) {
            captureDialog.actionName = name;
            captureDialog.ownNorm = norm;
            captureDialog.onDone = cb;
            captureDialog.captured = "";
            captureDialog.open();
        }
        onOpened: {
            page.hs.setCapture(true);
            catcher.forceActiveFocus();
        }
        onClosed: page.hs.setCapture(false)

        Rectangle {
            id: catcher
            Layout.fillWidth: true
            implicitHeight: 96
            radius: Appearance.rounding.verysmall
            color: Appearance.m3colors.m3surfaceContainer
            border.width: catcher.activeFocus ? 2 : 1
            border.color: catcher.activeFocus ? Appearance.colors.colPrimary : Qt.alpha(Appearance.colors.colOutlineVariant, 0.6)
            focus: true

            Keys.onPressed: event => {
                event.accepted = true;
                if (event.key === Qt.Key_Escape && event.modifiers === Qt.NoModifier) {
                    captureDialog.close();
                    return;
                }
                if ((event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) && !(event.modifiers & (Qt.MetaModifier | Qt.ControlModifier | Qt.AltModifier))) {
                    event.accepted = false; // plain Tab moves focus to the buttons
                    return;
                }
                const k = KeyUtil.fromEvent(event, Qt);
                if (!k) return;
                const other = KeyUtil.byCode(k); // taken under its number: use that, or both would run
                captureDialog.captured = other && !page.activeKeys[KeyUtil.norm(k)] && page.activeKeys[KeyUtil.norm(other)] ? other : k;
            }
            Keys.onReleased: event => { event.accepted = true; }

            Keycaps {
                anchors.centerIn: parent
                visible: captureDialog.captured.length > 0
                keys: KeyUtil.caps(captureDialog.captured)
            }
            StyledText {
                anchors.centerIn: parent
                visible: captureDialog.captured.length === 0
                text: Translation.tr("Waiting for keys…")
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
            }
            MouseArea {
                anchors.fill: parent
                onClicked: catcher.forceActiveFocus()
            }
        }
        StyledText {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: (captureDialog.conflict || captureDialog.invalid) ? Appearance.m3colors.m3error : Appearance.colors.colSubtext
            text: captureDialog.invalid ? Translation.tr("Add a modifier like Super, Ctrl or Alt so the key can still be typed.")
                : captureDialog.conflict ? Translation.tr("Already used by “%1”. Setting it here removes it from there.").arg(captureDialog.conflict.row.title)
                : Translation.tr("Esc cancels. Tab moves to the buttons.")
        }
        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton {
                label: Translation.tr("Cancel")
                onClicked: captureDialog.close()
            },
            SettingsButton {
                label: captureDialog.conflict ? Translation.tr("Replace") : Translation.tr("Set")
                suggested: true
                enabled: captureDialog.captured.length > 0 && !captureDialog.invalid
                onClicked: {
                    const cb = captureDialog.onDone;
                    const key = captureDialog.captured;
                    captureDialog.close();
                    if (cb) cb(key);
                }
            }
        ]
    }

    // ---------------------------------------------------------------- add / edit custom shortcut
    SettingsDialog {
        id: addDialog
        property int editIndex: -1
        property string mode: "app"
        property string appId: ""
        property string autoName: "" // the name filled in from the app: another app replaces it, a typed one stays
        property string key: ""
        title: editIndex >= 0 ? Translation.tr("Edit shortcut") : Translation.tr("Add shortcut")
        description: Translation.tr("Open an app or run a command with a key combination.")
        width: 520

        readonly property var apps: {
            const q = appSearch.text.trim().toLowerCase();
            const list = DesktopEntries.applications.values.filter(a => !a.noDisplay)
                .filter(a => !q || a.name.toLowerCase().includes(q) || (a.genericName ?? "").toLowerCase().includes(q));
            return list.sort((a, b) => a.name.localeCompare(b.name)).slice(0, 200);
        }

        function openFor(index) {
            addDialog.editIndex = index;
            const o = index >= 0 ? page.overrides[index] : null;
            addDialog.key = o?.key ?? "";
            nameField.text = o?.name ?? "";
            cmdField.text = o?.cmd ?? "";
            appSearch.text = "";
            const m = (o?.cmd ?? "").match(/^gtk-launch (?:'([^']+)'|(\S+))$/);
            addDialog.appId = m ? (m[1] ?? m[2]) : "";
            addDialog.autoName = addDialog.appId ? DesktopEntries.byId(addDialog.appId)?.name ?? "" : "";
            addDialog.mode = (!o || m) ? "app" : "command";
            addDialog.open();
        }

        readonly property string command: mode === "app" ? (appId ? page.hs.launchCommand(appId) : "") : cmdField.text.trim()

        SettingsSegmented {
            options: [{ label: Translation.tr("App"), value: "app" }, { label: Translation.tr("Command"), value: "command" }]
            currentValue: addDialog.mode
            onSelected: v => addDialog.mode = v
        }

        ColumnLayout {
            Layout.fillWidth: true
            visible: addDialog.mode === "app"
            spacing: Appearance.spacing.s
            SettingsTextField {
                id: appSearch
                Layout.fillWidth: true
                placeholderText: Translation.tr("Search apps")
                wrapMode: TextEdit.NoWrap
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 220
                radius: Appearance.rounding.verysmall
                color: Appearance.m3colors.m3surfaceContainer
                clip: true
                StyledText {
                    anchors.centerIn: parent
                    visible: addDialog.apps.length === 0
                    text: Translation.tr("No apps match “%1”").arg(appSearch.text.trim())
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colSubtext
                }
                ListView {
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
                    model: addDialog.apps
                    delegate: Rectangle {
                        id: appItem
                        function press() { appMouse.press(); }
                        required property var modelData
                        readonly property bool selected: addDialog.appId === modelData.id
                        width: ListView.view.width
                        height: 40
                        radius: Appearance.rounding.verysmall - 2
                        color: selected ? Appearance.colors.colCurrent : appMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: Appearance.spacing.s
                            anchors.rightMargin: Appearance.spacing.s
                            spacing: Appearance.spacing.s
                            Image {
                                Layout.preferredWidth: 22
                                Layout.preferredHeight: 22
                                sourceSize.width: 22
                                sourceSize.height: 22
                                source: ThemeIcons.path(appItem.modelData.icon, "application-x-executable")
                            }
                            StyledText {
                                Layout.fillWidth: true
                                text: appItem.modelData.name
                                elide: Text.ElideRight
                                font.pixelSize: Appearance.font.pixelSize.small
                                font.weight: appItem.selected ? Font.Medium : Font.Normal
                                color: appItem.selected ? Appearance.colors.colOnCurrent : Appearance.colors.colOnLayer1
                            }
                        }
                        KeyMouseArea {
                            id: appMouse
                            stop: false
                            label: appItem.modelData.name
                            ring: appItem.ListView.isCurrentItem && appItem.ListView.view.activeFocus
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                addDialog.appId = appItem.modelData.id;
                                if (!nameField.text || nameField.text === addDialog.autoName) nameField.text = appItem.modelData.name;
                                addDialog.autoName = appItem.modelData.name;
                            }
                        }
                    }
                }
            }
        }

        SettingsTextField {
            id: cmdField
            Layout.fillWidth: true
            visible: addDialog.mode === "command"
            placeholderText: Translation.tr("Command, for example: kitty -e btop")
            onAccepted: if (saveShortcut.enabled) saveShortcut.clicked()
            wrapMode: TextEdit.NoWrap
        }

        SettingsTextField {
            id: nameField
            Layout.fillWidth: true
            placeholderText: Translation.tr("Name")
            onAccepted: if (saveShortcut.enabled) saveShortcut.clicked()
            wrapMode: TextEdit.NoWrap
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Appearance.spacing.m
            StyledText {
                text: Translation.tr("Shortcut")
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colOnLayer1
            }
            Item { Layout.fillWidth: true }
            Keycaps {
                visible: addDialog.key.length > 0
                keys: KeyUtil.caps(addDialog.key)
            }
            SettingsButton {
                label: addDialog.key ? Translation.tr("Change…") : Translation.tr("Set shortcut…")
                onClicked: captureDialog.start(nameField.text || "new shortcut", addDialog.key ? KeyUtil.norm(addDialog.key) : "", k => addDialog.key = k)
            }
        }

        buttons: [
            SettingsButton {
                visible: addDialog.editIndex >= 0
                label: Translation.tr("Remove")
                destructive: true
                onClicked: {
                    page.setCustom(addDialog.editIndex, null);
                    addDialog.close();
                }
            },
            Item { Layout.fillWidth: true },
            SettingsButton {
                label: Translation.tr("Cancel")
                onClicked: addDialog.close()
            },
            SettingsButton {
                id: saveShortcut
                label: addDialog.editIndex >= 0 ? Translation.tr("Save") : Translation.tr("Add")
                suggested: true
                enabled: addDialog.command.length > 0 && addDialog.key.length > 0 && nameField.text.trim().length > 0
                onClicked: {
                    page.setCustom(addDialog.editIndex, { op: "add", key: addDialog.key, cmd: addDialog.command, name: nameField.text.trim() });
                    addDialog.close();
                }
            }
        ]
    }
}
