pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.services.network
import qs.services.dashboard
import qs.services.shapes
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.surface
import qs.modules.common.functions
import qs.modules.common.widgets.states
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth

// Wi-Fi / Bluetooth picker over the Overview's right column, in the Settings look (SurfaceHeader with
// back + rescan, SettingsRows in one card) (the old sidebar's lists, on the
// same services). Server safety: anything that would drop the current Wi-Fi (switching networks or
// disconnecting) needs a second tap within 3 s, because SSH and Remote Desktop ride on it.
Rectangle {
    id: root
    property string kind: "" // "wifi" | "bt"
    signal closed()
    radius: Appearance.rounding.card
    color: Appearance.m3colors.m3surfaceContainerLow // the panel surface: the picker covers the column's cards
    clip: true
    MouseArea { anchors.fill: parent } // keeps clicks off the cards underneath

    property string armed: "" // the row key waiting for its confirming second tap
    Timer { id: disarm; interval: 3000; onTriggered: root.armed = "" }
    function arm(key) { root.armed = key; disarm.restart(); }
    Component.onCompleted: if (kind === "wifi") Network.rescanWifi()

    readonly property var wifiList: root.kind === "wifi" ? Network.friendlyWifiNetworks.filter(n => (n?.ssid ?? "") !== "") : [] // every network (the list scrolls; it stopped at 12)
    readonly property var btList: root.kind === "bt" ? BluetoothStatus.connectedDevices.concat(BluetoothStatus.pairedButNotConnectedDevices) : [] // every paired device (was 10)
    readonly property var items: root.kind === "wifi" ? root.wifiList : root.btList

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
                icon: "arrow_back"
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
        }

        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentHeight: listCard.height
            boundsBehavior: Flickable.StopAtBounds
            Card { // the rows, one card (a Settings group)
                id: listCard
                width: parent.width
                height: rows.implicitHeight
                visible: root.items.length > 0
                ColumnLayout {
                    id: rows
                    width: parent.width
                    spacing: 0
                    Repeater {
                        model: root.items
                        delegate: SettingsRow {
                            id: row
                            required property var modelData
                            readonly property bool isWifi: root.kind === "wifi"
                            readonly property string key: isWifi ? (modelData?.ssid ?? "") : (modelData?.address ?? modelData?.name ?? "")
                            readonly property bool current: isWifi ? (modelData?.active ?? false) : (modelData?.connected ?? false)
                            readonly property bool busy: isWifi ? (Network.wifiConnectTarget === modelData && !current && Network.wifiConnecting)
                                : ((modelData?.state ?? 0) === BluetoothDeviceState.Connecting || (modelData?.state ?? 0) === BluetoothDeviceState.Disconnecting)
                            readonly property bool armedHere: root.armed === row.key
                            readonly property int s: row.modelData?.strength ?? 0
                            minHeight: 52
                            clickable: true
                            icon: row.isWifi ? (s > 80 ? "signal_wifi_4_bar" : s > 60 ? "network_wifi_3_bar" : s > 40 ? "network_wifi_2_bar" : s > 20 ? "network_wifi_1_bar" : "signal_wifi_0_bar")
                                : Icons.getBluetoothDeviceMaterialSymbol(row.modelData?.icon || "")
                            iconColor: row.armedHere ? Appearance.colors.colOnErrorContainer : row.current ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
                            tint: row.armedHere ? Appearance.colors.colErrorContainer : "transparent"
                            titleColor: row.armedHere ? Appearance.colors.colOnErrorContainer : Appearance.colors.colOnLayer1
                            subtitleColor: row.armedHere ? Appearance.colors.colOnErrorContainer : row.current ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                            title: row.isWifi ? (row.modelData?.ssid ?? "") : (row.modelData?.name || row.modelData?.deviceName || "")
                            subtitle: row.armedHere ? (row.isWifi ? (row.current ? Translation.tr("Tap again to disconnect · SSH / RDP drop") : Translation.tr("Tap again to switch · SSH / RDP drop"))
                                                                  : Translation.tr("Tap again to disconnect"))
                                : row.busy ? Translation.tr("Connecting…")
                                : row.current ? Translation.tr("Connected") : ""
                            onClicked: {
                                const d = row.modelData;
                                if (!d || row.busy) return;
                                if (row.isWifi) {
                                    // any change while connected drops the remote sessions: confirm first
                                    if (Network.active && !row.armedHere) { root.arm(row.key); return; }
                                    root.armed = "";
                                    if (row.current) Network.disconnectWifiNetwork();
                                    else Network.connectToWifiNetwork(d);
                                } else {
                                    if (d.connected) {
                                        if (!row.armedHere) { root.arm(row.key); return; }
                                        root.armed = "";
                                        d.disconnect();
                                    } else d.connect();
                                }
                            }
                            MaterialSymbol {
                                visible: row.isWifi && ((row.modelData?.isSecure ?? false) || row.current)
                                text: row.current ? "check" : "lock"
                                iconSize: 18
                                color: row.armedHere ? Appearance.colors.colOnErrorContainer : row.current ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                            }
                        }
                    }
                }
            }
            StyledText { // empty state
                anchors.horizontalCenter: parent.horizontalCenter
                y: 24
                visible: root.items.length === 0
                text: root.kind === "wifi" ? (Network.wifiScanning ? Translation.tr("Scanning…") : Translation.tr("No networks found"))
                    : (BluetoothStatus.enabled ? Translation.tr("No paired devices") : Translation.tr("Bluetooth is off"))
                color: Appearance.colors.colSubtext
                font.pixelSize: Appearance.font.pixelSize.small
            }
        }
        // (GNOME Quick Settings "Wi-Fi Settings" / "Bluetooth Settings" row): the footnote was plain text,
        // so the way to a password prompt or to pairing was not clickable, and Bluetooth had none at all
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
                    text: root.kind === "wifi" ? Translation.tr("New secured network? Wi-Fi settings") : Translation.tr("Pair a new device in Bluetooth settings")
                    color: Appearance.colors.colOnSurfaceVariant
                    font.pixelSize: Appearance.font.pixelSize.smallie
                }
                MaterialSymbol { text: "open_in_new"; iconSize: 16; color: Appearance.colors.colOnSurfaceVariant }
            }
            MouseArea { id: linkMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: moreLink.act() }
            activeFocusOnTab: true
            Accessible.role: Accessible.Link
            Accessible.name: moreLink.page
            Keys.onPressed: event => { if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { moreLink.act(); event.accepted = true; } }
            FocusRing { show: moreLink.activeFocus }
        }
    }
}
