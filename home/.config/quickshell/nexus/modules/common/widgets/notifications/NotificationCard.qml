import qs.modules.common
import qs.modules.common.act
import qs.modules.common.motion
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.common.widgets.notifications.reply
import qs.modules.ii.background.widgets.place
import qs.services
import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Notifications
import qs.modules.common.themeicons

/**
 * NexusOS notification card (clock language), shared by the popups and the Dashboard list.
 *
 *   NotificationCard { width: 400; notif: someNotif }            // a Notifications.Notif object
 *   NotificationCard { width: 400; notif: n; popup: true; stackCount: 2; onStackClicked: ... }
 *
 * - app icon in a cookie (error container when urgent), app name and relative time, title, body (markup stripped,
 *   links open), image thumbnail, a progress bar for download-type notifications (hint "value" 0..100),
 *   inline actions as pill buttons (the "default" action is the card click)
 * - swipe left/right to dismiss (spring back if not far enough), middle click dismisses, close button on hover
 * - popup: true pauses the timeout while hovered and draws the elevated style; stackCount > 0 shows the
 *   cards of the same app stacked behind (click the "N more" chip -> stackClicked)
 * - nothing animates and the clock timer stops while the card is not visible
 */
Item {
    id: root
    // the card names itself (app, title, body) for Orca's review of the pop-up / list
    Accessible.role: Accessible.Notification
    Accessible.name: [root.notif?.appName ?? "", root.notif?.summary ?? ""].filter(s => !!s).join(": ")
    Accessible.description: Notifications.bodyLines(root.notif)
    property var notif: null
    property bool popup: false
    property int stackCount: 0               // more notifications from the same app behind this one
    property bool showAppHeader: true
    // a long body can be read in full (end-4 NotificationItem `expanded`, caelestia
    // Notification.qml expanded state): the chevron shows when the body is cut, or while expanded
    property bool expanded: false
    property bool menuOpen: false // right-click menu: Copy text, Mute app, Dismiss
    signal stackClicked()
    signal dismissed()

    // a reminder is sent as critical to stay up and pass Do Not Disturb; it isn't an alarm, so no error colours
    readonly property bool urgent: parseInt(notif?.urgency ?? "1") >= NotificationUrgency.Critical && !(notif?.nexusReminder ?? false)
    readonly property bool replying: root.popup && root.notif !== null && Notifications.replyingId === root.notif.notificationId
    readonly property var buttons: (root.popup && (root.notif?.canReply ?? false) ? [{ "identifier": "inline-reply", "text": Translation.tr("Reply") }] : [])
        .concat((notif?.actions ?? []).filter(a => a.identifier !== "default" && (a.text ?? "") !== ""))
    readonly property var defaultAction: (notif?.actions ?? []).find(a => a.identifier === "default") ?? null
    readonly property int progress: notif?.progress ?? -1
    readonly property string bodyText: NotificationUtils.processNotificationBody(notif?.body ?? "", notif?.appName || notif?.summary || "")
                                           .replace(/\n/g, "<br/>")
    readonly property string iconSource: {
        const a = notif?.appIcon ?? "";
        if (a.startsWith("material:")) return "";
        if (a.startsWith("/")) return FileUtils.fileUrl(a); // a bare path would be looked up inside the shell (snapd sends its icon this way)
        if (a.startsWith("file:") || a.startsWith("image:")) return a;
        // the app's own icon (caelestia: Quickshell.iconPath(appIcon)); desktop entries may give an
        // absolute path (kitty: /usr/lib/kitty/logo/kitty.png), which iconPath would turn into a bad qrc: URL
        const entryIcon = DesktopEntries.heuristicLookup(notif?.appName ?? "")?.icon ?? "";
        // libnotify (notify-send -i NAME) sends the icon as the "image-path" hint with an empty app_icon; Quickshell
        // turns it into image://icon/NAME. That is the app's icon, not a picture (DMS/mako: icon slot): try it as is,
        // then through its desktop entry (com.microsoft.VSCode -> Icon=vscode).
        const hintIcon = root.imageIsIcon && !root.imageIsPicture ? root.imageIconName : "";
        const hintEntryIcon = hintIcon ? (DesktopEntries.heuristicLookup(hintIcon)?.icon ?? "") : "";
        for (const name of [a, hintIcon, hintEntryIcon, entryIcon]) {
            if (!name) continue;
            if (name.startsWith("/")) return FileUtils.fileUrl(name);
            const p = ThemeIcons.path(name, true);
            if (p) return p;
        }
        return "";
    }
    // An "image-path" hint that is an icon name arrives as image://icon/<name> (libnotify's notify-send -i, VS Code
    // with its desktop id com.microsoft.VSCode, which no theme has: "Could not load icon" / a magenta square).
    // It is the sender's icon: it goes in the icon cookie above (iconSource), never in the picture slot.
    readonly property bool imageIsIcon: (notif?.image ?? "").startsWith("image://icon/")
    readonly property string imageIconName: {
        if (!root.imageIsIcon) return "";
        const name = notif.image.slice(13);
        if (name === (notif.nexusFile ?? "")) return name; // "%" and "?" are part of a file's name
        try { return decodeURIComponent(name.split("?")[0]); } catch (e) { return name; }
    }
    readonly property string symbolName: [notif?.appIcon ?? "", root.imageIconName].find(n => n.startsWith("material:"))?.slice(9) ?? "" // notify-send -i sends it as the picture
    // our file notifications (screenshots, recordings) send the picture as an absolute path: a thumbnail, not an icon
    readonly property bool imageIsPicture: imageIsIcon && imageIconName.startsWith("/") && (notif?.nexusFile ?? "") !== ""
    readonly property string imageSource: imageIsPicture ? FileUtils.fileUrl(imageIconName) : imageIsIcon ? "" : (notif?.image ?? "")
    // progress said once: a body that is only the percentage is hidden (the bar shows it);
    // a body with real text keeps it and the bar drops its label
    readonly property bool bodyIsProgress: progress >= 0
        && /^\s*\d{1,3}(\.\d+)?\s*%?\s*$/.test(bodyText.replace(/<[^>]*>/g, ""))

    readonly property int pad: 14
    // ghost cards behind the stack: popups only. In a list (Dashboard) the "+N" chip says it, like caelestia's
    // NotifGroupList (no ghosts); ghosts there read as a broken bar under a height-limited card
    property bool stackGhosts: popup
    readonly property int stackDepth: stackGhosts ? Math.min(2, stackCount) : 0
    implicitHeight: box.height + stackDepth * 8

    // -------- swipe to dismiss
    property real dx: 0
    property bool dragging: false
    property bool leaving: false
    Behavior on dx {
        enabled: !root.dragging && !root.leaving && !Appearance.reduceMotion
        Anim { type: Anim.EmphasizedDecel; baseDuration: 220 } // back home, no overshoot
    }
    Anim { // shared motion (modules/common/motion/Anim.qml): accelerate off the edge
        id: flyOut
        target: root; property: "dx"
        type: Anim.EmphasizedAccel
        property bool discardAfter: true
        onFinished: if (discardAfter) root.discardNow()
    }
    // a popup timing out slides off the same way, but stays in the history (no discard)
    Connections {
        target: root.popup ? root.notif : null
        function onExitingChanged() {
            if (!root.notif?.exiting) { // it got something new to say while it left
                if (!root.leaving || !root.notif?.popup || flyOut.running) return;
                leaveAnim.stop();
                root.leaving = false;
                enterAnim.restart();
                return;
            }
            if (root.leaving) return;
            root.leaving = true;
            enterAnim.stop();
            leaveAnim.restart();
        }
    }
    // A new popup comes in from the right edge: a short slide and a fade, at its final size; a timed-out one leaves
    // the same way. A card re-created for a grown stack is already on screen and just shows.
    property real appear: 1 // opacity
    property real slide: 0  // px to the right of its place
    readonly property int slideFrom: 32
    ParallelAnimation {
        id: enterAnim
        Anim { target: root; property: "appear"; to: 1; type: Anim.DefaultEffects }
        Anim { target: root; property: "slide"; to: 0; type: Anim.StandardSmall; baseDuration: 220; curve: Appearance.animationCurves.expressiveEffects }
    }
    ParallelAnimation {
        id: leaveAnim
        Anim { target: root; property: "appear"; to: 0; type: Anim.DefaultEffects; baseDuration: 150; curve: [0.3, 0.3, 0.7, 1, 1, 1] }
        Anim { target: root; property: "slide"; to: root.slideFrom; type: Anim.EmphasizedAccel; baseDuration: 150 }
    }
    function dismiss(dir) {
        if (leaving) return;
        enterAnim.complete();
        leaving = true;
        flyOut.discardAfter = true;
        flyOut.to = (dir < 0 ? -1 : 1) * (width + 48);
        flyOut.restart();
    }
    function discardNow() {
        root.dismissed();
        if (root.notif) Notifications.discardNotification(root.notif.notificationId);
    }

    Component.onCompleted: {
        if (!popup || stackCount !== 0) return;
        appear = 0;
        slide = Appearance.reduceMotion ? 0 : slideFrom;
        enterAnim.restart();
    }

    // -------- relative time ("now", "5 m" ...), ticking only while visible
    property double now: Date.now()
    Timer {
        interval: 30000; repeat: true; triggeredOnStart: true // shown again after an hour, it said "now"
        running: root.visible && root.notif !== null
        onTriggered: root.now = Date.now()
    }
    // "now", "5m", "2h", "Yesterday", the weekday within a week, then "3 Dec" ("3 Dec 2025" from another year),
    // like GNOME's message list / macOS Notification Centre
    readonly property string timeText: {
        if (!root.notif || !root.notif.time) return "";
        const d = new Date(root.notif.time), now = new Date(root.now), diff = now.getTime() - d.getTime();
        if (diff < 60000) return Translation.tr("now");
        if (d.toDateString() === now.toDateString())
            return diff < 3600000 ? Translation.tr("%1m").arg(Math.floor(diff / 60000)) : Translation.tr("%1h").arg(Math.floor(diff / 3600000));
        const y = new Date(now); y.setDate(y.getDate() - 1); // calendar day, not 24 h (23/25 h DST days)
        if (d.toDateString() === y.toDateString()) return Translation.tr("Yesterday");
        if (diff < 6 * 86400000) return Qt.locale().dayName(d.getDay(), Locale.LongFormat);
        return Qt.locale().toString(d, d.getFullYear() === now.getFullYear() ? "d MMM" : "d MMM yyyy");
    }

    // pause the popup timeout while the pointer is on the card
    readonly property bool hovered: cardMouse.containsMouse || closeMouse.containsMouse || actionsHovered || menuHovered
    // the area under the pointer, not a yes or no: going from one button to the next, the new one can say "here" before the old one says "left"
    property Item buttonUnder: null
    property Item menuUnder: null
    readonly property bool actionsHovered: root.buttonUnder !== null
    // Like a GNOME / macOS context menu, the right-click menu closes when the pointer leaves the card for 0.6 s and
    // when the card is hidden; it does not hold the timeout by itself.
    readonly property bool menuHovered: root.menuUnder !== null
    Timer {
        interval: 600
        running: root.menuOpen && !cardMouse.containsMouse && !root.menuHovered && !root.actionsHovered
        onTriggered: root.menuOpen = false
    }
    onVisibleChanged: if (!visible) menuOpen = false
    onHoveredChanged: {
        if (!popup || !notif) return;
        if (hovered) Notifications.pauseTimeout(notif.notificationId);
        else Notifications.resumeTimeout(notif.notificationId);
    }
    // replaced by a newer one while the pointer was on it: its time runs on
    Component.onDestruction: if (popup && notif && hovered) Notifications.resumeTimeout(notif.notificationId)

    // stacked cards of the same app behind this one
    Repeater {
        model: root.stackDepth
        Rectangle {
            required property int index
            z: -1 - index
            x: root.dx + root.slide + 10 * (index + 1)
            width: root.width - 20 * (index + 1)
            y: box.height - 24 + 8 * (index + 1)
            height: 24
            radius: Appearance.rounding.card
            color: ColorUtils.mix(root.popup ? Appearance.m3colors.m3surfaceContainerHighest : Appearance.colors.colLayer3, Appearance.m3colors.m3background, 0.85 - 0.25 * index)
            border.width: 1
            border.color: ColorUtils.transparentize(Appearance.colors.colOutlineVariant, 0.3)
            opacity: root.appear * (1 - Math.min(1, Math.abs(root.dx) / root.width))
        }
    }

    Rectangle {
        id: box
        x: root.dx + root.slide
        width: root.width
        // grows while the right-click menu is open: a 1-line card is shorter than the menu, which then
        // hung out of the card, outside the popup window's input mask (its lower rows could not be clicked)
        height: Math.max(content.height + root.pad * 2, root.menuOpen ? cardMenu.height + 12 : 0)
        radius: Appearance.rounding.card // the shared card token (Settings group)
        opacity: root.appear * (1 - 0.8 * Math.min(1, Math.abs(root.dx) / Math.max(1, root.width)))
        // popups float over anything: opaque surface roles (the theme's layer colours carry transparency)
        readonly property color base: root.popup ? Appearance.m3colors.m3surfaceContainerHigh : Appearance.colors.colLayer2
        color: root.urgent ? ColorUtils.mix(base, Appearance.m3colors.m3errorContainer, 0.75) : base
        border.width: 1
        border.color: root.urgent ? ColorUtils.transparentize(Appearance.m3colors.m3error, 0.4)
                                  : Appearance.colors.colCardBorder

        // card body: click = default action (or just hide the popup), drag = swipe, middle click = dismiss
        MouseArea {
            id: cardMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
            cursorShape: root.dragging ? Qt.ClosedHandCursor : root.popup || root.defaultAction || expandBtn.visible ? Qt.PointingHandCursor : Qt.ArrowCursor
            property bool moved: false
            onPressed: ev => { if (pressedButtons === ev.button) moved = false; }
            Grab {
                id: swipe
                area: cardMouse
                space: root
                along: Qt.Horizontal
                threshold: 8
                property real from: 0 // taken while it was still gliding back
                property real lastX: 0
                property double lastT: 0
                property real vel: 0
                onDownChanged: if (down) { from = root.dx; lastX = px; lastT = Date.now(); vel = 0; }
                onStarted: { root.dragging = true; cardMouse.moved = true; }
                onMoved: {
                    const t = Date.now();
                    if (t > lastT) vel = 0.6 * vel + 0.4 * (px - lastX) / (t - lastT);
                    lastX = px; lastT = t;
                    root.dx = from + px - startX;
                }
                onDropped: {
                    root.dragging = false;
                    // the speed at the moment of letting go counts, and only outwards: held still first = no flick, pushed back = keep it
                    const v = Date.now() - lastT > 70 ? 0 : vel * Math.sign(root.dx);
                    if (v > -0.4 && Math.abs(root.dx) > root.width * 0.35 || v > 1.1) root.dismiss(root.dx);
                    else root.dx = 0;   // glide back
                }
                onCancelled: { root.dragging = false; root.dx = 0; }
            }
            onClicked: ev => {
                if (moved || swipe.swallow) return;
                if (ev.button === Qt.MiddleButton) { root.dismiss(1); return; }
                if (!root.notif) return;
                if (ev.button === Qt.RightButton) { // context menu at the pointer
                    const p = mapToItem(box, ev.x, ev.y);
                    cardMenu.x = Math.max(6, Math.min(box.width - cardMenu.width - 6, p.x));
                    cardMenu.y = Math.max(6, Math.min(box.height - cardMenu.height - 6, p.y));
                    root.menuOpen = true;
                    return;
                }
                if (root.menuOpen) { root.menuOpen = false; return; }
                if (root.replying) return;
                if (root.defaultAction) Notifications.attemptInvokeAction(root.notif.notificationId, "default");
                else if (root.popup) Notifications.timeoutNotification(root.notif.notificationId);
                else if (expandBtn.visible) root.expanded = !root.expanded; // in a list: nothing to open, so show the whole text
            }
        }

        Item {
            id: content
            x: root.pad; y: root.pad
            width: parent.width - root.pad * 2
            height: Math.max(cookie.height, textCol.height, thumb.visible ? thumb.height : 0)

            // app icon in a cookie
            StillCookie {
                id: cookie
                anchors.left: parent.left
                implicitSize: 44
                color: root.urgent ? Appearance.m3colors.m3errorContainer : Appearance.colors.colPrimaryContainer
                rotation: root.urgent ? 15 : 0
                IconImage {
                    id: appIcon
                    anchors.centerIn: parent
                    implicitSize: 26
                    rotation: -cookie.rotation
                    source: root.iconSource
                    visible: root.iconSource !== "" && status !== Image.Error
                    asynchronous: true
                }
                MaterialSymbol {
                    anchors.centerIn: parent
                    rotation: -cookie.rotation
                    visible: !appIcon.visible
                    text: root.urgent ? "priority_high"
                        : root.symbolName !== "" ? root.symbolName
                        : NotificationUtils.findSuitableMaterialSymbol(root.notif?.summary ?? "")
                    iconSize: 22
                    color: root.urgent ? Appearance.m3colors.m3onErrorContainer : Appearance.colors.colOnPrimaryContainer
                }
            }

            Column {
                id: textCol
                anchors.left: cookie.right
                anchors.leftMargin: 12
                width: content.width - cookie.width - 12 - (thumb.visible ? thumb.width + 12 : 0)
                spacing: Appearance.spacing.xs

                // app name · time                                   [x]
                Item {
                    visible: root.showAppHeader
                    width: parent.width
                    height: Appearance.room(18)
                    StyledText {
                        anchors.left: parent.left
                        anchors.right: expandBtn.visible ? expandBtn.left : moreChip.visible ? moreChip.left : closeBtn.left; anchors.rightMargin: Appearance.spacing.s
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight
                        text: (root.notif?.appName || Translation.tr("Notification")) + (root.timeText ? "  ·  " + root.timeText : "")
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                    }
                    // "N more" from the same app: expands the group
                    Rectangle {
                        id: moreChip
                        visible: root.stackCount > 0
                        anchors.right: closeBtn.left; anchors.rightMargin: Appearance.spacing.s
                        anchors.verticalCenter: parent.verticalCenter
                        height: Appearance.room(22)
                        width: moreText.implicitWidth + 16
                        radius: Appearance.rounding.unsharpenmore
                        color: moreMouse.containsPress ? Appearance.colors.colSecondaryContainerActive : moreMouse.containsMouse ? Appearance.colors.colSecondaryContainerHover : Appearance.colors.colSecondaryContainer
                        StyledText {
                            id: moreText
                            anchors.centerIn: parent
                            text: `+${root.stackCount}` // compact: the app name keeps the room
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            font.weight: Font.Medium
                            color: Appearance.colors.colOnSecondaryContainer
                        }
                        MouseArea {
                            id: moreMouse
                            anchors.fill: parent; anchors.margins: -3
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onContainsMouseChanged: if (containsMouse) root.buttonUnder = moreMouse; else if (root.buttonUnder === moreMouse) root.buttonUnder = null
                            onClicked: root.stackClicked()
                            Accessible.role: Accessible.Button
                            Accessible.name: Translation.tr("%1 more from %2 · show all").arg(root.stackCount).arg(root.notif?.appName || Translation.tr("this app"))
                            Accessible.onPressAction: root.stackClicked()
                        }
                        PopupToolTip {
                            extraVisibleCondition: moreMouse.containsMouse
                            text: Translation.tr("%1 more from %2 · show all").arg(root.stackCount).arg(root.notif?.appName || Translation.tr("this app"))
                        }
                    }
                    Rectangle { // show the whole body
                        id: expandBtn
                        visible: (bodyLabel.visible && bodyLabel.truncated) || summaryLabel.truncated || root.expanded // a cut summary too
                        anchors.right: moreChip.visible ? moreChip.left : closeBtn.left; anchors.rightMargin: Appearance.spacing.s
                        anchors.verticalCenter: parent.verticalCenter
                        width: 22; height: 22; radius: Appearance.rounding.verysmall // Settings icon button, not a circle
                        color: expandMouse.containsPress ? Appearance.colors.colLayer4Active : expandMouse.containsMouse ? Appearance.colors.colLayer4Hover : "transparent"
                        MaterialSymbol { // caelestia Notification.qml expandBtn - one chevron that turns over
                            anchors.centerIn: parent
                            text: "expand_more"; iconSize: 18
                            rotation: root.expanded ? 180 : 0
                            Behavior on rotation { Anim { type: Anim.FastSpatial } }
                            color: Appearance.colors.colOnLayer3
                        }
                        MouseArea {
                            id: expandMouse
                            anchors.fill: parent; anchors.margins: -4
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onContainsMouseChanged: if (containsMouse) root.buttonUnder = expandMouse; else if (root.buttonUnder === expandMouse) root.buttonUnder = null
                            onClicked: root.expanded = !root.expanded
                            Accessible.role: Accessible.Button
                            Accessible.name: root.expanded ? Translation.tr("Show less") : Translation.tr("Show more")
                            Accessible.onPressAction: root.expanded = !root.expanded
                        }
                        PopupToolTip {
                            extraVisibleCondition: expandMouse.containsMouse
                            text: root.expanded ? Translation.tr("Show less") : Translation.tr("Show more")
                        }
                    }
                    Rectangle {
                        id: closeBtn
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: 22; height: 22; radius: Appearance.rounding.verysmall // not a circle
                        opacity: root.hovered ? 1 : 0
                        visible: opacity > 0
                        Behavior on opacity { Anim { type: Anim.FastEffects } }
                        color: closeMouse.containsPress ? ColorUtils.over(Appearance.colors.colLayer4, Appearance.colors.colLayer4Active) : closeMouse.containsMouse ? ColorUtils.over(Appearance.colors.colLayer4, Appearance.colors.colLayer4Hover) : Appearance.colors.colLayer4
                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: "close"; iconSize: 16
                            color: Appearance.colors.colOnLayer3
                        }
                        MouseArea {
                            id: closeMouse
                            anchors.fill: parent; anchors.margins: -4
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.dismiss(1)
                            Accessible.role: Accessible.Button
                            Accessible.name: Translation.tr("Dismiss")
                            Accessible.onPressAction: root.dismiss(1)
                        }
                    }
                }
                StyledText {
                    id: summaryLabel
                    width: parent.width
                    visible: text !== ""
                    text: root.notif?.summary ?? ""
                    // one line, the whole summary once the card is expanded
                    wrapMode: Text.Wrap
                    maximumLineCount: root.expanded ? 6 : 1
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnLayer2
                }
                StyledText {
                    id: bodyLabel
                    width: parent.width
                    visible: root.bodyText !== "" && !root.bodyIsProgress
                    text: root.bodyText
                    textFormat: Text.StyledText
                    wrapMode: Text.Wrap
                    maximumLineCount: root.expanded ? 1000 : root.popup ? 3 : 4
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: Appearance.colors.colOnLayer1
                    onLinkActivated: link => {
                        if (!/^file:\/\/\//i.test(link)) return Act.web(link);
                        let path = link.slice(7); // shown in its folder, not opened
                        try { path = decodeURIComponent(path); } catch (e) {} // a "%" of its own
                        Act.launch(["nautilus", "--select", path], Translation.tr("Couldn't show %1").arg(path.replace(/^.*\//, "")));
                    }
                }
                // progress (download-type notifications send the "value" hint)
                Item {
                    visible: root.progress >= 0
                    width: parent.width
                    height: Appearance.room(22)
                    Rectangle {
                        id: track
                        anchors.left: parent.left
                        anchors.right: pct.visible ? pct.left : parent.right
                        anchors.rightMargin: pct.visible ? 10 : 0
                        anchors.verticalCenter: parent.verticalCenter
                        height: 6; radius: Appearance.rounding.unsharpen // a flat bar, not a capsule
                        color: Appearance.colors.colSecondaryContainer
                        Rectangle {
                            anchors.left: parent.left
                            height: parent.height; radius: Appearance.rounding.unsharpen
                            width: parent.width * Math.max(0, Math.min(100, root.progress)) / 100
                            color: Appearance.colors.colPrimary
                            Behavior on width { enabled: root.visible && !Appearance.reduceMotion; Anim { type: Anim.StandardSmall } }
                        }
                    }
                    StyledText {
                        id: pct
                        visible: root.bodyIsProgress || root.bodyText === ""
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.progress + "%"
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        font.weight: Font.Medium
                        color: Appearance.colors.colSubtext
                    }
                }
                Loader { // the reply line takes the place of the buttons
                    active: root.replying
                    visible: active
                    width: parent.width
                    sourceComponent: ReplyField { notif: root.notif }
                }
                // actions as Settings buttons (flat box, radius verysmall)
                // caelestia Notification.qml ButtonRow (fillWidth) - one or two actions share the row in
                // equal widths, so the row reads as one control; three or more keep their natural widths and wrap
                Flow {
                    id: actionFlow
                    anchors.left: parent.left
                    readonly property bool equal: root.buttons.length > 0 && root.buttons.length <= 2
                    readonly property real equalWidth: (width - spacing * (root.buttons.length - 1)) / Math.max(1, root.buttons.length)
                    visible: root.buttons.length > 0 && !root.replying
                    // below the thumbnail the row uses its column too, so Open / Edit / Show in Files / Delete fit on one line
                    width: parent.width + (thumb.visible && y >= thumb.height ? thumb.width + 12 : 0)
                    spacing: Appearance.spacing.s
                    topPadding: Appearance.spacing.xs
                    Repeater {
                        model: root.buttons
                        Rectangle {
                            id: pill
                            required property var modelData
                            required property int index
                            height: Appearance.sizes.controlHeight - 2
                            width: actionFlow.equal ? actionFlow.equalWidth : Math.min(textCol.width, label.implicitWidth + 28)
                            radius: Appearance.rounding.verysmall
                            readonly property bool primary: index === 0
                            color: primary ? (pillMouse.pressed ? Appearance.colors.colPrimaryActive : pillMouse.containsMouse ? Appearance.colors.colPrimaryHover : Appearance.colors.colPrimary)
                                           : (pillMouse.pressed ? Appearance.colors.colSecondaryContainerActive : pillMouse.containsMouse ? Appearance.colors.colSecondaryContainerHover : Appearance.colors.colSecondaryContainer)
                            Behavior on color { CAnim { baseDuration: 120 } }
                            StyledText {
                                id: label
                                anchors.centerIn: parent
                                width: Math.min(implicitWidth, parent.width - 28)
                                elide: Text.ElideRight
                                text: pill.modelData.text
                                font.pixelSize: Appearance.font.pixelSize.smallie
                                font.weight: Font.Medium
                                color: pill.primary ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSecondaryContainer
                            }
                            MouseArea {
                                id: pillMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onContainsMouseChanged: if (containsMouse) root.buttonUnder = pillMouse; else if (root.buttonUnder === pillMouse) root.buttonUnder = null
                                function run(): void { if (root.notif) Notifications.attemptInvokeAction(root.notif.notificationId, pill.modelData.identifier); }
                                onClicked: run()
                                Accessible.role: Accessible.Button
                                Accessible.name: pill.modelData.text
                                Accessible.onPressAction: run()
                            }
                        }
                    }
                }
            }

            // image thumbnail
            ClippingRectangle {
                id: thumb
                anchors.right: parent.right
                width: 64; height: 64
                radius: Appearance.rounding.verysmall
                color: Appearance.colors.colLayer3
                visible: root.imageSource !== "" && thumbImg.status !== Image.Error
                Image {
                    id: thumbImg
                    anchors.fill: parent
                    source: root.imageSource
                    fillMode: Image.PreserveAspectCrop
                    sourceSize: Qt.size(128, 128)
                    asynchronous: true
                    cache: false
                }
            }
        }

        // right-click menu (Settings menu look: surfaceContainer, radius 12, outline border)
        Rectangle {
            id: cardMenu
            visible: root.menuOpen
            z: 10
            width: 200
            height: menuCol.implicitHeight + 8
            radius: Appearance.rounding.small
            color: Appearance.m3colors.m3surfaceContainerHighest
            border.width: 1
            border.color: ColorUtils.transparentize(Appearance.colors.colOutlineVariant, 0.5)
            readonly property var items: [
                { icon: "content_copy", label: Translation.tr("Copy text"), act: () => Quickshell.clipboardText = Notifications.plainText(root.notif) },
                ...Notifications.muteEntries(root.notif?.appName ?? ""), // for 1 h / 4 h / always
                { icon: "close", label: Translation.tr("Dismiss"), act: () => root.dismiss(1) }
            ]
            function run(entry) {
                root.menuOpen = false;
                entry.act();
            }
            Column {
                id: menuCol
                x: 4; y: 4
                width: parent.width - 8
                Repeater {
                    model: cardMenu.items
                    Rectangle {
                        required property var modelData
                        readonly property bool isHeader: modelData.header !== undefined // the app a mute acts on
                        width: menuCol.width
                        height: isHeader ? 28 : 36
                        radius: Appearance.rounding.verysmall
                        color: !isHeader && itemMouse.containsPress ? Appearance.colors.colLayer1Active : !isHeader && itemMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
                        MaterialSymbol {
                            x: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.icon ?? ""; iconSize: 18
                            color: Appearance.colors.colOnLayer1
                        }
                        StyledText {
                            x: parent.isHeader ? 10 : 38
                            width: parent.width - x - 8
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                            text: modelData.header ?? modelData.label
                            font.pixelSize: parent.isHeader ? Appearance.font.pixelSize.smaller : Appearance.font.pixelSize.small
                            font.weight: parent.isHeader ? Font.Medium : Font.Normal
                            color: parent.isHeader ? Appearance.colors.colSubtext : Appearance.colors.colOnLayer1
                        }
                        MouseArea {
                            id: itemMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: parent.isHeader ? Qt.ArrowCursor : Qt.PointingHandCursor
                            onContainsMouseChanged: if (containsMouse) root.menuUnder = itemMouse; else if (root.menuUnder === itemMouse) root.menuUnder = null
                            onClicked: if (!parent.isHeader) cardMenu.run(modelData)
                            Accessible.role: parent.isHeader ? Accessible.StaticText : Accessible.MenuItem
                            Accessible.name: modelData.header ?? modelData.label
                            Accessible.onPressAction: if (!parent.isHeader) cardMenu.run(modelData)
                        }
                    }
                }
            }
        }
    }
}
