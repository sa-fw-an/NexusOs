pragma ComponentBehavior: Bound
import QtQuick

// Can lay its children out as a row or as a column.
// Qt's Row is a Grid with a fixed direction, so this one is based on Grid.
// Named after the row-or-column widget of GTK.
Grid {
    id: root
    
    property bool vertical: false
    // set one after the other: for a moment with one row and one column there would be room for one child only
    function arrange(): void {
        if (vertical) { rows = -1; columns = 1; }
        else { columns = -1; rows = 1; }
    }
    onVerticalChanged: arrange()
    Component.onCompleted: arrange()

    property alias spacing: root.rowSpacing
    columnSpacing: rowSpacing
}
