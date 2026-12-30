import QtQuick
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.states
import "guide.js" as Book

// A place that a search found: its title, a piece of the text and the keys.
Item {
    id: root
    required property var modelData
    required property int index
    property bool current: false
    property string query: ""
    signal chosen()
    signal pointed()
    readonly property color ink: root.current ? Appearance.colors.colOnCurrent : Appearance.colors.colOnLayer1
    implicitHeight: Math.max(words.implicitHeight, caps.visible ? caps.implicitHeight : 0) + 2 * Appearance.spacing.s
    Accessible.role: Accessible.ListItem
    Accessible.name: root.modelData.title
    Accessible.selected: root.current
    Accessible.onPressAction: root.chosen()

    Rectangle {
        anchors.fill: parent
        radius: Appearance.rounding.verysmall
        color: root.current ? Appearance.colors.colCurrent : "transparent"
        HoverLayer { hovered: mouse.containsMouse && !root.current; pressed: mouse.containsPress }
    }
    MaterialSymbol {
        id: sign
        x: Appearance.spacing.m
        anchors.verticalCenter: parent.verticalCenter
        text: root.modelData.icon
        iconSize: 20
        color: root.current ? Appearance.colors.colCurrentIcon : Appearance.colors.colSubtext
    }
    Column {
        id: words
        x: sign.x + 20 + Appearance.spacing.m
        width: parent.width - x - Appearance.spacing.m - (caps.visible ? caps.width + Appearance.spacing.m : 0)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Appearance.spacing.xxs
        StyledText {
            width: parent.width
            text: root.modelData.title
            shouldUseNumberFont: false
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            color: root.ink
        }
        StyledText {
            width: parent.width
            text: [root.modelData.where, Book.excerpt(root.modelData.text, root.query, 150)].filter(x => x).join("  ·  ")
            textFormat: Text.PlainText
            shouldUseNumberFont: false
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: root.current ? Appearance.colors.colOnCurrent : Appearance.colors.colSubtext
        }
    }
    GuideCaps {
        id: caps
        visible: root.modelData.isKeys
        combos: root.modelData.caps
        ink: root.current ? Appearance.colors.colOnCurrent : Appearance.colors.colSubtext
        anchors.right: parent.right
        anchors.rightMargin: Appearance.spacing.m
        anchors.verticalCenter: parent.verticalCenter
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPositionChanged: root.pointed()
        onClicked: root.chosen()
    }
}
