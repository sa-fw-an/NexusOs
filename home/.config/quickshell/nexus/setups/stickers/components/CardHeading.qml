// From impasto (github.com/andreumassanet/impasto), components/CardHeading.qml. GPL-3.0.
import QtQuick
import QtQuick.Layouts

import "../theme"

Text {
    Layout.fillWidth: true
    Layout.preferredHeight: Theme.cardRow
    verticalAlignment: Text.AlignBottom
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSizeLabel
    font.weight: Font.DemiBold
    font.letterSpacing: 0.8
    font.capitalization: Font.AllUppercase
    color: Theme.textMuted
}
