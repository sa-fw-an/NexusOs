import QtQuick
import org.kde.kirigami as Kirigami

Kirigami.Icon {
    id: root
    
    property real implicitSize: 26
    implicitWidth: implicitSize
    implicitHeight: implicitSize

    roundToIconSize: false
    animated: true // only a fade from one icon to the next
}
