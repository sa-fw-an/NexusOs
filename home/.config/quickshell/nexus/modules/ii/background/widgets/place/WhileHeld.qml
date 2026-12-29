import QtQuick

// Lies over the whole window while something is carried (Grab.qml, GiveUp.qml) and hears what gives it up.
// - The second button is reported to what lies under the pointer, and that is often not the item that was taken any more
//   (a corner that stays behind, a card carried out of the gallery).
// - Esc goes to the item with the focus, and a Shortcut of the window takes it before that. Another Shortcut for Esc would
//   not do: Qt then gives the key to the two of them in turn. So this has the focus meanwhile and gives it back.
// Being on top it also decides how the pointer looks: whoever uses it must say so (cursorShape), else a drag shows an arrow.
MouseArea {
    id: over
    required property Item of   // any item of the window
    property bool on: false
    // Who has the focus is only known while the window has the keyboard: remembered, for a drag that starts without it
    property Item now: null
    property Item last: null
    readonly property bool isWhileHeld: true
    onNowChanged: {
        if (!now || now.isWhileHeld) return;
        last = now;
        if (on) Qt.callLater(over.take); // the keyboard came during the drag, or something took it
    }
    function take() { if (over.on && over.now) over.forceActiveFocus(); }
    signal giveUp()
    // `parent` and `now` are set, not bound: a window that is taken down changes both when no binding can be worked out any more
    function place() { const top = over.of.Window.contentItem; if (top) over.parent = top; }
    parent: null
    onOfChanged: over.place()
    Component.onCompleted: {
        over.place();
        if (!over.parent) over.parent = over.of;
        over.now = over.of.Window.activeFocusItem;
    }
    Connections {
        target: over.of.Window
        function onContentItemChanged() { over.place(); }
        function onActiveFocusItemChanged() { over.now = over.of.Window.activeFocusItem; }
    }
    anchors.fill: parent
    z: 1e6
    visible: on || pressed
    acceptedButtons: Qt.RightButton
    onPressed: over.giveUp()
    Keys.onShortcutOverride: event => event.accepted = event.key === Qt.Key_Escape
    Keys.onEscapePressed: over.giveUp()
    onOnChanged: {
        if (on) take();
        else if (focus) { if (last) last.forceActiveFocus(); else focus = false; }
    }
}
