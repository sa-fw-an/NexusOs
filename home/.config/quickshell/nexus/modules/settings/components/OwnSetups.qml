pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.menu
import qs.modules.common.widgets
import "cfg.js" as Cfg

// The user's own setups in Settings > Theme & colours: save, import, and the menu of a card with its questions
SettingsRow {
    id: root
    property var setup: null // the one the menu or a question is about
    readonly property bool here: root.setup?.id === Setups.current
    property string note: ""
    property bool bad: false

    title: Translation.tr("Your own setup")
    subtitle: Setups.busy ? Translation.tr("One moment…") : root.note || Translation.tr("Save the desktop as it is now, to come back to it or to share it.")
    subtitleColor: root.bad && !Setups.busy ? Appearance.m3colors.m3error : Appearance.colors.colSubtext

    function say(text: string, bad: bool): void { root.note = text; root.bad = bad; quiet.restart(); }
    function openMenu(s: var, button: Item): void {
        root.setup = s;
        const p = button.mapToItem(menu.parent, 0, button.height + Appearance.spacing.xs);
        menu.x = Math.max(8, Math.min(menu.parent.width - menu.width - 8, p.x + button.width - menu.width));
        menu.y = p.y + menu.height > menu.parent.height - 8 ? Math.max(8, p.y - button.height - menu.height - 2 * Appearance.spacing.xs) : p.y;
        menu.open();
    }
    function askName(s: var): void {
        root.setup = s;
        nameField.text = s?.name ?? "";
        nameDialog.open();
        nameField.selectAll();
        nameField.forceActiveFocus();
    }
    function nameGiven(): void {
        const name = nameField.text.trim();
        if (name === "" || Setups.busy) return;
        nameDialog.close();
        if (root.setup) Setups.rename(root.setup.id, name); else Setups.keep(name);
        mixDialog.close();
    }

    readonly property Timer _quiet: Timer { id: quiet; interval: 8000; onTriggered: { root.note = ""; root.bad = false; } }
    readonly property Connections _told: Connections {
        target: Setups
        function onTold(text: string, bad: bool): void { root.say(text, bad); }
    }
    readonly property FilePicker _file: FilePicker {
        id: filePicker
        title: Translation.tr("Choose a setup file")
        filters: ["Setups:*.nexus-setup"]
        folder: FileUtils.trimFileProtocol(Directories.downloads)
        onAccepted: path => Setups.add(path)
    }
    readonly property FilePicker _picture: FilePicker {
        id: picturePicker
        property string setupId: ""
        images: true
        title: Translation.tr("Choose a picture")
        onAccepted: path => Setups.setPicture(picturePicker.setupId, path)
    }
    readonly property FilePicker _folder: FilePicker {
        id: folderPicker
        directory: true
        title: Translation.tr("Choose a folder")
        folder: shareDialog.folder
        onAccepted: path => shareDialog.folder = path
    }

    readonly property MixDialog _mix: MixDialog { id: mixDialog; onKept: root.askName(null) }

    SettingsButton {
        label: Translation.tr("Mix…")
        enabled: !Setups.busy
        onClicked: mixDialog.open()
        StyledToolTip { text: Translation.tr("Take each part of the desktop from another setup") }
    }
    SettingsButton {
        label: Translation.tr("Import…")
        enabled: !Setups.busy
        onClicked: filePicker.open()
    }
    SettingsButton {
        label: Translation.tr("Save…")
        suggested: true
        enabled: !Setups.busy
        onClicked: root.askName(null)
    }

    readonly property Popup _menu: Popup {
        id: menu
        parent: Overlay.overlay
        padding: Appearance.spacing.xs
        width: list.implicitWidth + 2 * padding
        height: list.implicitHeight + 2 * padding
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        background: MenuSurface {}
        onOpened: { list.current = null; list.forceActiveFocus(); }
        contentItem: MenuList {
            id: list
            minWidth: 220
            entries: [
                { icon: "edit", text: Translation.tr("Rename…"), run: () => root.askName(root.setup) },
                ...(root.here ? [
                    { icon: "sync", text: Translation.tr("Update from the desktop"), run: () => Setups.update() },
                    { icon: "photo_camera", text: Translation.tr("Take a new picture"), run: () => Setups.shoot(root.setup.id, Translation.tr("New picture taken.")) }] : []),
                { icon: "image", text: Translation.tr("Choose a picture…"), run: () => { picturePicker.setupId = root.setup.id; picturePicker.open(); } },
                { icon: "ios_share", text: Translation.tr("Share…"), run: () => shareDialog.open() },
                { separator: true },
                { icon: "delete", text: Translation.tr("Delete…"), run: () => deleteDialog.open() }
            ].map(e => Object.assign(e, { enabled: !Setups.busy }))
            onTriggered: index => { const e = list.entries[index]; menu.close(); e.run(); }
        }
    }

    readonly property SettingsDialog _name: SettingsDialog {
        id: nameDialog
        title: root.setup ? Translation.tr("Rename the setup") : Translation.tr("Save as a new setup")
        description: root.setup ? "" : Translation.tr("Keeps the bar, Dock, widgets, style and wallpaper. Your windows step aside for a moment while the picture is taken.")
        SettingsTextField {
            id: nameField
            Layout.fillWidth: true
            maximumLength: 40
            placeholderText: Translation.tr("Name")
            onAccepted: root.nameGiven()
        }
        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton { label: Translation.tr("Cancel"); onClicked: nameDialog.close() },
            SettingsButton {
                label: root.setup ? Translation.tr("Rename") : Translation.tr("Save")
                suggested: true
                enabled: nameField.text.trim() !== ""
                onClicked: root.nameGiven()
            }
        ]
    }
    readonly property SettingsDialog _delete: SettingsDialog {
        id: deleteDialog
        title: Translation.tr("Delete %1?").arg(root.setup?.name ?? "")
        description: root.here ? Translation.tr("You go back to the standard desktop. This can't be undone.") : Translation.tr("This can't be undone.")
        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton { label: Translation.tr("Cancel"); onClicked: deleteDialog.close() },
            SettingsButton {
                label: Translation.tr("Delete")
                destructive: true
                onClicked: { deleteDialog.close(); Setups.remove(root.setup.id); }
            }
        ]
    }
    readonly property SettingsDialog _share: SettingsDialog {
        id: shareDialog
        property string folder: FileUtils.trimFileProtocol(Directories.downloads)
        property bool plain: false
        property bool withWallpaper: true
        readonly property string wall: Setups.wallpaperOf(root.setup)
        readonly property bool online: (root.setup?.wallpaper?.file ?? "") !== "" // anyone can download it
        readonly property bool sendable: shareDialog.wall !== "" && !shareDialog.online && !Setups.isVideo(shareDialog.wall)
        title: Translation.tr("Share %1").arg(root.setup?.name ?? "")
        description: Translation.tr("Saves one file that others can import.")
        onAboutToShow: shareDialog.plain = false
        SetupPicture {
            Layout.fillWidth: true
            implicitHeight: width * 9 / 16
            visible: !shareDialog.plain
            setup: root.setup ?? { id: Setups.base }
            pixels: 960
        }
        SettingsSwitchRow {
            title: Translation.tr("Show my desktop")
            subtitle: shareDialog.plain ? Translation.tr("The picture is only the wallpaper.") : Translation.tr("Others see this picture. Check it for private things.")
            enabled: shareDialog.wall !== "" && !Setups.isVideo(shareDialog.wall)
            checked: !shareDialog.plain
            onToggled: v => shareDialog.plain = !v
        }
        SettingsSwitchRow {
            visible: shareDialog.sendable
            title: Translation.tr("Include the wallpaper")
            checked: shareDialog.withWallpaper
            onToggled: v => shareDialog.withWallpaper = v
        }
        SettingsRow {
            title: Translation.tr("Save in")
            subtitle: Cfg.tilde(shareDialog.folder, Quickshell.env("HOME"))
            SettingsButton { label: Translation.tr("Change…"); onClicked: folderPicker.open() }
        }
        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton { label: Translation.tr("Cancel"); onClicked: shareDialog.close() },
            SettingsButton {
                label: Translation.tr("Save file")
                suggested: true
                onClicked: { shareDialog.close(); Setups.share(root.setup.id, shareDialog.folder, shareDialog.plain, shareDialog.sendable && shareDialog.withWallpaper); }
            }
        ]
    }
}
