pragma ComponentBehavior: Bound
import qs.modules.common.motion
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.states
import qs.modules.common.functions
import qs.modules.settings.components
import qs.modules.settings.components.time

// Theme & colours: where colours come from (wallpaper / preset / custom accent), light & dark (with an
// automatic schedule), widget style and app theming. Everything goes through scripts/colors/switchwall.sh, so
// the shell, GTK, Qt, kitty and Hyprland recolour together; the shell change is revealed with the circle wipe.
SettingsPage {
    id: page
    title: Translation.tr("Theme & colours")

    readonly property string switchwall: Directories.wallpaperSwitchScriptPath
    readonly property bool dark: MaterialThemeLoader.effectiveDark // the chosen one, from the click on
    readonly property var palette: Config.options.appearance.palette
    readonly property string accent: page.palette.accentColor ?? ""
    readonly property string presetId: page.palette.source === "preset" ? (page.palette.preset ?? "") : ""
    // auto = wallpaper, accent = custom colour, preset = one of scripts/colors/presets.json
    readonly property string source: page.presetId ? "preset" : (page.accent ? "accent" : "auto")
    readonly property var activePreset: page.presets.find(p => p.id === page.presetId) ?? null

    property string view: "auto"
    Component.onCompleted: {
        page.view = page.source === "accent" ? "custom" : page.source === "preset" ? "presets" : "auto";
        Appearance.style.loadStyles();
    }

    property var presets: []
    FileView {
        path: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/colors/presets.json`
        blockLoading: true
        onLoaded: {
            try {
                page.presets = JSON.parse(text()).presets;
            } catch (e) {
                console.warn("[Settings] presets.json:", e);
            }
        }
    }

    // a click is "busy" until the generated colours arrive
    property string pending: ""
    onSourceChanged: {
        page.view = page.source === "accent" ? "custom" : page.source === "preset" ? "presets" : "auto"; // show what is in use now
    }
    Connections {
        target: MaterialThemeLoader
        function onLastPaletteChanged() { page.pending = ""; }
    }
    // The shell remembers the choice itself and switchwall.sh writes the same into the file. With the script alone, a setting
    // changed before its write had come back saved the old palette over it: the choice (or an Undo) was lost.
    function remember(source, preset, accent) {
        const p = Config.options.appearance.palette;
        p.preset = preset; p.accentColor = accent; p.source = source;
    }
    Timer {
        running: page.pending.length > 0
        interval: 15000
        onTriggered: page.pending = ""
    }

    function runSwitchwall(args) {
        MaterialThemeLoader.wipeOnNextChange();
        Quickshell.execDetached(["bash", "-c", `'${page.switchwall}' ${args}`]);
    }
    // the switches of "Colours in apps" take effect now, not at the next theme change
    Connections {
        target: Config.options.appearance.wallpaperTheming
        function onEnableAppsAndShellChanged() { appColours.restart(); }
        function onEnableQtAppsChanged() { appColours.restart(); }
        function onEnableTerminalChanged() { appColours.restart(); }
    }
    Connections {
        target: Config.options.appearance.wallpaperTheming.terminalGenerationProps
        function onForceDarkModeChanged() { appColours.restart(); }
        function onHarmonyChanged() { appColours.restart(); }
        function onHarmonizeThresholdChanged() { appColours.restart(); }
        function onTermFgBoostChanged() { appColours.restart(); }
    }
    Timer {
        id: appColours
        interval: 600
        onTriggered: Quickshell.execDetached([page.switchwall, "--noswitch"])
    }
    Component.onDestruction: { // the page is left before they were due
        if (appColours.running) Quickshell.execDetached([page.switchwall, "--noswitch"]);
        if (paletteLater.running) page.applyPalette(paletteLater.palette);
    }
    function applyPreset(id) {
        if (id === page.presetId || page.pending) return;
        page.remember("preset", id, "");
        page.pending = `preset:${id}`;
        page.runSwitchwall(`--noswitch --preset '${id}'`);
        Appearance.style.applyPaletteHook(id);
    }
    function applyAuto() {
        if (page.source === "auto") return;
        page.remember("auto", "", "");
        page.pending = "auto";
        page.runSwitchwall("--noswitch --auto");
    }
    function applyAccent(c) {
        const hex = String(c).toLowerCase().replace(/^(?=[0-9a-f]{6}$)/, "#");
        if (!/^#[0-9a-f]{6}$/.test(hex) || (page.source === "accent" && page.accent.toLowerCase() === hex)) return;
        page.remember("accent", "", hex);
        page.pending = `accent:${hex}`;
        page.runSwitchwall(`--noswitch --color '${hex}'`);
    }
    // For automated tests over IPC (`qs -c nexus ipc call settings pageCall themeState ""`)
    function showView(v) {
        page.view = v;
        return page.view;
    }
    function themeState() {
        return { source: page.source, preset: page.presetId, pending: page.pending, view: page.view, accent: page.accent, dark: page.dark, presets: page.presets.map(p => p.id) };
    }

    readonly property var accents: [
        { name: "Blue", color: "#3584e4" }, { name: "Teal", color: "#2190a4" }, { name: "Green", color: "#3a944a" },
        { name: "Yellow", color: "#c88800" }, { name: "Orange", color: "#ed5b00" }, { name: "Red", color: "#e62d42" },
        { name: "Pink", color: "#d56199" }, { name: "Purple", color: "#9141ac" }, { name: "Slate", color: "#6f8396" }
    ]


    // ---------------------------------------------------------------- style (design system) × palette
    // Style = shape, corners, surfaces, type, motion, density (Appearance.style in modules/common/Appearance.qml, scripts/colors/styles/*.json).
    // Any style combines with any palette below. A click applies it with the circle wipe.
    readonly property var styleList: Appearance.style.styles
    readonly property var activeStyle: page.styleList.find(s => s.id === Appearance.style.styleId) ?? null
    property bool advancedOpen: false
    function reveal(group) { if (group === Translation.tr("Style")) page.advancedOpen = true; } // a search result under "Fine-tune this style"
    // Surprise me can be clicked again and again; one Undo brings back exactly what was there before the first click.
    // A look the user has chosen himself in between starts a new round.
    readonly property bool lookBusy: page.pending.length > 0 || paletteLater.running
    function look() {
        return { style: Appearance.style.styleId, overrides: Object.assign({}, Appearance.style.overrides), source: page.source, preset: page.presetId, accent: page.accent };
    }
    function surprise() {
        const ss = page.styleList.filter(s => s.id !== Appearance.style.styleId);
        const ps = page.presets.filter(p => p.id !== page.presetId);
        if (ss.length === 0 || page.lookBusy) return;
        const now = page.look();
        if (!Appearance.style.lookBefore || Appearance.style.lookBefore.after !== JSON.stringify(now)) Appearance.style.lookBefore = now;
        const st = ss[Math.floor(Math.random() * ss.length)];
        const pick = st.suggestedPalette && Math.random() < 0.5 ? st.suggestedPalette : (ps.length ? ps[Math.floor(Math.random() * ps.length)].id : "");
        const next = pick && pick !== page.presetId ? { source: "preset", preset: pick, accent: "" } : { source: now.source, preset: now.preset, accent: now.accent };
        Appearance.style.lookBefore = Object.assign({}, Appearance.style.lookBefore, { after: JSON.stringify(Object.assign({ style: st.id, overrides: {} }, next)) });
        Appearance.style.setStyleAnimated(st.id);
        page.paletteAfterStyle(next);
    }
    function undoSurprise() {
        const was = Appearance.style.lookBefore;
        if (!was || page.lookBusy) return;
        Appearance.style.lookBefore = null;
        const sameStyle = was.style === Appearance.style.styleId && JSON.stringify(was.overrides) === JSON.stringify(Appearance.style.overrides);
        if (!sameStyle) Appearance.style.restoreStyle(was.style, was.overrides);
        page.paletteAfterStyle(was);
    }
    function applyPalette(p) {
        if (p.source === "preset") page.applyPreset(p.preset);
        else if (p.source === "accent") page.applyAccent(p.accent);
        else page.applyAuto();
    }
    function paletteAfterStyle(p) {
        if (p.source === page.source && p.preset === page.presetId && p.accent === page.accent) return;
        paletteLater.palette = p;
        paletteLater.restart();
    }
    Timer { // palette after the style wipe has finished (two wipes, never two at once)
        id: paletteLater
        property var palette: ({})
        interval: 900
        onTriggered: page.applyPalette(paletteLater.palette)
    }
    Shortcut {
        sequences: [StandardKey.Undo]
        enabled: Appearance.style.lookBefore !== null && !page.lookBusy
        onActivated: page.undoSurprise()
    }
    function styleState() {
        return { style: Appearance.style.styleId, isDefault: Appearance.style.isDefault, overrides: Appearance.style.overrides, styles: page.styleList.map(s => s.id), advanced: page.advancedOpen };
    }
    function showAdvanced(on) {
        page.advancedOpen = on === true || on === "true";
        return page.advancedOpen;
    }

    SettingsGroup {
        visible: Setups.list.length > 0
        title: Translation.tr("Setup")
        description: Translation.tr("The whole desktop at once: bar, dock, widgets, style and wallpaper. What you change in a setup stays in it.")
        SettingsRow {
            title: Setups.active ? Setups.data.name ?? "" : "NexusOS"
            subtitle: Setups.active ? (Setups.data.about ?? "") : Translation.tr("The standard desktop")
            SettingsButton {
                visible: Setups.active && !Setups.data.draft
                label: Translation.tr("Reset")
                Accessible.description: tip
                readonly property string tip: Setups.data.own ? Translation.tr("Put this setup back as it was saved") : Translation.tr("Put this setup back as it came")
                onClicked: Setups.reset()
                StyledToolTip { text: parent.tip }
            }
        }
        SettingsRow {
            belowContent: GridLayout {
                Layout.fillWidth: true
                Layout.topMargin: Appearance.spacing.xs
                Layout.bottomMargin: Appearance.spacing.xs
                columns: width < 520 ? 2 : 3
                columnSpacing: Appearance.spacing.m
                rowSpacing: Appearance.spacing.m
                Repeater {
                    model: [{ id: Setups.base, name: "NexusOS" }].concat(Setups.list)
                    delegate: SetupCard {
                        required property var modelData
                        setup: modelData
                        onMore: button => ownSetups.openMenu(modelData, button)
                    }
                }
            }
        }
        OwnSetups { id: ownSetups }
    }

    LaterGroup {
        asynchronous: Setups.list.length > 0 // without setups it is the first one
        SettingsGroup {
            title: Translation.tr("Style")
            description: Translation.tr("How everything is shaped and moves: corners, surfaces, type and motion. Combine with any palette.")
            SettingsRow {
                title: page.activeStyle ? page.activeStyle.name + (Appearance.style.isDefault || Object.keys(Appearance.style.overrides).length === 0 ? "" : Translation.tr(" (customised)")) : Appearance.style.styleName
                subtitle: page.activeStyle ? page.activeStyle.description : ""
                SettingsButton {
                    visible: Appearance.style.lookBefore !== null
                    enabled: !page.lookBusy
                    label: Translation.tr("Undo")
                    Accessible.description: Translation.tr("Back to the style and colours before Surprise me")
                    onClicked: page.undoSurprise()
                    StyledToolTip { text: Translation.tr("Back to the style and colours before Surprise me") }
                }
                SettingsButton {
                    enabled: !page.lookBusy
                    label: Translation.tr("Surprise me")
                    onClicked: page.surprise()
                }
            }
            SettingsRow {
                belowContent: GridLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: Appearance.spacing.xs
                    Layout.bottomMargin: Appearance.spacing.xs
                    columns: width < 520 ? 3 : 4
                    columnSpacing: Appearance.spacing.m
                    rowSpacing: Appearance.spacing.m
                    Repeater {
                        model: page.styleList
                        delegate: StyleCard {
                            required property var modelData
                            st: modelData
                        }
                    }
                }
            }
            SettingsRow {
                title: Translation.tr("Fine-tune this style")
                subtitle: Object.keys(Appearance.style.overrides).length > 0 ? Translation.tr("%1 change(s) on top of %2").arg(Object.keys(Appearance.style.overrides).length).arg(Appearance.style.styleName)
                    : Translation.tr("Shape, corners, surface, shadow, motion and spacing")
                clickable: true
                showChevron: true
                onClicked: page.advancedOpen = !page.advancedOpen
            }
            SettingsRow {
                visible: page.advancedOpen
                title: Translation.tr("Shapes")
                subtitle: Translation.tr("Cookies, clock and icon chips")
                SettingsComboBox {
                    implicitWidth: 180
                    options: [{ label: Translation.tr("Cookie"), value: "cookie" }, { label: Translation.tr("Squircle"), value: "squircle" },
                        { label: Translation.tr("Square"), value: "sharp" }, { label: Translation.tr("Pixel"), value: "pixel" }, { label: Translation.tr("Circle"), value: "pill" }]
                    current: Appearance.style.shape
                    onSelected: v => Appearance.style.setOverride("shape", v)
                }
            }
            SettingsSliderRow {
                visible: page.advancedOpen
                title: Translation.tr("Corner roundness")
                from: 0; to: 2; stepSize: 0.05
                formatValue: v => `${Math.round(v * 100)}%`
                value: Appearance.style.radiusScale
                onMoved: v => {
                    Appearance.style.setOverride("radius.scale", Math.round(v * 100) / 100);
                    if (Appearance.style.radiusMax < 40 && v > 0) Appearance.style.setOverride("radius.max", 40);
                }
            }
            SettingsRow {
                visible: page.advancedOpen
                title: Translation.tr("Surfaces")
                SettingsSegmented {
                    options: [{ label: Translation.tr("Tonal"), value: "tonal" }, { label: Translation.tr("Glass"), value: "glass" },
                        { label: Translation.tr("Ink"), value: "ink" }, { label: Translation.tr("Flat"), value: "flat" }]
                    currentValue: Appearance.style.surfaceKind
                    onSelected: v => {
                        Appearance.style.setOverride("surface.kind", v);
                        const g = v === "glass";
                        Appearance.style.setOverride("surface.panelOpacity", g && Appearance.style.panelOpacity >= 1 ? 0.62 : null);
                        Appearance.style.setOverride("surface.cardOpacity", g && Appearance.style.cardOpacity >= 1 ? 0.5 : null);
                        Appearance.style.setOverride("surface.blur", g ? true : null);
                    }
                }
            }
            SettingsRow {
                visible: page.advancedOpen
                title: Translation.tr("Shadows")
                SettingsSegmented {
                    options: [{ label: Translation.tr("Soft"), value: "soft" }, { label: Translation.tr("Hard"), value: "hard" },
                        { label: Translation.tr("Glow"), value: "glow" }, { label: Translation.tr("None"), value: "none" }]
                    currentValue: Appearance.style.shadow
                    onSelected: v => {
                        Appearance.style.setOverride("surface.shadow", v);
                        if (v === "hard" && Appearance.style.shadowOffset === 0) Appearance.style.setOverride("surface.shadowOffset", 4);
                    }
                }
            }
            SettingsRow {
                visible: page.advancedOpen
                title: Translation.tr("Motion")
                SettingsSegmented {
                    options: [{ label: Translation.tr("Springy"), value: "spring" }, { label: Translation.tr("Smooth"), value: "smooth" },
                        { label: Translation.tr("Snappy"), value: "snappy" }, { label: Translation.tr("Off"), value: "none" }]
                    currentValue: Appearance.style.motionProfile
                    onSelected: v => Appearance.style.setOverride("motion.profile", v)
                }
            }
            SettingsRow {
                visible: page.advancedOpen
                title: Translation.tr("Spacing")
                SettingsSegmented {
                    options: [{ label: Translation.tr("Compact"), value: "compact" }, { label: Translation.tr("Comfortable"), value: "comfy" },
                        { label: Translation.tr("Airy"), value: "airy" }]
                    currentValue: Appearance.style.density
                    onSelected: v => Appearance.style.setOverride("density", v)
                }
            }
            SettingsRow {
                visible: page.advancedOpen
                title: Translation.tr("Reset to %1").arg(Appearance.style.styleName)
                subtitle: Translation.tr("Drop the changes above.")
                SettingsButton {
                    label: Translation.tr("Reset")
                    enabled: Object.keys(Appearance.style.overrides).length > 0
                    onClicked: Appearance.style.clearOverrides()
                }
            }
        }
    }

    // ---------------------------------------------------------------- colour theme
    LaterGroup {
        SettingsGroup {
            title: Translation.tr("Palette")
            SettingsRow {
                title: page.view === "presets" ? (page.activePreset ? page.activePreset.name : "Presets")
                    : page.view === "custom" ? (page.source === "accent" ? `Custom accent ${page.accent.toUpperCase()}` : "Custom accent")
                    : "From your wallpaper"
                subtitle: page.view === "presets" ? (page.activePreset ? `${page.activePreset.variants} · light and dark versions · kept when the wallpaper changes`
                        : "Pick a palette. Each has light and dark versions and stays when the wallpaper changes.")
                    : page.view === "custom" ? (page.source === "accent" ? "Kept when the wallpaper changes." : "Pick any colour; the palette is built around it.")
                    : page.source === "auto" ? "Colours are picked from the wallpaper and change with it."
                    : "Choose Auto to follow the wallpaper again."
                SettingsSegmented {
                    options: [{ label: Translation.tr("Auto"), value: "auto" }, { label: Translation.tr("Presets"), value: "presets" }, { label: Translation.tr("Custom"), value: "custom" }]
                    currentValue: page.view
                    onSelected: v => {
                        page.view = v;
                        if (v === "auto") page.applyAuto();
                    }
                }
            }

            // presets
            SettingsRow {
                visible: page.view === "presets"
                belowContent: GridLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: Appearance.spacing.xs
                    Layout.bottomMargin: Appearance.spacing.xs
                    columns: 3
                    columnSpacing: Appearance.spacing.m
                    rowSpacing: Appearance.spacing.m
                    Repeater {
                        model: page.presets
                        delegate: PresetCard {
                            required property var modelData
                            preset: modelData
                            pg: page
                        }
                    }
                }
            }

            // auto
            SettingsRow {
                visible: page.view === "auto"
                title: Translation.tr("Wallpaper")
                subtitle: (Config.options.background.wallpaperPath ?? "").split("/").pop()
                clickable: true
                showChevron: true
                onClicked: HyprSettings.navigateTo("Wallpaper")
                Rectangle {
                    implicitWidth: 72
                    implicitHeight: 42
                    radius: Appearance.style.radius(8)
                    color: Appearance.colors.colLayer1
                    clip: true
                    layer.enabled: true
                    Image {
                        anchors.fill: parent
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        sourceSize.width: 144
                        autoTransform: true // a photo held upright, as on the desktop
                        source: FileUtils.fileUrl(Config.options.background.wallpaperPath)
                    }
                }
            }

            // custom accent
            SettingsRow {
                visible: page.view === "custom"
                title: Translation.tr("Accent colour")
                subtitle: Translation.tr("Pick a colour; the rest of the palette is built around it.")
                belowContent: Flow {
                    Layout.fillWidth: true
                    spacing: Appearance.spacing.s
                    Repeater {
                        model: page.accents
                        delegate: AccentSwatch {
                            required property var modelData
                            swatchColor: modelData.color
                            label: modelData.name
                            active: page.source === "accent" && page.accent.toLowerCase() === modelData.color
                            onPicked: page.applyAccent(modelData.color)
                        }
                    }
                }
            }
            SettingsSliderRow {
                id: hueRow
                visible: page.view === "custom"
                title: Translation.tr("Any colour")
                subtitle: Translation.tr("Drag to choose a hue, then apply.")
                from: 0; to: 359; stepSize: 1
                formatValue: v => `${Math.round(v)}°`
                value: 220
                onMoved: v => {
                    hueRow.value = v;
                    customHex.text = page.hueHex(v);
                }
            }
            SettingsRow {
                visible: page.view === "custom"
                title: Translation.tr("Hex")
                Rectangle {
                    implicitWidth: 28
                    implicitHeight: 28
                    radius: 14
                    color: /^#[0-9a-fA-F]{6}$/.test(customHex.text) ? customHex.text : "transparent"
                    border.width: 1
                    border.color: Qt.alpha(Appearance.colors.colOnLayer1, 0.12)
                }
                SettingsTextField {
                    id: customHex
                    implicitWidth: 120
                    readonly property string chosen: page.accent || page.hueHex(220)
                    text: chosen
                    onChosenChanged: text = chosen // typing and the slider take the binding away
                    onAccepted: page.applyAccent(text.trim())
                }
                SettingsButton {
                    label: Translation.tr("Apply")
                    enabled: /^#?[0-9a-fA-F]{6}$/.test(customHex.text.trim())
                    onClicked: page.applyAccent(customHex.text.trim())
                }
                SettingsButton {
                    label: Translation.tr("Pick from screen")
                    onClicked: page.runSwitchwall("--noswitch --color")
                }
            }
            SettingsRow {
                visible: page.view !== "presets"
                title: Translation.tr("Colour scheme")
                subtitle: Translation.tr("How the palette is built from the wallpaper or accent.")
                SettingsComboBox {
                    implicitWidth: 200
                    options: [
                        { label: Translation.tr("Automatic"), value: "auto" }, { label: Translation.tr("Tonal spot"), value: "scheme-tonal-spot" },
                        { label: Translation.tr("Neutral"), value: "scheme-neutral" }, { label: Translation.tr("Content"), value: "scheme-content" },
                        { label: Translation.tr("Expressive"), value: "scheme-expressive" }, { label: Translation.tr("Fidelity"), value: "scheme-fidelity" },
                        { label: Translation.tr("Fruit salad"), value: "scheme-fruit-salad" }, { label: Translation.tr("Monochrome"), value: "scheme-monochrome" },
                        { label: Translation.tr("Rainbow"), value: "scheme-rainbow" }
                    ]
                    current: Config.options.appearance.palette.type
                    onSelected: v => {
                        Config.options.appearance.palette.type = v;
                        if (page.source !== "preset") page.runSwitchwall(`--noswitch --type ${v}`); // the config file is written a moment later
                    }
                }
            }
        }
    }

    function hueHex(h) {
        const c = Qt.hsla(h / 360, 0.6, 0.5, 1);
        const x = v => Math.round(v * 255).toString(16).padStart(2, "0");
        return `#${x(c.r)}${x(c.g)}${x(c.b)}`;
    }

    // ---------------------------------------------------------------- light & dark
    LaterGroup {
        SettingsGroup {
            title: Translation.tr("Light & dark")
            SettingsRow {
                minHeight: 150
                belowContent: RowLayout {
                    Layout.fillWidth: true
                    spacing: Appearance.spacing.m
                    Repeater {
                        model: [{ dark: false, label: Translation.tr("Light") }, { dark: true, label: Translation.tr("Dark") }]
                        delegate: ColumnLayout {
                            id: styleOpt
                            required property var modelData
                            readonly property bool active: page.dark === modelData.dark
                            readonly property var pv: page.activePreset ? page.activePreset[modelData.dark ? "dark" : "light"] : null
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1 // equal halves, whatever the words measure
                            spacing: Appearance.spacing.s
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 96
                                radius: Appearance.rounding.small
                                color: styleOpt.pv ? styleOpt.pv.bg : styleOpt.modelData.dark ? "#1e1e22" : "#f4f2f6"
                                border.width: styleOpt.active ? 2 : 1
                                border.color: styleOpt.active ? Appearance.colors.colPrimary : Qt.alpha(Appearance.colors.colOutlineVariant, 0.8)
                                Rectangle { // tiny window mock-up
                                    anchors.centerIn: parent
                                    width: parent.width * 0.62
                                    height: 54
                                    radius: 8
                                    color: styleOpt.pv ? styleOpt.pv.s0 : styleOpt.modelData.dark ? "#2c2c32" : "#ffffff"
                                    Rectangle { x: 10; y: 12; width: parent.width * 0.5; height: 6; radius: 3; color: styleOpt.pv ? styleOpt.pv.fg : styleOpt.modelData.dark ? "#55555e" : "#d4d2d8" }
                                    Rectangle { x: 10; y: 26; width: parent.width * 0.7; height: 6; radius: 3; opacity: 0.6; color: styleOpt.pv ? styleOpt.pv.fg2 : styleOpt.modelData.dark ? "#44444c" : "#e4e2e8" }
                                    Rectangle { x: 10; y: 40; width: parent.width * 0.35; height: 6; radius: 3; color: styleOpt.pv ? styleOpt.pv.primary : Appearance.colors.colPrimary }
                                }
                                MaterialShapeWrappedMaterialSymbol {
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.margins: Appearance.spacing.s
                                    visible: styleOpt.active
                                    shape: MaterialShape.Shape.Cookie9Sided
                                    text: "check"
                                    iconSize: 14
                                    padding: Appearance.spacing.xs
                                    color: Appearance.colors.colPrimary
                                    colSymbol: Appearance.colors.colOnPrimary
                                }
                                KeyMouseArea {
                                    anchors.fill: parent
                                    label: styleOpt.modelData.label
                                    onClicked: if (!styleOpt.active) MaterialThemeLoader.setDarkMode(styleOpt.modelData.dark)
                                }
                            }
                            StyledText {
                                Layout.alignment: Qt.AlignHCenter
                                text: styleOpt.modelData.label
                                font.pixelSize: Appearance.font.pixelSize.small
                                font.weight: styleOpt.active ? Font.Medium : Font.Normal
                                color: Appearance.colors.colOnLayer1
                            }
                        }
                    }
                }
            }
            SettingsSwitchRow {
                title: Translation.tr("Switch automatically")
                subtitle: MaterialThemeLoader.autoDarkStatus || "Light during the day, dark at night."
                checked: Config.options.appearance.autoDarkMode.enable
                onToggled: v => Config.options.appearance.autoDarkMode.enable = v
            }
            SettingsRow {
                visible: Config.options.appearance.autoDarkMode.enable
                title: Translation.tr("Schedule")
                SettingsSegmented {
                    options: [{ label: Translation.tr("Sunset to sunrise"), value: "sun" }, { label: Translation.tr("Custom hours"), value: "custom" }]
                    currentValue: Config.options.appearance.autoDarkMode.schedule
                    onSelected: v => Config.options.appearance.autoDarkMode.schedule = v
                }
            }
            SettingsRow {
                visible: Config.options.appearance.autoDarkMode.enable && Config.options.appearance.autoDarkMode.schedule === "custom"
                title: Translation.tr("Light from")
                TimeField {
                    value: Config.options.appearance.autoDarkMode.lightTime
                    onCommitted: v => Config.options.appearance.autoDarkMode.lightTime = v
                }
            }
            SettingsRow {
                visible: Config.options.appearance.autoDarkMode.enable && Config.options.appearance.autoDarkMode.schedule === "custom"
                title: Translation.tr("Dark from")
                TimeField {
                    value: Config.options.appearance.autoDarkMode.darkTime
                    onCommitted: v => Config.options.appearance.autoDarkMode.darkTime = v
                }
            }
        }
    }

    // ---------------------------------------------------------------- panels
    // (Desktop widget skin: Desktop & apps > Widgets. appearance.widgetStyle stays in Config.qml for later.)
    LaterGroup {
        SettingsGroup {
            title: Translation.tr("Panels")
            SettingsSwitchRow {
                title: Translation.tr("Transparency")
                subtitle: Translation.tr("Panels let some of the wallpaper show through.")
                checked: Config.options.appearance.transparency.enable
                onToggled: v => Config.options.appearance.transparency.enable = v
            }
            SettingsRow { // moved here from Typography & motion (appearance, not type)
                title: Translation.tr("Rounded screen corners")
                SettingsSegmented {
                    options: [{ label: Translation.tr("Off"), value: 0 }, { label: Translation.tr("On"), value: 1 }, { label: Translation.tr("Except fullscreen"), value: 2 }]
                    currentValue: Config.options.appearance.fakeScreenRounding
                    onSelected: v => Config.options.appearance.fakeScreenRounding = v
                }
            }
        }
    }

    // ---------------------------------------------------------------- app colors
    LaterGroup {
        SettingsGroup {
            title: Translation.tr("Colours in apps")
            description: Translation.tr("Use the theme colours outside the shell too.")
            SettingsSwitchRow {
                title: Translation.tr("Shell and utilities")
                checked: Config.options.appearance.wallpaperTheming.enableAppsAndShell
                onToggled: v => Config.options.appearance.wallpaperTheming.enableAppsAndShell = v
            }
            SettingsSwitchRow {
                title: Translation.tr("Qt apps")
                enabled: Config.options.appearance.wallpaperTheming.enableAppsAndShell
                checked: Config.options.appearance.wallpaperTheming.enableQtApps
                onToggled: v => Config.options.appearance.wallpaperTheming.enableQtApps = v
            }
            SettingsSwitchRow {
                title: Translation.tr("Terminal")
                enabled: Config.options.appearance.wallpaperTheming.enableAppsAndShell
                checked: Config.options.appearance.wallpaperTheming.enableTerminal
                onToggled: v => Config.options.appearance.wallpaperTheming.enableTerminal = v
            }
            SettingsSwitchRow {
                title: Translation.tr("Always use a dark terminal")
                enabled: Config.options.appearance.wallpaperTheming.enableTerminal
                checked: Config.options.appearance.wallpaperTheming.terminalGenerationProps.forceDarkMode
                onToggled: v => Config.options.appearance.wallpaperTheming.terminalGenerationProps.forceDarkMode = v
            }
            SettingsSliderRow {
                visible: Config.options.appearance.wallpaperTheming.enableTerminal && page.source !== "preset"
                title: Translation.tr("Terminal colour harmony")
                subtitle: Translation.tr("How much terminal colours are tinted towards the wallpaper.")
                from: 0; to: 1; stepSize: 0.1
                formatValue: v => `${Math.round(v * 100)}%`
                value: Config.options.appearance.wallpaperTheming.terminalGenerationProps.harmony
                onMoved: v => Config.options.appearance.wallpaperTheming.terminalGenerationProps.harmony = Math.round(v * 10) / 10
            }
            SettingsSliderRow {
                visible: Config.options.appearance.wallpaperTheming.enableTerminal && page.source !== "preset"
                title: Translation.tr("Harmonize threshold")
                from: 0; to: 100; stepSize: 10
                formatValue: v => `${Math.round(v)}`
                value: Config.options.appearance.wallpaperTheming.terminalGenerationProps.harmonizeThreshold
                onMoved: v => Config.options.appearance.wallpaperTheming.terminalGenerationProps.harmonizeThreshold = Math.round(v)
            }
            SettingsSliderRow {
                visible: Config.options.appearance.wallpaperTheming.enableTerminal && page.source !== "preset"
                title: Translation.tr("Terminal text boost")
                from: 0; to: 1; stepSize: 0.05
                formatValue: v => `${Math.round(v * 100)}%`
                value: Config.options.appearance.wallpaperTheming.terminalGenerationProps.termFgBoost
                onMoved: v => Config.options.appearance.wallpaperTheming.terminalGenerationProps.termFgBoost = Math.round(v * 100) / 100
            }
        }
    }

    // ---------------------------------------------------------------- components
    // Live mini preview of a preset in the current light/dark mode: a tiny window with a bar strip, a card
    // and the three accent dots. Colours are the preset's own (named preset hex values).
    component PresetCard: ColumnLayout {
        id: card
        required property var preset
        required property var pg    // the page (inline components cannot see the file's ids)
        readonly property var v: card.preset[card.pg.dark ? "dark" : "light"]
        readonly property bool active: card.pg.presetId === card.preset.id
        readonly property bool busy: card.pg.pending === `preset:${card.preset.id}`
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        spacing: Appearance.spacing.s

        Rectangle {
            id: frame
            Layout.fillWidth: true
            implicitHeight: 100
            radius: Appearance.rounding.small
            color: card.v.bg
            border.width: card.active ? 2 : 1
            border.color: card.active ? Appearance.colors.colPrimary
                : cardMouse.containsMouse ? Qt.alpha(Appearance.colors.colOnLayer1, 0.35) : Qt.alpha(Appearance.colors.colOnLayer1, 0.12)
            Behavior on border.color {
                CAnim { baseDuration: Appearance.animation.motion.fastEffects }
            }
            clip: true
            Accessible.role: Accessible.RadioButton
            Accessible.name: card.preset.name
            Accessible.checkable: true
            Accessible.checked: card.active
            Accessible.focusable: true
            Accessible.onPressAction: card.pg.applyPreset(card.preset.id)
            activeFocusOnTab: true
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    card.pg.applyPreset(card.preset.id);
                    event.accepted = true;
                }
            }

            Rectangle { // bar strip
                x: 8; y: 8
                width: parent.width - 16
                height: 10
                radius: 5
                color: card.v.s0
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    x: 5
                    spacing: Appearance.spacing.xxs
                    Repeater {
                        model: 3
                        Rectangle { width: 4; height: 4; radius: 2; color: card.v.fg2; opacity: 0.7 }
                    }
                }
                Rectangle { anchors.centerIn: parent; width: 18; height: 4; radius: 2; color: card.v.fg; opacity: 0.8 }
                Rectangle { anchors.right: parent.right; anchors.rightMargin: Appearance.spacing.xs; anchors.verticalCenter: parent.verticalCenter; width: 10; height: 4; radius: 2; color: card.v.primary }
            }
            Rectangle { // window card
                x: 8; y: 24
                width: (parent.width - 16) * 0.64
                height: 46
                radius: 8
                color: card.v.s0
                Rectangle { x: 8; y: 8; width: parent.width * 0.55; height: 5; radius: 2.5; color: card.v.fg }
                Rectangle { x: 8; y: 18; width: parent.width * 0.75; height: 4; radius: 2; color: card.v.fg2; opacity: 0.7 }
                Rectangle { x: 8; y: 30; width: 26; height: 9; radius: 4.5; color: card.v.primary }
                Rectangle { x: 38; y: 30; width: 18; height: 9; radius: 4.5; color: card.v.s1 }
            }
            Rectangle { // side widget
                x: 8 + (parent.width - 16) * 0.64 + 6; y: 24
                width: parent.width - x - 8
                height: 46
                radius: 8
                color: card.v.s1
                MaterialShape { anchors.centerIn: parent; implicitSize: 24; shape: MaterialShape.Shape.Cookie9Sided; color: card.v.secondary }
            }
            Row { // accent dots
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.margins: Appearance.spacing.s
                spacing: Appearance.spacing.xs
                Repeater {
                    model: [card.v.primary, card.v.secondary, card.v.tertiary]
                    Rectangle {
                        required property var modelData
                        width: 10; height: 10; radius: 5
                        color: modelData
                    }
                }
            }
            MaterialShapeWrappedMaterialSymbol { // selected: cookie check (like the clock's shapes)
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: Appearance.spacing.xs
                shape: MaterialShape.Shape.Cookie9Sided
                text: card.busy ? "progress_activity" : "check"
                iconSize: 14
                padding: Appearance.spacing.xs
                color: Appearance.colors.colPrimary
                colSymbol: Appearance.colors.colOnPrimary
                opacity: card.active || card.busy ? 1 : 0
                scale: card.active || card.busy ? 1 : 0.4
                rotation: card.active ? 0 : -60
                Behavior on opacity {
                    Anim { type: Anim.DefaultEffects }
                }
                Behavior on scale {
                    Anim { type: Anim.FastSpatial }
                }
                Behavior on rotation {
                    Anim { type: Anim.Standard }
                }
            }
            Rectangle { // keyboard focus ring
                anchors.fill: parent
                visible: frame.activeFocus
                color: "transparent"
                radius: parent.radius
                border.width: 2
                border.color: Appearance.colors.colPrimary
            }
            MouseArea {
                id: cardMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: card.pg.applyPreset(card.preset.id)
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Appearance.spacing.xxs
            spacing: 0
            StyledText {
                Layout.fillWidth: true
                text: card.preset.name
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.smallie
                font.weight: card.active ? Font.Medium : Font.Normal
                color: Appearance.colors.colOnLayer1
            }
            StyledText {
                Layout.fillWidth: true
                text: card.preset.variants ?? ""
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
        }
    }


    // Live mini preview of a style: drawn with THAT style's corner scale, surface, border, shadow, shape family
    // and title font, in the current palette over the wallpaper (so Glass reads as glass).
    component StyleCard: ColumnLayout {
        id: sc
        required property var st
        readonly property bool active: Appearance.style.styleId === sc.st.id
        readonly property var sf: sc.st.surface ?? ({})
        readonly property real rs: Math.min(sc.st.radius?.max ?? 99, (sc.st.radius?.scale ?? 1))
        readonly property string kind: sc.sf.kind ?? "tonal"
        readonly property string titleFont: (sc.st.type?.numbers || sc.st.type?.title) || Appearance.font.family.numbers
        readonly property color ink: Appearance.m3colors.m3onSurface
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        spacing: Appearance.spacing.s

        Rectangle {
            id: frame
            Layout.fillWidth: true
            implicitHeight: 104
            radius: Appearance.rounding.small
            color: Appearance.m3colors.m3background
            border.width: sc.active ? 2 : 1
            border.color: sc.active ? Appearance.colors.colPrimary
                : scMouse.containsMouse ? Qt.alpha(Appearance.colors.colOnLayer1, 0.35) : Qt.alpha(Appearance.colors.colOnLayer1, 0.12)
            clip: true
            Accessible.role: Accessible.RadioButton
            Accessible.name: sc.st.name
            Accessible.checkable: true
            Accessible.checked: sc.active
            Accessible.focusable: true
            Accessible.onPressAction: Appearance.style.setStyleAnimated(sc.st.id)
            activeFocusOnTab: true
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    Appearance.style.setStyleAnimated(sc.st.id);
                    event.accepted = true;
                }
            }
            Image { // wallpaper behind (glass shows it through)
                anchors.fill: parent
                anchors.margins: frame.border.width
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize.width: 240
                opacity: sc.kind === "glass" ? 1 : 0.35
                autoTransform: true // a photo held upright, as on the desktop
                source: FileUtils.fileUrl(Config.options.background.wallpaperPath)
            }
            // hard / glow shadow under the panel
            Rectangle {
                x: panel.x + (sc.sf.shadow === "hard" ? Math.max(2, (sc.sf.shadowOffset ?? 4) * 0.75) : 0)
                y: panel.y + (sc.sf.shadow === "hard" ? Math.max(2, (sc.sf.shadowOffset ?? 4) * 0.75) : 2)
                width: panel.width; height: panel.height; radius: panel.radius
                visible: sc.sf.shadow === "hard" || sc.sf.shadow === "glow"
                color: sc.sf.shadow === "hard" ? (Appearance.m3colors.darkmode ? Appearance.m3colors.m3outline : sc.ink)
                    : sc.sf.shadow === "glow" ? Qt.alpha(Appearance.m3colors.m3primary, 0.35) : Qt.alpha("black", 0.25)
            }
            Rectangle {
                id: panel
                x: 10; y: 10
                width: parent.width - 20
                height: parent.height - 20
                radius: Math.round(12 * sc.rs)
                color: sc.kind === "glass" ? Qt.alpha(Appearance.m3colors.m3surfaceContainerHigh, 0.55)
                    : (sc.kind === "ink" || sc.kind === "flat") ? Appearance.m3colors.m3background : Appearance.m3colors.m3surfaceContainer
                border.width: Math.min(2, sc.sf.border ?? 1)
                border.color: sc.sf.borderRole === "ink" ? sc.ink : sc.sf.borderRole === "outline" ? Appearance.m3colors.m3outline
                    : sc.sf.borderRole === "glass" ? Qt.alpha(sc.ink, 0.2) : Qt.alpha(Appearance.m3colors.m3outlineVariant, 0.6)
                Rectangle { // Ink: the retro title strip
                    visible: sc.st.decor?.titleStrips === true
                    x: 0; y: 0; width: parent.width; height: 12
                    color: sc.ink
                }
                StyledText { // Terminal: title sits on the top border, like btop
                    visible: sc.st.decor?.boxFrames === true
                    x: 8; y: -height / 2
                    text: "┤ cpu ├"
                    font.family: "JetBrains Mono NF"
                    font.pixelSize: 10
                    color: Appearance.m3colors.m3primary
                    Rectangle { anchors.fill: parent; z: -1; color: panel.color }
                }
                MaterialShape {
                    id: chip
                    x: 10; anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: sc.st.decor?.titleStrips ? 6 : 0
                    implicitSize: 34
                    shape: MaterialShape.Shape.Cookie9Sided
                    familyOverride: sc.st.shape ?? "cookie"
                    color: Appearance.m3colors.m3primaryContainer
                }
                StyledText {
                    anchors.left: chip.right
                    anchors.leftMargin: 8
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 10
                    anchors.verticalCenter: chip.verticalCenter
                    text: "12:45"
                    font.family: sc.titleFont
                    font.pixelSize: 20
                    font.weight: Font.Medium
                    color: sc.ink
                }
                Rectangle { // a pill / square control in the style's corners
                    anchors.right: parent.right; anchors.bottom: parent.bottom
                    anchors.margins: 8
                    width: 26; height: 10
                    radius: (sc.st.radius?.pill ?? true) ? 5 : Math.round(3 * sc.rs)
                    color: Appearance.m3colors.m3primary
                }
            }
            MaterialShapeWrappedMaterialSymbol {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Appearance.spacing.xs
                shape: MaterialShape.Shape.Cookie9Sided
                text: "check"
                iconSize: 12
                padding: Appearance.spacing.xxs
                color: Appearance.colors.colPrimary
                colSymbol: Appearance.colors.colOnPrimary
                opacity: sc.active ? 1 : 0
                scale: sc.active ? 1 : 0.4
                Behavior on opacity { Anim { type: Anim.DefaultEffects } }
                Behavior on scale { Anim { type: Anim.FastSpatial } }
            }
            Rectangle { // keyboard focus ring
                anchors.fill: parent
                visible: frame.activeFocus
                color: "transparent"
                radius: parent.radius
                border.width: 2
                border.color: Appearance.colors.colPrimary
            }
            MouseArea {
                id: scMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Appearance.style.setStyleAnimated(sc.st.id)
            }
        }
        StyledText {
            Layout.fillWidth: true
            Layout.leftMargin: Appearance.spacing.xxs
            text: sc.st.name
            elide: Text.ElideRight
            font.pixelSize: Appearance.font.pixelSize.smallie
            font.weight: sc.active ? Font.Medium : Font.Normal
            color: Appearance.colors.colOnLayer1
        }
    }

    component AccentSwatch: ColumnLayout {
        id: sw
        property color swatchColor
        property string label
        property bool active
        signal picked()
        spacing: Appearance.spacing.xs
        width: 54
        Item {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 38
            implicitHeight: 38
            activeFocusOnTab: true
            Accessible.role: Accessible.RadioButton
            Accessible.name: sw.label
            Accessible.checkable: true
            Accessible.checked: sw.active
            Accessible.focusable: true
            Accessible.onPressAction: sw.picked()
            Keys.onPressed: event => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) { sw.picked(); event.accepted = true; } }
            MaterialShape {
                anchors.centerIn: parent
                implicitSize: 38
                shape: MaterialShape.Shape.Cookie9Sided
                color: sw.swatchColor
                rotation: sw.active ? 20 : 0
                Behavior on rotation {
                    Anim { type: Anim.Standard }
                }
                HoverLayer {
                    radius: width / 2
                    hovered: swMouse.containsMouse
                    pressed: swMouse.pressed
                }
            }
            MaterialSymbol {
                anchors.centerIn: parent
                visible: sw.active
                text: "check"
                iconSize: 18
                color: "white"
            }
            Rectangle {
                anchors.fill: parent
                anchors.margins: -3
                radius: width / 2
                visible: parent.activeFocus
                color: "transparent"
                border.width: 2
                border.color: Appearance.colors.colPrimary
            }
            MouseArea {
                id: swMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: sw.picked()
            }
        }
        StyledText {
            Layout.alignment: Qt.AlignHCenter
            Layout.maximumWidth: 56
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: sw.label
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: sw.active ? Appearance.colors.colOnLayer1 : Appearance.colors.colSubtext
        }
    }
}
