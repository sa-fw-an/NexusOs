import qs.modules.common.motion
import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

/**
 * NexusOS power menu card (lock screen popover and the session overlay).
 * Lists the actions; destructive ones confirm with a short countdown in place
 * (activate again = now, Esc / Cancel = stop). Emits activated(id); the host runs it.
 * Keyboard: Up/Down, Enter/Space, Esc.
 *   ids: lock, logout, sleep, restart, shutdown, bootmenu, firmware
 */
FocusScope {
    id: root

    property bool lockScreen: false           // hides Lock / Log out
    property bool bootMenuSupported: false    // "Restart to boot menu" needs boot loader support
    property bool sleepDisabled: true         // server mode: sleep is masked
    property int confirmSeconds: 5

    signal activated(string id)
    signal closeRequested()

    readonly property var allItems: [
        { id: "lock", icon: "lock", label: "Lock", group: 0, confirm: false },
        { id: "logout", icon: "logout", label: "Log out", group: 0, confirm: true, doing: "Logging out" },
        { id: "sleep", icon: "bedtime", label: "Sleep", group: 1, confirm: false },
        { id: "restart", icon: "restart_alt", label: "Restart", group: 2, confirm: true, doing: "Restarting" },
        { id: "shutdown", icon: "power_settings_new", label: "Shut down", group: 2, confirm: true, doing: "Shutting down" },
        { id: "bootmenu", icon: "list", label: "Restart to boot menu", group: 3, confirm: true, doing: "Restarting to the boot menu" },
        { id: "firmware", icon: "memory", label: "Restart to BIOS", group: 3, confirm: true, doing: "Restarting to the BIOS" }
    ]
    readonly property var items: allItems.filter(i =>
        !(root.lockScreen && (i.id === "lock" || i.id === "logout"))
        && !(i.id === "bootmenu" && !root.bootMenuSupported))
    function isDisabled(item) { return item.id === "sleep" && root.sleepDisabled; }

    property int currentIndex: firstEnabled()
    property string pendingId: ""       // counting down
    property int remaining: 0

    function firstEnabled() {
        for (let i = 0; i < items.length; i++) if (!isDisabled(items[i])) return i;
        return 0;
    }
    function move(delta) {
        let i = root.currentIndex;
        for (let n = 0; n < root.items.length; n++) {
            i = (i + delta + root.items.length) % root.items.length;
            if (!root.isDisabled(root.items[i])) { root.currentIndex = i; return; }
        }
    }
    function trigger(index) {
        const item = root.items[index];
        if (!item || root.isDisabled(item)) return;
        root.currentIndex = index;
        if (item.confirm && root.pendingId !== item.id) {
            root.pendingId = item.id;
            root.remaining = root.confirmSeconds;
            countdown.restart();
            return;
        }
        root.cancel();
        root.activated(item.id);
    }
    function cancel() {
        countdown.stop();
        root.pendingId = "";
    }
    function reset() {
        root.cancel();
        root.currentIndex = root.firstEnabled();
    }

    Timer {
        id: countdown
        interval: 1000
        repeat: true
        onTriggered: {
            root.remaining -= 1;
            if (root.remaining <= 0) {
                const id = root.pendingId;
                root.cancel();
                root.activated(id);
            }
        }
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) { root.move(1); event.accepted = true; }
        else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) { root.move(-1); event.accepted = true; }
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            if (!event.isAutoRepeat) root.trigger(root.currentIndex); // held down is no second press: that would skip the countdown
            event.accepted = true;
        }
        else if (event.key === Qt.Key_Escape) {
            if (root.pendingId) root.cancel(); else root.closeRequested();
            event.accepted = true;
        }
    }

    implicitWidth: 300
    implicitHeight: card.implicitHeight

    Rectangle {
        id: card
        anchors.fill: parent
        implicitHeight: column.implicitHeight + 12
        radius: Appearance.rounding.normal
        color: Appearance.m3colors.m3surfaceContainer
        border.width: 1
        border.color: Qt.alpha(Appearance.colors.colOutlineVariant, 0.5)

        MouseArea { anchors.fill: parent } // clicks on the card itself stay here

        ColumnLayout {
            id: column
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 6 }
            spacing: 0

            Repeater {
                model: root.items
                delegate: ColumnLayout {
                    id: entry
                    required property var modelData
                    required property int index
                    readonly property bool disabled: root.isDisabled(modelData)
                    readonly property bool current: root.currentIndex === index
                    readonly property bool pending: root.pendingId === modelData.id
                    readonly property bool marked: !entry.disabled && (entry.current || entry.pending) // the row Enter presses
                    Layout.fillWidth: true
                    spacing: 0

                    Rectangle { // group separator
                        visible: entry.index > 0 && root.items[entry.index - 1].group !== entry.modelData.group
                        Layout.fillWidth: true
                        Layout.leftMargin: Appearance.spacing.s
                        Layout.rightMargin: Appearance.spacing.s
                        Layout.topMargin: Appearance.spacing.xs
                        Layout.bottomMargin: Appearance.spacing.xs
                        implicitHeight: 1
                        color: Qt.alpha(Appearance.colors.colOutlineVariant, 0.6)
                    }

                    Rectangle {
                        id: row
                        Layout.fillWidth: true
                        implicitHeight: 42
                        radius: Appearance.rounding.verysmall
                        clip: true
                        Accessible.role: Accessible.Button
                        Accessible.name: rowLabel.text
                        Accessible.focused: entry.marked && root.activeFocus
                        Accessible.onPressAction: root.trigger(entry.index)
                        color: entry.marked ? (rowMouse.pressed ? Appearance.colors.colSelectedHover : Appearance.colors.colSelected) : "transparent"
                        Behavior on color { CAnim { baseDuration: Appearance.animation.motion.defaultEffects } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: Appearance.spacing.m
                            anchors.rightMargin: Appearance.spacing.m
                            spacing: Appearance.spacing.m
                            opacity: entry.disabled ? 0.45 : 1
                            MaterialSymbol {
                                text: entry.modelData.icon
                                iconSize: 20
                                color: entry.marked ? Appearance.colors.colOnSelected : Appearance.colors.colOnLayer1
                            }
                            StyledText {
                                id: rowLabel
                                Layout.fillWidth: true
                                text: entry.pending ? `${entry.modelData.doing} in ${root.remaining} s` : entry.modelData.label
                                elide: Text.ElideRight
                                font.pixelSize: Appearance.font.pixelSize.small
                                color: entry.marked ? Appearance.colors.colOnSelected : Appearance.colors.colOnLayer1
                            }
                            StyledText {
                                visible: entry.disabled
                                text: "Off in server mode"
                                font.pixelSize: Appearance.font.pixelSize.smallie
                                color: Appearance.colors.colSubtext
                            }
                            StyledText { // the row itself is the "now" target; this one stops it
                                id: cancelText
                                visible: entry.pending
                                text: "Cancel"
                                font.pixelSize: Appearance.font.pixelSize.smallie
                                font.weight: Font.Medium
                                font.underline: cancelMouse.containsMouse
                                color: Appearance.colors.colOnSelected
                                MouseArea {
                                    id: cancelMouse
                                    anchors.fill: parent
                                    anchors.margins: -8
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.cancel()
                                }
                            }
                        }

                        Rectangle { // countdown: drains along the bottom edge
                            visible: entry.pending
                            anchors.bottom: parent.bottom
                            anchors.left: parent.left
                            height: 2
                            width: entry.pending ? parent.width * Math.max(0, root.remaining - 1) / root.confirmSeconds : parent.width
                            color: Appearance.colors.colOnSelected
                            Behavior on width { NumberAnimation { duration: 1000; easing.type: Easing.Linear } }  // motion-lint: ignore (countdown bar: functional 1 s timing)
                        }

                        MouseArea {
                            id: rowMouse
                            anchors.fill: parent
                            z: -1
                            enabled: !entry.disabled
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.currentIndex = entry.index
                            onClicked: root.trigger(entry.index)
                        }
                    }
                }
            }
        }
    }
}
