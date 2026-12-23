// SPDX-License-Identifier: MIT
// Adapted from duxlabs-dev/dux-shell (DankMaterialShell) @ 3975356d2919ac06780d3447e895e84b56b26be3:
// quickshell/Modules/Dock/DockWindowPreview.qml (card, tiles, latched shape, "+N") and
// Modules/SurfaceWidgets/ApplicationStrip.qml (hover settle / linger). Copyright (c) Avenge Media LLC, MIT licence.
// Provenance: ~/.config/nexusos/CREDITS.md.
// NexusOS changes: drawn inside the dock surface (as DockMenu), a flat card without blur; one still per window,
// live only for the tile under the pointer; tiles are keyed by window; only open windows are ever captured.
pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.motion
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets

Item {
    id: root
    required property var dock      // the dock window
    required property var dockRoot  // Dock.qml's scope (running windows, icons, actions)
    property bool blocked: false    // menu open, drag, hidden, locked

    property string key: ""         // dock item whose windows are shown ("" = closed)
    property string shownKey: ""    // the same, kept until the fade-out has ended
    readonly property bool open: key !== ""
    // from here up to the dock's own input area, so the pointer can travel between the two
    readonly property bool containsMouse: cardHover.hovered || bridgeArea.containsMouse
    readonly property Item hitItem: hit

    // ---------------------------------------------------------------- hover (settle, then follow the pointer)
    property string pressedKey: ""  // clicked: stays closed until the pointer has left that icon
    property string testKey: ""     // testing aid (dock IPC): stands in for the pointer
    property int testLive: -1       // ... and this tile is the one under it
    readonly property string hoverKey: testKey || dock.hoverKey
    onHoverKeyChanged: if (hoverKey !== pressedKey) pressedKey = ""
    readonly property string pointerKey: !blocked && hoverKey !== pressedKey && windowsOf(hoverKey).length > 0 ? hoverKey : ""
    readonly property string target: pointerKey || (!blocked && containsMouse && windowsOf(key).length > 0 ? key : "")
    onTargetChanged: {
        if (target === key) { settle.stop(); return; }
        settle.interval = key === "" ? 450 : target !== "" ? 120 : 280;
        settle.restart();
    }
    onBlockedChanged: if (blocked) dismiss()
    Timer { id: settle; onTriggered: root.key = root.target }
    onKeyChanged: {
        if (key !== "") { shownKey = key; return; } // moving on to another app keeps the card up
        if (!card.visible) shownKey = "";           // left before the card was ever drawn
    }
    function dismiss() {
        settle.stop();
        pressedKey = hoverKey;
        key = "";
    }

    function state() {
        const t = [];
        for (let i = 0; i < tiles.count; i++) { const it = tiles.itemAt(i); t.push([it?.title ?? "", it?.hasPicture ?? false, Math.round(it?.width ?? 0), it?.isLive ?? false]); }
        return { key: key, shownKey: shownKey, visible: card.visible, extent: extent, more: more, card: [card.x, card.y, card.width, card.height], tiles: t };
    }
    function windowsOf(k) {
        return k.startsWith("app:") ? (dockRoot.running.map[k.slice(4)]?.toplevels ?? []) : [];
    }
    readonly property var toplevels: windowsOf(shownKey)
    onToplevelsChanged: if (open && toplevels.length === 0) { settle.stop(); key = ""; }

    // ---------------------------------------------------------------- geometry
    readonly property real pad: Appearance.spacing.s
    readonly property real titleHeight: 28
    readonly property real screenShape: (dock.screen?.width ?? 16) / Math.max(1, dock.screen?.height ?? 9)
    readonly property real flowLength: dock.width - 2 * Appearance.spacing.xl
    readonly property real typicalStride: (dock.screen?.height ?? 1080) / 8 * screenShape + pad
    readonly property int tileLimit: Math.max(1, Math.floor(flowLength / typicalStride))
    readonly property var shown: toplevels.slice(0, tileLimit)
    readonly property int more: toplevels.length - shown.length
    // above the dock, and above the icon at its largest whatever the magnification is doing right now
    readonly property real cardBottom: Math.min(dock.glassTop, dock.iconBottom - dockRoot.iconSize * (dockRoot.maxScale > 1.001 ? dockRoot.maxScale + 0.08 : 1)) - pad
    readonly property real shapeSum: {
        let sum = 0;
        for (let i = 0; i < tiles.count; i++)
            sum += tiles.itemAt(i)?.shape ?? screenShape;
        return Math.max(0.1, sum);
    }
    readonly property real extent: Math.floor(Math.max(48, Math.min((dock.screen?.height ?? 1080) / 7,
        cardBottom - pad - titleHeight - 3 * pad,
        (flowLength - pad * (2 * shown.length + 1) - (more > 0 ? 64 + pad : 0)) / shapeSum)))
    readonly property bool shaped: {
        for (let i = 0; i < tiles.count; i++)
            if (!tiles.itemAt(i)?.shaped) return false;
        return tiles.count > 0;
    }
    property bool revealed: false
    onShapedChanged: if (shaped && open) revealed = true
    Timer { // a window that gives no picture must not hold the card back
        running: root.open && !root.revealed
        interval: 180
        onTriggered: root.revealed = true
    }

    Item { // input area: the card, and the gap down to the dock
        id: hit
        x: card.x
        y: card.y
        width: root.open ? card.width : 0
        height: root.open ? Math.max(card.height, root.dock.inputTop - card.y) : 0
    }

    MouseArea { // the gap: keeps the card open, and the dock below must not see this hover
        id: bridgeArea
        x: hit.x
        y: card.y + card.height
        width: hit.width
        height: Math.max(0, hit.height - card.height)
        enabled: root.open
        visible: root.open
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
    }

    StyledRectangularShadow {
        target: card; opacity: card.opacity; visible: card.visible
        transform: Scale { origin.x: card.centre - card.x; origin.y: card.height; xScale: card.grow; yScale: card.grow }
    }

    Rectangle {
        id: card
        readonly property real centre: root.dock.contentLeft + (root.dockRoot.layout.centers[root.shownKey] ?? 0)
        x: Math.round(Math.max(8, Math.min(root.dock.width - width - 8, centre - width / 2)))
        y: Math.round(root.cardBottom - height)
        width: row.width + 2 * root.pad
        height: root.titleHeight + root.extent + 3 * root.pad
        radius: Appearance.rounding.small
        color: Appearance.m3colors.m3surfaceContainer
        border.width: 1
        border.color: Appearance.colors.colCardBorder

        // grows out of its icon, as the dock menu does
        readonly property bool up: root.open && root.revealed
        property real grow: up ? 1 : 0.94
        Behavior on grow { id: growMove; Anim { type: Anim.EmphasizedDecel; baseDuration: growMove.targetValue === 1 ? 180 : 110 } }
        transform: Scale { origin.x: card.centre - card.x; origin.y: card.height; xScale: card.grow; yScale: card.grow }

        opacity: up ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { id: fade; Anim { type: Anim.FastEffects; baseDuration: fade.targetValue === 1 ? 150 : 110 } }
        // closed: the tiles, and with them every picture, go; the card itself stays for the next hover
        onVisibleChanged: if (!visible && !root.open) { root.shownKey = ""; root.revealed = false; }

        Accessible.role: Accessible.Grouping
        Accessible.name: Translation.tr("Windows")

        HoverHandler { id: cardHover }
        MouseArea { // padding between tiles: the dock below must not see hover or clicks
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.AllButtons
        }

        Row {
            id: row
            x: root.pad
            y: root.pad
            spacing: root.pad

            Repeater {
                id: tiles
                model: ScriptModel { values: root.shown }

                delegate: Rectangle {
                    id: tile
                    required property var modelData
                    required property int index
                    readonly property bool hasPicture: view.hasContent
                    readonly property bool isLive: view.live
                    // capture only windows still in ToplevelManager (as DockItem): a closed one has a null handle, and
                    // capturing that ends the Wayland connection. Never let this, or `live`, depend on focus state:
                    // the focus change is announced before a closed window leaves the list.
                    readonly property var source: modelData && ToplevelManager.toplevels.values.includes(modelData) ? modelData : null
                    readonly property string address: root.dockRoot.addressOf(source)
                    readonly property string title: (root.dockRoot.isMinimizedAddr(address) ? Translation.tr("Minimized") + "  ·  " : "")
                        + (source?.title || root.dockRoot.labelFor(root.dockRoot.itemByKey[root.shownKey]))
                    readonly property bool hovered: tileArea.containsMouse || closeButton.hovered

                    // latched: a capture has no size while it starts over
                    property real shape: root.screenShape
                    property bool shaped: false

                    width: Math.round(root.extent * shape) + root.pad
                    height: root.titleHeight + root.extent + root.pad
                    radius: Appearance.rounding.verysmall
                    color: hovered ? Appearance.colors.colLayer1Hover : Qt.alpha(Appearance.colors.colLayer1Hover, 0)

                    Accessible.role: Accessible.Button
                    Accessible.name: title
                    Accessible.onPressAction: tile.pick()

                    function pick() {
                        const a = address;
                        root.dismiss();
                        root.dockRoot.focusAddress(a);
                    }
                    function closeWindow() { source?.close(); }

                    MouseArea {
                        id: tileArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        onClicked: mouse => mouse.button === Qt.MiddleButton ? tile.closeWindow() : tile.pick()
                    }

                    StyledText {
                        anchors.left: parent.left
                        anchors.leftMargin: root.pad
                        anchors.right: closeButton.left
                        anchors.rightMargin: Appearance.spacing.xs
                        height: root.titleHeight
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                        text: tile.title
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        color: Appearance.colors.colOnLayer1
                    }
                    RippleButton {
                        id: closeButton
                        anchors.right: parent.right
                        anchors.rightMargin: Appearance.spacing.xxs
                        y: 2
                        implicitWidth: 24
                        implicitHeight: 24
                        width: 24
                        height: 24
                        buttonRadius: 6
                        colBackgroundHover: Appearance.colors.colErrorContainer
                        Accessible.name: Translation.tr("Close")
                        releaseAction: () => tile.closeWindow()
                        contentItem: MaterialSymbol {
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: "close"
                            iconSize: 16
                            color: closeButton.hovered ? Appearance.colors.colOnErrorContainer : Appearance.colors.colOnLayer1
                        }
                    }

                    ClippingRectangle {
                        x: root.pad / 2
                        y: root.titleHeight + root.pad / 2
                        width: tile.width - root.pad
                        height: root.extent
                        radius: 6
                        color: Appearance.m3colors.m3surfaceContainerLow

                        Image { // no picture (yet): the app's icon
                            anchors.centerIn: parent
                            width: 40
                            height: 40
                            sourceSize: Qt.size(40, 40)
                            visible: !view.hasContent && root.revealed
                            source: visible ? root.dockRoot.iconFor(tile.source?.appId ?? "") : ""
                        }
                        ScreencopyView {
                            id: view
                            property bool rearm: false
                            property int tries: 0
                            captureSource: rearm ? null : tile.source
                            // Turning `live` on captures at once. While a window closes, its tile is taken down and Qt
                            // re-sends hover before `source` has caught up, so a plain hover binding captured the dead
                            // window (null handle: the shell lost its Wayland connection). Hence only from a timer,
                            // where a close is either fully done or has not begun, and with the list asked directly.
                            readonly property bool wantLive: tile.hovered || root.testLive === tile.index
                            onWantLiveChanged: { live = false; if (wantLive) liveStart.restart(); else liveStart.stop(); }
                            Component.onCompleted: if (wantLive) liveStart.restart()
                            live: false
                            anchors.centerIn: parent
                            constraintSize: Qt.size(parent.width, parent.height)
                            width: implicitWidth
                            height: implicitHeight
                            // a full-size window drawn this small by plain linear sampling breaks thin text
                            layer.enabled: hasContent
                            layer.mipmap: true
                            layer.smooth: true
                            layer.textureSize: Qt.size(Math.ceil(width * 3), Math.ceil(height * 3))
                            function latchShape() {
                                if (!hasContent || sourceSize.height <= 0) return;
                                tile.shape = Math.max(3 / 4, Math.min(root.screenShape * 4 / 3, sourceSize.width / sourceSize.height));
                                tile.shaped = true;
                            }
                            onHasContentChanged: latchShape()
                            onSourceSizeChanged: latchShape()
                        }
                        Timer {
                            id: liveStart
                            interval: 80
                            onTriggered: view.live = view.wantLive && root.open && ToplevelManager.toplevels.values.includes(tile.modelData)
                        }
                        Timer { // Hyprland can refuse a capture (a window being resized): ask again (as Mission Control)
                            interval: 350
                            repeat: true
                            running: root.open && !view.hasContent && view.tries < 10
                            onTriggered: { view.tries++; view.rearm = true; view.rearm = false; }
                        }
                    }
                }
            }

            RippleButton { // more windows than fit: Mission Control shows them all (as the dock menu)
                visible: root.more > 0
                implicitWidth: 64
                width: 64
                height: root.titleHeight + root.extent + root.pad
                buttonRadius: Appearance.rounding.verysmall
                Accessible.name: Translation.tr("%1 more windows").arg(root.more)
                releaseAction: () => { root.dismiss(); root.dockRoot.openMission(); }
                contentItem: StyledText {
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: "+" + root.more
                    color: Appearance.colors.colOnLayer1
                }
            }
        }
    }
}
