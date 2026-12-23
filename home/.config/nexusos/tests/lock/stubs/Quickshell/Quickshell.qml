pragma Singleton
import QtQuick
QtObject { property var screens: []; function env(n) { return "/nonexistent"; } function shellPath(p) { return p; } function execDetached(c) {} }
