import QtQuick
import qs.modules.ii.overlay

StyledOverlayWidget {
    id: root
    minimumWidth: 275
    minimumHeight: 100
    contentItem: FpsLimiterContent {
        radius: root.contentRadius
    }
}
