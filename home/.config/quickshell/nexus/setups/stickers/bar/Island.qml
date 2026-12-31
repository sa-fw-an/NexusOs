// From impasto (github.com/andreumassanet/impasto), bar/Bar.qml. GPL-3.0.
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.services
import qs.services.core
import qs.services.dashboard
import qs.services.island
import "../theme"
import "../services"
import "../components"

// The notch in the middle of the top edge: the time at rest, a summary under the pointer, a short word when
// something happens, a page when it is opened. Only the box moves; every layer is laid out at its final size.
PanelWindow {
    id: root

    required property var bar
    required property var barWindow

    readonly property string page: root.bar.page
    readonly property var event: root.bar.here ? DynamicIsland.current : null
    Binding { target: DynamicIsland; property: "covered"; value: true; when: root.bar.here && root.page !== "" }
    Component.onDestruction: DynamicIsland.covered = false
    property bool summary: false
    readonly property string layer: root.page !== "" ? "page" : root.event ? (root.event.slider ? "level" : "notice") : root.summary ? "summary" : "rest"
    readonly property bool busy: root.layer !== "rest" || hover.hovered
    readonly property real restWidth: rest.implicitWidth

    // what a layer showed last stays on it while it fades
    property string lastPage: ""
    property var lastEvent: null
    onPageChanged: {
        if (root.page === "") return
        root.lastPage = root.page
        root.summary = false
        keys.forceActiveFocus()
    }
    onEventChanged: if (root.event) root.lastEvent = root.event
    function holdNotice(): void { DynamicIsland.hold = hover.hovered && root.layer === "notice" }
    onLayerChanged: if (root.bar.here) root.holdNotice() // it may come up under a pointer that rests

    screen: root.bar.screen
    color: "transparent"
    anchors.top: true
    implicitWidth: 760
    implicitHeight: 580
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0
    WlrLayershell.namespace: "nexus-setup:island"
    // over a full-screen window only while it has something to say
    WlrLayershell.layer: root.layer === "rest" ? WlrLayer.Top : WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.page !== "" ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    mask: Region { item: root.bar.shown ? box : null } // hidden: the edge under it brings the bar back

    // the bar is let in, so one click goes from page to page; the on-screen keyboard once the grab has begun
    HyprlandFocusGrab {
        id: grab
        property bool begun: false
        windows: grab.begun && GlobalFocusGrab.keyboard ? [root, root.barWindow, GlobalFocusGrab.keyboard] : [root, root.barWindow]
        onActiveChanged: Qt.callLater(() => { if (grab) grab.begun = grab.active; }) // gone with a change of the setup
        onCleared: root.bar.close()
    }
    Timer { // a grab taken before the surface has its keyboard is given back at once
        running: root.page !== "" && !grab.active
        interval: 100
        onTriggered: grab.active = true
    }
    Connections {
        target: root.bar
        function onPageChanged() { if (root.bar.page === "") grab.active = false }
    }

    Timer {
        running: hover.hovered && !root.summary && root.layer === "rest" && !hover.quiet && !rest.pressed && !Dashboard.open
        interval: 90
        onTriggered: root.summary = true
    }
    Timer {
        running: root.summary && !hover.hovered
        interval: 260
        onTriggered: root.summary = false
    }
    Connections {
        target: Dashboard
        function onOpenChanged() { if (Dashboard.open) root.summary = false }
    }

    readonly property var size: {
        switch (root.layer) {
        case "page": return Qt.size(pages.implicitWidth, pages.implicitHeight)
        case "level": return Qt.size(Math.max(280, root.restWidth), 62)
        case "notice": return Qt.size(notice.implicitWidth, notice.implicitHeight)
        case "summary": return Qt.size(glance.implicitWidth, glance.implicitHeight)
        default: return Qt.size(root.restWidth, Theme.capsuleHeight + 2 * Theme.barTop)
        }
    }

    Item {
        id: stage
        anchors.fill: parent
        transform: Translate { y: root.bar.shown ? 0 : -60; Behavior on y { NumberAnimation { duration: Theme.durationMedium; easing.type: Theme.easing } } }

        RectangularShadow {
            visible: box.height > 60
            anchors.fill: box
            radius: box.bottomLeftRadius
            blur: 30
            offset.y: 6
            color: "#73000000"
        }
        NotchFillet {
            anchors.right: box.left
            anchors.rightMargin: -0.5
            mirrored: true
        }
        NotchFillet {
            anchors.left: box.right
            anchors.leftMargin: -0.5
        }

        Rectangle {
            id: box
            anchors.horizontalCenter: parent.horizontalCenter
            width: root.size.width
            height: root.size.height
            bottomLeftRadius: Math.min(height / 2, 22)
            bottomRightRadius: Math.min(height / 2, 22)
            color: Theme.island
            clip: true

            Behavior on width { NumberAnimation { duration: Theme.durationMorph; easing.type: Theme.easing } }
            Behavior on height { NumberAnimation { duration: Theme.durationMorph; easing.type: Theme.easing } }

            HoverHandler {
                id: hover
                property bool quiet: false // it was just closed under the pointer
                onHoveredChanged: {
                    if (!hover.hovered) hover.quiet = false
                    root.holdNotice()
                }
                Component.onDestruction: DynamicIsland.hold = false // no leave comes when the window goes
            }

            FocusScope {
                id: keys
                anchors.fill: parent
                focus: true
                Keys.onEscapePressed: {
                    hover.quiet = hover.hovered
                    root.bar.close()
                }

                Layer {
                    name: "rest"
                    Rest {
                        id: rest
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: Theme.barTop
                        bar: root.bar
                    }
                }
                Layer {
                    name: "summary"
                    Loader {
                        id: glance
                        anchors.horizontalCenter: parent.horizontalCenter
                        active: root.summary || parent.opacity > 0
                        sourceComponent: Summary { bar: root.bar }
                    }
                }
                Layer {
                    name: "level"
                    Level {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 280
                        height: 62
                        event: root.lastEvent?.slider ? root.lastEvent : null
                    }
                }
                Layer {
                    name: "notice"
                    Notice {
                        id: notice
                        anchors.horizontalCenter: parent.horizontalCenter
                        event: root.lastEvent?.slider ? null : root.lastEvent
                        bar: root.bar
                    }
                }
                Layer {
                    name: "page"
                    Loader {
                        id: pages
                        anchors.horizontalCenter: parent.horizontalCenter
                        active: root.page !== "" || parent.opacity > 0
                        source: root.lastPage !== "" ? `${root.lastPage[0].toUpperCase()}${root.lastPage.slice(1)}Page.qml` : ""
                        onLoaded: arrive.restart()
                        NumberAnimation { id: arrive; target: pages; property: "opacity"; from: 0; to: 1; duration: Theme.durationMedium }
                    }
                }
            }
        }

        NotchOutline {
            shapeLeft: box.x
            shapeRight: box.x + box.width
            shapeHeight: box.height
            radius: box.bottomLeftRadius
        }
    }

    component Layer: Item {
        property string name: ""
        anchors.fill: parent
        opacity: root.layer === name ? 1 : 0
        visible: opacity > 0
        enabled: root.layer === name
        Behavior on opacity { NumberAnimation { duration: Theme.durationFast } }
    }

    Connections { // spoken, as the shared bar does
        target: DynamicIsland
        enabled: root.bar.here
        function onCurrentChanged() {
            const e = DynamicIsland.current
            if (e && e.kind !== "notification") box.Accessible.announce([e.title, e.subtitle].filter(t => t).join(", "))
        }
    }
    Connections {
        target: Notifications
        enabled: root.bar.here
        function onNotify(n) { if (n?.popup) box.Accessible.announce([n.appName, n.summary, Notifications.plainBody(n)].filter(t => t).join(", ")) }
    }
}
