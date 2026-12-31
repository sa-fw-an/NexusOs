// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/nihil/dashboard/NihilDashboard.qml): one sheet of glass out of the bar, its pages down the side.
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.services
import qs.services.core
import qs.services.dashboard
import qs.services.media
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.motion
import qs.modules.common.widgets.states

Scope {
    Component.onCompleted: { Desk.used = true; MediaIsland.hide(); MediaIsland.closed(); }
    Component.onDestruction: { Desk.used = false; Dashboard.closed(); }
    LazyLoader {
        id: keeper
        readonly property bool now: Dashboard.mapped
        activeAsync: Dashboard.built
        onNowChanged: if (now) active = true
        component: PanelWindow {
            id: win
            screen: Screens.screens.find(s => s.name === Dashboard.screenName) ?? ActiveScreen.screen
            readonly property bool open: Dashboard.open
            readonly property var meta: ({
                apps: { icon: "apps", name: Translation.tr("Apps") },
                control: { icon: "tune", name: Translation.tr("Control") },
                today: { icon: "calendar_month", name: Translation.tr("Today") },
                media: { icon: "music", name: Translation.tr("Media") },
                focus: { icon: "timer", name: Translation.tr("Focus") },
                board: { icon: "view_kanban", name: Translation.tr("Board") },
                pins: { icon: "keep", name: Translation.tr("Pins") },
                clipboard: { icon: "clipboard", name: Translation.tr("Clipboard") },
                system: { icon: "monitor_heart", name: Translation.tr("System") },
                wallpapers: { icon: "image", name: Translation.tr("Wallpapers") },
                weather: { icon: "partly_cloudy_day", name: Translation.tr("Weather") }
            })
            // the chosen ones (Settings > Top bar), and one that something else opened, while it is open
            readonly property var pages: Object.keys(meta).filter(p => !Desk.tabs[p] || Dashboard.chosen.includes(Desk.tabs[p]) || p === Desk.page)
            function step(by) { Desk.show(Dashboard.screenName, pages[(pages.indexOf(Desk.page) + by + pages.length) % pages.length]); }
            property real reach: 0
            property real arrive: 0
            onOpenChanged: { if (open) { leaving.stop(); coming.restart(); sheet.forceActiveFocus(); } else { coming.stop(); leaving.restart(); GlobalFocusGrab.removeDismissable(win); } }
            Component.onCompleted: if (open) { coming.start(); sheet.forceActiveFocus(); }
            Component.onDestruction: GlobalFocusGrab.removeDismissable(win)
            Timer { running: win.open; interval: 120; onTriggered: GlobalFocusGrab.addDismissable(win) }
            Connections { target: GlobalFocusGrab; function onDismissed() { Dashboard.hide(); } }
            ParallelAnimation {
                id: coming
                Anim { target: win; property: "reach"; to: 1; type: Anim.EmphasizedDecel; baseDuration: 300 }
                SequentialAnimation {
                    PauseAnimation { duration: Appearance.animation.motion.effect(90) }
                    Anim { target: win; property: "arrive"; to: 1; type: Anim.EmphasizedDecel; baseDuration: 260 }
                }
            }
            SequentialAnimation {
                id: leaving
                ParallelAnimation {
                    Anim { target: win; property: "arrive"; to: 0; type: Anim.FastEffects }
                    Anim { target: win; property: "reach"; to: 0; type: Anim.EmphasizedAccel; baseDuration: 190 }
                }
                ScriptAction { script: Dashboard.closed() }
            }

            visible: open || reach > 0
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "nexus-setup-sheet-blur"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
            anchors.left: true
            implicitWidth: sheet.x + sheet.wide + 40
            implicitHeight: sheet.tall + 80
            mask: Region { item: win.open ? pane : null }

            FocusScope {
                id: sheet
                readonly property real wide: Math.min(1000, (win.screen?.width ?? 1920) - 110)
                readonly property real tall: Math.min(640, (win.screen?.height ?? 1080) - 80)
                readonly property real side: 196
                x: Setups.barPlace === "left" ? 72 : 12
                anchors.verticalCenter: parent.verticalCenter
                width: wide
                height: tall
                Keys.onEscapePressed: { if (Desk.page === "control" && page.item?.kind) page.item.kind = ""; else if (Dashboard.wallPreview !== "") Dashboard.wallPreview = ""; else Dashboard.hide(); }
                Keys.onPressed: e => {
                    const ctrl = e.modifiers & Qt.ControlModifier;
                    if (ctrl && (e.key === Qt.Key_Tab || e.key === Qt.Key_PageDown)) win.step(e.modifiers & Qt.ShiftModifier ? -1 : 1);
                    else if (ctrl && (e.key === Qt.Key_Backtab || e.key === Qt.Key_PageUp)) win.step(-1);
                    else if (e.modifiers & Qt.AltModifier && e.key >= Qt.Key_0 && e.key <= Qt.Key_9) { const p = win.pages[(e.key - Qt.Key_0 + 9) % 10]; if (p) Desk.show(Dashboard.screenName, p); }
                    else return;
                    e.accepted = true;
                }

                Glass { id: pane; width: Math.round(sheet.wide * win.reach); height: sheet.tall; followPointer: true }
                MouseArea { anchors.fill: pane; acceptedButtons: Qt.AllButtons }

                Item {
                    width: pane.width
                    height: pane.height
                    clip: win.reach < 1
                    opacity: win.arrive
                    Item {
                        width: sheet.wide
                        height: sheet.tall
                        x: -8 * (1 - win.arrive)

                        // ---- the pages, the person, the ways out
                        Item {
                            x: 14; y: 14
                            width: sheet.side - 14
                            height: parent.height - 28
                            Rectangle { anchors.right: parent.right; y: 18; width: 1; height: parent.height - 36; gradient: Gradient { GradientStop { position: 0; color: "transparent" } GradientStop { position: 0.2; color: Look.line } GradientStop { position: 0.8; color: Look.line } GradientStop { position: 1; color: "transparent" } } }
                            Column {
                                id: nav
                                y: 6
                                width: parent.width - 14
                                spacing: 2
                                Row {
                                    height: 40
                                    leftPadding: 12
                                    spacing: 12
                                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 17; height: 17; radius: 9; color: "transparent"; border.width: 2; border.color: Look.ink }
                                    Words { anchors.verticalCenter: parent.verticalCenter; text: "NexusOS"; size: 17; font.weight: Font.DemiBold }
                                }
                                Repeater {
                                    model: ScriptModel { values: win.pages }
                                    Item {
                                        id: row
                                        required property string modelData
                                        readonly property var page: win.meta[modelData]
                                        readonly property bool chosen: Desk.page === modelData
                                        readonly property color tone: chosen || spot.containsMouse ? Look.ink : Look.second
                                        width: nav.width; height: Math.min(37, (sheet.tall - 180) / win.pages.length - nav.spacing) // all of them on a low screen too
                                        Wash { anchors.fill: parent; visible: row.chosen || spot.containsMouse; tone: row.chosen ? Qt.alpha(Look.ink, 0.22) : Look.fillHover }
                                        Icon { x: 12; anchors.verticalCenter: parent.verticalCenter; text: row.page.icon; size: 18; color: row.tone }
                                        Words { x: 42; width: parent.width - x - 6; anchors.verticalCenter: parent.verticalCenter; text: row.page.name; font.weight: row.chosen ? Font.DemiBold : Font.Medium; color: row.tone }
                                        MouseArea { id: spot; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Desk.show(Dashboard.screenName, row.modelData) }
                                        FocusRing { show: row.activeFocus }
                                        activeFocusOnTab: true
                                        Keys.onPressed: e => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(e.key) && !e.modifiers) { Desk.show(Dashboard.screenName, row.modelData); e.accepted = true; } }
                                        Accessible.role: Accessible.PageTab
                                        Accessible.name: row.page.name
                                        Accessible.onPressAction: Desk.show(Dashboard.screenName, row.modelData)
                                    }
                                }
                            }
                            Column {
                                anchors { bottom: parent.bottom; bottomMargin: 4 }
                                width: parent.width - 14
                                spacing: 10
                                Row {
                                    leftPadding: 6
                                    spacing: 10
                                    Rectangle {
                                        width: 32; height: 32; radius: 16
                                        color: Look.fillHover
                                        Words { anchors.centerIn: parent; text: SystemInfo.username.charAt(0).toUpperCase(); font.weight: Font.DemiBold }
                                    }
                                    Column {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: nav.width - 54
                                        Words { width: parent.width; text: SystemInfo.username; size: 13; font.weight: Font.Medium }
                                        Words { width: parent.width; text: Translation.tr("Up %1").arg(DateTime.uptime); size: 12; color: Look.third }
                                    }
                                }
                                Row {
                                    spacing: 4
                                    readonly property real slot: (nav.width - 8) / 3
                                    Key { width: parent.slot; icon: "gear"; name: Translation.tr("Settings"); onPressed: { Dashboard.hide(); GlobalStates.settingsRequested(""); } }
                                    Key { width: parent.slot; icon: "lock"; name: Translation.tr("Lock"); onPressed: { Dashboard.hide(); Session.lock(); } }
                                    Key { width: parent.slot; icon: "power"; name: Translation.tr("Power"); onPressed: { Dashboard.hide(); GlobalStates.sessionOpen = true; } }
                                }
                            }
                        }

                        // ---- the page
                        Loader {
                            id: page
                            property string carried: ""
                            readonly property string wanted: Desk.page
                            onWantedChanged: if (win.open) carried = wanted
                            Connections { target: win; function onOpenChanged() { if (win.open) page.carried = page.wanted; } }
                            Component.onCompleted: carried = wanted
                            x: sheet.side + 16
                            y: 20
                            width: sheet.wide - x - 20
                            height: sheet.tall - 40
                            active: win.visible
                            source: carried === "" ? "" : Qt.resolvedUrl("pages/" + Look.cap(carried) + ".qml")
                            onLoaded: { if (item.hasOwnProperty("screen")) item.screen = win.screen; if (item.hasOwnProperty("live")) item.live = Qt.binding(() => win.open && page.carried === page.wanted); come.restart(); }
                            transform: Translate { id: slide }
                            ParallelAnimation {
                                id: come
                                Anim { target: page; property: "opacity"; from: 0; to: 1; type: Anim.SlowEffects }
                                Anim { target: slide; property: "y"; from: 10; to: 0; type: Anim.EmphasizedDecel }
                            }
                        }
                    }
                }
            }
        }
    }
    Connections { // the music page stands in for the media card
        target: MediaIsland
        function onOpenChanged() {
            if (!MediaIsland.open) return;
            const name = MediaIsland.screenName || ActiveScreen.name;
            Qt.callLater(() => { MediaIsland.hide(); MediaIsland.closed(); Desk.flip(name, "media"); });
        }
    }
}
