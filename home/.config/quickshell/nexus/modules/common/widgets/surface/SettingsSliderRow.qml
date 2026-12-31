import qs.modules.common.motion
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Row with a full-width slider under the label, captions at both ends (e.g. "Slow" / "Fast").
SettingsRow {
    id: root
    property real value: 0
    property real from: 0
    property real to: 1
    property real stepSize: 0
    property real defaultValue: NaN
    property string fromLabel: ""
    property string toLabel: ""
    property var formatValue: v => `${Math.round(v * 100) / 100}`
    signal moved(real value)

    minHeight: 92

    // reset, then the current value, next to the title ("Off", "1.5×", "60%"); the value is hidden when the row brings its
    // own (CfgSlider). The track below always has the full width.
    RowLayout {
        spacing: Appearance.spacing.xs
        HeaderIconButton { // Noctalia NValueSlider `showReset`: shown when the value is off its default
            visible: root.showReset
            implicitWidth: 24
            implicitHeight: 24
            opacity: root.atDefault ? 0 : 1
            enabled: !root.atDefault && root.enabled
            icon: "restore"
            iconSize: 18
            iconColor: Appearance.colors.colSubtext
            tooltip: Translation.tr("Reset to default")
            onClicked: root.moved(root.defaultValue)
            Behavior on opacity { Anim { type: Anim.FastEffects } }
        }
        StyledText {
            visible: (root.control?.length ?? 1) <= 1
            text: root.formatValue(slider.value)
            font.pixelSize: Appearance.font.pixelSize.small
            font.weight: Font.Medium
            color: Appearance.colors.colPrimary
        }
    }

    property bool showReset: !isNaN(root.defaultValue)
    readonly property bool atDefault: isNaN(root.defaultValue)
        || Math.abs(slider.value - root.defaultValue) <= (root.stepSize > 0 ? root.stepSize / 2 : Math.abs(root.to - root.from) / 1000)

    belowContent: [
        RowLayout {
        Layout.fillWidth: true
        spacing: Appearance.spacing.xs
        StyledSlider {
            id: slider
            Accessible.name: root.title
            Layout.fillWidth: true
            configuration: StyledSlider.Configuration.XS
            from: root.from
            to: root.to
            stepSize: root.stepSize
            snapMode: root.stepSize > 0 ? Slider.SnapAlways : Slider.NoSnap
            value: root.value
            stopIndicatorValues: isNaN(root.defaultValue) ? [] : [root.defaultValue]
            tooltipContent: root.formatValue(slider.value)
            onMoved: root.moved(slider.value)
            handleColor: "transparent" // cookie thumb below (clock family)
            MaterialShape { // cookie thumb; turns a little with the value, like the clock's cookie
                shape: MaterialShape.Shape.Cookie9Sided
                implicitSize: slider.pressed ? 26 : 22
                color: Appearance.colors.colPrimary
                x: slider.leftPadding + slider.shownPosition * slider.effectiveDraggingWidth - width / 2
                y: (slider.height - height) / 2
                rotation: slider.shownPosition * 120
                Behavior on implicitSize {
                    Anim { type: Anim.StandardSmall }
                }
            }
            Keys.onLeftPressed: { slider.mirrored ? slider.increase() : slider.decrease(); root.moved(slider.value); }
            Keys.onRightPressed: { slider.mirrored ? slider.decrease() : slider.increase(); root.moved(slider.value); }
        }
        },
        RowLayout {
            Layout.fillWidth: true
            visible: root.fromLabel.length > 0 || root.toLabel.length > 0
            StyledText {
                text: root.fromLabel
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: Appearance.colors.colSubtext
            }
            Item { Layout.fillWidth: true }
            StyledText {
                text: root.toLabel
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: Appearance.colors.colSubtext
            }
        }
    ]
}
