pragma Singleton
import QtQuick
import qs.services.dashboard

// Which page of the sheet shows. The Dashboard knows six; the others are kept here, over them.
QtObject {
    id: root
    property string own: ""
    readonly property var tabs: ({ today: "overview", media: "media", pins: "pins", board: "kanban", wallpapers: "wallpapers", weather: "weather" })
    readonly property string page: own !== "" ? own : Object.keys(tabs).find(k => tabs[k] === Dashboard.tab) ?? "today"
    function show(screen, name) {
        if (root.tabs[name]) { Dashboard.show(screen, root.tabs[name]); root.own = ""; }
        else { root.own = name; Dashboard.show(screen); } // first the page: an open Today reads the notifications
    }
    function flip(screen, name) {
        if (Dashboard.open && root.page === name && Dashboard.screenName === screen) Dashboard.hide();
        else root.show(screen, name);
    }
    property Binding cover: Binding { target: Dashboard; property: "covered"; value: root.own !== "" }
    property Connections watch: Connections {
        target: Dashboard
        function onTabChanged() { root.own = ""; }
        function onOpenChanged() { if (!Dashboard.open) root.own = ""; }
        function onFocusCardChanged() { if (Dashboard.focusCard !== "") root.own = ""; }
        function onPickerRequestChanged() { if (Dashboard.pickerRequest !== "") root.own = "control"; }
    }
}
