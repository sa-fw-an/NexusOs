import QtQuick
QtObject { enum P { Hours, Minutes, Seconds } property int precision; property bool enabled: true; onEnabledChanged: if (enabled) date = new Date(); property date date: new Date() }
