import QtQuick
// Behaves like quickshell 0.3.2 src/services/pam/qml.cpp: abort() drops the conversation without a signal,
// completed() comes after active turned false. Nothing here talks to PAM.
QtObject {
    property string config: ""
    property string configDirectory: ""
    property bool active: false
    property bool refuses: false
    property string message: ""
    property bool messageIsError: false
    property bool responseRequired: false
    property int starts: 0
    signal pamMessage()
    signal completed(int result)
    function start() { if (refuses) return false; if (!active) { starts++; active = true; } return true; }
    function abort() { active = false; }
    property string answered: ""
    function respond(t) { answered = t; }
    function say(m, err) { message = m; messageIsError = err; pamMessage(); }
    function end(r) { active = false; completed(r); }       // what a live conversation does
    function lateEnd(r) { completed(r); }                   // an answer that slipped through anyway
}
