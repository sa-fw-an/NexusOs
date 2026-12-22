import qs.modules.common.motion
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Page scaffold: title + optional one-line description, then groups.
ContentPage {
    id: root
    property string title: ""
    property string subtitle: ""
    property string backTo: ""   // parent page name for subpages (shows a back link)
    forceWidth: true
    baseWidth: 640
    bottomContentPadding: 48

    // Sticky section header: the title of the group scrolled past stays pinned at the top of the page.
    property string stickyTitle: ""
    function updateSticky() {
        let t = "";
        const kids = Array.from(root.contentData);
        for (const k of kids) {
            if (!k || !k.visible || k.title === undefined || !k.title || k.y === undefined) continue;
            if (k.y + 20 + 8 < root.contentY + 40) t = k.title; // 20 = column top margin, 40 = sticky bar height
        }
        if (t !== root.stickyTitle) root.stickyTitle = t;
    }
    onContentYChanged: root.updateSticky()

    // Tab / Shift+Tab walk the rows, but the page never scrolled, so the focus ring went off screen on long
    // pages. Keep the focused control in view, below the sticky header (GNOME / macOS scroll to the focused control).
    readonly property Item kbFocusItem: root.Window.activeFocusItem
    onKbFocusItemChanged: Qt.callLater(root.revealFocus)
    function revealFocus() {
        const it = root.kbFocusItem;
        if (!it || !root.visible) return;
        let p = it;
        while (p && p !== root.contentItem) p = p.parent;
        if (!p) return;
        const pos = it.mapToItem(root.contentItem, 0, 0);
        const maxY = Math.max(0, root.contentHeight - root.height);
        let y = root.contentY;
        if (pos.y < y + 48) y = pos.y - 48;                                     // 40 px sticky header + margin
        else if (pos.y + it.height > y + root.height - 16) y = pos.y + it.height - root.height + 16;
        y = Math.max(0, Math.min(maxY, y));
        if (Math.abs(y - root.contentY) > 0.5) root.contentY = y;
    }
    property Item stickyBar: null
    function makeSticky() {
        root.stickyBar = Qt.createQmlObject(`import QtQuick
            import qs.modules.common
            import qs.modules.common.motion
            import qs.modules.common.widgets
            Rectangle {
                z: 50
                x: 0; y: 0
                width: parent.width
                height: 40
                color: Appearance.m3colors.m3surfaceContainerLow
                opacity: parent.stickyTitle.length > 0 ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { Anim { type: Anim.FastEffects } }
                StyledText {
                    x: Math.round((parent.width - parent.parent.baseWidth) / 2) + 4
                    anchors.verticalCenter: parent.verticalCenter
                    text: parent.parent.stickyTitle
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnLayer1
                }
                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 1
                    color: Qt.alpha(Appearance.colors.colOnLayer1, 0.08)
                }
            }`, root, "settingsSticky");
    }

    // Staggered entrance of the page's groups (like the clock / lock screen): each child fades and rises in
    // 40 ms after the previous one. Off when motion is reduced (Appearance.motionScale = 0).
    // P2-MS-02/35: lengths and curve from the motion tokens (slowEffects fade, fastSpatial rise, emphasized decelerate).
    Component.onCompleted: { root.makeSticky(); Qt.callLater(root.enter); }
    function enter() {
        const scale = Appearance.motionScale ?? 1;
        if (scale <= 0) return;
        const m = Appearance.animation.motion, curve = Array.from(Appearance.animationCurves.emphasizedDecel).join(", ");
        const kids = Array.from(root.contentData).filter(k => k && k.visible === true && k.opacity !== undefined);
        kids.slice(0, 8).forEach((k, i) => {
            try {
                const anim = Qt.createQmlObject(`import QtQuick
                    SequentialAnimation {
                        property Item target
                        property Translate shift: Translate { y: 14 }
                        PropertyAction { target: target; property: "opacity"; value: 0 }
                        PauseAnimation { duration: ${Math.round(i * 40 * scale)} }
                        ParallelAnimation {
                            NumberAnimation { target: target; property: "opacity"; to: 1; duration: ${m.scaled(m.slowEffects)}; easing.type: Easing.BezierSpline; easing.bezierCurve: [${curve}] }
                            NumberAnimation { target: shift; property: "y"; to: 0; duration: ${m.scaled(m.fastSpatial)}; easing.type: Easing.BezierSpline; easing.bezierCurve: [${curve}] }
                        }
                        onFinished: { target.transform = []; destroy(); }
                    }`, root, "settingsEnter");
                anim.target = k;
                k.transform = [anim.shift];
                anim.start();
            } catch (e) {
                k.opacity = 1;
            }
        });
    }

    ColumnLayout {
        Layout.fillWidth: true
        Layout.topMargin: Appearance.spacing.s
        Layout.bottomMargin: -6
        spacing: Appearance.spacing.xs
        Item {
            visible: root.backTo.length > 0
            Layout.leftMargin: -4
            Layout.bottomMargin: Appearance.spacing.xs
            implicitWidth: backRow.implicitWidth
            implicitHeight: backRow.implicitHeight
            // the back link was mouse-only; Tab reaches it, Space / Enter go back (Alt+Left / Esc too: SettingsApp)
            activeFocusOnTab: visible
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    HyprSettings.navigateTo(root.backTo);
                    event.accepted = true;
                }
            }
            Rectangle {
                anchors.fill: parent
                anchors.margins: -4
                visible: parent.activeFocus
                color: "transparent"
                radius: Appearance.rounding.verysmall
                border.width: 2
                border.color: Appearance.colors.colPrimary
            }
            RowLayout {
                id: backRow
                spacing: Appearance.spacing.xxs
                MaterialSymbol {
                    text: "chevron_left"
                    iconSize: 20
                    color: backMouse.containsMouse ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                }
                StyledText {
                    text: Translation.tr(root.backTo)
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: backMouse.containsMouse ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                }
            }
            MouseArea {
                id: backMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: HyprSettings.navigateTo(root.backTo)
            }
        }
        StyledText {
            Layout.fillWidth: true
            text: root.title
            font.family: Appearance.font.family.title
            font.pixelSize: Appearance.font.pixelSize.title
            font.variableAxes: Appearance.font.variableAxes.title
            color: Appearance.colors.colOnLayer0
        }
        StyledText {
            Layout.fillWidth: true
            visible: root.subtitle.length > 0
            text: root.subtitle
            wrapMode: Text.Wrap
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: Appearance.colors.colSubtext
        }
    }
}
