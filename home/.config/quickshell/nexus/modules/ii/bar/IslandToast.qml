pragma ComponentBehavior: Bound
import qs.services
import qs.services.island
import qs.services.dashboard
import qs.services.shapes
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import qs.services.perfcount
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland

/**
 * NexusOS Dynamic Island event view (services/island/DynamicIsland.qml). The bar pill stretches
 * into a capsule for a moment and settles back: geometry and radius spring out of the pill's
 * rectangle, the badge is an M3 expressive shape that morphs between events (cookie for charging
 * that fills with the battery level, ring for timers, turning cookie while busy), sliders for
 * volume / brightness. Hover keeps it, click runs its action, wheel adjusts volume / brightness.
 */
PanelWindow {
    id: win
    FrameTap { name: "island" } // perfProbe frame counter

    property rect pillRect: Qt.rect(0, 0, 120, 28)
    readonly property var ev: DynamicIsland.current
    property var shownEv: null // last non-null event (kept while collapsing)
    // live events (ev.live === "timer") read the running value, never the snapshot taken when posted
    readonly property bool liveTimer: win.shownEv?.live === "timer" && TimerService.pomodoroRunning
    readonly property real timerFraction: TimerService.pomodoroLapDuration > 0 ? TimerService.pomodoroSecondsLeft / TimerService.pomodoroLapDuration : 0
    readonly property string subtitleText: {
        if (!win.liveTimer) return win.shownEv?.subtitle ?? "";
        const t = Math.max(0, TimerService.pomodoroSecondsLeft);
        return `${Math.floor(t / 60)}:${(t % 60) < 10 ? "0" : ""}${t % 60} ${Translation.tr("left")}`;
    }
    // An event that takes the place of another is there at once, readable from its first frame, and rises the last few pixels:
    // fading the old one out first left the box empty, and dropped every event that came in meanwhile. A slider that is
    // being turned (same kind) only gets its new value. The badge keeps its own morph.
    property real rise: 0
    onEvChanged: {
        if (!ev) return;
        const other = shownEv && shownEv !== ev && !(ev.slider && shownEv.kind === ev.kind);
        shownEv = ev;
        if (other && win.p > 0 && !Appearance.reduceMotion) riseAnim.restart();
    }
    Anim { id: riseAnim; target: win; property: "rise"; from: 6; to: 0; type: Anim.EmphasizedDecel; baseDuration: 200 }

    readonly property real screenW: win.screen?.width ?? 1920
    // the capsule hangs under the bar, centred on the pill; width follows its content (clamped)
    readonly property real capMinW: 240
    readonly property real capMaxW: 400
    readonly property real capW: Math.max(capMinW, Math.min(capMaxW, row.implicitWidth + 8 + 16))
    readonly property real capH: Appearance.room(52)
    // DMS DIsland / macOS live activities, centred on the notch: the capsule settles on the bar's
    // horizontal centre, next to the clock, instead of ~300 px left under the media slot; it still grows
    // out of the pill (the morph travels there)
    readonly property real centreX: screenW / 2
    readonly property real capX: Math.max(8, Math.min(screenW - capW - 8, centreX - capW / 2))
    property bool low: false // over a bar at the bottom
    readonly property real capY: low ? win.implicitHeight - Appearance.sizes.barHeight - 6 - capH : Appearance.sizes.barHeight + 6
    // the pill is given in the window of the bar, which ends where this one does at the bottom
    readonly property real pillY: low ? win.implicitHeight - (Appearance.sizes.barHeight + Appearance.rounding.screenRounding) + win.pillRect.y : win.pillRect.y
    // the surface spans the whole bar width at a fixed height (only the mask follows the capsule), so a
    // pill that moves or changes width while the island is open never resizes / moves the layer surface
    readonly property real winX: 0

    property real p: 0 // 0 = pill, 1 = capsule
    function lerp(a, b, t) { return a + (b - a) * t; }

    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0
    anchors {
        top: !win.low
        bottom: win.low
        left: true
        right: true
    }
    implicitHeight: Appearance.sizes.barHeight + 6 + capH + 24
    WlrLayershell.namespace: "noanim"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region { item: capsule }

    Component.onCompleted: {
        // the event may already be current when this window is created: onEvChanged does not fire for the
        // initial value, which left an empty capsule (only the fallback "info" badge). Take it now.
        if (win.ev) win.shownEv = win.ev;
        if (win.shownEv) openAnim.restart();
        else DynamicIsland.closed(); // nothing to show: unmap instead of opening an empty capsule
    }
    Connections {
        target: DynamicIsland
        function onCurrentChanged() {
            if (DynamicIsland.current) { closeAnim.stop(); if (win.p < 1 && !openAnim.running) openAnim.restart(); }
            else { openAnim.stop(); closeAnim.restart(); }
        }
    }
    // Motion: shared Anim (modules/common/motion/Anim.qml; M3 expressive tokens, obeys reduce motion)
    Anim { id: openAnim; target: win; property: "p"; to: 1; type: Anim.EmphasizedDecel; baseDuration: 260 }
    Anim {
        id: closeAnim
        target: win; property: "p"; to: 0; type: Anim.EmphasizedAccel; baseDuration: 220
        onFinished: DynamicIsland.closed()
    }

    // width follows the event while open
    property real animCapW: capW
    Behavior on animCapW { Anim { type: Anim.EmphasizedDecel; baseDuration: 220 } }

    readonly property color colBadge: {
        switch (shownEv?.accent) {
        case "secondary": return Appearance.colors.colSecondaryContainer;
        case "tertiary": return Appearance.colors.colTertiaryContainer;
        case "error": return Appearance.colors.colErrorContainer;
        default: return Appearance.colors.colPrimaryContainer;
        }
    }
    readonly property color colOnBadge: {
        switch (shownEv?.accent) {
        case "secondary": return Appearance.colors.colOnSecondaryContainer;
        case "tertiary": return Appearance.colors.colOnTertiaryContainer;
        case "error": return Appearance.colors.colOnErrorContainer;
        default: return Appearance.colors.colOnPrimaryContainer;
        }
    }
    readonly property color colStrong: shownEv?.accent === "error" ? Appearance.colors.colError
        : shownEv?.accent === "tertiary" ? Appearance.colors.colTertiary : Appearance.colors.colPrimary
    readonly property color colOnStrong: shownEv?.accent === "error" ? Appearance.colors.colOnError
        : shownEv?.accent === "tertiary" ? Appearance.colors.colOnTertiary : Appearance.colors.colOnPrimary
    readonly property var shapes: [MaterialShape.Shape.Cookie9Sided, MaterialShape.Shape.Cookie12Sided, MaterialShape.Shape.Cookie7Sided,
        MaterialShape.Shape.Cookie4Sided, MaterialShape.Shape.Pentagon, MaterialShape.Shape.Cookie6Sided, MaterialShape.Shape.Clover4Leaf]

    Rectangle {
        id: capsule
        x: win.lerp(win.pillRect.x, win.capX, win.p) - win.winX
        y: win.lerp(win.pillY, win.capY, win.p)
        width: Math.max(1, win.lerp(win.pillRect.width, win.animCapW, win.p))
        height: Math.max(1, win.lerp(win.pillRect.height, win.capH, Math.min(1, win.p)))
        radius: win.lerp(win.pillRect.height / 2, Appearance.rounding.card, Math.min(1, win.p)) // bar pill -> card box
        color: ColorUtils.mix(Appearance.m3colors.m3surfaceContainer, Appearance.colors.colSecondaryContainer, Math.min(1, win.p * 1.6))
        border.width: 1
        border.color: Qt.alpha(Appearance.colors.colOutlineVariant, 0.5 * Math.min(1, win.p * 2)) // colCardBorder, faded in
        clip: true

        HoverHandler {
            onHoveredChanged: DynamicIsland.hold = hovered
            Component.onDestruction: DynamicIsland.hold = false // no leave comes when the window goes
        }
        // the capsule can always be dismissed without acting (NotificationCard: middle click +
        // swipe; DMS DIslandSurface handles Left/Right separately): middle or right click dismisses, a
        // horizontal swipe dismisses, the action runs only from its chip.
        MouseArea {
            id: capMouse
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
            property real startX: 0
            property bool swiped: false
            onPressed: ev => { capMouse.startX = ev.x; capMouse.swiped = false; }
            onPositionChanged: ev => {
                if (!capMouse.swiped && (capMouse.pressedButtons & Qt.LeftButton) && Math.abs(ev.x - capMouse.startX) > 40 && !DynamicIsland.current?.slider) {
                    capMouse.swiped = true;
                    DynamicIsland.dismiss();
                }
            }
            onClicked: ev => {
                if (capMouse.swiped) return;
                const e = DynamicIsland.current;
                if (ev.button === Qt.MiddleButton || ev.button === Qt.RightButton) { DynamicIsland.dismiss(); return; }
                if (e?.kind === "notification") { Dashboard.showNotifications(win.screen?.name); DynamicIsland.dismiss(); }
                else if (!e?.slider) DynamicIsland.dismiss();
            }
            // the bar's scroll rule (ScrollUtils: natural touchpad direction, "up" = more) and one step
            // per notch / ~50 units of touchpad travel
            property real wheelAcc: 0
            onWheel: wheel => {
                const k = DynamicIsland.current?.kind;
                if (k !== "volume" && k !== "brightness") return;
                const step = ScrollUtils.fromTouchpad(wheel) ? 50 : 120;
                const dy = ScrollUtils.valueDelta(wheel);
                if (capMouse.wheelAcc !== 0 && Math.sign(dy) !== Math.sign(capMouse.wheelAcc)) capMouse.wheelAcc = 0;
                capMouse.wheelAcc += dy;
                while (Math.abs(capMouse.wheelAcc) >= step) {
                    const up = capMouse.wheelAcc > 0;
                    capMouse.wheelAcc += up ? -step : step;
                    if (k === "volume") up ? Audio.incrementVolume() : Audio.decrementVolume();
                    else { // this island's own screen
                        const m = Brightness.getMonitorForScreen(win.screen);
                        const mon = m?.available ? m : Brightness.monitors.find(x => x.internal);
                        up ? Brightness.increaseBrightness(mon) : Brightness.decreaseBrightness(mon);
                    }
                }
            }
        }

        RowLayout {
            id: row
            // laid out at its final width from the start and uncovered as the box grows, so the box is never empty and no word
            // is cut and re-cut on the way; it goes with the box when that closes
            x: Appearance.spacing.s
            width: win.animCapW - Appearance.spacing.s - Appearance.spacing.l
            anchors.verticalCenter: parent.verticalCenter
            spacing: Appearance.spacing.m
            opacity: DynamicIsland.current ? 1 : Math.max(0, Math.min(1, win.p / 0.6))

            // ---- badge: always 36 px, 8 px from the capsule's edge ----
            Item {
                id: badge
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: 36
                implicitHeight: 36
                readonly property var e: win.shownEv
                readonly property real liveValue: win.liveTimer ? win.timerFraction : (badge.e?.value ?? 0)
                readonly property real shapeSize: badge.e?.ring === true ? 28 : 36
                Item { // fixed box: every shape is scaled into it, so none sticks out
                    anchors.centerIn: parent
                    width: badge.shapeSize
                    height: badge.shapeSize
                    clip: false
                    MaterialShape {
                        id: badgeShape
                        anchors.fill: parent
                        implicitSize: badge.shapeSize
                        // grows out as a circle, then springs into the event's own shape (morph.js)
                        shape: win.p > 0.96 ? Shapes.forEvent(badge.e) : MaterialShape.Shape.Circle // one shape per meaning (services/shapes)
                        color: win.colBadge
                        Behavior on color { CAnim { baseDuration: 200 } }
                        RotationAnimator on rotation { // busy: the cookie turns
                            from: 0; to: 360; duration: 6000; loops: Animation.Infinite // motion-lint: ignore (busy indicator, off under Reduce motion)
                            running: (badge.e?.value ?? -1) === -2 && win.visible && !Appearance.reduceMotion
                        }
                    }
                    Item { // charging: the cookie fills with the battery level
                        visible: badge.e?.fill === true
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: parent.height * Math.max(0, Math.min(1, badge.e?.value ?? 0))
                        clip: true
                        Behavior on height { Anim { type: Anim.EmphasizedDecel; baseDuration: 600 } }
                        MaterialShape {
                            anchors.bottom: parent.bottom
                            width: badge.shapeSize
                            height: badge.shapeSize
                            implicitSize: badge.shapeSize
                            shape: badgeShape.shape
                            color: win.colStrong
                        }
                    }
                }
                Shape { // timers: a progress ring around a smaller badge, inside the same 36 px box
                    visible: badge.e?.ring === true
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeColor: win.colStrong
                        strokeWidth: 3
                        fillColor: "transparent"
                        capStyle: ShapePath.RoundCap
                        PathAngleArc {
                            centerX: 18; centerY: 18; radiusX: 16.5; radiusY: 16.5
                            startAngle: -90
                            sweepAngle: 360 * Math.max(0, Math.min(1, badge.liveValue))
                        }
                    }
                }
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: badge.e?.icon ?? "info"
                    fill: 1
                    iconSize: badge.e?.ring === true ? 16 : 20
                    // on the charging fill the icon sits on the strong colour
                    color: badge.e?.fill === true && (badge.e?.value ?? 0) > 0.5 ? win.colOnStrong : win.colOnBadge
                }
            }

            // ---- text / slider ----
            ColumnLayout {
                transform: Translate { y: win.rise } // the words only: the badge stays where it is
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                Layout.maximumWidth: win.capMaxW - 8 - 36 - 12 - 16 - (actionChip.visible ? actionChip.implicitWidth + 12 : 0)
                spacing: Appearance.spacing.xxs
                RowLayout {
                    Layout.fillWidth: true
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: win.shownEv?.title ?? ""
                        color: Appearance.colors.colOnLayer2
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        font.variableAxes: Appearance.font.variableAxes.title
                    }
                    StyledText { // the app a notice comes from
                        visible: text !== ""
                        text: (win.shownEv?.more ?? 0) > 0 ? [win.shownEv?.source ?? "", `+${win.shownEv.more}`].filter(t => t !== "").join(" · ") : win.shownEv?.source ?? ""
                        color: Appearance.colors.colOnSurfaceVariant
                        font.pixelSize: Appearance.font.pixelSize.smaller
                    }
                    StyledText { // value at the right for sliders
                        visible: win.shownEv?.slider === true
                        text: win.shownEv?.subtitle ?? ""
                        color: Appearance.colors.colOnSurfaceVariant
                        font.family: Appearance.font.family.numbers
                        font.pixelSize: Appearance.font.pixelSize.smaller
                    }
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: win.shownEv?.slider !== true && win.subtitleText !== "" && win.subtitleText !== win.shownEv?.title
                    elide: Text.ElideRight
                    text: win.subtitleText
                    color: Appearance.colors.colOnSurfaceVariant
                    font.pixelSize: Appearance.font.pixelSize.smaller
                }
                StyledSlider { // the shared slider (Settings), slim for the capsule; drag sets volume / brightness
                    id: capSlider
                    Accessible.name: win.shownEv?.title ?? ""
                    visible: win.shownEv?.slider === true
                    Layout.fillWidth: true
                    Layout.preferredWidth: 200
                    implicitHeight: 18
                    configuration: StyledSlider.Configuration.XS
                    trackWidth: 6
                    trackRadius: 3
                    handleHeight: 18
                    stopIndicatorValues: []
                    from: 0
                    to: 1
                    value: Math.max(0, Math.min(1, win.shownEv?.value ?? 0))
                    highlightColor: win.colStrong
                    trackColor: Appearance.colors.colTrack
                    handleColor: "transparent" // cookie thumb below (clock family), as SettingsSliderRow
                    onMoved: {
                        const k = DynamicIsland.current?.kind;
                        if (k === "volume" && Audio.sink?.audio) Audio.slide(Audio.sink.audio, capSlider.value);
                        else if (k === "brightness") {
                            const m = Brightness.getMonitorForScreen(win.screen);
                            const mon = m?.available ? m : Brightness.monitors.find(x => x.internal);
                            mon?.setBrightness(Math.max(0.01, capSlider.value));
                        }
                    }
                    MaterialShape {
                        shape: MaterialShape.Shape.Cookie9Sided
                        implicitSize: capSlider.pressed ? 18 : 14
                        color: win.colStrong
                        x: capSlider.leftPadding + capSlider.shownPosition * capSlider.effectiveDraggingWidth - width / 2
                        y: (capSlider.height - height) / 2
                        Behavior on implicitSize {
                            Anim { type: Anim.StandardSmall }
                        }
                    }
                }
            }

            // ---- action chip ----
            Rectangle {
                id: actionChip
                Accessible.role: Accessible.Button
                Accessible.name: actionText.text
                Accessible.onPressAction: DynamicIsland.runAction()
                Layout.alignment: Qt.AlignVCenter
                visible: !!win.shownEv?.action
                implicitHeight: 28
                implicitWidth: actionText.implicitWidth + 24
                radius: Appearance.rounding.verysmall // a Settings button, not a pill
                // hover / pressed state layers like SettingsButton (8 % / 16 % of the on-colour)
                color: chipMouse.pressed ? ColorUtils.mix(win.colOnStrong, win.colStrong, 0.16)
                    : chipMouse.containsMouse ? ColorUtils.mix(win.colOnStrong, win.colStrong, 0.08) : win.colStrong
                StyledText {
                    id: actionText
                    anchors.centerIn: parent
                    text: win.shownEv?.action?.label ?? ""
                    color: win.colOnStrong
                    font.pixelSize: Appearance.font.pixelSize.smaller
                }
                MouseArea {
                    id: chipMouse
                    anchors.fill: parent
                    anchors.margins: -4
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: DynamicIsland.runAction()
                }
            }
        }
    }
}
