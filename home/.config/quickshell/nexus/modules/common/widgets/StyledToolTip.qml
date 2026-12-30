import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Controls

ToolTip {
    id: root
    property string keys: "" // the shortcut, behind the text
    property bool extraVisibleCondition: true
    property bool alternativeVisibleCondition: false
    property bool immediate: false // a value that is being changed; everything else waits (Appearance.tooltips)

    readonly property bool wanted: (parent?.visible ?? true) && ((extraVisibleCondition && (parent?.hovered === undefined || parent.hovered)) || alternativeVisibleCondition)
    onWantedChanged: Appearance.tooltips.want(root, root.wanted)
    Component.onCompleted: {
        if (root.wanted) Appearance.tooltips.want(root, true);
        if (root.parent?.spokenTip !== undefined) root.parent.spokenTip = Qt.binding(() => root?.text ?? ""); // the button's name for the screen reader
    }
    Component.onDestruction: Appearance.tooltips.want(root, false)
    readonly property bool internalVisibleCondition: root.wanted && Appearance.tooltips.current === root
    verticalPadding: 5
    horizontalPadding: 10
    background: null
    font {
        family: Appearance.font.family.main
        variableAxes: Appearance.font.variableAxes.main
        pixelSize: Appearance?.font.pixelSize.smaller ?? 14
        hintingPreference: Font.PreferNoHinting // Prevent shaky text
    }

    delay: 0
    visible: internalVisibleCondition
    
    contentItem: StyledToolTipContent {
        id: contentItem
        font: root.font
        text: root.text
        keys: root.keys
        shown: root.internalVisibleCondition
        horizontalPadding: root.horizontalPadding
        verticalPadding: root.verticalPadding
    }
}
