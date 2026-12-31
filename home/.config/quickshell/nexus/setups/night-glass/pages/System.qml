import QtQuick
import qs.modules.ii.bar.dashboard

Item { // the page has its own "live", which the panel must not write
    DashSystem { anchors.fill: parent }
}
