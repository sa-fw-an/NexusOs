import qs.services
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.settings.components

SettingsPage {
    id: page
    title: Translation.tr("Date & time")

    property bool ntp: true
    property string timezone: ""
    property var zones: []
    property string message: ""

    Runner { id: runner }
    function refresh() {
        runner.run(["bash", "-c", "timedatectl show -p NTP -p Timezone; echo ---; timedatectl list-timezones"], (c, out) => {
            const [head, list] = out.split("---\n");
            const kv = {};
            for (const line of head.trim().split("\n")) {
                const i = line.indexOf("=");
                kv[line.slice(0, i)] = line.slice(i + 1);
            }
            page.ntp = kv.NTP === "yes";
            page.timezone = kv.Timezone ?? "";
            page.zones = (list ?? "").trim().split("\n").filter(Boolean);
        });
    }
    Component.onCompleted: refresh()
    function pickZone(zone) {
        if (!zone) return;
        if (zone === page.timezone) { tzDialog.close(); return; }
        runner.act(["timedatectl", "set-timezone", zone], code => {
            page.message = code !== 0 ? Translation.tr("Couldn't change the time zone.") : "";
            page.refresh();
        });
        tzDialog.close();
    }

    SettingsGroup {
        SettingsSwitchRow {
            title: Translation.tr("Automatic date and time")
            subtitle: Translation.tr("Uses the internet to keep the clock right. Changing this needs your password.")
            checked: page.ntp
            onToggled: v => runner.act(["timedatectl", "set-ntp", v ? "true" : "false"], code => {
                page.message = code !== 0 ? Translation.tr("Couldn't change automatic time.") : "";
                page.refresh();
            })
        }
        SettingsRow {
            title: Translation.tr("Time zone")
            subtitle: page.timezone.replace(/_/g, " ")
            clickable: true
            showChevron: true
            onClicked: tzDialog.open()
        }
        SettingsRow {
            visible: page.message.length > 0
            title: page.message
            minHeight: 44
        }
    }

    SettingsGroup {
        title: Translation.tr("Clock")
        SettingsRow {
            title: Translation.tr("Time format")
            SettingsSegmented {
                options: [{ label: Translation.tr("24-hour"), value: "hh:mm" }, { label: Translation.tr("AM / PM"), value: "h:mm AP" }]
                currentValue: Config.options.time.format === "h:mm ap" ? "h:mm AP" : Config.options.time.format
                onSelected: v => {
                    // keep the lock screen (hyprlock) in sync, as the shell always did
                    const conf = `${FileUtils.trimFileProtocol(Directories.config)}/hypr/hyprlock.conf`;
                    Quickshell.execDetached(["bash", "-c", v === "hh:mm" ? `sed -i 's/\\$TIME12\\b/$TIME/' '${conf}'` : `sed -i 's/\\$TIME\\b/$TIME12/' '${conf}'`]);
                    // GTK apps (file chooser "Modified" column, GNOME apps) follow the same 12 / 24 h choice
                    const cf = v === "hh:mm" ? "24h" : "12h";
                    Quickshell.execDetached(["bash", "-c", `gsettings set org.gnome.desktop.interface clock-format ${cf}; gsettings set org.gtk.Settings.FileChooser clock-format ${cf}; gsettings set org.gtk.gtk4.Settings.FileChooser clock-format ${cf}`]);
                    Config.options.time.format = v;
                }
            }
        }
        CfgSwitch {
            title: Translation.tr("Show seconds")
            path: "time.secondPrecision"
        }
    }

    SettingsDialog {
        id: tzDialog
        title: Translation.tr("Time zone")
        width: 480
        onOpened: {
            tzSearch.text = "";
            tzDialog.mark();
            tzSearch.forceActiveFocus();
        }
        function mark(): void { // Enter without a search keeps the zone that is set
            tzList.currentIndex = tzSearch.text.trim() === "" ? tzList.model.indexOf(page.timezone) : 0;
            tzList.positionViewAtIndex(Math.max(0, tzList.currentIndex), ListView.Center);
        }
        SettingsTextField {
            id: tzSearch
            Layout.fillWidth: true
            placeholderText: Translation.tr("Search cities and regions")
            wrapMode: TextEdit.NoWrap
            // keyboard picking (GNOME's time zone search): arrows move, Enter sets the highlighted zone
            onTextChanged: Qt.callLater(tzDialog.mark) // the list follows the text a moment later
            Keys.onDownPressed: tzList.currentIndex = Math.min(tzList.count - 1, tzList.currentIndex + 1)
            Keys.onUpPressed: tzList.currentIndex = Math.max(0, tzList.currentIndex - 1)
            onAccepted: page.pickZone(tzList.model[tzList.currentIndex])
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 320
            radius: Appearance.rounding.verysmall
            color: Appearance.m3colors.m3surfaceContainer
            clip: true
            ListView {
                id: tzList
                anchors.fill: parent
                anchors.margins: Appearance.spacing.xs
                boundsBehavior: Flickable.StopAtBounds
                model: {
                    const q = tzSearch.text.trim().toLowerCase().replace(/ /g, "_");
                    return page.zones.filter(z => !q || z.toLowerCase().includes(q));
                }
                StyledText {
                    anchors.centerIn: parent
                    visible: tzSearch.text.trim() !== "" && tzList.count === 0
                    text: Translation.tr("No results")
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colSubtext
                }
                delegate: Rectangle {
                    id: tzItem
                    required property string modelData
                    readonly property bool current: modelData === page.timezone
                    width: ListView.view.width
                    height: 40
                    radius: Appearance.rounding.verysmall - 2
                    color: current ? Appearance.colors.colCurrent : tzMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
                    border.width: tzItem.ListView.isCurrentItem && !tzItem.current ? 2 : 0
                    border.color: tzItem.current ? Appearance.colors.colOnCurrent : Appearance.colors.colFocus
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        x: 12
                        width: parent.width - 24
                        text: tzItem.modelData.replace(/_/g, " ").replace(/\//g, " › ")
                        elide: Text.ElideRight
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.weight: tzItem.current ? Font.Medium : Font.Normal
                        color: tzItem.current ? Appearance.colors.colOnCurrent : Appearance.colors.colOnLayer1
                    }
                    MouseArea {
                        id: tzMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            page.pickZone(tzItem.modelData);
                        }
                    }
                }
            }
        }
        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton { label: Translation.tr("Cancel"); onClicked: tzDialog.close() }
        ]
    }
}
