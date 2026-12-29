// From caelestia-dots/shell, modules/bar/components/ActiveWindow.qml (GPL-3.0).
import qs.services
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.widgets
import QtQuick
import Quickshell.Hyprland
import "."

// The current window's title, written downwards. A new title fades in over the old one.
Item {
    id: root
    required property HyprlandMonitor monitor
    property real maxHeight: 300
    readonly property var window: {
        const w = HyprlandData.windowByAddress[`0x${Hyprland.activeToplevel?.address ?? ""}`] ?? null;
        return w && w.workspace?.id === root.monitor?.activeWorkspace?.id ? w : null;
    }
    readonly property string title: root.window?.title || root.window?.class || Translation.tr("Desktop")
    property Title current: text1
    onTitleChanged: root.swap()
    Component.onCompleted: root.current.text = root.title
    function swap(): void {
        const next = root.current === text1 ? text2 : text1;
        next.text = root.title;
        root.current = next;
    }

    implicitWidth: 24
    implicitHeight: icon.implicitHeight + 8 + current.width
    clip: true
    Behavior on implicitHeight { Anim {} }

    AppSymbol {
        id: icon
        anchors.horizontalCenter: parent.horizontalCenter
        appClass: root.window?.class ?? ""
        iconSize: 20
        color: Appearance.m3colors.m3primary
    }
    Title { id: text1 }
    Title { id: text2 }
    component Title: StyledText {
        id: label
        x: (root.width + height) / 2
        y: icon.implicitHeight + 8
        width: Math.min(implicitWidth, Math.max(0, root.maxHeight - y))
        elide: Text.ElideRight
        textFormat: Text.PlainText
        transformOrigin: Item.TopLeft
        rotation: 90
        font.pixelSize: Math.min(20, Appearance.px(15))
        font.letterSpacing: 0.6
        color: Appearance.m3colors.m3primary
        opacity: root.current === label ? 1 : 0
        Behavior on opacity { Anim { type: Anim.DefaultEffects } }
    }
}
