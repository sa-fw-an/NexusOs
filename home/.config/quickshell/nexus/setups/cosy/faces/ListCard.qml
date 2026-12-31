// From end4-pC (https://github.com/pctrade/end4-pC, GPL-3.0), modules/ii/background/widgets/todo/TodoWidget.qml and notes/NotesWidget.qml
import QtQuick
import QtQuick.Controls
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import "../../shapes/faces"

// A title, a plus, and coloured rows. The plus and a click on a row's text turn the card over to write.
Item {
    id: root
    property string title: ""
    property string hint: ""
    property string emptyText: ""
    property string emptyIcon: "check"
    property var rows: [] // [{ text, done }]
    onRowsChanged: list.fit()
    property bool ticks: false
    property int firstColor: 0
    property bool preview: false
    signal added(text: string)
    signal edited(index: int, text: string)
    signal ticked(index: int)
    signal removed(index: int)
    readonly property color ink: Appearance.colors.colOnPrimaryContainer
    property int editing: -1
    property var draft: null // { index, from, text }: typed and not saved yet
    function write(index: int): void { if (root.preview) return; root.editing = index; sheet.show(); }

    component Round: RippleButton {
        property string glyph: ""
        property color ink: root.ink
        implicitWidth: 28
        implicitHeight: 28
        buttonRadius: 14
        colBackgroundHover: Qt.alpha(ink, 0.15)
        contentItem: MaterialSymbol { horizontalAlignment: Text.AlignHCenter; text: parent.glyph; iconSize: 18; color: parent.ink }
    }
    component Fab: FloatingActionButton {
        baseSize: 38
        colBackground: Appearance.colors.colTertiaryContainer
        colBackgroundHover: Appearance.colors.colTertiaryContainerHover
        colRipple: Appearance.colors.colTertiaryContainerActive
        colOnBackground: Appearance.colors.colOnTertiaryContainer
    }

    Card {
        id: card
        anchors.fill: parent
        transform: Scale { origin.x: card.width / 2; xScale: sheet.cardScale }

        StyledText { x: 20; y: 12; width: parent.width - 82; height: 38; verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight; text: root.title; font.pixelSize: Appearance.cardPx(22); font.weight: Font.Medium; color: root.ink }
        Fab { anchors { right: parent.right; top: parent.top; margins: 12 } iconText: "add"; Accessible.name: root.hint; onClicked: root.write(-1) }

        Column {
            visible: root.rows.length === 0
            anchors { centerIn: parent; verticalCenterOffset: 20 }
            width: parent.width - 32
            spacing: 8
            MaterialShapeWrappedMaterialSymbol { anchors.horizontalCenter: parent.horizontalCenter; shape: MaterialShape.Shape.Cookie9Sided; color: Qt.alpha(root.ink, 0.12); colSymbol: root.ink; text: root.emptyIcon; iconSize: 26; padding: 14 }
            StyledText { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; text: root.emptyText; color: root.ink; opacity: 0.9 }
        }

        ListView {
            id: list
            anchors { fill: parent; margins: 12; topMargin: 60 }
            clip: true
            spacing: 6
            interactive: false // a drag moves the card
            property real goal: 0 // where the wheel is going: notches add up while the list still glides
            NumberAnimation { id: glide; target: list; property: "contentY"; to: list.goal; duration: Appearance.animation.motion.scaled(160); easing.type: Easing.OutCubic }
            Component.onCompleted: fit()
            function fit(): void { // another number of rows starts the list at the top: back to where it was
                if (list.count === root.rows.length) return;
                const was = list.contentY;
                glide.stop();
                list.model = root.rows.length;
                list.forceLayout();
                list.contentY = Math.max(0, Math.min(was, list.contentHeight - list.height));
            }
            WheelHandler {
                enabled: list.contentHeight > list.height
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: e => {
                    list.goal = Math.max(0, Math.min(list.contentHeight - list.height, (glide.running ? list.goal : list.contentY) - (e.pixelDelta.y || e.angleDelta.y / 2)));
                    glide.restart();
                }
            }
            delegate: Rectangle {
                id: row
                required property int index
                readonly property var entry: root.rows[index] ?? ({ text: "", done: false })
                readonly property int tone: (index + root.firstColor) % 3
                readonly property color rowInk: tone === 0 ? Appearance.colors.colOnTertiary : tone === 1 ? Appearance.colors.colOnSecondary : Appearance.colors.colOnPrimary
                width: list.width
                height: 54
                radius: Appearance.rounding.normal
                color: tone === 0 ? Appearance.colors.colTertiary : tone === 1 ? Appearance.colors.colSecondary : Appearance.colors.colPrimary
                opacity: entry.done ? 0.6 : 1
                HoverHandler { id: over }
                Rectangle {
                    id: tick
                    visible: root.ticks
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: 26
                    height: 26
                    radius: 13
                    color: row.entry.done ? Qt.alpha(row.rowInk, 0.2) : "transparent"
                    border { width: 2; color: row.rowInk }
                    MaterialSymbol { anchors.centerIn: parent; visible: row.entry.done === true; text: "check"; iconSize: 16; color: row.rowInk }
                    MouseArea {
                        anchors { fill: parent; margins: -6 }
                        cursorShape: Qt.PointingHandCursor
                        Accessible.role: Accessible.CheckBox
                        Accessible.name: row.entry.text
                        onClicked: root.ticked(row.index)
                    }
                }
                StyledText {
                    id: words
                    anchors { left: tick.visible ? tick.right : parent.left; right: parent.right; leftMargin: tick.visible ? 10 : 16; rightMargin: over.hovered ? 44 : 14; verticalCenter: parent.verticalCenter }
                    text: row.entry.text
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.cardPx(15)
                    font.weight: Font.Medium
                    font.strikeout: row.entry.done === true
                    color: row.rowInk
                    MouseArea { width: Math.min(words.implicitWidth, words.width); height: parent.height; enabled: !root.ticks; cursorShape: Qt.PointingHandCursor; onClicked: root.write(row.index) }
                }
                Round { visible: over.hovered; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } glyph: "delete"; ink: row.rowInk; Accessible.name: Translation.tr("Delete"); onClicked: root.removed(row.index) }
            }
        }
    }

    Sheet {
        id: sheet
        card: root
        content: Component {
            Item {
                id: page
                property string from: "" // as it was when the card was turned over
                function keep(): void { root.draft = area.text.trim() !== "" && area.text !== page.from ? { index: root.editing, from: page.from, text: area.text } : null; }
                function save(): void {
                    const t = area.text.replace(/\s*\n\s*/g, " ").trim();
                    // the rows may have moved meanwhile, and the row itself may be gone
                    const at = root.editing < 0 || root.rows[root.editing]?.text === page.from ? root.editing : root.rows.findIndex(r => r.text === page.from);
                    if (t !== "") { if (at < 0) root.added(t); else root.edited(at, t); }
                    root.draft = null;
                    sheet.close();
                }
                Round { y: 5; glyph: "arrow_back"; Accessible.name: Translation.tr("Back"); onClicked: sheet.close() }
                Fab { anchors.right: parent.right; iconText: "save"; Accessible.name: Translation.tr("Save"); onClicked: page.save() }
                Rectangle {
                    anchors { fill: parent; topMargin: 48 }
                    radius: Appearance.rounding.normal
                    color: Appearance.colors.colSurfaceContainerLow
                    ScrollView {
                        anchors { fill: parent; margins: 6 }
                        StyledTextArea {
                            id: area
                            focus: true
                            textFormat: TextEdit.PlainText
                            wrapMode: TextEdit.Wrap
                            placeholderText: root.hint
                            background: null
                            Keys.onReturnPressed: page.save()
                            Keys.onEnterPressed: page.save()
                            Component.onCompleted: {
                                if (root.editing >= 0) page.from = root.rows[root.editing]?.text ?? "";
                                const d = root.draft;
                                text = d?.index === root.editing && d.from === page.from ? d.text : page.from;
                                cursorPosition = length;
                                forceActiveFocus();
                            }
                            onTextChanged: if (activeFocus) page.keep()
                        }
                    }
                }
            }
        }
    }
}
