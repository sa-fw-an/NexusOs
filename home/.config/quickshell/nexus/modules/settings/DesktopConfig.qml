import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings.components
import qs.modules.ii.background.widgets

SettingsPage {
    id: page
    title: Translation.tr("Desktop")

    readonly property var clock: Config.options.background.widgets.clock
    function stylePresent(name) {
        return (!page.clock.showOnlyWhenLocked && page.clock.style === name) || page.clock.styleLocked === name;
    }
    readonly property var placement: [{ label: Translation.tr("Anywhere"), value: "free" }, { label: Translation.tr("Least busy area"), value: "leastBusy" }, { label: Translation.tr("Busiest area"), value: "mostBusy" }]

    // ---------------------------------------------------------------- clock
    SettingsGroup {
        title: Translation.tr("Clock")
        CfgSwitch { title: Translation.tr("Clock on the desktop"); path: "background.widgets.clock.enable" }
        CfgCombo {
            visible: page.clock.enable
            title: Translation.tr("Position")
            path: "background.widgets.clock.placementStrategy"
            options: page.placement
        }
        CfgSwitch {
            visible: page.clock.enable
            title: Translation.tr("Only on the lock screen")
            path: "background.widgets.clock.showOnlyWhenLocked"
        }
        CfgSegmented {
            visible: page.clock.enable && !page.clock.showOnlyWhenLocked
            title: Translation.tr("Style")
            path: "background.widgets.clock.style"
            options: [{ label: Translation.tr("Digital"), value: "digital" }, { label: Translation.tr("Analog"), value: "cookie" }]
        }
        CfgSegmented {
            visible: page.clock.enable
            title: Translation.tr("Style on the lock screen")
            path: "background.widgets.clock.styleLocked"
            options: [{ label: Translation.tr("Digital"), value: "digital" }, { label: Translation.tr("Analog"), value: "cookie" }]
        }
        CfgSwitch { visible: page.clock.enable; title: Translation.tr("Quote under the clock"); path: "background.widgets.clock.quote.enable" }
        CfgText {
            visible: page.clock.enable && page.clock.quote.enable
            title: Translation.tr("Quote")
            path: "background.widgets.clock.quote.text"
            wide: true
            placeholder: Translation.tr("Something worth reading every day")
        }
    }

    SettingsGroup {
        title: Translation.tr("Digital clock")
        visible: page.clock.enable && page.stylePresent("digital")
        CfgSwitch { title: Translation.tr("Vertical"); path: "background.widgets.clock.digital.vertical" }
        CfgSwitch { title: Translation.tr("Animate when the time changes"); path: "background.widgets.clock.digital.animateChange" }
        CfgSwitch { title: Translation.tr("Show the date"); path: "background.widgets.clock.digital.showDate" }
        CfgSwitch {
            title: Translation.tr("Adaptive alignment")
            subtitle: Translation.tr("Aligns the date and quote depending on where the clock is.")
            path: "background.widgets.clock.digital.adaptiveAlignment"
        }
        CfgText { title: Translation.tr("Font"); path: "background.widgets.clock.digital.font.family"; placeholder: Translation.tr("Font family") }
        CfgSlider { title: Translation.tr("Weight"); path: "background.widgets.clock.digital.font.weight"; from: 100; to: 1000; stepSize: 10; defaultValue: 350 }
        CfgSlider { title: Translation.tr("Size"); path: "background.widgets.clock.digital.font.size"; from: 50; to: 700; stepSize: 5; defaultValue: 90 }
        CfgSlider {
            title: Translation.tr("Width")
            subtitle: Translation.tr("Only for variable fonts such as Google Sans Flex.")
            path: "background.widgets.clock.digital.font.width"; from: 25; to: 125; stepSize: 1; defaultValue: 100
        }
        CfgSlider { title: Translation.tr("Roundness"); path: "background.widgets.clock.digital.font.roundness"; from: 0; to: 100; stepSize: 1 }
    }

    SettingsGroup {
        title: Translation.tr("Analog clock")
        visible: page.clock.enable && page.stylePresent("cookie")
        CfgSlider { title: Translation.tr("Sides"); path: "background.widgets.clock.cookie.sides"; from: 0; to: 40; stepSize: 1; defaultValue: 14 }
        CfgCombo {
            title: Translation.tr("Dial")
            path: "background.widgets.clock.cookie.dialNumberStyle"
            options: [{ label: Translation.tr("None"), value: "none" }, { label: Translation.tr("Dots"), value: "dots" }, { label: Translation.tr("Full"), value: "full" }, { label: Translation.tr("Numbers"), value: "numbers" }]
            onOptionsChanged: {}
        }
        Connections { // keep dependent options valid, as before
            target: Config.options.background.widgets.clock.cookie
            function onDialNumberStyleChanged() {
                const c = Config.options.background.widgets.clock.cookie;
                if (c.dialNumberStyle !== "dots" && c.dialNumberStyle !== "full") c.hourMarks = false;
                if (c.dialNumberStyle === "numbers") c.timeIndicators = false;
            }
        }
        CfgSwitch {
            title: Translation.tr("Hour marks")
            subtitle: Translation.tr("Available with the Dots and Full dials.")
            enabled: ["dots", "full"].includes(page.clock.cookie.dialNumberStyle)
            path: "background.widgets.clock.cookie.hourMarks"
        }
        CfgSwitch {
            title: Translation.tr("Digits in the middle")
            enabled: page.clock.cookie.dialNumberStyle !== "numbers"
            path: "background.widgets.clock.cookie.timeIndicators"
        }
        CfgCombo {
            title: Translation.tr("Hour hand")
            path: "background.widgets.clock.cookie.hourHandStyle"
            options: [{ label: Translation.tr("Hidden"), value: "hide" }, { label: Translation.tr("Classic"), value: "classic" }, { label: Translation.tr("Hollow"), value: "hollow" }, { label: Translation.tr("Filled"), value: "fill" }]
        }
        CfgCombo {
            title: Translation.tr("Minute hand")
            path: "background.widgets.clock.cookie.minuteHandStyle"
            options: [{ label: Translation.tr("Hidden"), value: "hide" }, { label: Translation.tr("Classic"), value: "classic" }, { label: Translation.tr("Thin"), value: "thin" }, { label: Translation.tr("Medium"), value: "medium" }, { label: Translation.tr("Bold"), value: "bold" }]
        }
        CfgCombo {
            title: Translation.tr("Second hand")
            path: "background.widgets.clock.cookie.secondHandStyle"
            options: [{ label: Translation.tr("Hidden"), value: "hide" }, { label: Translation.tr("Classic"), value: "classic" }, { label: Translation.tr("Line"), value: "line" }, { label: Translation.tr("Dot"), value: "dot" }]
        }
        CfgCombo {
            title: Translation.tr("Date")
            path: "background.widgets.clock.cookie.dateStyle"
            options: [{ label: Translation.tr("Hidden"), value: "hide" }, { label: Translation.tr("Bubble"), value: "bubble" }, { label: Translation.tr("Border"), value: "border" }, { label: Translation.tr("Rectangle"), value: "rect" }]
        }
        CfgSwitch {
            title: Translation.tr("Style from the wallpaper")
            subtitle: Translation.tr("Uses Gemini to pick a style that suits the wallpaper. Needs a Gemini API key.")
            path: "background.widgets.clock.cookie.aiStyling"
        }
        CfgSwitch {
            title: Translation.tr("Softer shape")
            subtitle: Translation.tr("Uses the older sine-wave outline.")
            path: "background.widgets.clock.cookie.useSineCookie"
        }
        CfgSwitch {
            title: Translation.tr("Rotate constantly")
            subtitle: Translation.tr("Uses a lot of graphics power.")
            path: "background.widgets.clock.cookie.constantlyRotate"
        }
    }

    // ---------------------------------------------------------------- weather & parallax
    SettingsGroup {
        title: Translation.tr("Weather")
        CfgSwitch { title: Translation.tr("Weather on the desktop"); path: "background.widgets.weather.enable" }
        CfgCombo {
            visible: Config.options.background.widgets.weather.enable
            title: Translation.tr("Position")
            path: "background.widgets.weather.placementStrategy"
            options: page.placement
        }
        CfgSwitch { title: Translation.tr("Use my location"); subtitle: Translation.tr("Falls back to the city below, then to your time zone."); path: "bar.weather.enableGPS" }
        CfgText { title: Translation.tr("City"); subtitle: Translation.tr("Leave empty to use your time zone (%1).").arg((MaterialThemeLoader.timeZone || "local").split("/").pop().replace(/_/g, " ")); path: "bar.weather.city"; placeholder: Translation.tr("City name") }
        CfgSegmented {
            title: Translation.tr("Units")
            path: "bar.weather.useUSCS"
            options: [{ label: Translation.tr("Celsius"), value: false }, { label: Translation.tr("Fahrenheit"), value: true }]
        }
        CfgSlider { title: Translation.tr("Update every"); path: "bar.weather.fetchInterval"; from: 5; to: 50; stepSize: 5; unit: " min" }
    }

    SettingsGroup {
        title: Translation.tr("Desktop widgets")
        description: Translation.tr("Cards on the wallpaper. They refresh only while you can see them. Drag to move; right-click one for style, size or remove.")
        SettingsRow {
            title: Translation.tr("Widget gallery")
            subtitle: WidgetRegistry.instances.length === 1 ? Translation.tr("1 widget on the desktop") : Translation.tr("%1 widgets on the desktop").arg(WidgetRegistry.instances.length)
            SettingsButton {
                label: Translation.tr("Open gallery")
                suggested: true
                onClicked: WidgetRegistry.openStore("")
            }
        }
        CfgSwitch {
            title: Translation.tr("Hide duplicates in the bar")
            subtitle: Translation.tr("Bar resources and weather step aside while a Vitals, Server status or Sky widget shows them.")
            path: "background.widgets.dedupeBar"
        }
        CfgSwitch { title: Translation.tr("Cookie pulse"); subtitle: Translation.tr("Cookie widgets breathe with the bass while music plays."); path: "background.widgets.cookiePulse" }
        CfgSegmented {
            title: Translation.tr("Default style")
            path: "background.widgets.skin"
            options: [{ label: Translation.tr("Cookie"), value: "cookie" }, { label: Translation.tr("Ink"), value: "ink" }]
        }
        CfgText {
            title: Translation.tr("Tunnel hostname")
            subtitle: Translation.tr("Shown on the Network widget. Never contacted.")
            path: "background.widgets.network.tunnelHostname"
            placeholder: "ssh.example.com"
        }
    }

    SettingsGroup {
        title: Translation.tr("Living desktop")
        description: Translation.tr("Subtle life on the wallpaper. It pauses whenever a window covers the desktop, in fullscreen, while locked, with the screen off, or on battery below 20 %.")
        CfgSwitch { title: Translation.tr("Weather particles"); subtitle: Translation.tr("Rain and snow when the sky says so."); path: "background.living.particles" }
        CfgSwitch { title: Translation.tr("Music bloom"); subtitle: Translation.tr("A soft light that breathes with what is playing."); path: "background.living.bloom" }
    }

    SettingsGroup {
        title: Translation.tr("Wallpaper movement")
        CfgSwitch { title: Translation.tr("Move with desktops"); path: "background.parallax.enableWorkspace" }
        CfgSwitch { title: Translation.tr("Move when sidebars open"); path: "background.parallax.enableSidebar" }
        CfgSwitch { title: Translation.tr("Move vertically"); path: "background.parallax.vertical" }
        CfgSlider {
            title: Translation.tr("Wallpaper zoom")
            path: "background.parallax.workspaceZoom"
            factor: 100; unit: "%"
            from: 100; to: 200; stepSize: 1; defaultValue: 107
        }
    }

    // ---------------------------------------------------------------- dock & overview
    SettingsGroup {
        title: Translation.tr("Dock")
        CfgSwitch { title: Translation.tr("Dock"); path: "dock.enable" }
        CfgSwitch { visible: Config.options.dock.enable; title: Translation.tr("Show when the pointer reaches the bottom edge"); path: "dock.hoverToReveal" }
        CfgSwitch { visible: Config.options.dock.enable; title: Translation.tr("Keep it shown at startup"); path: "dock.pinnedOnStartup" }
        // macOS Dock settings have Size and Magnification; dock.height / dock.magnification / dock.smartHide
        // were read by Dock.qml but had no control
        CfgSwitch {
            visible: Config.options.dock.enable && Config.options.dock.pinnedOnStartup
            title: Translation.tr("Hide when a window covers it")
            subtitle: Translation.tr("Slides away while a window overlaps it or fills the screen.")
            path: "dock.smartHide"
        }
        CfgSlider {
            visible: Config.options.dock.enable
            title: Translation.tr("Size")
            path: "dock.height"
            from: 40; to: 100; stepSize: 2; defaultValue: 60
            fromLabel: Translation.tr("Small"); toLabel: Translation.tr("Large")
            formatValue: v => `${Math.round(Math.max(32, Math.min(104, v * 56 / 60)))} px`
        }
        CfgSlider {
            visible: Config.options.dock.enable
            title: Translation.tr("Magnification")
            subtitle: Translation.tr("Icons grow under the pointer.")
            path: "dock.magnification"
            factor: 100
            from: 100; to: 220; stepSize: 10; defaultValue: 160
            fromLabel: Translation.tr("Off"); toLabel: Translation.tr("Large")
            formatValue: v => v <= 101 ? Translation.tr("Off") : `${Math.round(v)}%`
        }
        CfgSwitch { visible: Config.options.dock.enable; title: Translation.tr("Tint app icons"); path: "dock.monochromeIcons" }
    }

    SettingsGroup {
        title: Translation.tr("Desktop grid")
        description: Translation.tr("All desktops in a grid (Super+Shift+Tab).")
        CfgSwitch { title: Translation.tr("Desktop grid"); path: "overview.enable" }
        CfgSlider { title: Translation.tr("Size"); path: "overview.scale"; factor: 100; unit: "%"; from: 5; to: 40; stepSize: 1; defaultValue: 18 }
        CfgSlider { title: Translation.tr("Rows"); path: "overview.rows"; from: 1; to: 6; stepSize: 1; defaultValue: 2 }
        CfgSlider { title: Translation.tr("Columns"); path: "overview.columns"; from: 1; to: 10; stepSize: 1; defaultValue: 5 }
        CfgSwitch { title: Translation.tr("Centre app icons"); path: "overview.centerIcons" }
        CfgSegmented {
            title: Translation.tr("Horizontal order")
            path: "overview.orderRightLeft"
            options: [{ label: Translation.tr("Left to right"), value: false }, { label: Translation.tr("Right to left"), value: true }]
        }
        CfgSegmented {
            title: Translation.tr("Vertical order")
            path: "overview.orderBottomUp"
            options: [{ label: Translation.tr("Top to bottom"), value: false }, { label: Translation.tr("Bottom to top"), value: true }]
        }
    }

    // ---------------------------------------------------------------- sidebars
    SettingsGroup {
        title: Translation.tr("Sidebars")
        CfgSegmented {
            title: Translation.tr("Quick settings style")
            path: "sidebar.quickToggles.style"
            options: [{ label: Translation.tr("Tiles"), value: "android" }, { label: Translation.tr("Classic"), value: "classic" }]
        }
        CfgSlider {
            visible: Config.options.sidebar.quickToggles.style === "android"
            title: Translation.tr("Tile columns"); path: "sidebar.quickToggles.android.columns"; from: 1; to: 8; stepSize: 1; defaultValue: 5
        }
        CfgSwitch { title: Translation.tr("Sliders in quick settings"); path: "sidebar.quickSliders.enable" }
        CfgSwitch { visible: Config.options.sidebar.quickSliders.enable; title: Translation.tr("Brightness slider"); path: "sidebar.quickSliders.showBrightness" }
        CfgSwitch { visible: Config.options.sidebar.quickSliders.enable; title: Translation.tr("Volume slider"); path: "sidebar.quickSliders.showVolume" }
        CfgSwitch { visible: Config.options.sidebar.quickSliders.enable; title: Translation.tr("Microphone slider"); path: "sidebar.quickSliders.showMic" }
        CfgSwitch { title: Translation.tr("Translator"); path: "sidebar.translator.enable" }
        CfgSwitch {
            title: Translation.tr("Keep the right sidebar ready")
            subtitle: Translation.tr("Opens faster, uses about 15 MB more memory.")
            path: "sidebar.keepRightSidebarLoaded"
        }
    }

    SettingsGroup {
        title: Translation.tr("Open sidebars from screen corners")
        CfgSwitch { title: Translation.tr("Corner areas"); path: "sidebar.cornerOpen.enable" }
        CfgSwitch {
            visible: Config.options.sidebar.cornerOpen.enable
            title: Translation.tr("Open on hover")
            subtitle: Translation.tr("Otherwise click the corner.")
            path: "sidebar.cornerOpen.clickless"
        }
        CfgSwitch {
            visible: Config.options.sidebar.cornerOpen.enable && !Config.options.sidebar.cornerOpen.clickless
            title: Translation.tr("Open on hover at the very corner")
            path: "sidebar.cornerOpen.clicklessCornerEnd"
        }
        CfgSlider {
            visible: Config.options.sidebar.cornerOpen.enable && !Config.options.sidebar.cornerOpen.clickless && Config.options.sidebar.cornerOpen.clicklessCornerEnd
            title: Translation.tr("Corner vertical offset")
            subtitle: Translation.tr("Ignores the corner when the pointer arrives along the top edge.")
            path: "sidebar.cornerOpen.clicklessCornerVerticalOffset"; from: 0; to: 20; stepSize: 1; unit: " px"
        }
        CfgSwitch { visible: Config.options.sidebar.cornerOpen.enable; title: Translation.tr("Use the bottom corners"); path: "sidebar.cornerOpen.bottom" }
        CfgSwitch {
            visible: Config.options.sidebar.cornerOpen.enable
            title: Translation.tr("Scroll to change brightness and volume")
            path: "sidebar.cornerOpen.valueScroll"
        }
        CfgSwitch { visible: Config.options.sidebar.cornerOpen.enable; title: Translation.tr("Show the corner areas"); path: "sidebar.cornerOpen.visualize" }
        CfgSlider { visible: Config.options.sidebar.cornerOpen.enable; title: Translation.tr("Area width"); path: "sidebar.cornerOpen.cornerRegionWidth"; from: 1; to: 300; stepSize: 1; unit: " px" }
        CfgSlider { visible: Config.options.sidebar.cornerOpen.enable; title: Translation.tr("Area height"); path: "sidebar.cornerOpen.cornerRegionHeight"; from: 1; to: 300; stepSize: 1; unit: " px" }
    }

    // ---------------------------------------------------------------- overlays
    SettingsGroup {
        title: Translation.tr("Volume and brightness pop-up")
        CfgSlider { title: Translation.tr("Hide after"); path: "osd.timeout"; from: 100; to: 3000; stepSize: 100; unit: " ms" }
    }

    SettingsGroup {
        title: Translation.tr("Widget overlay")
        description: Translation.tr("Opened with Super+G.")
        CfgSwitch { title: Translation.tr("Zoom in when opening"); path: "overlay.openingZoomAnimation" }
        CfgSwitch { title: Translation.tr("Darken the screen"); path: "overlay.darkenScreen" }
        CfgText { title: Translation.tr("Floating image"); path: "overlay.floatingImage.imageSource"; wide: true; placeholder: Translation.tr("Image file or link") }
        CfgText {
            title: Translation.tr("Crosshair")
            subtitle: Translation.tr("A code in Valorant's format.")
            path: "crosshair.code"
            wide: true
        }
        SettingsRow {
            title: Translation.tr("Design a crosshair")
            clickable: true
            showChevron: true
            onClicked: Qt.openUrlExternally(`https://www.vcrdb.net/builder?c=${Config.options.crosshair.code}`)
        }
    }

    SettingsGroup {
        title: Translation.tr("Screenshots and recording")
        CfgText { title: Translation.tr("Save screenshots to"); path: "screenSnip.savePath"; wide: true; placeholder: Translation.tr("Leave empty to only copy to the clipboard") }
        CfgText { title: Translation.tr("Save recordings to"); path: "screenRecord.savePath"; wide: true; placeholder: "Folder" }
        CfgSwitch { title: Translation.tr("Highlight windows when selecting"); path: "regionSelector.targetRegions.windows" }
        CfgSwitch { title: Translation.tr("Highlight panels when selecting"); path: "regionSelector.targetRegions.layers" }
        CfgSwitch {
            title: Translation.tr("Highlight content when selecting")
            subtitle: Translation.tr("Detects images and boxed areas on screen. Runs locally.")
            path: "regionSelector.targetRegions.content"
        }
        CfgSwitch { title: Translation.tr("Show aim lines"); path: "regionSelector.rect.showAimLines" }
        CfgSegmented {
            title: Translation.tr("Image search selection")
            path: "search.imageSearch.useCircleSelection"
            options: [{ label: Translation.tr("Rectangle"), value: false }, { label: Translation.tr("Circle"), value: true }]
        }
        CfgSlider {
            visible: Config.options.search.imageSearch.useCircleSelection
            title: Translation.tr("Circle stroke width"); path: "regionSelector.circle.strokeWidth"; from: 1; to: 20; stepSize: 1; unit: " px"
        }
        CfgSlider {
            visible: Config.options.search.imageSearch.useCircleSelection
            title: Translation.tr("Circle padding"); path: "regionSelector.circle.padding"; from: 0; to: 100; stepSize: 5; unit: " px"
        }
    }
}
