// NexusOS Spotlight hint chip ("Paste ↵", "Actions Ctrl K"), drawn as a Settings SettingsButton:
// flat colLayer2 box, radius verysmall, smallie Medium label. strong = suggested (filled primary),
// destructive = error text (error container when strong), onSel = sits on a selected row.
import QtQuick

Rectangle {
    id: hint
    property string label: ""
    property string keys: ""
    property bool strong: false
    property bool destructive: false
    property bool onSel: false
    // The words change colour at once, when the new colour reads better on the box: gliding together, both would be the same grey for a moment
    property real lit: strong ? 1 : 0
    Behavior on lit { Anim { type: Anim.FastEffects } }
    readonly property color fgOn: destructive ? Tokens.m3onErrorContainer : Tokens.colOnPrimary
    readonly property color fgOff: onSel ? Tokens.colOnSelected : destructive ? Tokens.colError : Tokens.colOnLayer1
    readonly property color fg: lit >= 1 ? fgOn : lit <= 0 ? fgOff : contrast(fgOn, seen) > contrast(fgOff, seen) ? fgOn : fgOff
    readonly property color seen: Qt.tint(onSel ? Tokens.colSelected : Tokens.panelColor, color) // the box as the eye gets it
    function lum(c) { const f = v => v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4); return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b); }
    function contrast(a, b) { const x = lum(a) + 0.05, y = lum(b) + 0.05; return Math.max(x, y) / Math.min(x, y); }
    // the keys are quieter than the label, as far as they stay readable on this box
    readonly property color keyInk: Qt.alpha(fg, [0.72, 0.8, 0.88].find(a => contrast(Qt.tint(seen, Qt.alpha(fg, a)), seen) >= 4.8) ?? 1)
    width: hintRow.implicitWidth + 2 * Math.round(height / 2.4)
    height: Tokens.size.control
    radius: Tokens.radius.verysmall
    property color rest: onSel ? Qt.alpha(Tokens.colOnSelected, 0.12) : Tokens.colLayer2
    Behavior on rest { CAnim { baseDuration: Tokens.motion.fastEffects } }
    readonly property color full: destructive ? Tokens.m3errorContainer : Tokens.colPrimary
    color: Qt.rgba(rest.r + (full.r - rest.r) * lit, rest.g + (full.g - rest.g) * lit, rest.b + (full.b - rest.b) * lit, rest.a + (full.a - rest.a) * lit)
    Row {
        id: hintRow
        anchors.centerIn: parent
        spacing: 6
        Text {
            visible: hint.label.length > 0
            text: hint.label
            font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smallie; font.weight: Font.Medium
            color: hint.fg
            anchors.verticalCenter: parent.verticalCenter
        }
        Text {
            text: hint.keys
            font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smallie; font.weight: Font.Medium
            color: hint.keyInk
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
