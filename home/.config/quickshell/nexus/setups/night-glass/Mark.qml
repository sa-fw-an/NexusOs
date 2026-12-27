import QtQuick

// The screen is being recorded or shared.
Key {
    id: root
    property string sign: ""
    width: 40; height: 40
    bare: true
    Icon { anchors.centerIn: parent; text: root.sign; size: 20; color: Look.danger }
}
