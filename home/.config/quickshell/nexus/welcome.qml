//@ pragma UseQApplication
//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
//@ pragma Env QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000

// Adjust this to make the app smaller or larger
//@ pragma Env QT_SCALE_FACTOR=1

// NexusOS first-run setup: a few short steps, then the desktop.
import qs.modules.common.motion
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.states
import qs.modules.common.functions
import qs.modules.settings.components
import qs.modules.ii.bar.dashboard.pickers

ApplicationWindow {
    id: root
    property string firstRunFilePath: FileUtils.trimFileProtocol(`${Directories.state}/user/first_run.txt`)
    property string firstRunFileContent: "This file records that the welcome window was finished."
    property bool showNextTime: false
    property bool finished: false // "Get started" or "Skip setup"; Esc and closing the window are not: it comes back at the next login
    property int step: 0
    // no step for hardware that is not there
    property bool hasWifi: false
    Process {
        running: true
        command: ["sh", "-c", "nmcli -t -f TYPE device | grep -qx wifi"]
        onExited: code => root.hasWifi = code === 0
    }
    // a computer without a web browser cannot open a single link: offer one now (~/.local/bin/nexus-open installs it)
    property bool needsBrowser: false
    property var offers: ({})
    Process {
        id: offersProc
        running: true
        command: ["sh", "-c", '[ -x "$HOME/.local/bin/nexus-open" ] && exec "$HOME/.local/bin/nexus-open" offers']
        stdout: StdioCollector { onStreamFinished: {
            try { root.offers = JSON.parse(text); } catch (e) { return; }
            const all = ["firefox", "chromium", "falkon"].filter(k => root.offers[k]);
            if (!root.needsBrowser) root.needsBrowser = all.length > 0 && !all.some(k => root.offers[k].installed) && !DesktopEntries.applications.values.some(a => (a.categories ?? []).includes("WebBrowser"));
        } }
    }
    Connections { // it was installed: say so on the page
        target: DesktopEntries
        enabled: root.needsBrowser
        function onApplicationsChanged() { offersProc.running = true; }
    }
    readonly property var steps: [welcomeStep, styleStep, hs.hasTouchpad ? touchpadStep : null, hasWifi ? wifiStep : null, placeStep, needsBrowser ? browserStep : null, keysStep, doneStep].filter(s => s)
    readonly property int stepCount: steps.length
    property var shown: null // the step on screen stays when another one is put in before it (the browser list comes late)
    onStepChanged: shown = steps[step]
    onStepsChanged: { const at = steps.indexOf(shown); if (at >= 0) step = at; shown = steps[step]; }
    readonly property var hs: HyprSettings

    visible: true
    title: Translation.tr("Welcome to NexusOS")
    minimumWidth: 640
    minimumHeight: 520
    width: 760
    height: 680 // the longest step (keys, with a touchpad) without scrolling
    color: Appearance.m3colors.m3surfaceContainerLow

    // a city that was just typed is saved: a click on a button does not take the keys from the field
    function leaveField() { if (root.activeFocusItem instanceof TextInput) bottomRow.forceActiveFocus(); }
    onClosing: {
        root.leaveField();
        // The shell shows this app at login while the first-run file is missing
        if (root.showNextTime)
            Quickshell.execDetached(["rm", "-f", root.firstRunFilePath]);
        else if (root.finished)
            Quickshell.execDetached(["bash", "-c", `mkdir -p "$(dirname '${StringUtils.shellSingleQuoteEscape(root.firstRunFilePath)}')" && echo '${StringUtils.shellSingleQuoteEscape(root.firstRunFileContent)}' > '${StringUtils.shellSingleQuoteEscape(root.firstRunFilePath)}'`]);
        Qt.quit();
    }

    Component.onCompleted: {
        MaterialThemeLoader.reapplyTheme();
        Config.readWriteDelay = 0;
        Config.blockWrites = true; // the last change is written before the window is gone
        const start = Number(Quickshell.env("NEXUS_WELCOME_STEP") ?? 0);
        if (start > 0 && start < root.stepCount) root.step = start;
    }

    Shortcut {
        sequences: [StandardKey.Cancel]
        enabled: !root.hs.modalOpen
        onActivated: root.close()
    }

    function runSwitchwall(args) {
        Quickshell.execDetached(["bash", "-c", `'${Directories.wallpaperSwitchScriptPath}' ${args}`]);
    }

    function goOn() {
        root.leaveField();
        if (root.step < root.stepCount - 1) root.step++;
        else { root.finished = true; root.close(); }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 32
        spacing: Appearance.spacing.xl
        focus: true
        Keys.onPressed: event => { // what no control took: the arrows scroll a long page, Enter with nothing chosen is the main button
            const way = { [Qt.Key_Down]: 60, [Qt.Key_Up]: -60, [Qt.Key_PageDown]: stepView.height, [Qt.Key_PageUp]: -stepView.height }[event.key];
            if (way && stepView.interactive) {
                stepView.contentY = Math.max(0, Math.min(stepView.contentY + way, stepView.contentHeight - stepView.height));
                event.accepted = true;
                return;
            }
            if ((event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter) || event.isAutoRepeat) return;
            if (root.activeFocusItem instanceof TextInput || root.activeFocusItem?.activeFocusOnTab) return;
            root.goOn();
            event.accepted = true;
        }

        // ---------------------------------------------------------------- step content
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            StyledFlickable { // small window or long words: scrolls instead of running over the buttons
                id: stepView
                anchors.fill: parent
                clip: contentHeight > height
                contentHeight: Math.max(height, stepLoader.item?.implicitHeight ?? 0)
                interactive: contentHeight > height
                Loader {
                    id: stepLoader
                    width: stepView.width
                    height: stepView.contentHeight
                    sourceComponent: root.shown
                    opacity: 1
                    onSourceComponentChanged: { stepView.atOnce = true; stepView.contentY = 0; stepView.atOnce = false; fadeIn.restart(); }
                    NumberAnimation {
                        id: fadeIn
                        target: stepLoader
                        property: "opacity"
                        from: 0
                        to: 1
                        duration: Appearance.animation.motion.effect(Appearance.animation.motion.defaultEffects)
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Appearance.animationCurves.expressiveEffects
                    }
                }
            }
        }

        // ---------------------------------------------------------------- footer
        Item {
            id: bottomRow
            Layout.fillWidth: true
            implicitHeight: buttons.implicitHeight
            Row { // in the middle of the window, whatever buttons stand beside it; long words push it aside
                anchors.verticalCenter: parent.verticalCenter
                x: Math.min((bottomRow.width - width) / 2, (skip.visible ? skip.x : next.x) - width - Appearance.spacing.m)
                spacing: Appearance.spacing.s
                Repeater {
                    model: root.stepCount
                    delegate: Rectangle {
                        required property int index
                        width: 6
                        height: 6
                        radius: 3
                        color: index === root.step ? Appearance.colors.colPrimary : Qt.alpha(Appearance.colors.colOutlineVariant, 0.9)
                        Behavior on color {
                            CAnim { baseDuration: Appearance.animation.motion.defaultEffects }
                        }
                    }
                }
            }
            RowLayout {
                id: buttons
                width: parent.width
                spacing: Appearance.spacing.s
                SettingsButton {
                    label: Translation.tr("Back")
                    opacity: root.step > 0 ? 1 : 0
                    enabled: root.step > 0
                    onClicked: { root.leaveField(); root.step--; if (root.step === 0) next.forceActiveFocus(); } // this button is off there and would drop the keys
                }
                Item { Layout.fillWidth: true }
                SettingsButton {
                    id: skip
                    visible: root.step < root.stepCount - 1
                    label: Translation.tr("Skip setup")
                    onClicked: { root.finished = true; root.close(); }
                }
                SettingsButton {
                    id: next
                    label: root.step === root.stepCount - 1 ? Translation.tr("Get started") : Translation.tr("Continue")
                    suggested: true
                    onClicked: root.goOn()
                }
            }
        }
    }

    component StepTitle: ColumnLayout {
        property string title
        property string subtitle
        Layout.fillWidth: true
        spacing: Appearance.spacing.s
        StyledText {
            Layout.fillWidth: true
            text: parent.title
            wrapMode: Text.Wrap
            font.family: Appearance.font.family.title
            font.pixelSize: 28
            font.variableAxes: Appearance.font.variableAxes.title
            color: Appearance.colors.colOnLayer0
        }
        StyledText {
            Layout.fillWidth: true
            visible: parent.subtitle.length > 0
            text: parent.subtitle
            wrapMode: Text.Wrap
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colSubtext
        }
    }

    // ---------------------------------------------------------------- 1. welcome
    Component {
        id: welcomeStep
        ColumnLayout {
            spacing: Appearance.spacing.l
            Item { Layout.fillHeight: true }
            MaterialSymbol {
                Layout.alignment: Qt.AlignHCenter
                text: "waving_hand"
                iconSize: 64
                color: Appearance.colors.colPrimary
            }
            StyledText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: Translation.tr("Welcome to NexusOS")
                font.family: Appearance.font.family.title
                font.pixelSize: 32
                font.variableAxes: Appearance.font.variableAxes.title
                color: Appearance.colors.colOnLayer0
            }
            StyledText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: Translation.tr("Let's set up a few things. It takes about a minute,\nand you can change everything later in Settings.")
                wrapMode: Text.Wrap
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
            }
            Item { Layout.fillHeight: true }
        }
    }

    // ---------------------------------------------------------------- 2. style
    Component {
        id: styleStep
        ColumnLayout {
            spacing: Appearance.spacing.l
            StepTitle {
                title: Translation.tr("Light or dark")
                subtitle: Translation.tr("Colours come from your wallpaper unless you pick an accent. More looks: Settings › Theme & colours.")
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: Appearance.spacing.l
                Repeater {
                    model: [{ dark: false, label: Translation.tr("Light") }, { dark: true, label: Translation.tr("Dark") }]
                    delegate: ColumnLayout {
                        id: opt
                        required property var modelData
                        readonly property bool active: Appearance.m3colors.darkmode === modelData.dark
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1 // equal halves, whatever the words measure
                        spacing: Appearance.spacing.s
                        Rectangle {
                            id: styleCard
                            function pick() { if (!opt.active) root.runSwitchwall(`--mode ${opt.modelData.dark ? "dark" : "light"} --noswitch`); }
                            activeFocusOnTab: true
                            Accessible.role: Accessible.RadioButton
                            Accessible.name: opt.modelData.label
                            Accessible.checked: opt.active
                            Accessible.onPressAction: styleCard.pick()
                            Keys.onPressed: event => { if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { styleCard.pick(); event.accepted = true; } }
                            FocusRing { show: styleCard.activeFocus; baseRadius: styleCard.radius; z: 2 }
                            Layout.fillWidth: true
                            implicitHeight: 130
                            radius: Appearance.rounding.small
                            color: opt.modelData.dark ? "#1e1e22" : "#f4f2f6"
                            border.width: opt.active ? 2 : 1
                            border.color: opt.active ? Appearance.colors.colPrimary : Qt.alpha(Appearance.colors.colOutlineVariant, 0.8)
                            Rectangle {
                                anchors.centerIn: parent
                                width: parent.width * 0.6
                                height: 70
                                radius: 8
                                color: opt.modelData.dark ? "#2c2c32" : "#ffffff"
                                Rectangle { x: 12; y: 16; width: parent.width * 0.5; height: 7; radius: 3; color: opt.modelData.dark ? "#55555e" : "#d4d2d8" }
                                Rectangle { x: 12; y: 32; width: parent.width * 0.7; height: 7; radius: 3; color: opt.modelData.dark ? "#44444c" : "#e4e2e8" }
                                Rectangle { x: 12; y: 48; width: parent.width * 0.35; height: 7; radius: 3; color: Appearance.colors.colPrimary }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: styleCard.pick()
                            }
                        }
                        StyledText {
                            Layout.alignment: Qt.AlignHCenter
                            text: opt.modelData.label
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: Appearance.colors.colOnLayer1
                        }
                    }
                }
            }
            SettingsGroup {
                SettingsRow {
                    title: Translation.tr("Accent colour")
                    belowContent: Flow {
                        Layout.fillWidth: true
                        spacing: Appearance.spacing.m
                        Repeater {
                            model: [
                                { c: "", n: Translation.tr("Wallpaper") }, { c: "#3584e4", n: Translation.tr("Blue") }, { c: "#2190a4", n: Translation.tr("Teal") }, { c: "#3a944a", n: Translation.tr("Green") },
                                { c: "#c88800", n: Translation.tr("Yellow") }, { c: "#ed5b00", n: Translation.tr("Orange") }, { c: "#e62d42", n: Translation.tr("Red") },
                                { c: "#d56199", n: Translation.tr("Pink") }, { c: "#9141ac", n: Translation.tr("Purple") }
                            ]
                            delegate: Rectangle {
                                id: sw
                                required property var modelData
                                readonly property bool active: (Config.options.appearance.palette.accentColor ?? "").toLowerCase() === modelData.c
                                function pick() { root.runSwitchwall(sw.modelData.c ? `--noswitch --color '${sw.modelData.c}'` : "--noswitch --color clear"); }
                                activeFocusOnTab: true
                                Accessible.role: Accessible.RadioButton
                                Accessible.name: sw.modelData.n
                                Accessible.checked: sw.active
                                Accessible.onPressAction: sw.pick()
                                Keys.onPressed: event => { if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { sw.pick(); event.accepted = true; } }
                                FocusRing { show: sw.activeFocus; baseRadius: 16 }
                                width: 32
                                height: 32
                                radius: 16
                                color: modelData.c || Appearance.colors.colPrimary
                                border.width: active ? 3 : 0
                                border.color: Appearance.colors.colOnLayer1
                                MaterialSymbol {
                                    anchors.centerIn: parent
                                    visible: !sw.modelData.c
                                    text: "wallpaper"
                                    iconSize: 16
                                    color: Appearance.colors.colOnPrimary
                                }
                                StyledToolTip { extraVisibleCondition: swMouse.containsMouse || sw.activeFocus; text: sw.modelData.n }
                                MouseArea {
                                    id: swMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: sw.pick()
                                }
                            }
                        }
                    }
                }
            }
            Item { Layout.fillHeight: true }
        }
    }

    // ---------------------------------------------------------------- 3. touchpad
    Component {
        id: touchpadStep
        ColumnLayout {
            spacing: Appearance.spacing.l
            StepTitle {
                title: Translation.tr("Touchpad")
                subtitle: Translation.tr("Pick what feels natural. You'll find more options in Settings › Mouse & touchpad.")
            }
            SettingsGroup {
                SettingsSwitchRow {
                    title: Translation.tr("Natural scrolling")
                    subtitle: Translation.tr("Scrolling moves the content, not the view.")
                    checked: root.hs.value("input.touchpad.natural_scroll", true)
                    onToggled: v => {
                        root.hs.set("input.touchpad.natural_scroll", v);
                        root.hs.setTouchpad("natural_scroll", v);
                    }
                }
                SettingsSwitchRow {
                    title: Translation.tr("Tap to click")
                    checked: root.hs.value("input.touchpad.tap_to_click", true)
                    onToggled: v => root.hs.set("input.touchpad.tap_to_click", v)
                }
                SettingsSliderRow {
                    title: Translation.tr("Scroll speed")
                    from: 0.1; to: 1.5; defaultValue: 0.5
                    fromLabel: Translation.tr("Slower"); toLabel: Translation.tr("Faster")
                    formatValue: v => `${Math.round(v * 100)}%`
                    value: root.hs.value("input.touchpad.scroll_factor", 0.5)
                    onMoved: v => root.hs.set("input.touchpad.scroll_factor", Math.round(v * 100) / 100)
                }
            }
            Item { Layout.fillHeight: true }
        }
    }

    // ---------------------------------------------------------------- 4. Wi-Fi (GNOME Initial Setup: Network)
    Component {
        id: wifiStep
        ColumnLayout {
            spacing: Appearance.spacing.l
            Component.onCompleted: Network.rescanWifi()
            StepTitle {
                title: Translation.tr("Wi-Fi")
                subtitle: Network.active ? (Network.noInternet ? Translation.tr("Connected to %1, but there is no internet.") : Translation.tr("Connected to %1.")).arg(Network.active.ssid)
                    : Network.ethernet ? Translation.tr("Connected by cable. You can join a Wi-Fi network too.")
                    : !Network.known ? Translation.tr("Checking the network…") : !Network.wifiEnabled ? Translation.tr("Wi-Fi is off.")
                    : Translation.tr("Choose a network, or continue without one.")
            }
            SettingsButton {
                visible: Network.known && !Network.wifiEnabled
                label: Translation.tr("Turn Wi-Fi on")
                onClicked: Network.enableWifi(true)
            }
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                StyledFlickable {
                    visible: Network.wifiEnabled
                    width: parent.width
                    height: wifiList.implicitHeight <= parent.height ? wifiList.implicitHeight : wifiList.wholeRows(parent.height)
                    clip: true
                    contentHeight: wifiList.implicitHeight
                    WifiList { id: wifiList; width: parent.width }
                }
            }
        }
    }

    // ---------------------------------------------------------------- 5. place (GNOME Initial Setup: Time Zone / Privacy)
    Component {
        id: placeStep
        ColumnLayout {
            spacing: Appearance.spacing.l
            StepTitle {
                title: Translation.tr("Your place")
                subtitle: Translation.tr("Used for the weather. Change it later in Settings › Desktop.")
            }
            SettingsGroup {
                CfgSwitch {
                    title: Translation.tr("Use my location")
                    subtitle: Translation.tr("When it is off or not found, the city below is used.")
                    path: "bar.weather.enableGPS"
                }
                CfgText {
                    title: Translation.tr("City")
                    path: "bar.weather.city"
                    placeholder: Translation.tr("City name")
                }
                CfgSegmented {
                    title: Translation.tr("Units")
                    path: "bar.weather.useUSCS"
                    options: [{ label: Translation.tr("Celsius"), value: false }, { label: Translation.tr("Fahrenheit"), value: true }]
                }
            }
            Item { Layout.fillHeight: true }
        }
    }

    // ---------------------------------------------------------------- a web browser
    Component {
        id: browserStep
        ColumnLayout {
            spacing: Appearance.spacing.l
            StepTitle {
                title: Translation.tr("Web browser")
                subtitle: Translation.tr("This computer has none yet. Choose one; you can go on here while it is installed.")
            }
            SettingsGroup {
                Repeater {
                    model: ["firefox", "chromium", "falkon"].filter(k => root.offers[k]).map(k => Object.assign({ id: k }, root.offers[k]))
                    delegate: SettingsRow {
                        id: browserRow
                        required property var modelData
                        icon: "public"
                        title: browserRow.modelData.name
                        subtitle: browserRow.modelData.what + (browserRow.modelData.download ? " · " + Translation.tr("downloads %1").arg(browserRow.modelData.download) : "")
                        SettingsButton {
                            enabled: !browserRow.modelData.installed
                            label: browserRow.modelData.installed ? Translation.tr("Installed") : Translation.tr("Install…")
                            onClicked: Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/nexus-open", "offer", browserRow.modelData.id])
                        }
                    }
                }
            }
            StyledText {
                Layout.fillWidth: true
                text: Translation.tr("More apps: Settings › Apps.")
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
            }
            Item { Layout.fillHeight: true }
        }
    }

    // ---------------------------------------------------------------- 6. essentials
    Component {
        id: keysStep
        ColumnLayout {
            spacing: Appearance.spacing.l
            StepTitle {
                title: Translation.tr("Get around")
                subtitle: Translation.tr("Super is the key next to Alt: it has the Windows logo, or ⌘ on an Apple keyboard.")
            }
            SettingsGroup {
                SettingsRow {
                    minHeight: 48
                    icon: "apps"
                    title: Translation.tr("All apps: the squares in the dock, at the bottom of the screen")
                }
                Repeater {
                    model: [
                        { t: Translation.tr("Search apps, files and more"), k: ["Super", "Space"] },
                        { t: Translation.tr("See all windows (Mission Control)"), k: ["Super", "Tab"] },
                        { t: Translation.tr("Switch windows"), k: ["Alt", "Tab"] },
                        { t: Translation.tr("Close a window"), k: ["Super", "Q"] },
                        { t: Translation.tr("Open Settings"), k: ["Super", "I"] },
                        { t: Translation.tr("All shortcuts"), k: ["Super", "/"] }
                    ]
                    delegate: SettingsRow {
                        required property var modelData
                        minHeight: 48
                        title: modelData.t
                        Keycaps { keys: modelData.k }
                    }
                }
                SettingsRow {
                    visible: root.hs.hasTouchpad
                    minHeight: 48
                    title: Translation.tr("Switch desktops")
                    subtitle: Translation.tr("Swipe left or right with three or four fingers.")
                }
                SettingsRow {
                    visible: root.hs.hasTouchpad
                    minHeight: 48
                    title: Translation.tr("Mission Control")
                    subtitle: Translation.tr("Swipe up with four fingers.")
                }
            }
            Item { Layout.fillHeight: true }
        }
    }

    // ---------------------------------------------------------------- 7. done
    Component {
        id: doneStep
        ColumnLayout {
            spacing: Appearance.spacing.l
            Item { Layout.fillHeight: true }
            MaterialSymbol {
                Layout.alignment: Qt.AlignHCenter
                text: "check_circle"
                iconSize: 64
                color: Appearance.colors.colPrimary
            }
            StyledText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: Translation.tr("You're all set")
                font.family: Appearance.font.family.title
                font.pixelSize: 32
                font.variableAxes: Appearance.font.variableAxes.title
                color: Appearance.colors.colOnLayer0
            }
            StyledText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: Translation.tr("Everything else lives in Settings (Super+I).")
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
            }
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: Appearance.spacing.s
                SettingsButton {
                    label: Translation.tr("Open Settings")
                    onClicked: Quickshell.execDetached([Quickshell.shellPath("scripts/settings/open.sh")])
                }
            }
            Item { Layout.fillHeight: true }
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: Appearance.spacing.s
                StyledSwitch {
                    Accessible.name: Translation.tr("Show this again at the next login")
                    checked: root.showNextTime
                    onClicked: root.showNextTime = checked
                }
                StyledText {
                    text: Translation.tr("Show this again at the next login")
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: Appearance.colors.colSubtext
                }
            }
        }
    }
}
