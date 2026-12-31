pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.surface
import qs.modules.settings.components

// The day or the week: how long in all, against the one before, and when.
Item {
    id: root
    required property var usage // ScreenTime.report
    required property int hour  // the hour whose apps are listed, -1 = all
    signal move(int by)
    signal mode(string name)
    signal pick(int index)
    readonly property bool week: usage.mode === "week"

    Layout.fillWidth: true
    implicitHeight: content.implicitHeight + 2 * Appearance.spacing.l

    ColumnLayout {
        id: content
        anchors { fill: parent; margins: Appearance.spacing.l }
        spacing: Appearance.spacing.m

        RowLayout {
            Layout.fillWidth: true
            spacing: Appearance.spacing.xs
            HeaderIconButton {
                Layout.leftMargin: -8
                icon: Translation.rightToLeft ? "chevron_right" : "chevron_left"
                enabled: root.usage.back
                opacity: enabled ? 1 : 0.35
                tooltip: enabled ? (root.week ? Translation.tr("The week before") : Translation.tr("The day before")) : ""
                onClicked: root.move(-1)
            }
            HeaderIconButton {
                icon: Translation.rightToLeft ? "chevron_left" : "chevron_right"
                enabled: root.usage.forward
                opacity: enabled ? 1 : 0.35
                tooltip: enabled ? (root.week ? Translation.tr("The week after") : Translation.tr("The day after")) : ""
                onClicked: root.move(1)
            }
            StyledText {
                Layout.fillWidth: true
                Layout.leftMargin: Appearance.spacing.xs
                text: ScreenTime.periodText(root.usage)
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.small
                font.weight: Font.Medium
                color: Appearance.colors.colOnLayer1
            }
            SettingsSegmented {
                options: [{ label: Translation.tr("Day"), value: "day" }, { label: Translation.tr("Week"), value: "week" }]
                currentValue: root.usage.mode
                onSelected: v => root.mode(v)
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Appearance.spacing.xxs
            StyledText {
                text: ScreenTime.duration(root.usage.total)
                font.family: Appearance.font.family.title
                font.pixelSize: Appearance.font.pixelSize.display
                font.variableAxes: Appearance.font.variableAxes.title
                font.features: ({ "tnum": 1 })
                color: Appearance.colors.colOnLayer1
            }
            StyledText {
                Layout.fillWidth: true
                readonly property string against: ScreenTime.compareText(root.usage)
                visible: text !== ""
                text: root.usage.total <= 0 ? (root.usage.current ? Translation.tr("Nothing counted yet. It fills up while you use your apps.") : Translation.tr("Nothing was counted."))
                    : against !== "" ? against : root.usage.from <= ScreenTime.first && root.usage.current ? Translation.tr("Comparisons follow when there is something to compare with.") : ""
                wrapMode: Text.Wrap
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: Appearance.colors.colSubtext
            }
        }
        UsageBars {
            Layout.fillWidth: true
            Layout.topMargin: Appearance.spacing.s
            implicitHeight: 156
            values: root.usage.bars
            ceiling: ScreenTime.ceiling(Math.max(...root.usage.bars), root.week)
            selected: root.week ? -1 : root.hour
            now: !root.usage.current ? -1 : root.week ? root.usage.days.indexOf(ScreenTime.today) : DateTime.hours
            labels: root.week ? root.usage.days.map(d => ScreenTime.dayName(d, "ddd")) : root.usage.bars.map((v, i) => i % 6 === 0 ? ScreenTime.hourText(i) : "")
            valueText: v => ScreenTime.duration(v)
            nameText: i => root.week ? ScreenTime.dayName(root.usage.days[i] ?? root.usage.from, "dddd") : `${ScreenTime.hourText(i)} – ${ScreenTime.hourText(i + 1)}`
            onPicked: i => root.pick(i)
        }
    }
}
