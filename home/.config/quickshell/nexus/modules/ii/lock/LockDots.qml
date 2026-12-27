import QtQuick
import Quickshell
import qs.modules.common.motion

/**
 * One mark for each typed character, for the lock faces of the desktop setups. `dot` draws a mark; its place in the row is
 * `parent.place`. More marks than fit push the first ones out at the left.
 */
Item {
    id: root
    property int length: 0
    property real spacing: 6
    property bool centered: true
    required property Component dot
    clip: true
    Row {
        id: row
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.spacing
        x: width > root.width ? root.width - width : root.centered ? (root.width - width) / 2 : 0
        Behavior on x { Anim { type: Anim.FastSpatial } }
        Repeater {
            model: ScriptModel { values: Array.from({ length: root.length }, (_, i) => i) }
            Loader {
                required property int modelData
                readonly property int place: modelData
                anchors.verticalCenter: parent?.verticalCenter
                sourceComponent: root.dot
            }
        }
    }
}
