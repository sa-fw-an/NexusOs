import qs.modules.common.motion
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Modal dialog over the whole Settings window: title, optional description, body, buttons row.
Popup {
    id: root
    property string title: ""
    property string description: ""
    default property alias body: bodyColumn.data
    property alias buttons: buttonRow.data

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: 460
    padding: Appearance.spacing.xl
    modal: true
    dim: true
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

    property bool counted: false
    function count(on) {
        if (counted === on) return;
        counted = on;
        HyprSettings.modalCount += on ? 1 : -1;
    }
    onOpened: count(true)
    onClosed: count(false)
    Component.onDestruction: count(false) // the window went away with the dialog open: onClosed never came

    Overlay.modal: Rectangle {
        color: Qt.alpha(Appearance.m3colors.m3scrim, 0.35)
    }

    enter: Transition {
        Anim { property: "opacity"; from: 0; to: 1; type: Anim.DefaultEffects }
        Anim { property: "scale"; from: 0.97; to: 1; type: Anim.StandardSmall }
    }
    exit: Transition {
        Anim { property: "opacity"; from: 1; to: 0; type: Anim.FastEffects }
    }

    background: Rectangle {
        radius: Appearance.rounding.normal
        color: Appearance.m3colors.m3surfaceContainerHigh
        border.width: 1
        border.color: Qt.alpha(Appearance.colors.colOutlineVariant, 0.5)
    }

    contentItem: ColumnLayout {
        spacing: Appearance.spacing.l
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Appearance.spacing.s
            StyledText {
                Layout.fillWidth: true
                visible: root.title.length > 0
                text: root.title
                wrapMode: Text.Wrap
                font.family: Appearance.font.family.title
                font.pixelSize: Appearance.font.pixelSize.title
                font.variableAxes: Appearance.font.variableAxes.title
                color: Appearance.colors.colOnLayer0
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
        ColumnLayout {
            id: bodyColumn
            Layout.fillWidth: true
            visible: children.length > 0
            spacing: Appearance.spacing.m
        }
        RowLayout {
            id: buttonRow
            Layout.fillWidth: true
            Layout.topMargin: Appearance.spacing.xs
            spacing: Appearance.spacing.s
            visible: children.length > 0
        }
    }
}
