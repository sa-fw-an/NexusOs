import qs.services
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings.components

SettingsPage {
    id: page
    title: Translation.tr("Users")

    readonly property string user: Quickshell.env("USER")
    property string realName: ""
    property string icon: ""
    property int uid: 1000
    property string message: ""
    property int iconRev: 0
    property bool admin: true // was always "Administrator"; now from the wheel group (GNOME account type)

    Runner { id: runner }
    readonly property string objPath: `/org/freedesktop/Accounts/User${page.uid}`
    function refresh() {
        runner.run(["bash", "-c", `id -u; busctl get-property org.freedesktop.Accounts /org/freedesktop/Accounts/User$(id -u) org.freedesktop.Accounts.User RealName; f=$(busctl get-property org.freedesktop.Accounts /org/freedesktop/Accounts/User$(id -u) org.freedesktop.Accounts.User IconFile | sed 's/^s "//; s/"$//'); [ -f "$f" ] && echo "s \"$f\"" || echo ""; id -nG | tr ' ' '\\n' | grep -qxE 'wheel|sudo|admin' && echo admin || echo standard`], (c, out) => {
            const l = out.replace(/^\n+/, "").split("\n");
            page.uid = Number(l[0]) || 1000;
            page.realName = (l[1] ?? "").replace(/^s "/, "").replace(/"$/, "");
            page.icon = (l[2] ?? "").replace(/^s "/, "").replace(/"$/, "");
            page.admin = (l[3] ?? "admin").trim() !== "standard";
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
                implicitWidth: 260
                text: page.realName
                placeholderText: page.user
                onEditingFinished: {
                    if (text === page.realName) return;
                    runner.run(["busctl", "call", "org.freedesktop.Accounts", page.objPath, "org.freedesktop.Accounts.User", "SetRealName", "s", text],
                        code => {
                            page.message = code === 0 ? "" : Translation.tr("The name couldn't be changed.");
                            page.refresh();
                        });
                }
            }
        }
        SettingsRow {
            title: Translation.tr("Password")
            subtitle: Translation.tr("Opens a terminal to change your password.")
            SettingsButton {
                label: Translation.tr("Change…")
                onClicked: Quickshell.execDetached(["bash", "-c", Config.options.apps.changePassword])
            }
        }
        SettingsRow {
            visible: page.message.length > 0
            title: page.message
            minHeight: 44
        }
    }

    FilePicker {
        id: avatarFile
        title: Translation.tr("Choose a picture")
        images: true
        folder: Directories.pictures.toString().replace(/^file:\/\//, "")
        onAccepted: path => {
            // AccountsService keeps its own copy; ~/.face is read by some apps directly
            runner.run(["bash", "-c", 'cp -f "$1" "$HOME/.face" && busctl call org.freedesktop.Accounts "$2" org.freedesktop.Accounts.User SetIconFile s "$HOME/.face"', "x", path, page.objPath],
                code => {
                    page.message = code === 0 ? "" : Translation.tr("The picture couldn't be changed.");
                    page.refresh();
                });
        }
    }
}
