import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.act
import qs.modules.settings.components

SettingsPage {
    id: page
    title: Translation.tr("Sound")

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property var outputs: Audio.outputDevices
    readonly property var inputs: Audio.inputDevices
    readonly property var streams: Audio.outputAppNodes

    PwObjectTracker {
        objects: [...page.outputs, ...page.inputs, ...page.streams]
    }

    function deviceOptions(list) {
        return list.map(n => ({ label: n.description || Audio.friendlyDeviceName(n), value: n.id }));
    }

    // Balance: -1 (left) .. 1 (right), from the first two channel volumes
    function balanceOf(node) {
        const v = node?.audio?.volumes ?? [];
        if (v.length < 2) return 0;
        const l = v[0], r = v[1], m = Math.max(l, r);
        if (m <= 0) return 0;
        return l >= r ? -(1 - r / m) : (1 - l / m);
    }
    function setBalance(node, b) {
        const a = node?.audio;
        if (!a || (a.volumes ?? []).length < 2) return;
        const m = Math.max(...a.volumes);
        const l = b > 0 ? m * (1 - b) : m;
        const r = b < 0 ? m * (1 + b) : m;
        const vols = a.volumes.slice();
        vols[0] = l;
        vols[1] = r;
        a.volumes = vols;
    }

    component VolumeRow: SettingsSliderRow {
        id: vrow
        property var node
        property var audio: node?.audio ?? null
        property real maxVolume: 1
        from: 0
        to: maxVolume
        fromLabel: ""
        toLabel: ""
        formatValue: v => `${Math.round(v * 100)}%`
        value: audio?.volume ?? 0
        onMoved: v => { if (vrow.node?.isSink) Audio.setLevel(vrow.audio, v); else if (vrow.audio) vrow.audio.volume = v; }
        control: [
            StyledText {
                text: `${Math.round((vrow.audio?.volume ?? 0) * 100)}%`
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: Appearance.colors.colSubtext
            },
            MuteButton { audio: vrow.audio }
        ]
    }

    component MuteButton: SettingsButton {
        property var node
        property var audio: node?.audio ?? null
        readonly property bool muted: audio?.muted ?? false
        label: muted ? Translation.tr("Unmute") : Translation.tr("Mute")
        implicitWidth: 84
        onClicked: if (audio) audio.muted = !audio.muted
    }

    SettingsGroup {
        title: Translation.tr("Output")
        SettingsRow {
            visible: page.outputs.length === 0
            title: Translation.tr("No output devices")
        }
        SettingsRow {
            visible: page.outputs.length > 0
            title: Translation.tr("Output device")
            SettingsComboBox {
                implicitWidth: 300
                options: page.deviceOptions(page.outputs)
                current: page.sink?.id ?? -1
                onSelected: id => Audio.setDefaultSink(page.outputs.find(n => n.id === id))
            }
        }
        VolumeRow {
            visible: !!page.sink
            title: Translation.tr("Output volume")
            node: page.sink
            maxVolume: Config.options.audio.protection.enable ? Math.max(1, Config.options.audio.protection.maxAllowed / 100)
                : (Config.options.audio.overAmplify ? 1.5 : 1)
            defaultValue: 1
        }
        // GNOME Settings › Sound › Over-amplification (off by default: 100 % is the ceiling)
        CfgSwitch {
            visible: !!page.sink
            title: Translation.tr("Over-amplification")
            subtitle: Translation.tr("Lets the volume go up to 150%. Sound may distort.")
            path: "audio.overAmplify"
        }
        SettingsSliderRow {
            visible: !!page.sink && (page.sink.audio?.volumes ?? []).length >= 2
            title: Translation.tr("Balance")
            from: -1; to: 1; defaultValue: 0
            fromLabel: Translation.tr("Left"); toLabel: Translation.tr("Right")
            formatValue: v => Math.abs(v) < 0.02 ? Translation.tr("Centre") : v < 0 ? Translation.tr("Left %1%").arg(Math.round(-v * 100)) : Translation.tr("Right %1%").arg(Math.round(v * 100))
            value: page.balanceOf(page.sink)
            onMoved: v => page.setBalance(page.sink, Math.abs(v) < 0.04 ? 0 : v)
        }
        SettingsRow {
            visible: !!page.sink
            title: Translation.tr("Test speakers")
            subtitle: Translation.tr("Plays a short sound on the selected output.")
            SettingsButton {
                label: Translation.tr("Play sound")
                onClicked: Act.run(["bash", "-c", "pw-play /usr/share/sounds/freedesktop/stereo/audio-volume-change.oga 2>/dev/null || paplay /usr/share/sounds/freedesktop/stereo/audio-volume-change.oga"], Translation.tr("Couldn't play the test sound"))
            }
        }
    }

    SettingsGroup {
        title: Translation.tr("Input")
        SettingsRow {
            visible: page.inputs.length === 0
            title: Translation.tr("No input devices")
        }
        SettingsRow {
            visible: page.inputs.length > 0
            title: Translation.tr("Input device")
            SettingsComboBox {
                implicitWidth: 300
                options: page.deviceOptions(page.inputs)
                current: page.source?.id ?? -1
                onSelected: id => Audio.setDefaultSource(page.inputs.find(n => n.id === id))
            }
        }
        VolumeRow {
            visible: !!page.source
            title: Translation.tr("Input volume")
            node: page.source
            audio: Audio.mic // also for a microphone made by a program
            maxVolume: Config.options.audio.overAmplify ? 1.5 : 1 // as the output: 100 % is the end of the slider
            defaultValue: 1
        }
    }

    SettingsGroup {
        title: Translation.tr("Apps")
        description: Translation.tr("Volume of each app that's playing sound right now.")
        SettingsRow {
            visible: page.streams.length === 0
            title: Translation.tr("No apps are playing sound")
        }
        Repeater {
            model: ScriptModel { values: page.streams } // a slider being dragged stays when another app starts to play
            delegate: VolumeRow {
                required property var modelData
                title: Audio.appNodeDisplayName(modelData)
                node: modelData
                maxVolume: Config.options.audio.overAmplify ? 1.5 : 1
            }
        }
    }

    SettingsGroup {
        title: Translation.tr("Sounds")
        SettingsSwitchRow {
            title: Translation.tr("Battery alerts")
            subtitle: Translation.tr("Play a sound when the battery is low or full.")
            checked: Config.options.sounds.battery
            onToggled: v => Config.options.sounds.battery = v
        }
        SettingsSwitchRow {
            title: Translation.tr("Timer alerts")
            subtitle: Translation.tr("Play a sound when a focus timer ends.")
            checked: Config.options.sounds.pomodoro
            onToggled: v => Config.options.sounds.pomodoro = v
        }
    }

    SettingsGroup {
        title: Translation.tr("Hearing protection")
        SettingsSwitchRow {
            title: Translation.tr("Limit sudden volume jumps")
            subtitle: Translation.tr("Stops apps from raising the volume abruptly.")
            checked: Config.options.audio.protection.enable
            onToggled: v => Config.options.audio.protection.enable = v
        }
        SettingsSliderRow {
            visible: Config.options.audio.protection.enable
            title: Translation.tr("Largest allowed increase")
            from: 1; to: 50; stepSize: 1
            formatValue: v => `${Math.round(v)}%`
            value: Config.options.audio.protection.maxAllowedIncrease
            onMoved: v => Config.options.audio.protection.maxAllowedIncrease = Math.round(v)
        }
        SettingsSliderRow {
            visible: Config.options.audio.protection.enable
            title: Translation.tr("Maximum volume")
            from: 20; to: 154; stepSize: 1
            formatValue: v => `${Math.round(v)}%`
            value: Config.options.audio.protection.maxAllowed
            onMoved: v => Config.options.audio.protection.maxAllowed = Math.round(v)
        }
    }
}
