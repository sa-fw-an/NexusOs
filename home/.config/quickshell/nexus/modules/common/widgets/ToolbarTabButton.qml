import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Controls

RippleButton {
    id: root
    Accessible.role: Accessible.PageTab
    Accessible.selected: root.current
    required property string materialSymbol
    required property bool current
    horizontalPadding: 10

    implicitHeight: 40
    implicitWidth: implicitContentWidth + horizontalPadding * 2
    buttonRadius: Appearance.rounding.verysmall

    colBackground: ColorUtils.transparentize(Appearance.colors.colSurfaceContainer)
    colBackgroundHover: ColorUtils.transparentize(Appearance.colors.colOnSurface, current ? 1 : 0.95)
    colRipple: ColorUtils.transparentize(Appearance.colors.colOnSurface, 0.95)

    contentItem: Row {
        id: contentRow
        anchors.centerIn: parent
        spacing: Appearance.spacing.s

        MaterialSymbol {
            id: icon
            anchors.verticalCenter: parent.verticalCenter
            iconSize: 22
            text: root.materialSymbol
            fill: root.current ? 1 : 0
            color: root.current ? Appearance.colors.colCurrentIcon : Appearance.colors.colOnSurface
        }
        StyledText {
            id: label
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            font.weight: root.current ? Font.Medium : Font.Normal
            color: root.current ? Appearance.colors.colOnCurrent : Appearance.colors.colOnSurface
        }
    }
}
