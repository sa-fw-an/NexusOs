import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.states
import qs.modules.common.widgets.surface
import QtQuick
import Quickshell.Widgets

// One line of a Dashboard list: icon, title over a second line, time at the right and one action button that is always
// there (not only on hover, so it can be found). Click, Enter or Space opens it.
Rectangle {
    id: root
    property string title: ""
    property string detail: ""
    property int titleElide: Text.ElideMiddle // file names keep their ending
    property string trailing: ""
    property bool alarm: false   // the text at the right is bad news
    property string icon: ""     // symbol
    property url image: ""       // app icon or picture, instead of the symbol
    property bool picture: false // image is a photo: fill the box
    property string actionIcon: ""
    property string actionTip: ""
    property bool actionOn: false
    property bool opens: true // false: a line to read, only its button does something
    signal opened()
    signal acted()

    implicitHeight: Appearance.room(48)
    radius: Appearance.rounding.verysmall
    color: "transparent"
    activeFocusOnTab: root.opens
    Accessible.role: root.opens ? Accessible.Button : Accessible.ListItem
    Accessible.name: [root.title, root.detail, root.trailing].filter(x => x !== "").join(", ")
    Accessible.onPressAction: if (root.opens) root.opened()
    Keys.onPressed: event => {
        if (event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter && event.key !== Qt.Key_Space) return;
        if (!root.opens) return;
        root.opened();
        event.accepted = true;
    }
    HoverLayer { hovered: root.opens && mouse.containsMouse; pressed: root.opens && mouse.pressed }
    FocusRing { show: root.activeFocus }
    onActiveFocusChanged: { // Tab goes on to rows that are out of view: the list follows
        const list = root.ListView.view;
        if (root.activeFocus && list) list.currentIndex = list.indexAt(root.x + 1, root.y + 1);
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.opens ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (root.opens) root.opened()
    }
    Item {
        id: pic
        anchors { left: parent.left; leftMargin: Appearance.spacing.s; verticalCenter: parent.verticalCenter } // not x: the title hangs on it and right-to-left turns only anchors round
        width: 32; height: 32
        Image { // app icon
            id: appImg
            anchors.fill: parent
            anchors.margins: 2
            visible: !root.picture
            source: root.picture ? "" : root.image
            asynchronous: true
            sourceSize: Qt.size(64, 64)
            fillMode: Image.PreserveAspectFit
        }
        ClippingRectangle { // photo
            anchors.fill: parent
            visible: img.status === Image.Ready
            radius: Appearance.rounding.verysmall
            color: "transparent"
            Image {
                id: img
                anchors.fill: parent
                source: root.picture ? root.image : ""
                asynchronous: true
                sourceSize: Qt.size(64, 64)
                fillMode: Image.PreserveAspectCrop
            }
        }
        MaterialSymbol {
            anchors.centerIn: parent
            visible: img.status !== Image.Ready && appImg.status !== Image.Ready
            text: root.icon
            iconSize: 22
            color: Appearance.colors.colOnSurfaceVariant
        }
    }
    Column {
        anchors { left: pic.right; leftMargin: Appearance.spacing.m; right: time.left; rightMargin: Appearance.spacing.s; verticalCenter: parent.verticalCenter }
        StyledText {
            id: titleText
            width: parent.width
            elide: root.titleElide
            textFormat: Text.PlainText
            text: root.title
            color: Appearance.colors.colOnSurface
            font.pixelSize: Appearance.font.pixelSize.smallie
        }
        StyledText {
            id: detailText
            width: parent.width
            visible: text !== ""
            elide: Text.ElideMiddle
            textFormat: Text.PlainText
            text: root.detail
            color: Appearance.colors.colSubtext
            font.pixelSize: Appearance.font.pixelSize.smaller
        }
    }
    StyledText {
        id: time
        anchors { right: action.left; rightMargin: root.trailing !== "" ? Appearance.spacing.s : 0; verticalCenter: parent.verticalCenter }
        text: root.trailing
        color: root.alarm ? Appearance.colors.colError : Appearance.colors.colSubtext
        font.pixelSize: Appearance.font.pixelSize.smaller
    }
    HeaderIconButton {
        id: action
        anchors { right: parent.right; rightMargin: Appearance.spacing.xs; verticalCenter: parent.verticalCenter }
        visible: root.actionIcon !== ""
        width: visible ? 32 : 0; height: 32
        iconSize: 18
        icon: root.actionIcon
        fill: root.actionOn ? 1 : 0
        iconColor: root.actionOn ? Appearance.colors.colPrimary : Appearance.colors.colOnSurfaceVariant
        tooltip: root.actionTip
        onClicked: root.acted()
    }
    PopupToolTip { // cut names can be read whole
        extraVisibleCondition: mouse.containsMouse && (titleText.truncated || detailText.truncated)
        text: [root.title, root.detail].filter(x => x !== "").join("\n")
    }
}
