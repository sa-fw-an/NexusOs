import QtQuick
QtObject { property string path; property bool watchChanges; property bool printErrors; property bool blockLoading; property bool blockWrites; signal fileChanged(); function reload() {} function text() { return "{}"; } function setText(t) {} }
