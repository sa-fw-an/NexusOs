pragma Singleton
import QtQuick
import qs.services.dashboard

// Which page of the sheet shows. The Dashboard knows most of them; the others are kept here, over them.
QtObject {
    id: root
    property bool used: false // this is never let go: without its sheet (Panel.qml) it keeps out of the Dashboard
    onUsedChanged: root.own = ""
    property string own: ""
    readonly property var tabs: ({ today: "overview", media: "media", clipboard: "clipboard", system: "system", pins: "pins", board: "kanban", wallpapers: "wallpapers", weather: "weather" })
    readonly property string page: own !== "" ? own : Object.keys(tabs).find(k => tabs[k] === Dashboard.tab) ?? "today"
    function show(screen, name) {
        Dashboard.focusCard = "";
        if (root.tabs[name]) { Dashboard.show(screen, root.tabs[name]); root.own = ""; }
        else { root.own = name; Dashboard.show(screen); } // first the page: an open Today reads the notifications
    }
    function flip(screen, name) {
        if (Dashboard.open && root.page === name && Dashboard.screenName === screen) Dashboard.hide();
        else root.show(screen, name);
    }
    property Binding cover: Binding { target: Dashboard; property: "covered"; value: root.used && root.own !== "" }
    property Connections watch: Connections {
        target: Dashboard
        enabled: root.used
        function onTabChanged() { root.own = ""; }
        function onOpenChanged() { if (!Dashboard.open) root.own = ""; }
        function onFocusCardChanged() { if (Dashboard.focusCard !== "") root.own = ""; }
        function onPickerRequestChanged() { if (Dashboard.pickerRequest !== "") root.own = "control"; }
    }
}
