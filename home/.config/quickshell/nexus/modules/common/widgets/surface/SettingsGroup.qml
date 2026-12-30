import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.motion

// A titled group of rows on one flat rounded surface (GNOME "preferences group").
ColumnLayout {
    id: root
    property string title: ""
    property string description: ""
    default property alias rows: rowColumn.data
    property alias headerSuffix: headerSuffixSlot.data

    Layout.fillWidth: true
    spacing: Appearance.spacing.s

    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: Appearance.spacing.xs
        Layout.rightMargin: Appearance.spacing.xs
        visible: root.title.length > 0 || headerSuffixSlot.children.length > 0
        spacing: Appearance.spacing.s
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Appearance.spacing.xxs
            StyledText {
                Layout.fillWidth: true
                visible: root.title.length > 0
                // style decor (services/theme): Terminal = btop box title, Ink = retro title strip, titleCase
                readonly property string cased: Appearance.style.titleCase === "lower" ? root.title.toLowerCase()
                    : Appearance.style.titleCase === "upper" ? root.title.toUpperCase() : root.title
                text: Appearance.style.boxFrames ? `┌─ ${cased} ─` : cased
                font.pixelSize: Appearance.font.pixelSize.small
                font.weight: Font.DemiBold
                color: Appearance.style.boxFrames ? Appearance.colors.colPrimary
                    : Appearance.style.titleStrips ? Appearance.m3colors.m3background : Appearance.colors.colOnLayer1
                leftPadding: Appearance.style.titleStrips ? Appearance.spacing.s : 0
                topPadding: Appearance.style.titleStrips ? Appearance.spacing.xxs : 0
                bottomPadding: Appearance.style.titleStrips ? Appearance.spacing.xxs : 0
                Binding on font.weight { when: Appearance.style.boldHeadings; value: Font.Bold }
                Binding on font.family { when: Appearance.style.headingFont.length > 0; value: Appearance.style.headingFont }
                Binding on font.capitalization { when: Appearance.style.headingFont.length > 0; value: Font.AllUppercase }
                Rectangle { // Ink title strip
                    z: -1
                    visible: Appearance.style.titleStrips
                    anchors.fill: parent
                    color: Appearance.m3colors.m3onSurface
                }
            }
            StyledText {
                Layout.fillWidth: true
                visible: root.description.length > 0
                text: root.description
                wrapMode: Text.Wrap
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: Appearance.colors.colSubtext
            }
        }
        RowLayout {
            id: headerSuffixSlot
            spacing: Appearance.spacing.s
        }
    }

    // caelestia NetworkDetailPage: Behavior on implicitHeight: when a conditional row appears or
    // goes (an error, a device list, a "searching" row) the card grows / shrinks instead of jumping, and the
    // groups below glide. Off while the page loads (the page has its own entrance) and under Reduce motion.
    // A page that waits for its first list sets `loading`: that list appears whole, at whatever time it comes.
    property bool loading: false
    property bool _settled: false
    onLoadingChanged: root._settled = false
    Timer { interval: 600; running: !root.loading && !root._settled; onTriggered: root._settled = true }

    Card {
        Layout.fillWidth: true
        implicitHeight: rowColumn.implicitHeight
        visible: rowColumn.children.length > 0
        clip: heightAnim.running
        Behavior on implicitHeight {
            enabled: root._settled && !Appearance.reduceMotion
            Anim { id: heightAnim; type: Anim.Standard }
        }

        ColumnLayout {
            id: rowColumn
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
            }
            spacing: 0
        }
    }
}
