import QtQuick

/**
 * What a lock face of a desktop setup is given (setups/README.md, "Lock screen"). It is filled by LockFaceHost and only
 * read by the face, except for the five requests at the end. The typed text is not in it, only how long it is.
 */
QtObject {
    property bool here: true            // this screen has the password field; the others show the clock only
    property bool resting: false        // nobody is there: nothing typed, nothing to say. A face may hide its field then
    property bool still: false          // no endless animations (a while without input, the screens are off, reduced motion)
    property real enter: 1              // 0..1 while the lock screen comes, set by the shared code
    property real leave: 0              // 0..1 while it goes after the right password or finger
    property var rise: k => 1           // the same for the k-th element (0..4), eased and one after the other
    property var fall: k => 0
    readonly property bool leaving: leave > 0

    property date now: new Date()
    property string time: ""            // as the clock is set, "09:26" or "9:26 AM", in the digits of the language
    property string clock: "hh:mm"      // the format it is set to
    readonly property string figures: Qt.formatTime(now, clock).replace(/[^0-9:]/g, "").padStart(5, "0") // "09:26", always 0-9
    readonly property string half: /ap/i.test(clock) ? (now.getHours() < 12 ? Qt.locale().amText : Qt.locale().pmText) : "" // "AM", or nothing
    property string user: ""

    property int length: 0              // characters typed
    property bool busy: false           // the password is being checked
    property bool wrong: false          // it was wrong, for a moment
    property bool lockedOut: false      // too many tries: only waiting helps
    property string prompt: ""          // for the empty field: what to do, or what just happened
    property string message: ""         // only what just happened, and Caps Lock also while typing; "" = nothing to say
    property bool alarm: false          // it is bad news
    property string action: ""          // "" opens | "shutdown" | "restart" | "firmware": what the password is asked for
    property string finger: ""          // "" no reader | idle | scanning | failed | success | lockedOut
    property bool capsLock: false
    property string layout: ""          // "US"

    property var battery: null          // { percent, charging, plugged, low }
    property var weather: null          // { temp, icon, text }
    property int notifications: 0       // how many wait; -1 when the settings hide them
    property var notices: []            // { app, text }, only when the settings show their content
    property string remote: ""          // who is connected from outside. Show it on every screen
    property var media: null            // { title, artist, art, playing, canPrevious, canNext }
    property real songLength: 0         // seconds; both stay 0 without `property bool followsSong: true` in the face
    property real songPosition: 0

    property bool powerOpen: false      // the shared power menu is open (above the face's `power` item)
    property bool powerFocus: false     // the Tab key is on the power button

    signal submit()                     // check what is typed
    signal openPower()
    signal previousSong()
    signal toggleSong()
    signal nextSong()

    signal refused()                    // a wrong password, also a second one in a row
    signal fingerRefused()
}
