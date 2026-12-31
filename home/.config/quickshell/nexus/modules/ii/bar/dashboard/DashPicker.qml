pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.services.dashboard
import qs.modules.ii.bar.dashboard.pickers
import qs.services.shapes
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.surface
import qs.modules.common.widgets.states
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth

// Wi-Fi / Bluetooth picker over the Overview's right column, in the Settings look (SurfaceHeader with
// back + rescan, SettingsRows in one card). Server safety: anything that would drop the current Wi-Fi (switching
// networks,
// disconnecting, the switch) needs a second press, because SSH and Remote Desktop ride on it.
Rectangle {
    id: root
    property string kind: "" // "wifi" | "bt"
    signal closed()
    radius: Appearance.rounding.card
    color: Appearance.m3colors.m3surfaceContainerLow // the panel surface: the picker covers the column's cards
    clip: true
    MouseArea { anchors.fill: parent } // keeps clicks off the cards underneath

    readonly property bool wifi: root.kind === "wifi"
    readonly property bool on: root.wifi ? Network.wifiEnabled : BluetoothStatus.enabled
    property bool confirmOff: false // the switch was turned off: asked once more before it happens
    onKindChanged: root.confirmOff = false
    // the Wi-Fi tile asks through this card (Network.enableWifi). From here on the card asks: after Cancel the tile
    // has to ask again. Whichever comes first, the kind or the question; an open picker takes it too.
    function takeAsk() {
        if (!root.wifi || !Network.offAsked) return;
        root.confirmOff = true;
        Network.offAsked = false;
    }
    onWifiChanged: if (root.wifi) { root.takeAsk(); Network.rescanWifi(); }
    Component.onCompleted: root.takeAsk()
    Connections { target: Network; function onOffAskedChanged() { root.takeAsk(); } }
    function setOn(on) {
        root.confirmOff = false;
        if (root.wifi) Network.enableWifi(on, true);
        else if (Bluetooth.defaultAdapter) Bluetooth.defaultAdapter.enabled = on;
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Appearance.spacing.s

        SurfaceHeader { // back, title, rescan
            Layout.fillWidth: true
            leftPadding: 0
            rightPadding: 0
            icon: root.kind === "wifi" ? "wifi" : "bluetooth"
            title: root.kind === "wifi" ? Translation.tr("Wi-Fi networks") : Translation.tr("Bluetooth devices")
            leading: HeaderIconButton {
                icon: Translation.rightToLeft ? "arrow_forward" : "arrow_back"
                tooltip: Translation.tr("Back")
                onClicked: root.closed()
            }
            HeaderIconButton {
                visible: root.kind === "wifi"
                icon: "refresh"
                tooltip: Translation.tr("Scan again")
                onClicked: Network.rescanWifi()
                MaterialShape { // busy shape while scanning (shape vocabulary)
                    anchors.centerIn: parent
                    z: -1
                    implicitSize: 26; width: 26; height: 26
                    visible: Network.wifiScanning
                    shape: Shapes.of("busy")
                    color: Appearance.colors.colSecondaryContainer
                }
            }
            StyledSwitch {
                id: power
                enabled: root.wifi || BluetoothStatus.available
                checked: root.on
                Accessible.name: root.wifi ? Translation.tr("Wi-Fi") : Translation.tr("Bluetooth")
                onClicked: {
                    const want = !root.on;
                    power.checked = Qt.binding(() => root.on); // follows the hardware, not the press
                    // off cuts the remote sessions (Wi-Fi) or the devices in use (Bluetooth): ask first
                    if (!want && (root.wifi ? Network.remoteAtRisk : BluetoothStatus.connected)) root.confirmOff = !root.confirmOff;
                    else root.setOn(want);
                }
            }
        }

        Card { // the second step before turning off
            Layout.fillWidth: true
            visible: root.confirmOff && root.on
            implicitHeight: offCol.implicitHeight + 24
            ColumnLayout {
                id: offCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                spacing: Appearance.spacing.s
                StyledText {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: root.wifi ? `${Translation.tr("Turn Wi-Fi off?")} ${Network.dropText}`
                        : Translation.tr("Turn Bluetooth off? Connected devices will stop working, including a keyboard or mouse.")
                    color: Appearance.colors.colOnLayer1
                    font.pixelSize: Appearance.font.pixelSize.smallie
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Appearance.spacing.s
                    Item { Layout.fillWidth: true }
                    SettingsButton { label: Translation.tr("Cancel"); question: true; onVisibleChanged: if (visible) forceActiveFocus(Qt.TabFocusReason); onClicked: root.confirmOff = false }
                    SettingsButton { label: Translation.tr("Turn off"); question: true; destructive: true; onClicked: root.setOn(false) }
                }
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            StyledFlickable {
                width: parent.width
                // ends on a whole network row (a scrolled list still moves under it)
                height: root.wifi && list.item && list.height > parent.height ? list.item.wholeRows(parent.height) : parent.height
                clip: true
                contentHeight: list.height
                boundsBehavior: Flickable.StopAtBounds
                Loader {
                    id: list
                    width: parent.width
                    active: root.on
                    height: active && item ? item.implicitHeight : 0
                    sourceComponent: root.wifi ? wifiC : btC
                }
                Component { id: wifiC; WifiList {} }
                Component { id: btC; BluetoothList {} }
            }
            StyledText { // empty state
                anchors.horizontalCenter: parent.horizontalCenter
                y: 24
                visible: !root.on || (root.wifi && Network.friendlyWifiNetworks.length === 0)
                text: root.wifi ? (!root.on ? Translation.tr("Wi-Fi is off") : Network.wifiScanning ? Translation.tr("Scanning…") : Translation.tr("No networks found"))
                    : BluetoothStatus.available ? Translation.tr("Bluetooth is off") : Translation.tr("No Bluetooth adapter found")
                color: Appearance.colors.colSubtext
                font.pixelSize: Appearance.font.pixelSize.small
            }
        }
        // GNOME Quick Settings "Wi-Fi Settings" / "Bluetooth Settings" row: the way to a password prompt or to
        // pairing
        Rectangle {
            id: moreLink
            Layout.fillWidth: true
            implicitHeight: Appearance.sizes.fieldHeight
            radius: Appearance.rounding.verysmall
            color: "transparent"
            readonly property string page: root.kind === "wifi" ? "Wi-Fi" : "Bluetooth"
            function act() {
                Quickshell.execDetached(["qs", "-c", "nexus", "ipc", "call", "settings", "open", moreLink.page]);
                Dashboard.hide();
            }
            HoverLayer { hovered: linkMouse.containsMouse; pressed: linkMouse.pressed }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Appearance.spacing.s
                anchors.rightMargin: Appearance.spacing.s
                spacing: Appearance.spacing.s
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: root.kind === "wifi" ? Translation.tr("Wi-Fi settings") : Translation.tr("Bluetooth settings")
                    color: Appearance.colors.colOnSurfaceVariant
                    font.pixelSize: Appearance.font.pixelSize.smallie
                }
                MaterialSymbol { text: "open_in_new"; iconSize: 16; color: Appearance.colors.colOnSurfaceVariant }
            }
            MouseArea { id: linkMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: moreLink.act() }
            activeFocusOnTab: true
            Accessible.role: Accessible.Link
            Accessible.name: moreLink.page
            Accessible.onPressAction: moreLink.act()
            Keys.onPressed: event => { if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { moreLink.act(); event.accepted = true; } }
            FocusRing { show: moreLink.activeFocus }
        }
    }
}
