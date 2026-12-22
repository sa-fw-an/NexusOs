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
import Quickshell
import QtQuick
import QtQuick.Layouts

// Tiny Kanban: 3 columns, drag cards between them, Enter adds, x deletes. ~/.local/share/nexus/kanban.json
Item {
    id: root
    RowLayout {
        anchors.fill: parent
        spacing: Appearance.spacing.m
        Repeater {
            model: 3
            DashCard {
                id: col
                required property int index
                readonly property var colData: Dashboard.kanban[col.index] // C15: was `data` (shadowed Item.data)
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                // (Trello / GitHub Projects): no "· 0" on an empty column
                title: (col.colData?.items.length ?? 0) > 0 ? `${col.colData?.title ?? ""}  ·  ${col.colData.items.length}` : (col.colData?.title ?? "")
                color: drop.containsDrag ? ColorUtils.mix(Appearance.colors.colCard, Appearance.colors.colPrimary, 0.9) : Appearance.colors.colCard
                pad: 12
                DropArea {
                    id: drop
                    parent: col
                    anchors.fill: parent
                    keys: ["nexus-kanban"]
                    onDropped: ev => { Dashboard.moveCard(ev.source.cardId, col.index); ev.accept(); }
                }
                ColumnLayout {
                    anchors.fill: parent
                    spacing: Appearance.spacing.s
                    StyledListView { // smooth wheel (end-4 StyledListView)
                        id: cardList
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: Appearance.spacing.s
                        // keyed by card id (ScriptModel objectProp), so a move animates only the card that
                        // left / arrived and the rest make room, instead of both columns rebuilding
                        model: ScriptModel { values: col.colData?.items ?? []; objectProp: "id" }
                        add: Transition { ParallelAnimation {
                            Anim { property: "opacity"; from: 0; to: 1; type: Anim.DefaultEffects }
                            Anim { property: "scale"; from: 0.94; to: 1; type: Anim.FastSpatial }
                        } }
                        remove: Transition { Anim { property: "opacity"; to: 0; type: Anim.FastEffects } }
                        displaced: Transition { Anim { property: "y"; type: Anim.DefaultSpatial } }
                        // the add field follows the last card (it was at the bottom of a 480 px column)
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
                                Keys.onEscapePressed: event => { if (text !== "") { text = ""; event.accepted = true; } else event.accepted = false; }
                            }
                        }
                        Column { // friendly empty state, per column
                            anchors.centerIn: parent
                            width: parent.width - 24
                            spacing: Appearance.spacing.s
                            visible: cardList.count === 0
                            MaterialShape {
                                anchors.horizontalCenter: parent.horizontalCenter
                                implicitSize: 40
                                shape: [MaterialShape.Shape.Cookie9Sided, MaterialShape.Shape.Cookie6Sided, MaterialShape.Shape.Cookie12Sided][col.index] ?? MaterialShape.Shape.Circle
                                color: Appearance.m3colors.m3surfaceContainerHighest
                                MaterialSymbol {
                                    anchors.centerIn: parent
                                    text: ["lightbulb", "directions_run", "celebration"][col.index] ?? "inbox"
                                    iconSize: 20
                                    color: Appearance.colors.colOnSurfaceVariant
                                }
                            }
                            StyledText {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.Wrap
                                text: [Translation.tr("Jot down what's next"), Translation.tr("Drag a card here when you start it"), Translation.tr("Finished cards land here")][col.index] ?? ""
                                color: Appearance.colors.colOnSurfaceVariant
                                font.pixelSize: Appearance.font.pixelSize.smallie
                            }
                        }
                        delegate: Item {
                            id: cardItem
                            required property var modelData
                            property bool editing: false
                            function startEdit() {
                                editor.text = cardItem.modelData.text;
                                cardItem.editing = true;
                                editor.forceActiveFocus();
                                editor.selectAll();
                            }
                            function openMenu(x, y) {
                                const p = cardRect.mapToItem(root, x, y);
                                const id = cardItem.modelData.id;
                                const titles = Dashboard.kanban.map(c => c.title);
                                const moves = [];
                                for (let c = 0; c < titles.length; c++)
                                    if (c !== col.index) moves.push({ icon: c < col.index ? "arrow_back" : "arrow_forward", label: Translation.tr("Move to %1").arg(titles[c]), act: () => Dashboard.moveCard(id, c) });
                                ctxMenu.open([{ icon: "edit", label: Translation.tr("Edit"), act: () => cardItem.startEdit() }].concat(moves)
                                    .concat([{ icon: "delete", label: Translation.tr("Delete"), danger: true, act: () => Dashboard.removeCard(id) }]), p.x, p.y);
                            }
                            width: ListView.view.width
                            height: cardRect.height
                            Rectangle {
                                id: cardRect
                                property string cardId: cardItem.modelData.id
                                width: cardItem.width
                                height: Math.max(44, cardText.implicitHeight + 24)
                                radius: Appearance.rounding.verysmall
                                color: Appearance.m3colors.m3surfaceContainerHigh
                                // a card had no hover / press feedback before it was picked up
                                HoverLayer { hovered: (dragArea.containsMouse || delMouse.containsMouse) && !dragArea.drag.active && !cardItem.editing; pressed: dragArea.pressed && !dragArea.drag.active }
                                border.width: 1
                                border.color: dragArea.drag.active ? Appearance.colors.colPrimary : Appearance.colors.colCardBorder
                                Drag.active: dragArea.drag.active
                                Drag.keys: ["nexus-kanban"]
                                Drag.hotSpot.x: width / 2
                                Drag.hotSpot.y: height / 2
                                // (caelestia modules/nexus/common/ListEditor.qml held state + returnAnim):
                                // picked up = lifted (scale 1.03, surfaceContainerHighest, z); a miss glides home
                                states: State {
                                    name: "held"
                                    when: dragArea.drag.active
                                    ParentChange { target: cardRect; parent: root }
                                    PropertyChanges { target: cardRect; z: 100; scale: 1.03; color: Appearance.m3colors.m3surfaceContainerHighest }
                                }
                                transitions: [
                                    Transition { to: "held"; Anim { property: "scale"; type: Anim.FastSpatial } },
                                    Transition {
                                        from: "held"
                                        ParentAnimation { Anim { properties: "x,y"; type: Anim.DefaultSpatial } }
                                        Anim { property: "scale"; type: Anim.FastSpatial }
                                    }
                                ]
                                StyledText {
                                    id: cardText
                                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: Appearance.spacing.m; rightMargin: 34 }
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 4
                                    elide: Text.ElideRight
                                    text: cardItem.modelData.text
                                    color: col.index === 2 ? Appearance.colors.colOnSurfaceVariant : Appearance.colors.colOnSurface
                                    font.strikeout: col.index === 2
                                    font.pixelSize: Appearance.font.pixelSize.smallie
                                }
                                MouseArea {
                                    id: dragArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                    drag.target: cardItem.editing || (pressedButtons & Qt.RightButton) ? null : cardRect
                                    onReleased: {
                                        if (cardRect.Drag.target) cardRect.Drag.drop();
                                        cardRect.x = 0; cardRect.y = 0;
                                    }
                                    // right-click menu, double-click edits (macOS Reminders / GNOME Files)
                                    onClicked: ev => { if (ev.button === Qt.RightButton) cardItem.openMenu(ev.x, ev.y); }
                                    onDoubleClicked: ev => { if (ev.button === Qt.LeftButton) cardItem.startEdit(); }
                                }
                                // keyboard: Tab reaches a card; Ctrl+←/→ moves it, Enter / F2 edits, Delete removes,
                                // the menu key opens the menu
                                activeFocusOnTab: true
                                Keys.onPressed: event => {
                                    if (cardItem.editing) return;
                                    const ctrl = event.modifiers & Qt.ControlModifier;
                                    if (ctrl && event.key === Qt.Key_Left) Dashboard.moveCardBy(cardItem.modelData.id, -1);
                                    else if (ctrl && event.key === Qt.Key_Right) Dashboard.moveCardBy(cardItem.modelData.id, 1);
                                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_F2) cardItem.startEdit();
                                    else if (event.key === Qt.Key_Delete) Dashboard.removeCard(cardItem.modelData.id);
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
                                        selectionColor: Appearance.colors.colPrimaryContainer
                                        font.family: Appearance.font.family.main
                                        font.pixelSize: Appearance.font.pixelSize.smallie
                                        onAccepted: { Dashboard.editCard(cardItem.modelData.id, text); cardItem.editing = false; }
                                        Keys.onEscapePressed: event => { cardItem.editing = false; event.accepted = true; }
                                        onActiveFocusChanged: if (!activeFocus && cardItem.editing) { Dashboard.editCard(cardItem.modelData.id, text); cardItem.editing = false; }
                                    }
                                }
                                Rectangle {
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.margins: Appearance.spacing.s
                                    width: 22; height: 22; radius: height / 2
                                    visible: dragArea.containsMouse || delMouse.containsMouse
                                    color: delMouse.containsMouse ? Appearance.colors.colErrorContainer : "transparent"
                                    MaterialSymbol { anchors.centerIn: parent; text: "close"; iconSize: 14; color: Appearance.colors.colOnSurfaceVariant }
                                    MouseArea { id: delMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Dashboard.removeCard(cardItem.modelData.id) }
                                    PopupToolTip { extraVisibleCondition: delMouse.containsMouse; text: Translation.tr("Delete") }
                                }
                            }
                        }
                    }
                }
            }
        }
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
        z: 50
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Appearance.spacing.l
        width: undoRow.implicitWidth + 2 * Appearance.spacing.m
        height: 40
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
                implicitWidth: undoText.implicitWidth + 16
                implicitHeight: 28
                radius: Appearance.rounding.verysmall
                color: "transparent"
                HoverLayer { hovered: undoMouse.containsMouse; pressed: undoMouse.pressed; tint: Appearance.m3colors.m3inverseOnSurface }
                StyledText { id: undoText; anchors.centerIn: parent; text: Translation.tr("Undo"); color: Appearance.m3colors.m3inversePrimary; font.pixelSize: Appearance.font.pixelSize.smallie; font.weight: Font.Medium }
                MouseArea { id: undoMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { undoBar.shown = false; Dashboard.undoRemove(); } }
            }
        }
    }
    // Ctrl+Z anywhere on the board
    Shortcut { sequences: [StandardKey.Undo]; enabled: undoBar.shown; onActivated: { undoBar.shown = false; Dashboard.undoRemove(); } }
}
