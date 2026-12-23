pragma Singleton
import QtQuick
QtObject {
    property bool ready: false
    property bool isNewHyprlandInstance: false
    property QtObject states: QtObject { property bool screenLocked: false; property int lockFingerFailures: 0 }
}
