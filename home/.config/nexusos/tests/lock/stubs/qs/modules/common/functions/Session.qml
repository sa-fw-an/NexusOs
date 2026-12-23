pragma Singleton
import QtQuick
QtObject { property var done: []; function powerAction(a) { done = done.concat([a]); } }
