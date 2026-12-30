import QtQuick
import QtQuick.Layouts

// A group further down a long page: the page shows without it, and it is built in small steps right after,
// so that opening the page does not hold up the shell.
//   LaterGroup { SettingsGroup { ... } }     a condition for the whole group goes on LaterGroup's `visible`
Loader {
    id: later
    default property Component group
    readonly property string title: later.item?.title ?? "" // for the heading that stays at the top of the page
    Layout.fillWidth: true
    asynchronous: true
    sourceComponent: later.group
    // the steps are only small while frames are drawn: with nothing moving, all of it would be built in one go
    FrameAnimation { running: later.status === Loader.Loading }
}
