pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.widgets
import qs.modules.settings.components

// One app: icon, name, a bar next to the most used app, and its time. A click opens what can be set for it.
SettingsRow {
    id: root
    required property string app
    required property real seconds
    required property real most
    property bool open: false
    readonly property int limit: ScreenTime.limitOf(root.app)
    signal exclude()

    clickable: true
    showBelow: root.open
    Accessible.name: `${ScreenTime.nameOf(root.app)}, ${ScreenTime.duration(root.seconds)}`
    onClicked: root.open = !root.open

    RowLayout {
        Layout.fillWidth: true
        spacing: Appearance.spacing.m
        UsageIcon {
            implicitSize: 32
            app: root.app
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Appearance.spacing.xs
            RowLayout {
                Layout.fillWidth: true
                spacing: Appearance.spacing.m
                StyledText {
                    Layout.fillWidth: true
                    text: ScreenTime.nameOf(root.app)
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colOnLayer1
                }
                MaterialSymbol {
                    visible: root.limit > 0
                    text: "timer"
                    iconSize: 16
                    color: Appearance.colors.colSubtext
                }
                StyledText {
                    text: ScreenTime.duration(root.seconds)
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    font.features: ({ "tnum": 1 })
                    color: Appearance.colors.colSubtext
                }
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 4
                radius: Appearance.style.radius(2)
                color: Qt.alpha(Appearance.colors.colOnLayer1, 0.08)
                Rectangle {
                    anchors.left: parent.left // fills from the right in a turned window
                    width: root.most > 0 ? Math.max(4, parent.width * Math.min(1, root.seconds / root.most)) : 0
                    height: parent.height
                    radius: parent.radius
                    color: Appearance.colors.colPrimary
                    Behavior on width { Anim { type: Anim.Standard } }
                }
            }
        }
        MaterialSymbol {
            text: "expand_more"
            iconSize: 20
            rotation: root.open ? 180 : 0
            color: Appearance.colors.colSubtext
            Behavior on rotation { Anim { type: Anim.FastEffects } }
        }
    }
    belowContent: RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 32 + Appearance.spacing.m
        Layout.topMargin: Appearance.spacing.xs
        spacing: Appearance.spacing.s
        StyledText {
            text: Translation.tr("Daily limit")
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: Appearance.colors.colOnLayer1
        }
        LimitBox { app: root.app }
        Item { Layout.fillWidth: true }
        SettingsButton {
            label: Translation.tr("Don't count")
            onClicked: root.exclude()
        }
    }
}
