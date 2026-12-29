import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

// A sign with a number under it, there only while it matters
RippleButton {
    id: sign
    property string tip: ""
    property string symbol: ""
    property string figure: ""
    property color ink: Appearance.colors.colOnLayer0
    Layout.alignment: Qt.AlignHCenter
    Layout.fillHeight: false
    implicitWidth: Appearance.sizes.baseVerticalBarWidth - 2 * Appearance.spacing.xs
    implicitHeight: signColumn.implicitHeight + 5 * 2
    buttonRadius: Appearance.rounding.small
    colBackground: ColorUtils.transparentize(Appearance.colors.colLayer1Hover, 1)
    colBackgroundHover: Appearance.colors.colLayer1Hover
    colRipple: Appearance.colors.colLayer1Active
    Accessible.name: sign.tip
    PopupToolTip {
        extraVisibleCondition: sign.hovered
        anchorEdges: Config.options.bar.bottom ? Edges.Left : Edges.Right
        text: sign.tip
    }
    Column {
        id: signColumn
        anchors.centerIn: parent
        width: parent.width - 4
        MaterialSymbol { anchors.horizontalCenter: parent.horizontalCenter; text: sign.symbol; fill: sign.symbol === "stop_circle" ? 1 : 0; iconSize: Appearance.font.pixelSize.larger; color: sign.ink }
        StyledText {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 9
            text: sign.figure
            font.family: Appearance.font.family.numbers
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: sign.ink
        }
    }
}
