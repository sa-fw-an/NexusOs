// From impasto (github.com/andreumassanet/impasto), bar/modules/StatsModule.qml. GPL-3.0.
import QtQuick
import QtQuick.Layouts
import "../theme"
import "../services"
import "../components"

Page {
    Uses { stats: true }

    RowLayout {
        Layout.fillWidth: true
        spacing: 24

        Half {
            glyph: "󰻠"
            name: Tr.t("Processor")
            figure: StatsService.cpuText
            note: [Tr.t("load %1").arg(StatsService.load.toFixed(2)), StatsService.celsius > 0 ? `${Math.round(StatsService.celsius)}°C` : ""].filter(part => part !== "").join(" · ")
            values: StatsService.cpuHistory
            tint: Theme.accentLine
        }
        Half {
            glyph: "󰍛"
            name: Tr.t("Memory")
            figure: StatsService.memoryText
            note: Tr.t("%1 of %2").arg(StatsService.memoryUsed).arg(StatsService.memoryTotal)
            values: StatsService.memoryHistory
            tint: Theme.blue
        }
    }

    component Half: ColumnLayout {
        id: half
        property string glyph: ""
        property string name: ""
        property string figure: ""
        property string note: ""
        property var values: []
        property color tint: Theme.accentLine

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        spacing: 5

        RowLayout {
            Layout.fillWidth: true
            spacing: 7
            Text {
                text: half.glyph
                font.family: Theme.fontMono
                font.pixelSize: Theme.fontSizeMedium
                color: half.tint
            }
            Text {
                Layout.fillWidth: true
                text: half.name
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Font.DemiBold
                color: Theme.text
            }
            Text {
                text: half.figure
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeLarge
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
                color: Theme.text
            }
        }
        Text {
            Layout.fillWidth: true
            text: half.note
            elide: Text.ElideRight
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeLabel
            color: Theme.textMuted
        }
        Sparkline {
            Layout.fillWidth: true
            Layout.topMargin: 6
            Layout.preferredHeight: 46
            Layout.rightMargin: 4
            values: half.values
            stroke: half.tint
        }
    }
}
