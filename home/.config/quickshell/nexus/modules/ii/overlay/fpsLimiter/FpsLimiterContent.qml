import qs.services
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell.Io
import qs.modules.common
import qs.modules.common.act
import qs.modules.common.widgets
import qs.modules.ii.overlay

OverlayBackground {
    id: root

    enum State { Normal, Success, Error }

    property real padding: Appearance.spacing.l
    property var currentState: FpsLimiterContent.State.Normal
    property string problem: ""
    function fail(why) {
        root.problem = why;
        root.currentState = FpsLimiterContent.State.Error;
        iconResetTimer.restart();
    }
    implicitWidth: content.implicitWidth + (padding * 2)
    implicitHeight: content.implicitHeight + (padding * 2)

    Timer {
        id: iconResetTimer
        interval: 1000
        onTriggered: {
            root.currentState = FpsLimiterContent.State.Normal;
        }
    }

    function applyLimit() {
        var fpsValue = parseInt(fpsField.text);
        if (isNaN(fpsValue) || fpsValue < 0) {
            root.fail(Translation.tr("Enter a valid number"));
            fpsField.text = "";
            return;
        }

        if (fpsSetter.running) return;
        fpsSetter.command = ["bash", "-c", `f="$HOME/.config/MangoHud/MangoHud.conf"
            mkdir -p "\${f%/*}" || exit 1
            if grep -q '^fps_limit=' "$f" 2>/dev/null; then sed -i --follow-symlinks "s/^fps_limit=.*/fps_limit=$1/" "$f"; else { [ ! -s "$f" ] || [ -z "$(tail -c 1 "$f")" ] || echo; echo "fps_limit=$1"; } >> "$f"; fi || exit 1
            pkill -SIGUSR2 mangohud; true`, "nexus", String(fpsValue)];
        fpsSetter.running = true;
    }

    Process {
        id: fpsSetter
        onExited: code => { // the check mark only for a limit that is written
            if (code !== 0) { // the number stays in the field and covers the placeholder
                Act.say(Translation.tr("The limit was not saved"), "~/.config/MangoHud/MangoHud.conf");
                return root.fail(Translation.tr("The limit was not saved"));
            }
            root.currentState = FpsLimiterContent.State.Success;
            iconResetTimer.restart();
            fpsField.text = "";
        }
    }

    RowLayout {
        id: content
        anchors.centerIn: parent
        spacing: Appearance.spacing.xs

        ToolbarTextField {
            id: fpsField
            Layout.fillWidth: true
            Layout.preferredWidth: 200
            placeholderText: root.currentState === FpsLimiterContent.State.Error ? root.problem : Translation.tr("Set FPS limit")
            inputMethodHints: Qt.ImhDigitsOnly
            focus: true

            onAccepted: {
                root.applyLimit();
            }
        }

        IconToolbarButton {
            id: applyButton
            Accessible.name: Translation.tr("Save")
            text: switch (root.currentState) {
                case FpsLimiterContent.State.Error: return "close";
                case FpsLimiterContent.State.Success: return "check";
                case FpsLimiterContent.State.Normal:
                default: return "save";
            }
            enabled: root.currentState === FpsLimiterContent.State.Normal && fpsField.text.length > 0
            onClicked: {
                root.applyLimit();
            }
        }
    }
}
