pragma ComponentBehavior: Bound
import QtQuick

// Can lay its children out as a row or as a column.
// Qt's Row is a Grid with a fixed direction, so this one is based on Grid.
// Named after the row-or-column widget of GTK.
Grid {
    id: root
    
    property bool vertical: false
    columns: vertical ? 1 : -1
    rows: vertical ? -1 : 1

    property alias spacing: root.rowSpacing
    columnSpacing: rowSpacing
}
