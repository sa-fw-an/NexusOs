import QtQuick
Item {
    component S: QtObject { property bool watchFiles: true }
    property S settings: S {}
}
