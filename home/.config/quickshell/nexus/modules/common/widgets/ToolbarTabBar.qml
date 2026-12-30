pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.models
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.modules.common.functions

Item {
    id: root
    property alias currentIndex: tabBar.currentIndex
    required property var tabButtonList

    function incrementCurrentIndex() {
        tabBar.incrementCurrentIndex();
    }
    function decrementCurrentIndex() {
        tabBar.decrementCurrentIndex();
    }
    function setCurrentIndex(index) {
        tabBar.setCurrentIndex(index);
    }

    Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
    implicitWidth: contentItem.implicitWidth
    implicitHeight: 40

    property Component delegate: ToolbarTabButton {
        required property int index
        required property var modelData
        current: index == root.currentIndex
        text: modelData.name
        materialSymbol: modelData.icon
        onClicked: {
            root.setCurrentIndex(index);
        }
    }

    Row {
        id: contentItem
        z: 1
        anchors.centerIn: parent
        spacing: Appearance.spacing.xs

        Repeater {
            model: root.tabButtonList
            delegate: root.delegate
        }
    }

    Rectangle {
        id: activeIndicator
        z: 0
        color: Appearance.colors.colCurrent
        implicitWidth: contentItem.children[root.currentIndex]?.implicitWidth ?? 0
        implicitHeight: contentItem.children[root.currentIndex]?.implicitHeight ?? 0
        radius: Appearance.rounding.verysmall
        // Animation
        property Item targetItem: contentItem.children[root.currentIndex] ?? null
        AnimatedTabIndexPair {
            id: leftBound
            idx1Duration: 50
            idx2Duration: 200
            index: activeIndicator.targetItem?.x ?? 0 // null while tabs are (re)created
        }
        AnimatedTabIndexPair {
            id: rightBound
            idx1Duration: 50
            idx2Duration: 200
            index: (activeIndicator.targetItem?.x ?? 0) + (activeIndicator.targetItem?.width ?? 0)
        }
        x: Math.min(leftBound.idx1, leftBound.idx2)
        width: Math.max(rightBound.idx1, rightBound.idx2) - x
    }

    MouseArea {
        anchors.fill: parent
        z: 2
        acceptedButtons: Qt.NoButton
        cursorShape: Qt.PointingHandCursor
        onWheel: event => {
            const n = ScrollUtils.steps("tabs", "", event);
            for (let i = 0; i < Math.abs(n); i++) n < 0 ? root.incrementCurrentIndex() : root.decrementCurrentIndex();
        }
    }

    // TabBar lays out its own tabs, so it is used only for the logic and the visible tabs are drawn here
    TabBar {
        id: tabBar
        z: -1
        background: null
        Repeater {
            // Invisible tabs that give the TabBar the right number of indices
            model: root.tabButtonList.length
            delegate: TabButton {
                background: null
                focusPolicy: Qt.NoFocus // the visible tabs take the keys
                Accessible.ignored: true
            }
        }
    }
}
