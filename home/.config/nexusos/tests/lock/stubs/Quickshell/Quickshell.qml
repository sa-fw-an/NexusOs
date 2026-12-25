pragma Singleton
import QtQuick
QtObject { property var screens: []; function env(n) { return "/nonexistent"; } function shellPath(p) { return p; } property var detached: []; function execDetached(c) { detached = detached.concat([c]); } }
