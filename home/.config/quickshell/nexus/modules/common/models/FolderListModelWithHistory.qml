import QtQuick
import Qt.labs.folderlistmodel

FolderListModel {
    id: root
    property list<url> folderHistory: []
    property int currentFolderHistoryIndex: -1

    function pushToHistory(path) {
        if (`${folderHistory[currentFolderHistoryIndex]}` === `${path}`) // back and forward come here too
            return;
        folderHistory = folderHistory.slice(0, currentFolderHistoryIndex + 1);
        folderHistory.push(path);
        currentFolderHistoryIndex = folderHistory.length - 1;
    }

    function navigateUp() {
        if (`${root.parentFolder}` !== "") root.folder = root.parentFolder; // "/" has none
    }

    function navigateBack() {
        if (currentFolderHistoryIndex === 0)
            return;
        currentFolderHistoryIndex--;
        root.folder = folderHistory[currentFolderHistoryIndex];
    }

    function navigateForward() {
        if (currentFolderHistoryIndex >= folderHistory.length - 1) return;
        currentFolderHistoryIndex++;
        root.folder = folderHistory[currentFolderHistoryIndex];
    }

    onFolderChanged: {
        pushToHistory(folder);
    }

    Component.onCompleted: {
        root.folderHistory = [root.folder]
        root.currentFolderHistoryIndex = 0
    }
}
