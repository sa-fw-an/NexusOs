import QtQuick
import Quickshell

import qs
import qs.modules.common

LazyLoader {
    property bool extraCondition: true
    property bool ungated: false // NexusOS: lock loads before the desktop gate opens
    active: Config.ready && extraCondition && (ungated || GlobalStates.desktopGateOpen)
}
