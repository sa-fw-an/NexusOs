pragma ComponentBehavior: Bound
import qs.services
import qs.services.dashboard
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.surface
import qs.modules.common.functions
import qs.modules.common.motion
import qs.modules.common.widgets.states
import qs.modules.ii.bar.dashboard.menu
import qs.modules.ii.bar.dashboard.board
import qs.modules.ii.bar.dashboard.rows
import qs.modules.ii.background.widgets.place
import Quickshell
import QtQuick
import QtQuick.Layouts

// Board: notes and reminders under a tiny Kanban: 3 columns, drag cards between them, Enter adds, x deletes. ~/.local/share/nexus/kanban.json
Item {
    id: root
    // the board is as high as its fullest column needs (between a third and 60 % of the page); the rest is for the notes
    readonly property int fullest: Math.max(...Dashboard.kanban.map(c => c.items.length))
    property real wanted: 120 + root.fullest * 54 // only a card coming or going animates, not the tab getting its size
    Behavior on wanted { enabled: root.visible; Anim { type: Anim.DefaultSpatial } }
    readonly property real boardH: Math.round(Math.max(root.height * 0.33, Math.min(root.height * 0.6, root.wanted)))
    // a card in the hand: the column under the pointer and the place in it
    property int overCol: -1
    property int overAt: -1
    property string heldId: ""
    property var landed: null // { id, x, y }: dropped in another column, glides from there into its place
    Timer { interval: 1000; running: root.landed !== null; onTriggered: root.landed = null } // the card never came
    function columnAt(x, y) {
        for (let i = 0; i < columns.count; i++) {
            const c = columns.itemAt(i), p = c.mapFromItem(root, x, y);
            if (p.x >= 0 && p.x < c.width && p.y >= -40 && p.y < c.height + 40) return c; // a little above or below still means it
        }
        return null;
    }
    function placeCard(id, toCol, at) {
        Dashboard.loadData();
        const k = JSON.parse(JSON.stringify(Dashboard.kanban));
        const from = k.findIndex(c => c.items.some(x => x.id === id));
        if (from < 0) return;
        const i = k[from].items.findIndex(x => x.id === id), card = k[from].items.splice(i, 1)[0];
        k[toCol].items.splice(Math.max(0, Math.min(k[toCol].items.length, at)), 0, card);
        if (from === toCol && k[toCol].items.findIndex(x => x.id === id) === i) return;
        Dashboard.kanban = k;
        Dashboard.saveKanban();
    }
    RowLayout {
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: below.top; bottomMargin: Appearance.spacing.m }
        spacing: Appearance.spacing.m
        Repeater {
            id: columns
            model: 3
            DashCard {
                id: col
                required property int index
                readonly property var colData: Dashboard.kanban[col.index] // not `data`: that would shadow Item.data
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                // Trello / GitHub Projects: no "· 0" on an empty column
                title: (col.colData?.items.length ?? 0) > 0 ? `${col.colData?.title ?? ""}  ·  ${col.colData.items.length}` : (col.colData?.title ?? "")
                color: root.overCol === col.index ? ColorUtils.mix(Appearance.colors.colCard, Appearance.colors.colPrimary, 0.9) : Appearance.colors.colCard
                pad: 12
                function takeKeys(id) { // for a card that the keys moved here
                    const i = (col.colData?.items ?? []).findIndex(x => x.id === id);
                    if (i < 0) return;
                    cardList.positionViewAtIndex(i, ListView.Contain);
                    cardList.itemAtIndex(i)?.takeKeys();
                }
                // the place for the card at y (in root's coordinates): before the first card whose middle is below it
                function placeAt(id, y) {
                    const p = cardList.contentItem.mapFromItem(root, 0, y), items = (col.colData?.items ?? []).filter(x => x.id !== id);
                    let n = 0; // the last card above it counts: a card scrolled far out of view has no item
                    items.forEach((it, k) => {
                        const d = cardList.itemAtIndex(col.colData.items.findIndex(x => x.id === it.id));
                        if (d && p.y > d.y + d.height / 2) n = k + 1;
                    });
                    return n;
                }
                function lineY() { // where the line for that place goes, in the list's coordinates
                    const items = (col.colData?.items ?? []).filter(x => x.id !== root.heldId), i = root.overAt;
                    const of = id => cardList.itemAtIndex(col.colData.items.findIndex(x => x.id === id));
                    const next = i < items.length ? of(items[i].id) : null, last = items.length ? of(items[items.length - 1].id) : null;
                    return (next ? next.y : last ? last.y + last.height + Appearance.spacing.s : 0) - Appearance.spacing.s / 2 - cardList.contentY;
                }
                ColumnLayout {
                    anchors.fill: parent
                    spacing: Appearance.spacing.s
                    StyledListView { // smooth wheel (end-4 StyledListView)
                        id: cardList
                        currentIndex: -1 // no current card: when it goes, a ListView gives its keyboard focus to the next one, and an open editor would close
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: Appearance.spacing.s
                        // keyed by card id, as text: with new objects and objectProp, ScriptModel gives the rows after a deleted one each other's card. So a move animates only the card that
                        // left / arrived and the rest make room, instead of both columns rebuilding
                        model: ScriptModel { values: (col.colData?.items ?? []).map(x => x.id) }
                        Rectangle { // the card goes here
                            parent: cardList
                            visible: root.overCol === col.index && root.overAt >= 0
                            y: visible ? Math.max(0, Math.round(col.lineY()) - 1) : 0
                            z: 5
                            width: parent.width; height: 2
                            color: Appearance.colors.colPrimary
                        }
                        add: Transition { enabled: root.landed === null; ParallelAnimation {
                            Anim { property: "opacity"; from: 0; to: 1; type: Anim.DefaultEffects }
                            Anim { property: "scale"; from: 0.94; to: 1; type: Anim.FastSpatial }
                        } }
                        remove: Transition { Anim { property: "opacity"; to: 0; type: Anim.FastEffects } }
                        displaced: Transition { Anim { property: "y"; type: Anim.DefaultSpatial } }
                        // the add field follows the last card
                        footer: Item {
                            width: ListView.view.width
                            height: input.implicitHeight + Appearance.spacing.s
                            SearchField { // add a card (every column): the shared field, "add" icon
                                id: input
                                y: Appearance.spacing.s
                                width: parent.width
                                icon: "add"
                                placeholderText: Translation.tr("Add a card")
                                onAccepted: { Dashboard.addCard(col.index, text); text = ""; }
                                Component.onCompleted: text = Dashboard.drafts["card" + col.index] ?? ""
                                onTextChanged: Dashboard.drafts["card" + col.index] = text
                                Keys.onEscapePressed: event => { if (text !== "") { text = ""; event.accepted = true; } else event.accepted = false; }
                            }
                        }
                        EmptyHint { // what goes here, right under the field
                            x: Appearance.spacing.xs
                            y: Appearance.sizes.fieldHeight + 2 * Appearance.spacing.s + Appearance.spacing.xs
                            width: parent.width - 2 * x
                            visible: cardList.count === 0
                            text: [Translation.tr("Write what's next and press Enter."), Translation.tr("Drag a card here when you start it."), Translation.tr("Finished cards go here.")][col.index] ?? ""
                        }
                        delegate: Item {
                            id: cardItem
                            required property string modelData
                            required property int index
                            function takeKeys() { cardRect.forceActiveFocus(Qt.TabFocusReason); }
                            function moveBy(step) {
                                if (col.index + step < 0 || col.index + step >= columns.count) return;
                                const id = cardItem.card.id, to = columns.itemAt(col.index + step);
                                Dashboard.moveCardBy(id, step);
                                Qt.callLater(to.takeKeys, id);
                            }
                            function removeByKey() { // the keys go to the card that takes its place
                                const next = cardList.itemAtIndex(cardItem.index + 1) ?? cardList.itemAtIndex(cardItem.index - 1);
                                Dashboard.removeCard(cardItem.card.id);
                                next?.takeKeys();
                            }
                            readonly property var found: (col.colData?.items ?? []).find(x => x.id === cardItem.modelData) ?? null
                            property var card: cardItem.found ?? ({ id: cardItem.modelData, text: "" })
                            onFoundChanged: if (cardItem.found) cardItem.card = cardItem.found // a card on its way out keeps its words
                            property bool editing: false
                            // words being typed are never lost: another tab, or the page is put away while the editor is open
                            function keep() {
                                if (!cardItem.editing) return;
                                cardItem.editing = false;
                                if (editor.text !== cardItem.card.text) Dashboard.editCard(cardItem.card.id, editor.text);
                            }
                            onVisibleChanged: if (!cardItem.visible) cardItem.keep()
                            Component.onDestruction: cardItem.keep()
                            function startEdit() {
                                editor.text = cardItem.card.text;
                                cardItem.editing = true;
                                editor.forceActiveFocus();
                                editor.selectAll();
                            }
                            function openMenu(x, y) {
                                const p = cardRect.mapToItem(root, x, y);
                                const id = cardItem.card.id;
                                const titles = Dashboard.kanban.map(c => c.title);
                                const moves = [];
                                for (let c = 0; c < titles.length; c++)
                                    if (c !== col.index) moves.push({ icon: (c < col.index) !== Translation.rightToLeft ? "arrow_back" : "arrow_forward", label: Translation.tr("Move to %1").arg(titles[c]), act: () => Dashboard.moveCard(id, c) });
                                ctxMenu.open([{ icon: "edit", label: Translation.tr("Edit"), act: () => cardItem.startEdit() }].concat(moves)
                                    .concat([{ icon: "delete", label: Translation.tr("Delete"), danger: true, act: () => Dashboard.removeCard(id) }]), p.x, p.y);
                            }
                            width: ListView.view.width
                            height: cardRect.height
                            Rectangle {
                                id: cardRect
                                property string cardId: cardItem.card.id
                                width: cardItem.width
                                height: Math.max(44, (cardItem.editing ? editor.contentHeight : cardText.implicitHeight) + 24)
                                radius: Appearance.rounding.verysmall
                                color: hand.active ? Appearance.m3colors.m3surfaceContainerHighest : Appearance.m3colors.m3surfaceContainerHigh
                                HoverLayer { hovered: (dragArea.containsMouse || delMouse.containsMouse) && !hand.active && !cardItem.editing; pressed: dragArea.pressed && !hand.active }
                                border.width: 1
                                border.color: hand.active ? Appearance.colors.colPrimary : Appearance.colors.colCardBorder
                                function letGo() { root.overCol = -1; root.overAt = -1; root.heldId = ""; }
                                Component.onDestruction: if (hand.active) letGo() // deleted elsewhere while it was held
                                Component.onCompleted: if (root.landed?.id === cardItem.card.id) homeFrom(root.landed.x, root.landed.y)
                                // from where it was let go into its place, above the columns (a column cuts off what is beside it)
                                property bool homing: false
                                property real fromX: 0
                                property real fromY: 0
                                property real way: 0
                                onWayChanged: if (homing) {
                                    const h = cardItem.mapToItem(root, 0, 0); // asked every time: the place may still move
                                    x = fromX + (h.x - fromX) * way; y = fromY + (h.y - fromY) * way;
                                }
                                function homeFrom(px, py) {
                                    fromX = px; fromY = py; way = 0; homing = true;
                                    x = px; y = py;
                                    glideIn.restart();
                                }
                                Anim {
                                    id: glideIn
                                    target: cardRect; property: "way"; from: 0; to: 1; type: Anim.DefaultSpatial
                                    onFinished: { cardRect.homing = false; if (root.landed?.id === cardItem.card.id) root.landed = null; }
                                }
                                Grab {
                                    id: hand
                                    area: dragArea
                                    item: cardRect
                                    space: root
                                    armed: !cardItem.editing
                                    onStarted: { glideIn.stop(); cardRect.homing = false; root.heldId = cardItem.card.id; cardRect.forceActiveFocus(); }
                                    onMoved: {
                                        cardRect.x = itemX; cardRect.y = itemY;
                                        const c = root.columnAt(px, py);
                                        root.overCol = c ? c.index : -1;
                                        root.overAt = c ? c.placeAt(cardItem.card.id, py) : -1;
                                    }
                                    onDropped: {
                                        const c = root.overCol, at = root.overAt, id = cardItem.card.id;
                                        cardRect.letGo();
                                        if (c < 0) { cardRect.homeFrom(itemX, itemY); return; } // beside the board
                                        if (c === col.index) cardRect.homeFrom(itemX, itemY); // to its old or new place in this column
                                        else root.landed = { id: id, x: itemX, y: itemY };
                                        Qt.callLater(root.placeCard, id, c, at); // the card's own delegate may go with it
                                    }
                                    onCancelled: { cardRect.letGo(); cardRect.homeFrom(itemX, itemY); }
                                }
                                // picked up = lifted (caelestia modules/nexus/common/ListEditor.qml held state)
                                states: State {
                                    name: "held"
                                    when: hand.active || cardRect.homing
                                    ParentChange { target: cardRect; parent: root }
                                    PropertyChanges { target: cardRect; z: 100 }
                                }
                                scale: hand.active ? 1.03 : 1
                                Behavior on scale { Anim { type: Anim.FastSpatial } }
                                StyledText {
                                    id: cardText
                                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: Appearance.spacing.m; rightMargin: 34 }
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 4
                                    elide: Text.ElideRight
                                    text: cardItem.card.text
                                    color: col.index === 2 ? Appearance.colors.colOnSurfaceVariant : Appearance.colors.colOnSurface
                                    font.strikeout: col.index === 2
                                    font.pixelSize: Appearance.font.pixelSize.smallie
                                }
                                MouseArea {
                                    id: dragArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: hand.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                    preventStealing: true // the list must not take the card for a scroll
                                    // right-click menu, double-click edits (macOS Reminders / GNOME Files)
                                    onClicked: ev => { if (ev.button === Qt.RightButton && !hand.swallow) cardItem.openMenu(ev.x, ev.y); }
                                    onDoubleClicked: ev => { if (ev.button === Qt.LeftButton) cardItem.startEdit(); }
                                }
                                // keyboard: Tab reaches a card; Ctrl+←/→ moves it, Enter / F2 edits, Delete removes,
                                // the menu key opens the menu
                                activeFocusOnTab: true
                                Accessible.role: Accessible.ListItem
                                Accessible.name: cardItem.card.text
                                Accessible.focusable: true
                                Accessible.onPressAction: cardItem.startEdit()
                                onActiveFocusChanged: if (activeFocus && !hand.active && !cardRect.homing) cardList.positionViewAtIndex(cardItem.index, ListView.Contain)
                                Keys.onPressed: event => {
                                    if (cardItem.editing) return;
                                    const ctrl = event.modifiers & Qt.ControlModifier;
                                    if (ctrl && event.key === Qt.Key_Left) cardItem.moveBy(Translation.rightToLeft ? 1 : -1);
                                    else if (ctrl && event.key === Qt.Key_Right) cardItem.moveBy(Translation.rightToLeft ? -1 : 1);
                                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_F2) cardItem.startEdit();
                                    else if (event.key === Qt.Key_Delete) cardItem.removeByKey();
                                    else if (event.key === Qt.Key_Menu) cardItem.openMenu(cardRect.width / 2, cardRect.height / 2);
                                    else return;
                                    event.accepted = true;
                                }
                                FocusRing { show: cardRect.activeFocus; z: 20 }
                                Rectangle { // inline editor
                                    anchors.fill: parent
                                    visible: cardItem.editing
                                    radius: parent.radius
                                    color: Appearance.m3colors.m3surfaceContainerHighest
                                    border.width: 2
                                    border.color: Appearance.colors.colPrimary
                                    TextInput {
                                        id: editor
                                        anchors.fill: parent
                                        anchors.margins: Appearance.spacing.m
                                        verticalAlignment: TextInput.AlignVCenter
                                        wrapMode: TextInput.Wrap
                                        clip: true
                                        color: Appearance.colors.colOnSurface
                                        selectionColor: Appearance.colors.colSelected
                                        selectedTextColor: Appearance.colors.colOnSelected
                                        font.family: Appearance.font.family.main
                                        font.pixelSize: Appearance.font.pixelSize.smallie
                                        // handled here, so Enter does not also open the card again
                                        function finish() { cardItem.keep(); cardItem.takeKeys(); }
                                        Keys.onReturnPressed: editor.finish()
                                        Keys.onEnterPressed: editor.finish()
                                        Keys.onEscapePressed: event => { cardItem.editing = false; cardItem.takeKeys(); event.accepted = true; }
                                        onActiveFocusChanged: if (!activeFocus) cardItem.keep()
                                    }
                                }
                                Rectangle {
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.margins: Appearance.spacing.s
                                    width: 22; height: 22; radius: height / 2
                                    visible: dragArea.containsMouse || delMouse.containsMouse
                                    Accessible.role: Accessible.Button
                                    Accessible.name: Translation.tr("Delete")
                                    Accessible.onPressAction: Dashboard.removeCard(cardItem.card.id)
                                    color: delMouse.containsMouse ? Appearance.colors.colErrorContainer : "transparent"
                                    MaterialSymbol { anchors.centerIn: parent; text: "close"; iconSize: 14; color: Appearance.colors.colOnSurfaceVariant }
                                    MouseArea { id: delMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Dashboard.removeCard(cardItem.card.id) }
                                    PopupToolTip { extraVisibleCondition: delMouse.containsMouse; text: Translation.tr("Delete") }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    RowLayout { // under the board: a page to write on and the reminders
        id: below
        z: -1 // a card that is carried lies over it; written after the board, so that Tab comes here last
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: root.height - Appearance.spacing.m - root.boardH
        spacing: Appearance.spacing.m
        NotesCard { Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredWidth: 3 }
        RemindersCard { Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredWidth: 2 }
    }
    DashContextMenu { id: ctxMenu } 

    // a deleted card can be brought back for a few seconds (GNOME toast / macOS Reminders undo);
    // the x, Delete and the menu all deleted with no way back
    Rectangle {
        id: undoBar
        readonly property var rem: Dashboard.lastRemoved
        property bool shown: false
        onRemChanged: { undoBar.shown = undoBar.rem !== null; if (undoBar.shown) undoTimer.restart(); }
        Timer { id: undoTimer; interval: 6000; onTriggered: { undoBar.shown = false; Dashboard.lastRemoved = null; } }
        Component.onDestruction: Dashboard.lastRemoved = null
        Connections { target: Dashboard; function onTabChanged() { Dashboard.lastRemoved = null; } }
        z: 50
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Appearance.spacing.l
        width: undoRow.implicitWidth + 2 * Appearance.spacing.m
        height: Appearance.room(40)
        radius: Appearance.rounding.verysmall
        color: Appearance.m3colors.m3inverseSurface
        opacity: undoBar.shown ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { Anim { type: Anim.FastEffects } }
        RowLayout {
            id: undoRow
            anchors.centerIn: parent
            spacing: Appearance.spacing.m
            StyledText {
                Layout.maximumWidth: 320
                elide: Text.ElideRight
                text: Translation.tr("Deleted “%1”").arg(undoBar.rem?.card?.text ?? "")
                color: Appearance.m3colors.m3inverseOnSurface
                font.pixelSize: Appearance.font.pixelSize.smallie
            }
            Rectangle {
                id: undoButton
                function press() { undoBar.shown = false; Dashboard.undoRemove(); }
                activeFocusOnTab: undoBar.shown
                Accessible.role: Accessible.Button
                Accessible.name: undoText.text
                Accessible.onPressAction: undoButton.press()
                Keys.onReturnPressed: undoButton.press()
                Keys.onEnterPressed: undoButton.press()
                Keys.onSpacePressed: undoButton.press()
                FocusRing { show: undoButton.activeFocus }
                implicitWidth: undoText.implicitWidth + 16
                implicitHeight: Appearance.room(28)
                radius: Appearance.rounding.verysmall
                color: "transparent"
                HoverLayer { hovered: undoMouse.containsMouse; pressed: undoMouse.pressed; tint: Appearance.m3colors.m3inverseOnSurface }
                StyledText { id: undoText; anchors.centerIn: parent; text: Translation.tr("Undo"); color: Appearance.m3colors.m3inversePrimary; font.pixelSize: Appearance.font.pixelSize.smallie; font.weight: Font.Medium }
                MouseArea { id: undoMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: undoButton.press() }
            }
        }
    }
    // Ctrl+Z anywhere on the board
    Shortcut { sequences: [StandardKey.Undo]; enabled: undoBar.shown; onActivated: { undoBar.shown = false; Dashboard.undoRemove(); } }
}
