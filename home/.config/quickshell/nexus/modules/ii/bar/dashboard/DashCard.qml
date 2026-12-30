import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.surface
import QtQuick

// NexusOS dashboard card = the shared Card with a title and a pad around the content.
Card {
    id: root
    property string title: ""
    property real pad: 16
    property real titleX: root.pad // a card whose content is a list has a small pad; its title still lines up with its neighbours
    property int order: -1 // place in the tab; the cards arrive together with the panel, not one after another
    default property alias content: inner.data
    readonly property real contentTop: root.title !== "" ? 40 : root.pad

    StyledText {
        visible: root.title !== ""
        // Terminal (boxFrames): btop-style title on the top border in the accent colour
        anchors { left: parent.left; leftMargin: Appearance.style.boxFrames ? 10 : root.titleX }
        y: Appearance.style.boxFrames ? -height / 2 : 14
        text: Appearance.style.boxFrames ? `┤ ${root.title.toLowerCase()} ├` : root.title
        color: Appearance.style.boxFrames ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
        font.family: Appearance.style.boxFrames ? Appearance.font.family.monospace : defaultFont
        Binding on font.weight { when: Appearance.style.boldHeadings; value: Font.Bold }
        Binding on font.family { when: Appearance.style.headingFont.length > 0; value: Appearance.style.headingFont }
        Binding on font.capitalization { when: Appearance.style.headingFont.length > 0; value: Font.AllUppercase }
        Rectangle { z: -1; anchors.fill: parent; visible: Appearance.style.boxFrames; color: root.color }
        font.pixelSize: Appearance.font.pixelSize.smallie
        font.weight: Font.DemiBold
    }
    Item {
        id: inner
        anchors {
            fill: parent
            topMargin: root.contentTop
            leftMargin: root.pad
            rightMargin: root.pad
            bottomMargin: root.pad
        }
    }
}
