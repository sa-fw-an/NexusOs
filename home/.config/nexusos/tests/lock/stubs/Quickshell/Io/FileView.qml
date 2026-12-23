import QtQuick
QtObject { property string path; property bool watchChanges; property bool printErrors; signal fileChanged(); function reload() {} }
