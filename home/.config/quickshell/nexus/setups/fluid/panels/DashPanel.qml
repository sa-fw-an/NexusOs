// From caelestia-dots/shell, modules/dashboard (Wrapper.qml, Content.qml, Tabs.qml), GPL-3.0.
pragma ComponentBehavior: Bound
import qs.services
import qs.services.dashboard
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.widgets
import qs.modules.common.widgets.states
import qs.modules.ii.bar.dashboard
import QtQuick
import Quickshell
import "../dash"
import "."

// The dashboard from the top edge. Every page has its own size: the shape grows and shrinks with it, and the pages slide
// sideways in the order of their tabs.
Panel {
    id: root
    required property var frame
    required property string screenName
    property real maxHeight: 1000
    property real maxWidth: 1800
    readonly property var tabs: ({
        home: { icon: "dashboard", name: Translation.tr("Dashboard"), page: homePage, height: Appearance.room(404) },
        overview: { icon: "tune", name: Translation.tr("Controls"), page: controlsPage },
        media: { icon: "queue_music", name: Translation.tr("Media"), page: mediaPage, height: Appearance.room(330) },
        clipboard: { icon: "content_paste", name: Translation.tr("Clipboard"), page: clipboardPage },
        system: { icon: "monitor_heart", name: Translation.tr("System"), page: systemPage },
        performance: { icon: "speed", name: Translation.tr("Performance"), page: performancePage, height: Appearance.room(278) },
        kanban: { icon: "view_kanban", name: Translation.tr("Board"), page: boardPage },
        pins: { icon: "keep", name: Translation.tr("Pins"), page: pinsPage },
        wallpapers: { icon: "wallpaper", name: Translation.tr("Wallpapers"), page: wallpapersPage },
        weather: { icon: "partly_cloudy_day", name: Translation.tr("Weather"), page: weatherPage },
    })
    readonly property var order: root.frame.pages
    readonly property int current: Math.max(0, root.order.indexOf(Dashboard.tab))
    readonly property Item page: { pages.count; return pages.itemAt(root.current)?.item ?? null; }
    readonly property real bodyY: 72 + Appearance.room(18)
    // the shared pages are larger than a small screen: the whole panel gets smaller then
    property real fit: Math.min(1, root.maxWidth / (Appearance.room(844) + 30), root.maxHeight / (root.bodyY + Math.max(616, root.tabs[root.order[root.current]].height ?? Appearance.room(616)) + 15))
    Behavior on fit { enabled: root.offset < 0.5; Anim { type: Anim.DefaultSpatial } }

    property real bodyWidth: root.page?.implicitWidth ?? (root.tabs[root.order[root.current]].height ? Appearance.room(842) : Appearance.room(844))
    property real bodyHeight: root.page?.implicitHeight ?? root.tabs[root.order[root.current]].height ?? Appearance.room(616)
    Behavior on bodyWidth { enabled: root.offset < 0.5; Anim { type: Anim.DefaultSpatial } }
    Behavior on bodyHeight { enabled: root.offset < 0.5; Anim { type: Anim.DefaultSpatial } }
    width: Math.round((root.bodyWidth + 30) * root.fit)
    height: Math.round((root.bodyY + root.bodyHeight + 15) * root.fit)

    readonly property bool mine: Dashboard.screenName === root.screenName
    onOffsetChanged: if (root.offset >= 1 && root.mine && !Dashboard.open) Dashboard.closed()
    onOpenChanged: if (root.open) keys.forceActiveFocus()
    Connections {
        target: Dashboard
        function onTabChanged() { if (root.open) keys.forceActiveFocus(); }
    }
    // What had the keys can go away with them (a finished editor, a deleted card); then Esc would be dead
    readonly property Item keysAt: root.Window.activeFocusItem
    readonly property bool keysLost: !root.keysAt || !root.keysAt.visible || root.keysAt.parent === null
    onKeysLostChanged: if (root.keysLost) Qt.callLater(root.holdKeys)
    function holdKeys(): void { if (root.open && root.keysLost) keys.forceActiveFocus(); }
    function goBack(): void {
        if (typeof root.page?.picker === "string" && root.page.picker !== "") root.page.picker = "";
        else if (Dashboard.wallPreview !== "") Dashboard.wallPreview = "";
        else Dashboard.hide();
    }
    Keys.onPressed: event => {
        const ctrl = event.modifiers & Qt.ControlModifier, n = root.order.length;
        if (event.key === Qt.Key_Escape) root.goBack();
        else if (ctrl && [Qt.Key_Tab, Qt.Key_PageDown, Qt.Key_Backtab, Qt.Key_PageUp].includes(event.key)) {
            const back = event.key === Qt.Key_Backtab || event.key === Qt.Key_PageUp || event.modifiers & Qt.ShiftModifier;
            Dashboard.tab = root.order[(root.current + (back ? n - 1 : 1)) % n];
        } else if (!ctrl && event.key >= Qt.Key_1 && event.key < Qt.Key_1 + Math.min(9, n)) Dashboard.tab = root.order[event.key - Qt.Key_1];
        else return;
        event.accepted = true;
    }
    MouseArea { anchors.fill: parent; onPressed: root.frame.dashByHover = false } // used: it stays until it is closed

    Item {
        width: root.bodyWidth + 30
        height: root.bodyY + root.bodyHeight + 15
        scale: root.fit
        transformOrigin: Item.TopLeft
        clip: true
        Item { id: keys; focus: true }

        Row {
            id: tabRow
            x: 15
            width: parent.width - 30
            height: 72
            Repeater {
                id: tabItems
                model: ScriptModel { values: root.order }
                Item {
                    id: tab
                    required property string modelData
                    required property int index
                    readonly property bool active: root.current === tab.index
                    readonly property color ink: tab.active ? Appearance.m3colors.m3primary : Appearance.m3colors.m3onSurfaceVariant
                    readonly property real markWidth: Math.max(label.implicitWidth, 40) + 20
                    width: tabRow.width / root.order.length
                    height: tabRow.height
                    Rectangle {
                        anchors { fill: parent; topMargin: 8; bottomMargin: 6 }
                        radius: 12
                        color: "transparent"
                        HoverLayer { hovered: mouse.containsMouse; pressed: mouse.pressed; tint: tab.ink }
                        FocusRing { show: tab.activeFocus }
                    }
                    MaterialSymbol { anchors.horizontalCenter: parent.horizontalCenter; y: 13; text: root.tabs[tab.modelData].icon; iconSize: 24; fill: tab.active ? 1 : 0; color: tab.ink }
                    StyledText {
                        id: label
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 42
                        width: Math.min(implicitWidth, tab.width - 6)
                        elide: Text.ElideRight
                        text: root.tabs[tab.modelData].name
                        fontSizeMode: Text.HorizontalFit
                        minimumPixelSize: 13
                        font.pixelSize: Appearance.cardPx(15)
                        color: tab.ink
                    }
                    MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.frame.dashByHover = false; Dashboard.tab = tab.modelData; } }
                    activeFocusOnTab: true
                    Keys.onPressed: event => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) { Dashboard.tab = tab.modelData; event.accepted = true; } }
                    Accessible.role: Accessible.PageTab
                    Accessible.name: root.tabs[tab.modelData].name
                }
            }
        }
        Item { // the mark under the tab, cut to its upper half
            readonly property Item at: { tabItems.count; return tabItems.itemAt(root.current); }
            x: 15 + (at ? at.x + (at.width - width) / 2 : 0)
            y: 70
            width: at?.markWidth ?? 60
            height: 3
            clip: true
            Behavior on x { enabled: root.shown; Anim { type: Anim.DefaultSpatial } }
            Behavior on width { enabled: root.shown; Anim { type: Anim.DefaultSpatial } }
            Rectangle { width: parent.width; height: 6; radius: 3; color: Appearance.m3colors.m3primary }
        }
        Rectangle { x: 15; y: 73; width: parent.width - 30; height: 1; color: Appearance.m3colors.m3outlineVariant }

        Item {
            x: 15
            y: root.bodyY
            width: root.bodyWidth
            height: root.bodyHeight + 15
            clip: true
            Repeater {
                id: pages
                model: ScriptModel { values: root.order }
                Loader {
                    id: slot
                    required property string modelData
                    required property int index
                    readonly property bool chosen: root.current === slot.index
                    property real place: slot.index < root.current ? -1 : slot.index > root.current ? 1 : 0
                    Behavior on place { enabled: root.shown; Anim { type: Anim.DefaultSpatial } }
                    // the first page is built with the panel; the others when they are asked for, and let go when they left
                    active: Dashboard.mapped && root.mine && (slot.chosen || Math.abs(slot.place) < 1) || Dashboard.built && root.mine && slot.index === 0
                    asynchronous: slot.index !== 0 // the large pages come in when they are ready, without holding up the slide
                    opacity: status === Loader.Ready ? 1 : 0
                    Behavior on opacity { Anim { type: Anim.DefaultEffects } }
                    visible: root.shown && Math.abs(slot.place) < 1
                    x: slot.place * (Math.max(root.bodyWidth, width) + 30)
                    width: item?.implicitWidth ?? 0
                    height: item?.implicitHeight ?? 0
                    sourceComponent: root.tabs[slot.modelData].page
                }
            }
        }
    }
    Component { id: homePage; Home {} }
    Component { id: mediaPage; MediaPage {} }
    Component { id: performancePage; Performance {} }
    Component { id: controlsPage; DashOverview { implicitWidth: Appearance.room(844); implicitHeight: Appearance.room(616); onOpenTab: name => Dashboard.tab = name } }
    Component { id: clipboardPage; DashClipboard { implicitWidth: Appearance.room(844); implicitHeight: Appearance.room(616) } }
    Component { id: systemPage; DashSystem { implicitWidth: Appearance.room(844); implicitHeight: Appearance.room(616) } }
    Component { id: boardPage; DashKanban { implicitWidth: Appearance.room(844); implicitHeight: Appearance.room(616) } }
    Component { id: pinsPage; DashPins { implicitWidth: Appearance.room(844); implicitHeight: Appearance.room(616) } }
    Component { id: wallpapersPage; DashWallpapers { implicitWidth: Appearance.room(844); implicitHeight: Appearance.room(616) } }
    Component { id: weatherPage; DashWeather { implicitWidth: Appearance.room(844); implicitHeight: Appearance.room(616) } }
}
