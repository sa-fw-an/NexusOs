pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.common.widgets.surface
import qs.modules.common.widgets.states
import qs.modules.ii.background.widgets.kit
import qs.modules.ii.background.widgets.place

/**
 * NexusOS Widget Store: a bottom sheet listing every registry widget with a live preview
 * (instantiated in preview mode: real values, not interactive). Drag a card onto the desktop
 * to place it there, or press Add. The rest of the desktop stays usable (input mask = sheet),
 * so placed widgets can be dragged / right-clicked while the store is open.
 * One per screen (owned by Background.qml); opens on WidgetRegistry.storeScreen.
 * Open: desktop right-click > Widgets…, Settings > Desktop, `qs -c nexus ipc call desktopWidgets store`.
 */
Scope {
    id: store
    required property var screen
    readonly property bool shown: WidgetRegistry.storeOpen && WidgetRegistry.storeScreen === (screen?.name ?? "")
    readonly property string previewSkin: WidgetRegistry.skinName(null)
    onShownChanged: if (!shown) unmapDelay.restart()
    // Finished previews are kept as small pictures ({ key: { url, at, grab } }), so opening again shows them at
    // once and builds nothing; one older than a minute is built again behind its picture.
    property var pictures: ({})
    readonly property string look: `${store.previewSkin} ${Kit.c.colPrimary} ${Kit.c.colCard} ${Kit.paper}`
    function pictureKey(type) { return `${type} ${store.look}`; }
    function keepPicture(type, item) {
        const key = store.pictureKey(type), look = store.look;
        item.grabToImage(r => {
            // The collector does not see the size of a grab, so replaced pictures and those in other colours
            // are let go here; before, every change of theme or skin kept a full set.
            const kept = {}, gone = [];
            for (const [k, pic] of Object.entries(store.pictures)) {
                if (k !== key && k.endsWith(` ${look}`)) kept[k] = pic;
                else gone.push(pic.grab);
            }
            kept[key] = { url: r.url, at: Date.now(), grab: r };
            store.pictures = kept;
            for (const g of gone) g.destroy();
        });
    }
    Timer { id: unmapDelay; interval: Kit.med + 20 }

    Connections {
        target: GlobalStates
        function onScreenLockedChanged() { if (GlobalStates.screenLocked) WidgetRegistry.closeStore(); }
    }

    LazyLoader {
        active: store.shown || unmapDelay.running
        component: PanelWindow {
            id: win
            screen: store.screen
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "nexus-widget-store"
            WlrLayershell.keyboardFocus: store.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            anchors { top: true; bottom: true; left: true; right: true }
            mask: Region { item: sheet }

            // DMS ControlCenter/Widgets/CcWidgetLibrary.qml: type to filter the library by name or description
            property string query: ""
            readonly property var shownEntries: {
                const q = win.query.trim().toLowerCase();
                if (q === "") return WidgetRegistry.entries;
                return WidgetRegistry.entries.filter(e => `${e.name ?? ""} ${e.description ?? ""} ${e.id ?? ""}`.toLowerCase().includes(q));
            }
            onQueryChanged: { if (root.galleryRef) { root.galleryRef.currentIndex = 0; root.galleryRef.positionViewAtBeginning(); } }

            // The sheet comes first: it slides in once its first frame is up. Then the previews are built one at a time
            // (asynchronous, as caelestia components/AnimLoader.qml), each after the fade of the one before, so a
            // slow frame never falls into a movement.
            readonly property real openedAt: Date.now()
            property bool entered: false
            property int built: 0
            Timer { interval: 16; running: true; onTriggered: win.entered = true }
            Timer { interval: Kit.slow + 60; running: win.entered && win.built === 0; onTriggered: win.built = 1 }
            Timer { interval: Kit.fast + 40; repeat: true; running: win.built > 0 && win.built < WidgetRegistry.entries.length; onTriggered: win.built++ }

            // Dragging a card out: the same move as on the desktop (WidgetRegistry.session), so the outline and the
            // neighbours behave the same. Once the card has left the sheet, the sheet fades: the whole desktop is free.
            property var dragEntry: null
            property var dragGrab: null
            property bool away: false
            // Let go: the card in hand glides to its place and stays until the widget itself is there (its window needs
            // a quarter of a second, the desktop was empty meanwhile). Given up: it glides back to its card in the sheet.
            property var landing: null // { entry, x, y, back }
            Timer { id: landed; interval: win.landing?.back ? 220 : 480; onTriggered: win.landing = null }
            function land(e, x, y, back) { win.landing = { entry: e, x: x, y: y, back: back }; landed.restart(); }
            function startDrag(e, g) {
                win.landing = null;
                win.dragEntry = e; win.dragGrab = g; win.away = false;
            }
            function moveDrag() {
                if (!win.away && win.dragGrab.py > sheet.y) return;
                if (!win.away) {
                    win.away = true;
                    if (win.dragEntry.component) WidgetRegistry.beginMove("add", "", store.screen?.name ?? "", win.dragEntry.id, { x: ghost.x, y: ghost.y, w: ghost.width, h: ghost.height });
                }
                if (WidgetRegistry.session.on) WidgetRegistry.session.moveTo(ghost.x, ghost.y);
            }
            function endDrag(drop) {
                const e = win.dragEntry, out = win.away, to = WidgetRegistry.session.on ? WidgetRegistry.session.to : null, g = win.dragGrab;
                if (e?.component) {
                    if (drop && out && to) win.land(e, to.x, to.y, false);
                    else win.land(e, ghost.x + g.startX - g.px, ghost.y + g.startY - g.py, true);
                }
                win.dragEntry = null; win.dragGrab = null; win.away = false;
                if (!drop || !out || !e) { WidgetRegistry.cancelMove(); return; }
                if (e.component) WidgetRegistry.finishMove(e.id); else WidgetRegistry.addInstance(e.id, 0, 0);
            }
            function addDefault(e) {
                if (e.legacy) { WidgetRegistry.addInstance(e.id, 0, 0); return; }
                WidgetRegistry.addInstance(e.id, -1, 0, store.screen?.name ?? ""); // the first free place, top right
            }

            Item {
                id: root
                anchors.fill: parent
                focus: true
                property var galleryRef: null
                Keys.onPressed: event => {
                    // type-to-search (DMS CcWidgetLibrary): printable keys go to the search field
                    if (event.text.length === 1 && event.text > " " && event.text !== "\x7f" && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
                        searchField.text += event.text;
                        searchField.forceActiveFocus();
                        event.accepted = true;
                        return;
                    }
                    if (event.key === Qt.Key_Escape) { if (win.dragGrab) win.dragGrab.cancel(); else WidgetRegistry.closeStore(); }
                    else if (event.key === Qt.Key_Z && event.modifiers === Qt.ControlModifier) WidgetRegistry.undo();
                    else if (event.key === Qt.Key_Right) gallery.incrementCurrentIndex();
                    else if (event.key === Qt.Key_Left) gallery.decrementCurrentIndex();
                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) { const e = win.shownEntries[gallery.currentIndex]; if (e) win.addDefault(e); }
                    else return;
                    event.accepted = true;
                }

                // ---------------------------------------------------------------- sheet
                StyledRectangularShadow { target: sheet; opacity: sheet.opacity }
                Rectangle {
                    id: sheet
                    width: Math.min(parent.width - 48, 1240)
                    height: 360
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: parent.height - height - 96 + (store.shown && win.entered || Appearance.reduceMotion ? 0 : 40) // clear of the dock
                    opacity: store.shown && win.entered && !win.away ? 1 : 0
                    Behavior on y { NumberAnimation { duration: Kit.slow; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: Kit.med; easing.type: Easing.OutCubic } }
                    radius: Appearance.rounding.windowRounding
                    color: Appearance.colors.colLayer0
                    border.width: 1
                    border.color: Appearance.colors.colCardBorder

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 18
                        spacing: 14

                        SurfaceHeader { // the Settings header: icon + title left, segmented + plain close right
                            Layout.fillWidth: true
                            Layout.topMargin: -6
                            leftPadding: 0
                            rightPadding: 0
                            icon: "widgets"
                            // every string goes through Translation.tr, like Settings
                            title: Translation.tr("Widgets")
                            subtitle: WidgetRegistry.note?.uid === "" ? WidgetRegistry.note.text : Translation.tr("Drag one onto the desktop, or press Add. Right-click a widget to change its size or style.")
                            SearchField { // DMS CcWidgetLibrary search: Esc clears, then closes; Enter adds the current card
                                id: searchField
                                implicitWidth: 220
                                placeholderText: Translation.tr("Search widgets")
                                escClears: !win.dragGrab // then it lets the dragged widget go
                                text: win.query
                                onTextChanged: win.query = text
                                Keys.onPressed: event => {
                                    if (event.key === Qt.Key_Escape) {
                                        if (win.dragGrab) win.dragGrab.cancel();
                                        else WidgetRegistry.closeStore();
                                    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                        const e = win.shownEntries[gallery.currentIndex]; if (e) win.addDefault(e);
                                    } else if (event.key === Qt.Key_Down) gallery.incrementCurrentIndex();
                                    else if (event.key === Qt.Key_Up) gallery.decrementCurrentIndex();
                                    else return;
                                    event.accepted = true;
                                }
                            }
                            SettingsButton { // undo for Remove
                                visible: WidgetRegistry.lastRemoved !== null
                                label: Translation.tr("Put back %1").arg(WidgetRegistry.entry(WidgetRegistry.lastRemoved?.type)?.name ?? "")
                                onClicked: WidgetRegistry.restoreRemoved()
                            }
                            SettingsSegmented { // skin switch (also the global default)
                                options: WidgetRegistry.skins.map(k => ({ label: k.name, value: k.id }))
                                currentValue: WidgetRegistry.globalSkin()
                                onSelected: value => WidgetRegistry.setGlobalSkin(value)
                            }
                            HeaderIconButton {
                                icon: "close"
                                tooltip: Translation.tr("Close")
                                danger: true
                                onClicked: WidgetRegistry.closeStore()
                            }
                        }

                        ListView {
                            id: gallery
                            Component.onCompleted: root.galleryRef = gallery
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.leftMargin: 16 // a gutter for the chevrons, off the cards
                            Layout.rightMargin: 16
                            orientation: ListView.Horizontal
                            spacing: 12
                            clip: true
                            cacheBuffer: win.built > 5 ? 1300 : 0 // off-screen cards once the sheet is at rest; they stay built while scrolling
                            model: win.shownEntries
                            currentIndex: 0
                            highlightMoveDuration: Kit.med
                            boundsBehavior: Flickable.StopAtBounds
                            interactive: win.dragEntry === null
                            rightMargin: 8
                            // mouse wheel / touchpad: vertical motion scrolls the row sideways
                            WheelHandler {
                                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                                // same smooth wheel as DashPins / DashWallpapers: a mouse notch glides on the scroll
                                // curve; touchpad pixel deltas still follow the fingers 1:1
                                onWheel: event => {
                                    const px = event.phase !== Qt.NoScrollPhase; // fingers; Qt gives pixel deltas for a mouse wheel too
                                    const d = px ? (Math.abs(event.pixelDelta.x) > Math.abs(event.pixelDelta.y) ? event.pixelDelta.x : event.pixelDelta.y)
                                                 : (Math.abs(event.angleDelta.x) > Math.abs(event.angleDelta.y) ? event.angleDelta.x : event.angleDelta.y);
                                    const lo = gallery.originX, hi = gallery.originX + gallery.contentWidth + gallery.rightMargin - gallery.width;
                                    pageAnim.stop();
                                    if (px) { wheelAnim.stop(); gallery.contentX = Math.max(lo, Math.min(hi, gallery.contentX - d)); return; }
                                    gallery.wheelTarget = Math.max(lo, Math.min(hi, (wheelAnim.running ? gallery.wheelTarget : gallery.contentX) - d));
                                    wheelAnim.to = gallery.wheelTarget;
                                    wheelAnim.restart();
                                }
                            }
                            property real wheelTarget: 0
                            NumberAnimation { id: wheelAnim; target: gallery; property: "contentX"; duration: Appearance.animation.scroll.duration; easing.type: Appearance.animation.scroll.type; easing.bezierCurve: Appearance.animation.scroll.bezierCurve }
                            // chevron pages glide (DefaultSpatial) instead of jumping
                            function page(dir) {
                                const max = gallery.originX + gallery.contentWidth + gallery.rightMargin - gallery.width;
                                pageAnim.to = Math.max(gallery.originX, Math.min(max, gallery.contentX + dir * gallery.width * 0.8));
                                wheelAnim.stop();
                                pageAnim.restart();
                            }
                            NumberAnimation { id: pageAnim; target: gallery; property: "contentX"; duration: Appearance.animation.motion.scaled(Appearance.animation.motion.defaultSpatial ?? 350); easing.type: Easing.BezierSpline; easing.bezierCurve: Appearance.animationCurves.expressiveDefaultSpatial }

                            delegate: Rectangle {
                                id: cardItem
                                required property var modelData
                                required property int index
                                readonly property bool current: gallery.currentIndex === index
                                readonly property var picture: store.pictures[store.pictureKey(modelData.id)] ?? null
                                readonly property bool fresh: picture !== null && !pv.made && win.openedAt - picture.at < 60000
                                readonly property int count: WidgetRegistry.countOf(modelData.id)
                                width: 260
                                height: gallery.height
                                // hover = tonal fill + outline (no 1.02 scale: it blurred the live previews);
                                // keyboard current = 2 px primary; press = corners tighten (DMS CcTile bodyRadius)
                                radius: hover.pressed && !win.dragEntry ? Appearance.rounding.verysmall : Appearance.rounding.card
                                Behavior on radius { NumberAnimation { duration: Kit.fast; easing.type: Easing.OutCubic } }
                                color: hover.containsMouse || current ? ColorUtils.over(Appearance.colors.colCard, Appearance.colors.colLayer2Hover) : Appearance.colors.colCard
                                border.width: current ? 2 : 1
                                border.color: current ? Appearance.colors.colPrimary
                                    : hover.containsMouse ? Appearance.colors.colOutlineVariant : Appearance.colors.colCardBorder
                                Behavior on color { ColorAnimation { duration: Kit.fast } }

                                MouseArea {
                                    id: hover
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    preventStealing: true
                                    cursorShape: win.dragEntry ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onPressed: gallery.currentIndex = cardItem.index
                                }
                                Grab {
                                    id: pull
                                    area: hover
                                    space: root
                                    threshold: 8
                                    onStarted: win.startDrag(cardItem.modelData, pull)
                                    onMoved: win.moveDrag()
                                    onDropped: win.endDrag(true)
                                    onCancelled: win.endDrag(false)
                                }

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 12
                                    spacing: 8
                                    // live preview
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        radius: Appearance.rounding.verysmall
                                        color: Appearance.m3colors.m3surfaceContainerLowest
                                        clip: true
                                        Image {
                                            anchors.fill: parent
                                            anchors.margins: 8
                                            visible: pv.opacity < 1
                                            source: cardItem.picture?.url ?? ""
                                            fillMode: Image.PreserveAspectFit
                                            mipmap: true
                                        }
                                        Loader {
                                            id: pv
                                            readonly property string instanceUid: ""
                                            readonly property bool preview: true
                                            readonly property var previewConfig: ({ size: "m", skin: store.previewSkin })
                                            readonly property var bgScreen: null
                                            readonly property bool desktopShown: false
                                            active: !!cardItem.modelData.component && !cardItem.fresh && (win.built > cardItem.index || made)
                                            property bool made: false
                                            asynchronous: true
                                            onLoaded: { made = true; keep.restart(); }
                                            Timer { id: keep; interval: 1500; onTriggered: if (pv.item && store.shown) store.keepPicture(cardItem.modelData.id, pv.item) }
                                            opacity: status === Loader.Ready ? 1 : 0
                                            Behavior on opacity { NumberAnimation { duration: Kit.fast; easing.type: Easing.OutCubic } }
                                            sourceComponent: cardItem.modelData.component
                                            readonly property real fit: item ? Math.min(1, (parent.width - 16) / Math.max(1, item.width), (parent.height - 16) / Math.max(1, item.height)) : 1
                                            x: item ? (parent.width - item.width * fit) / 2 : 0
                                            y: item ? (parent.height - item.height * fit) / 2 : 0
                                            scale: fit
                                            transformOrigin: Item.TopLeft
                                        }
                                        ShapeIcon {
                                            visible: !cardItem.modelData.component
                                            anchors.centerIn: parent
                                            shape: MaterialShape.Shape.Cookie12Sided
                                            icon: cardItem.modelData.icon
                                            iconSize: 44
                                            padding: 18
                                        }
                                    }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        KitText {
                                            Layout.fillWidth: true
                                            text: cardItem.modelData.name
                                            font.pixelSize: Appearance.font.pixelSize.small
                                            font.weight: Font.DemiBold
                                            color: Appearance.colors.colOnLayer1
                                            elide: Text.ElideRight
                                        }
                                        Rectangle {
                                            visible: cardItem.count > 0
                                            implicitHeight: 22
                                            implicitWidth: countText.implicitWidth + 14
                                            radius: Appearance.rounding.unsharpenmore
                                            color: Appearance.colors.colSecondaryContainer
                                            KitText {
                                                id: countText
                                                anchors.centerIn: parent
                                                text: cardItem.modelData.legacy ? Translation.tr("On") : Translation.tr("%1 placed").arg(cardItem.count)
                                                font.pixelSize: Appearance.font.pixelSize.smaller
                                                color: Appearance.colors.colOnSecondaryContainer
                                            }
                                        }
                                    }
                                    KitText {
                                        id: descText
                                        Layout.fillWidth: true
                                        text: cardItem.modelData.description
                                        font.pixelSize: Appearance.font.pixelSize.smallie
                                        color: Appearance.colors.colOnSurfaceVariant
                                        verticalAlignment: Text.AlignTop
                                        wrapMode: Text.Wrap
                                        maximumLineCount: 2
                                        elide: Text.ElideRight
                                        Layout.preferredHeight: 34
                                        // a cut description shows in full on hover
                                        HoverHandler { id: descHover }
                                        PopupToolTip { extraVisibleCondition: descText.truncated && descHover.hovered; text: cardItem.modelData.description }
                                    }
                                    SettingsButton { // Settings button (tonal), not a filled pill
                                        Layout.fillWidth: true
                                        label: cardItem.modelData.legacy && cardItem.count > 0 ? Translation.tr("Remove") : Translation.tr("Add")
                                        Accessible.name: (destructive ? Translation.tr("Remove %1") : Translation.tr("Add %1")).arg(cardItem.modelData.name)
                                        onActiveFocusChanged: if (activeFocus) gallery.positionViewAtIndex(cardItem.index, ListView.Contain) // Tab brings its card into view; as currentIndex the card would take the focus from the button
                                        destructive: !!(cardItem.modelData.legacy && cardItem.count > 0) // legacy is undefined on most entries
                                        onClicked: {
                                            if (cardItem.modelData.legacy && cardItem.count > 0) WidgetRegistry.removeInstance(cardItem.modelData.id);
                                            else win.addDefault(cardItem.modelData);
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // DMS ControlCenter/Widgets/CcEmptyState.qml: nothing matches -> icon, title, subtitle, one action
                Column {
                    visible: store.shown && win.shownEntries.length === 0
                    x: sheet.x + (sheet.width - width) / 2
                    y: sheet.y + 72 + (sheet.height - 72 - height) / 2
                    width: 360
                    spacing: 8
                    Item {
                        anchors.horizontalCenter: parent.horizontalCenter
                        implicitWidth: 56; implicitHeight: 56
                        MaterialShape { anchors.fill: parent; implicitSize: 56; shape: MaterialShape.Shape.Cookie9Sided; color: Appearance.colors.colSecondaryContainer }
                        MaterialSymbol { anchors.centerIn: parent; text: "search_off"; iconSize: 24; color: Appearance.colors.colOnSecondaryContainer }
                    }
                    KitText {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: Translation.tr("No widgets match “%1”").arg(win.query.trim()) // the Dashboard wallpaper search uses curly quotes
                        elide: Text.ElideRight
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.weight: Font.Medium
                        color: Appearance.colors.colOnLayer1
                    }
                    KitText {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: Translation.tr("Try another word, or clear the search.")
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        color: Appearance.colors.colSubtext
                    }
                    SettingsButton {
                        anchors.horizontalCenter: parent.horizontalCenter
                        label: Translation.tr("Clear search")
                        onClicked: { searchField.text = ""; root.forceActiveFocus(); }
                    }
                }
                // macOS / Win11 pickers: chevrons both ways, inset in the sheet's gutter (not over a card),
                // shown only while there is more that way; a page glides (gallery.page)
                Repeater {
                    model: [-1, 1]
                    Item {
                        id: chev
                        Accessible.role: Accessible.Button
                        Accessible.name: chev.modelData < 0 ? Translation.tr("Previous page") : Translation.tr("Next page")
                        Accessible.onPressAction: chev.g.page(chev.modelData)
                        required property int modelData
                        readonly property var g: root.galleryRef
                        readonly property bool more: !g ? false : chev.modelData < 0 ? g.contentX > g.originX + 4
                            : g.contentX + g.width < g.originX + g.contentWidth - 4
                        x: chev.modelData < 0 ? sheet.x + 2 : sheet.x + sheet.width - 2 - width
                        y: sheet.y + 72
                        width: 30
                        height: sheet.height - 90
                        visible: opacity > 0
                        opacity: store.shown && chev.more && !win.away ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Kit.med } }
                        ShapeIcon {
                            anchors.centerIn: parent
                            shape: MaterialShape.Shape.Circle
                            icon: chev.modelData < 0 ? "chevron_left" : "chevron_right"
                            role: "secondary"
                            padding: 4
                            iconSize: 20
                            HoverLayer { radius: width / 2; hovered: chevMouse.containsMouse; pressed: chevMouse.pressed }
                            MouseArea {
                                id: chevMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: chev.g.page(chev.modelData)
                            }
                        }
                    }
                }

                // ---------------------------------------------------------------- drag ghost (true size)
                Item {
                    id: ghostHolder
                    anchors.fill: parent
                    visible: win.dragEntry !== null || win.landing !== null
                    DropOutline {
                        session: WidgetRegistry.session
                        shown: win.away && session.on && session.mode === "add"
                        radius: ghost.item?.look.radius ?? 0
                    }
                    Loader {
                        id: ghost
                        readonly property string instanceUid: ""
                        readonly property bool preview: true
                        readonly property var previewConfig: ({ size: "m", skin: store.previewSkin })
                        readonly property var bgScreen: null
                        readonly property bool desktopShown: false
                        readonly property var entry: win.dragEntry ?? win.landing?.entry ?? null
                        active: !!entry?.component
                        sourceComponent: entry?.component ?? null
                        // held at the same relative point as the card in the sheet
                        x: win.dragGrab ? win.dragGrab.px - width * Math.max(0, Math.min(1, win.dragGrab.offX / 260)) : win.landing?.x ?? 0
                        y: win.dragGrab ? win.dragGrab.py - height * Math.max(0, Math.min(1, win.dragGrab.offY / Math.max(1, gallery.height))) : win.landing?.y ?? 0
                        opacity: win.landing?.back ? 0 : 0.92
                        Behavior on x { enabled: win.landing !== null; Anim { type: Anim.StandardSmall } }
                        Behavior on y { enabled: win.landing !== null; Anim { type: Anim.StandardSmall } }
                        Behavior on opacity { enabled: win.landing !== null; Anim { type: Anim.FastEffects } }
                    }
                    ShapeIcon { // legacy widgets: drag a badge
                        visible: win.dragEntry !== null && !win.dragEntry.component
                        x: (win.dragGrab?.px ?? 0) - width / 2
                        y: (win.dragGrab?.py ?? 0) - height / 2
                        shape: MaterialShape.Shape.Cookie12Sided
                        icon: win.dragEntry?.icon ?? ""
                        iconSize: 36
                        padding: 16
                    }
                }
            }
        }
    }
}
