import qs.services
import qs.services.dashboard.notes
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.surface
import qs.modules.ii.bar.dashboard
import QtQuick
import Quickshell

// Dashboard > Board: a page to write on, saved while typing (macOS Notes' quick note, DankMaterialShell Notepad).
DashCard {
    id: root
    title: Translation.tr("Notes")
    Component.onCompleted: { Notes.load(); area.text = Notes.text; }
    Connections {
        target: Notes
        function onTextChanged() { if (area.text !== Notes.text) area.text = Notes.text; }
    }
    HeaderIconButton {
        parent: root
        anchors { right: parent.right; top: parent.top; margins: Appearance.spacing.xs }
        implicitWidth: 32; implicitHeight: 32; iconSize: 18
        visible: area.length > 0
        icon: "content_copy"
        iconColor: Appearance.colors.colOnSurfaceVariant
        tooltip: Translation.tr("Copy all")
        onClicked: Quickshell.clipboardText = area.text
    }
    StyledFlickable {
        id: flick
        anchors.fill: parent
        clip: true
        contentHeight: Math.max(area.implicitHeight, height)
        function follow(r) { // keep the cursor in view while typing
            if (r.y < contentY) contentY = r.y;
            else if (r.y + r.height > contentY + height) contentY = r.y + r.height - height;
        }
        StyledTextArea {
            id: area
            tabLeaves: true
            width: flick.width
            height: flick.contentHeight
            padding: 0
            leftPadding: 0
            rightPadding: 0
            wrapMode: TextEdit.Wrap
            textFormat: TextEdit.PlainText
            selectByMouse: true
            readOnly: !Notes.ready // unreadable file: nothing typed could be kept
            background: null
            placeholderText: Translation.tr("Write anything. It is saved as you type.")
            Accessible.name: root.title
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: Appearance.colors.colOnSurface
            onTextChanged: Notes.edit(area.text)
            onCursorRectangleChanged: if (area.activeFocus) flick.follow(area.cursorRectangle)
        }
    }
}
