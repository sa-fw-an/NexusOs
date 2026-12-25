pragma Singleton
import QtQuick
QtObject {
    property bool screenLocked: false
    property bool screenUnlocking: false
    property bool screenUnlockFailed: false
    property bool screenLockContainsCharacters: false
    property double lastFingerprintUnlock: 0
    property double lastUnlockAt: 0
    property bool lockRevealed: true
    property bool lockPreviewOpen: false
    property bool desktopGateOpen: false
    property bool lockSceneUp: false
    signal justUnlocked()
}
