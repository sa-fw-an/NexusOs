import QtQuick

// A picture in half cells: read very small, shown large without smoothing.
Image {
    property int cells: 24
    sourceSize: Qt.size(cells, cells)
    fillMode: Image.PreserveAspectCrop
    smooth: false
    mipmap: false
    asynchronous: true
}
