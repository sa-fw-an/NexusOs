import qs.services
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings.components
import qs.modules.settings.users
import qs.modules.common.act

SettingsPage {
    id: page
    title: Translation.tr("Users")

    readonly property string user: Quickshell.env("USER")
    property string realName: ""
    property string icon: ""
    property int uid: 1000
    property string message: ""
    property int iconRev: 0
    property bool admin: true // from the wheel group (GNOME account type)

    Runner { id: runner }
    readonly property string objPath: `/org/freedesktop/Accounts/User${page.uid}`
    function refresh() {
        runner.run(["bash", "-c", 'echo "uid=$(id -u)"; '
            + 'g() { busctl --json=short get-property org.freedesktop.Accounts "/org/freedesktop/Accounts/User$(id -u)" org.freedesktop.Accounts.User "$1" 2>/dev/null | jq -r .data; }; '
            + 'echo "name=$(g RealName)"; f=$(g IconFile); [ -f "$f" ] && echo "icon=$f"; '
            + 'id -nG | tr " " "\\n" | grep -qxE "wheel|sudo|admin" || echo standard'], (c, out) => {
            const v = {};
            for (const l of out.split("\n")) { const i = l.indexOf("="); v[i < 0 ? l : l.slice(0, i)] = l.slice(i + 1); }
            page.uid = Number(v.uid) || 1000;
            page.realName = v.name ?? "";
            page.icon = v.icon ?? "";
            page.admin = !("standard" in v);
            page.iconRev++;
        });
    }
    Component.onCompleted: refresh()

    SettingsGroup {
        SettingsRow {
            minHeight: 120
            belowContent: RowLayout {
                Layout.fillWidth: true
                spacing: Appearance.spacing.l
                Rectangle {
                    implicitWidth: 80
                    implicitHeight: 80
                    radius: 40
                    color: Appearance.colors.colSecondaryContainer
                    clip: true
                    layer.enabled: true
                    Image {
                        id: avatar
                        anchors.fill: parent
                        fillMode: Image.PreserveAspectCrop
                        cache: false
                        sourceSize.width: 160
                        source: page.icon ? `file://${page.icon}?${page.iconRev}` : ""
                        visible: status === Image.Ready
                    }
                    StyledText {
                        anchors.centerIn: parent
                        visible: avatar.status !== Image.Ready
                        text: (Array.from(page.realName || page.user || "?")[0] ?? "?").toUpperCase() // code point, not half an emoji
                        font.pixelSize: 32
                        color: Appearance.colors.colOnSecondaryContainer
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Appearance.spacing.xxs
                    StyledText {
                        Layout.fillWidth: true // a long name elides instead of running under the button
                        elide: Text.ElideRight
                        text: page.realName || page.user
                        font.family: Appearance.font.family.title
                        font.pixelSize: Appearance.font.pixelSize.title
                        color: Appearance.colors.colOnLayer0
                    }
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: `${page.user} · ${page.admin ? Translation.tr("Administrator") : Translation.tr("Standard")}`
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        color: Appearance.colors.colSubtext
                    }
                }
                SettingsButton {
                    label: Translation.tr("Change picture…")
                    onClicked: avatarFile.open()
                }
            }
        }
    }

    SettingsGroup {
        title: Translation.tr("Account")
        SettingsRow {
            title: Translation.tr("Name")
            SettingsTextField {
                id: nameField
                property bool asked: false
                implicitWidth: 260
                text: page.realName
                placeholderText: page.user
                onEditingFinished: {
                    if (text === page.realName || nameField.asked) return;
                    nameField.asked = true;
                    runner.run(["busctl", "call", "org.freedesktop.Accounts", page.objPath, "org.freedesktop.Accounts.User", "SetRealName", "s", text],
                        code => {
                            nameField.asked = false;
                            if (code !== 0) nameField.text = Qt.binding(() => page.realName); // else it asks again when the field is left
                            page.message = code === 0 ? "" : Translation.tr("The name couldn't be changed.");
                            page.refresh();
                        });
                }
            }
        }
        SettingsRow {
            title: Translation.tr("Password")
            SettingsButton {
                label: Translation.tr("Change…")
                onClicked: passwordDialog.start()
            }
        }
        SettingsRow {
            visible: page.message.length > 0
            title: page.message
            wrapTitle: true
            minHeight: 44
        }
    }

    SettingsGroup {
        title: Translation.tr("Other people")
        SettingsRow {
            icon: "group"
            title: Translation.tr("One account on this computer")
            subtitle: Translation.tr("NexusOS is set up for one person. A second person can't be added here yet.")
        }
    }

    PasswordDialog {
        id: passwordDialog
        onChanged: message => page.message = message
    }

    FilePicker {
        id: avatarFile
        title: Translation.tr("Choose a picture")
        images: true
        folder: Directories.pictures.toString().replace(/^file:\/\//, "")
        onAccepted: path => {
            // AccountsService keeps its own copy, of 1 MB at most (GNOME Settings also makes it 512 px); ~/.face is read by some apps directly
            runner.run(["bash", "-c", 't=$(mktemp "$HOME/.face.XXXXXX") || exit 1; trap \'rm -f "$t"\' EXIT; '
                + 'magick "-[0]" -auto-orient -thumbnail "500x500^" -gravity center -extent 500x500 -depth 8 "png:$t" < "$1" || cp -f -- "$1" "$t" || exit 1; '
                + 'chmod 644 "$t"; busctl call org.freedesktop.Accounts "$2" org.freedesktop.Accounts.User SetIconFile s "$t" && mv -f "$t" "$HOME/.face"', "x", path, page.objPath],
                code => {
                    page.message = code === 0 ? "" : Translation.tr("The picture couldn't be changed.");
                    page.refresh();
                });
        }
    }
}
