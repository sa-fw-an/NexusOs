// From impasto (github.com/andreumassanet/impasto), bar/island/NetworkDetail.qml. GPL-3.0.
import QtQuick
import qs.modules.common.widgets.states
import QtQuick.Layouts
import "../theme"
import "../components"

Rectangle {
    id: root

    property string glyph: ""
    property string name: ""
    property string note: ""
    property string trailing: ""
    property bool chosen: false
    property bool asking: false // for a password

    signal clicked()
    signal answered(string password)

    onAskingChanged: if (root.asking) password.forceActiveFocus()

    width: ListView.view?.width ?? 0
    height: root.asking ? 88 : 48
    radius: Theme.radiusMedium
    color: root.chosen || root.asking || mouse.containsMouse ? Theme.surfaceHover : Theme.surface
    border.color: root.chosen ? Theme.accent : Theme.border
    border.width: 1
    clip: true

    Behavior on height { NumberAnimation { duration: Theme.durationFast; easing.type: Theme.easing } }
    Behavior on color { ColorAnimation { duration: Theme.durationFast } }

    activeFocusOnTab: true
    Keys.onPressed: event => { if (root.activeFocus && [Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key) && !event.modifiers) { root.clicked(); event.accepted = true } }
    FocusRing { offset: 0; show: root.activeFocus } // inside: the row is clipped
    Accessible.role: Accessible.Button
    Accessible.name: [root.name, root.note].filter(t => t).join(", ")
    Accessible.onPressAction: root.clicked()

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            spacing: 10

            Text {
                Layout.preferredWidth: 18
                horizontalAlignment: Text.AlignHCenter
                text: root.glyph
                font.family: Theme.fontMono
                font.pixelSize: 15
                color: root.chosen ? Theme.accentLine : Theme.textMuted
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Text {
                    Layout.fillWidth: true
                    text: root.name
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: root.chosen ? Font.DemiBold : Font.Normal
                    color: root.chosen ? Theme.accentLine : Theme.text
                }
                Text {
                    Layout.fillWidth: true
                    text: root.note
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    color: Theme.textMuted
                }
            }
            Text {
                text: root.chosen ? "󰄬" : root.trailing
                font.family: Theme.fontMono
                font.pixelSize: 13
                color: root.chosen ? Theme.accentLine : Theme.textMuted
            }
        }

        RowLayout {
            Layout.fillWidth: true
            visible: root.asking
            spacing: 8

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                radius: Theme.radiusSmall
                color: Theme.island
                border.color: password.activeFocus ? Theme.accentLine : Theme.border
                border.width: 1

                TextInput {
                    id: password
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    verticalAlignment: TextInput.AlignVCenter
                    echoMode: TextInput.Password
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.text
                    selectionColor: Theme.accent
                    selectedTextColor: Theme.accentText
                    selectByMouse: true
                    clip: true
                    onAccepted: if (text !== "") root.answered(text)

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: password.text === ""
                        text: Tr.t("Password")
                        font: password.font
                        color: Theme.textMuted
                    }
                }
            }
            PillButton {
                text: Tr.t("Connect")
                active: true
                enabled: password.text !== ""
                onClicked: root.answered(password.text)
            }
        }
    }
}
