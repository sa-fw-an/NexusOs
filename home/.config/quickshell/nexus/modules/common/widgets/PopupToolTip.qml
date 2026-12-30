pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Controls
import Quickshell

Item {
    id: root
    property string text: ""
    property bool extraVisibleCondition: true
    property bool alternativeVisibleCondition: false
    property bool immediate: false // a value that is being changed; everything else waits (Appearance.tooltips)
    property real horizontalPadding: 10
    property real verticalPadding: 5
    property real horizontalMargin: horizontalPadding
    property real verticalMargin: verticalPadding
    
    function updateAnchor() {
        tooltipLoader.item?.anchor.updateAnchor();
    }

    readonly property bool wanted: (parent?.visible ?? true) && ((extraVisibleCondition && (parent?.hovered === undefined || parent.hovered)) || alternativeVisibleCondition)
    onWantedChanged: Appearance.tooltips.want(root, root.wanted)
    Component.onCompleted: {
        if (root.wanted) Appearance.tooltips.want(root, true);
        if (root.parent?.spokenTip !== undefined) root.parent.spokenTip = Qt.binding(() => root?.text ?? ""); // the button's name for the screen reader
    }
    Component.onDestruction: Appearance.tooltips.want(root, false)
    readonly property bool internalVisibleCondition: root.wanted && Appearance.tooltips.current === root
    property var anchorEdges: Edges.Top
    property var anchorGravity: anchorEdges

    property Item contentItem: StyledToolTipContent {
        id: contentItem
        anchors.centerIn: parent
        text: root.text
        shown: false
        Component.onCompleted: shown = true
        horizontalPadding: root.horizontalPadding
        verticalPadding: root.verticalPadding
    }

    Loader {
        id: tooltipLoader
        anchors.fill: parent
        active: root.internalVisibleCondition
        sourceComponent: PopupWindow {
            visible: true
            anchor {
                window: root.QsWindow.window
                item: root.parent
                edges: root.anchorEdges
                gravity: root.anchorGravity
            }
            mask: Region {
                item: null
            }

            color: "transparent"
            implicitWidth: root.contentItem.implicitWidth + root.horizontalMargin * 2
            implicitHeight: root.contentItem.implicitHeight + root.verticalMargin * 2

            data: [root.contentItem]
        }
    }
}
