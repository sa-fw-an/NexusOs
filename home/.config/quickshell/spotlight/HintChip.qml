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
    readonly property color fg: strong ? (destructive ? Tokens.m3onErrorContainer : Tokens.colOnPrimary)
                              : destructive ? Tokens.colError
                              : onSel ? Tokens.colOnSecondaryContainer : Tokens.colOnLayer1
    width: hintRow.implicitWidth + 2 * Math.round(height / 2.4)
    height: Tokens.size.control
    radius: Tokens.radius.verysmall
    color: strong ? (destructive ? Tokens.m3errorContainer : Tokens.colPrimary)
         : onSel ? Qt.alpha(Tokens.colOnSecondaryContainer, 0.12) : Tokens.colLayer2
    Behavior on color { CAnim { baseDuration: Tokens.motion.fastEffects } }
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
            color: Qt.alpha(hint.fg, 0.72)
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
