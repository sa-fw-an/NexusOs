import QtQuick
import qs.services as Nexus
import qs.services.core
import qs.services.media

// Which counted services a face or an island page needs, held only while it is on show.
Item {
    id: root
    property bool active: true
    property bool weather: false
    property bool stats: false
    property bool media: false // with the position
    property bool cover: false
    visible: false

    ServiceRef { service: Nexus.ResourceUsage; active: root.active && root.stats }
    ServiceRef { service: StatsService; active: root.active && root.stats }
    ServiceRef { service: MediaService; active: root.active && root.media }

    property var held: ({ weather: false, media: false })
    function sync(): void {
        const w = root.active && root.weather, m = root.active && (root.media || root.cover)
        if (w !== root.held.weather) Nexus.Weather.users += w ? 1 : -1
        if (m !== root.held.media) MediaIsland.viewers += m ? 1 : -1
        root.held = { weather: w, media: m }
    }
    onActiveChanged: root.sync()
    Component.onCompleted: root.sync()
    Component.onDestruction: {
        if (root.held.weather) Nexus.Weather.users--
        if (root.held.media) MediaIsland.viewers--
    }
}
