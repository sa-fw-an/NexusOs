pragma Singleton
import QtQuick
import qs.modules.common

QtObject {
    readonly property string clockFormat: Config.options.time.format
    readonly property bool clockShowsSeconds: false
}
