pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import "../modules/common/sun/SunTimes.js" as Sun
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.services.core

/**
 * Automatically reloads generated material colors.
 * It is necessary to run reapplyTheme() on startup because Singletons are lazily loaded.
 *
 * NexusOS fast light/dark switch (setDarkMode / toggleLightDark):
 *  - switchwall.sh keeps both palettes cached in <state>/user/generated/modes/{dark,light}/colors.json
 *  - on a toggle the current screen is frozen (ScreencopyView in a click-through overlay), the cached
 *    palette is applied to the shell immediately underneath, switchwall.sh swaps the cached app themes
 *    in the background, and the frozen frame is cut away by a circle growing from the cursor.
 */
Singleton {
    id: root
    property string filePath: Directories.generatedMaterialThemePath
    readonly property string modesDir: Directories.generatedMaterialThemePath.replace(/colors\.json$/, "modes")

    function reapplyTheme() {
        themeFileView.reload()
    }

    function isDarkPalette(json) {
        const h = (json.background ?? "#000000").replace("#", "")
        const r = parseInt(h.substr(0, 2), 16), g = parseInt(h.substr(2, 2), 16), b = parseInt(h.substr(4, 2), 16)
        return (Math.max(r, g, b) + Math.min(r, g, b)) / 2 / 255 < 0.5
    }

    function applyColors(fileContent, fromLiveFile) {
        let json
        try {
            json = JSON.parse(fileContent)
        } catch (e) {
            return
        }
        // While a toggle is in flight, a colors.json write of the other mode (from a superseded click) is stale
        if (fromLiveFile && root.expectDark !== null) {
            if (root.isDarkPalette(json) !== root.expectDark)
                return
            root.expectDark = null
        }
        root.lastPalette = json                         // raw palette, re-toned again when the style changes
        json = Appearance.style.transformPalette(json)  // NexusOS style surfaces (Appearance.style); identity by default
        for (const key in json) {
            if (json.hasOwnProperty(key)) {
                // Convert snake_case to CamelCase
                const camelCaseKey = key.replace(/_([a-z])/g, (g) => g[1].toUpperCase())
                const m3Key = `m3${camelCaseKey}`
                if (m3Key in Appearance.m3colors) Appearance.m3colors[m3Key] = json[key] // an unknown role threw and the rest stayed as it was
            }
        }

        if (Appearance.highContrast) Appearance.strongLines()
        Appearance.m3colors.darkmode = (Appearance.m3colors.m3background.hslLightness < 0.5)
        Appearance.paletteLoaded = true
    }

    // High contrast: the GNOME key. dconf writes its file on every change (as Dock.qml does it: no `gsettings monitor`
    // for the whole session), then one `gsettings get` reads it.
    FileView {
        path: `${Quickshell.env("HOME")}/.config/dconf/user`
        watchChanges: true
        printErrors: false
        onFileChanged: { reload(); contrastDelay.restart() }
    }
    Timer { id: contrastDelay; interval: 300; onTriggered: if (contrastCheck.running) restart(); else contrastCheck.running = true }
    Process {
        id: contrastCheck
        running: true
        command: ["gsettings", "get", "org.gnome.desktop.a11y.interface", "high-contrast"]
        stdout: StdioCollector { onStreamFinished: if (text.trim()) Appearance.highContrast = text.trim() === "true" }
    }
    Connections {
        target: Appearance
        function onHighContrastChanged() { if (root.lastPalette) root.applyColors(JSON.stringify(root.lastPalette), false) }
    }

    // style changes re-tone the last palette (runs under the wipe's frozen frame when started via wipeRun)
    property var lastPalette: null
    Connections {
        target: Appearance.style
        function onRevisionChanged() {
            if (root.lastPalette) root.applyColors(JSON.stringify(root.lastPalette), false)
        }
    }

    function resetFilePathNextTime() {
        resetFilePathNextWallpaperChange.enabled = true
    }

    Connections {
        id: resetFilePathNextWallpaperChange
        enabled: false
        target: Config.options.background
        function onWallpaperPathChanged() {
            root.filePath = ""
            root.filePath = Directories.generatedMaterialThemePath
            resetFilePathNextWallpaperChange.enabled = false
        }
    }

    Timer {
        id: delayedFileRead
        interval: Config.options?.hacks?.arbitraryRaceConditionDelay ?? 100
        repeat: false
        running: false
        onTriggered: {
            const text = themeFileView.text()
            if (root.wipeNextChange && !root.transitionActive && root.startWipe(text)) return
            root.applyColors(text, true)
        }
    }

	FileView {
        id: themeFileView
        path: Qt.resolvedUrl(root.filePath)
        blockLoading: true // see Component.onCompleted
        watchChanges: true
        onFileChanged: {
            this.reload()
            delayedFileRead.start()
        }
        onLoadedChanged: {
            const fileContent = themeFileView.text()
            root.applyColors(fileContent, true)
        }
        onLoadFailed: { root.resetFilePathNextTime(); Appearance.paletteLoaded = true }
    }

    // ------------------------------------------------------------------ fast light/dark switch
    property var expectDark: null          // mode of the latest toggle until its colors.json arrives
    property bool transitionActive: false  // overlay windows exist (capture + wipe)
    property bool committed: false         // new palette applied, wipe running
    property bool pendingDark: false
    property string pendingColors: ""
    property int capturedScreens: 0
    property real originX: -1              // cursor at click, global layout coordinates
    property real originY: -1
    property real wipeProgress: 0          // 0 -> 1: radius of the revealed circle

    // the mode the shell is in or is about to be in (a click during capture toggles back correctly)
    readonly property bool effectiveDark: (transitionActive && !committed) ? pendingDark : Appearance.m3colors.darkmode

    // printErrors off: a mode's cache does not exist until that mode has been generated once (readCache() returns "")
    FileView { id: darkCache; path: `${root.modesDir}/dark/colors.json`; blockAllReads: true; printErrors: false }
    FileView { id: lightCache; path: `${root.modesDir}/light/colors.json`; blockAllReads: true; printErrors: false }

    function readCache(dark) {
        const v = dark ? darkCache : lightCache
        v.reload()
        const t = v.text()
        return (t && t.length > 20) ? t : ""
    }

    // the apps follow once the clicking has stopped: one run for the last choice, and it doesn't slow the circle down
    Timer { id: switchSoon; interval: 300; property bool dark: false; onTriggered: root.runSwitch(switchSoon.dark) }
    function runSwitchSoon(dark) { switchSoon.dark = dark; switchSoon.restart() }
    function runSwitch(dark) {
        switchSoon.stop()
        Quickshell.execDetached([Directories.wallpaperSwitchScriptPath, "--mode", dark ? "dark" : "light", "--noswitch"])
    }

    property real clickTime: 0
    function setDarkMode(dark) {
        root.clickTime = Date.now()
        root.expectDark = dark
        expectTimeout.restart()
        if (root.transitionActive && !root.committed) {
            // still capturing: just retarget the pending switch
            root.pendingDark = dark
            root.pendingColors = root.readCache(dark)
            root.wipeOnly = false // also over a style or palette that is still captured: the apps follow
            return
        }
        const cached = root.readCache(dark)
        if (root.transitionActive) {
            // repeated click during the wipe: end it and switch straight away
            root.endTransition()
            if (cached) root.applyColors(cached, false)
            if (cached) root.runSwitchSoon(dark); else root.runSwitch(dark)
            return
        }
        if (!cached || dark === Appearance.m3colors.darkmode) {
            // no cached palette (first run / wallpaper just changed): the script does the full path
            if (cached) root.applyColors(cached, false)
            root.runSwitch(dark)
            return
        }
        root.pendingDark = dark
        root.pendingColors = cached
        root.committed = false
        root.capturedScreens = 0
        root.wipeProgress = 0
        cursorProc.running = true
        root.transitionActive = true // maps the overlays, which freeze the current frame
        captureTimeout.restart()
    }

    function toggleLightDark() {
        root.setDarkMode(!root.effectiveDark)
    }

    function screenCaptured() {
        root.capturedScreens += 1
        if (root.capturedScreens >= Screens.screens.length)
            root.commit()
    }

    function commit() {
        if (root.committed || !root.transitionActive) return
        root.committed = true
        captureTimeout.stop()
        if (root.pendingColors) root.applyColors(root.pendingColors, false) // shell: next frame, under the frozen frame
        if (root.pendingApply) { const f = root.pendingApply; root.pendingApply = null; f() } // style switch (wipeRun)
        if (!root.wipeOnly) root.runSwitchSoon(root.pendingDark)            // apps follow in the background
        wipeAnim.restart()
        console.log(`[ThemeSwitch] ${root.wipeOnly ? "palette" : root.pendingDark ? "dark" : "light"}: shell recoloured ${Date.now() - root.clickTime} ms after click (${root.capturedScreens}/${Screens.screens.length} screens frozen)`)
    }

    function endTransition() {
        wipeAnim.stop()
        root.transitionActive = false
        root.committed = false
        root.wipeProgress = 0
        root.wipeOnly = false
    }

    // ------------------------------------------------------------------ circle wipe for palette changes
    // Settings > Theme & colours (preset / accent / auto) calls wipeOnNextChange() before running switchwall.sh;
    // when the new colors.json lands, the screen is frozen, the palette applied underneath and revealed by the
    // same circle as the light/dark switch (no extra switchwall run: wipeOnly).
    property bool wipeNextChange: false
    property bool wipeOnly: false
    function wipeOnNextChange() {
        root.wipeNextChange = true
        wipeArmTimeout.restart()
    }
    function startWipe(text) {
        let json
        try {
            json = JSON.parse(text)
        } catch (e) {
            return false // partial write: wait for the next change
        }
        root.wipeNextChange = false
        wipeArmTimeout.stop()
        root.clickTime = Date.now()
        root.pendingDark = root.isDarkPalette(json)
        root.pendingColors = text
        root.wipeOnly = true
        root.committed = false
        root.capturedScreens = 0
        root.wipeProgress = 0
        cursorProc.running = true
        root.transitionActive = true
        captureTimeout.restart()
        return true
    }
    Timer { id: wipeArmTimeout; interval: 20000; onTriggered: root.wipeNextChange = false }

    // ------------------------------------------------------------------ circle wipe around any change (styles)
    // NexusOS Theme styles: wipeRun(fn) freezes the screens, runs fn underneath (Appearance.style.setStyle: radius, fonts,
    // surfaces and motion all change at once) and reveals it with the same circle. Appearance.style.wipeHook points here.
    property var pendingApply: null
    function wipeRun(fn) {
        if (typeof fn !== "function") return
        if (root.transitionActive && root.pendingApply) { // the one before still waits for its picture: after it, else the older choice wins
            const before = root.pendingApply
            root.pendingApply = () => { before(); fn() }
            return
        }
        if (root.transitionActive) { fn(); return }      // a wipe is already running: just apply
        root.clickTime = Date.now()
        root.pendingApply = fn
        root.pendingColors = ""
        root.pendingDark = Appearance.m3colors.darkmode
        root.wipeOnly = true
        root.committed = false
        root.capturedScreens = 0
        root.wipeProgress = 0
        cursorProc.running = true
        root.transitionActive = true
        captureTimeout.restart()
    }
    Component.onCompleted: {
        if (!root.lastPalette) root.applyColors(themeFileView.text(), true) // waits for the file: nothing is ever drawn in the built-in greys
        Appearance.style.wipeHook = fn => root.wipeRun(fn)
        tzProc.running = true
    }

    // ------------------------------------------------------------------ automatic light/dark
    // Config.options.appearance.autoDarkMode { enable, schedule: "sun" | "custom", lightTime, darkTime }.
    // "sun" uses sunrise/sunset at the time zone's reference location (/usr/share/zoneinfo/zone1970.tab).
    // Only a change of the scheduled mode switches, so a manual toggle holds until the next boundary.
    readonly property var autoCfg: Config.options?.appearance?.autoDarkMode ?? null
    readonly property bool autoEnabled: Config.ready && (root.autoCfg?.enable ?? false)
    property real sunLat: NaN
    property real sunLon: NaN
    property string timeZone: ""
    property int sunOffset: 0   // of the time zone the place was read for
    property int sunHour: -1    // when it was read
    PersistentProperties { // a reload is no boundary: a manual toggle holds
        id: kept
        reloadableId: "nexusAutoDark"
        property string mode: "" // what the schedule asked for last: "dark" | "light"
    }
    property string autoDarkStatus: ""

    function minutesOf(hhmm) {
        const m = /^(\d{1,2}):(\d{2})$/.exec(String(hhmm).trim())
        return m ? (Number(m[1]) % 24) * 60 + Number(m[2]) : -1
    }
    function fmt(d) {
        return Qt.locale().toString(d, Config.options?.time?.format ?? "hh:mm")
    }
    function scheduledDark(now) { // true / false, or null when unknown
        if (!root.autoCfg) return null
        if (root.autoCfg.schedule === "custom") {
            const l = root.minutesOf(root.autoCfg.lightTime), d = root.minutesOf(root.autoCfg.darkTime)
            if (l < 0 || d < 0 || l === d) return null
            const t = now.getHours() * 60 + now.getMinutes()
            const light = l < d ? (t >= l && t < d) : (t >= l || t < d)
            root.autoDarkStatus = `Light from ${root.fmt(new Date(2000, 0, 1, 0, l))}, dark from ${root.fmt(new Date(2000, 0, 1, 0, d))}.`
            return !light
        }
        if (isNaN(root.sunLat)) return null
        const s = Sun.sunTimes(now, root.sunLat, root.sunLon)
        if (!s) {
            const up = Sun.polarDay(now, root.sunLat)
            root.autoDarkStatus = `${up ? "The sun does not set today" : "The sun does not rise today"} (${root.timeZone.split("/").pop().replace(/_/g, " ")})`
            return !up
        }
        root.autoDarkStatus = `Sunrise ${root.fmt(s.sunrise)} · sunset ${root.fmt(s.sunset)} (${root.timeZone.split("/").pop().replace(/_/g, " ")})`
        return now < s.sunrise || now >= s.sunset
    }
    function asked(mode) { // also on disk: a restart of the shell is no boundary either
        kept.mode = mode
        Persistent.states.autoDark.mode = mode
        Persistent.states.autoDark.at = mode === "" ? 0 : Date.now()
    }
    function sameSince(ms) { // the schedule has not switched since then
        const now = Date.now()
        if (!(ms > 0 && ms <= now && now - ms < 86400000)) return false
        const want = root.scheduledDark(new Date(now))
        for (let t = ms; t < now; t += 15 * 60000) if (root.scheduledDark(new Date(t)) !== want) return false
        return true
    }
    function autoCheck() {
        if (!root.autoEnabled) return
        const hour = DateTime.hours // Warsaw and Madrid have the same offset, but not the same sunset: looked at once an hour, too
        if (!isNaN(root.sunLat) && (new Date().getTimezoneOffset() !== root.sunOffset || hour !== root.sunHour)) { // on a journey: another place, then again
            root.sunOffset = new Date().getTimezoneOffset()
            root.sunHour = hour
            tzProc.running = true
            return
        }
        if (!Persistent.ready) return
        const before = kept.mode === "" && root.sameSince(Persistent.states.autoDark.at), want = root.scheduledDark(new Date())
        if (want === null) return
        if (before && Persistent.states.autoDark.mode === (want ? "dark" : "light")) kept.mode = Persistent.states.autoDark.mode
        if (kept.mode !== (want ? "dark" : "light")) {
            root.asked(want ? "dark" : "light")
            if (want !== root.effectiveDark) {
                console.log(`[ThemeSwitch] automatic ${want ? "dark" : "light"} (${root.autoCfg.schedule})`)
                root.setDarkMode(want)
            }
        }
    }
    onAutoEnabledChanged: {
        if (root.autoEnabled) {
            if (isNaN(root.sunLat)) tzProc.running = true
            autoStartDelay.restart()
        } else {
            root.asked("")
            root.autoDarkStatus = ""
        }
    }
    function scheduleChanged() {
        if (!Config.ready) return // it is only being read
        root.asked("")
        root.autoCheck()
    }
    Connections {
        target: root.autoCfg
        function onScheduleChanged() { root.scheduleChanged() }
        function onLightTimeChanged() { root.scheduleChanged() }
        function onDarkTimeChanged() { root.scheduleChanged() }
    }
    Timer { id: autoStartDelay; interval: 4000; onTriggered: root.autoCheck() }
    // time zone + its reference city, read once (also the weather fallback hint in Settings > Desktop)
    Timer {
        running: root.autoEnabled
        interval: 60000
        repeat: true
        onTriggered: root.autoCheck()
    }
    Process {
        id: tzProc
        command: ["bash", "-c", Sun.tzCommand]
        stdout: StdioCollector {
            onStreamFinished: {
                const place = Sun.parseTz(this.text)
                root.timeZone = place?.zone ?? ""
                if (place) {
                    root.sunLat = place.lat
                    root.sunLon = place.lon
                    root.sunOffset = new Date().getTimezoneOffset()
                    root.sunHour = DateTime.hours
                }
                root.autoCheck()
            }
        }
    }

    Timer { id: expectTimeout; interval: 8000; onTriggered: root.expectDark = null }
    // never hold the switch for a slow capture: go without the frozen frame
    Timer { id: captureTimeout; interval: 180; onTriggered: root.commit() }

    NumberAnimation {
        id: wipeAnim
        target: root
        property: "wipeProgress"
        from: 0
        to: 1
        duration: Math.max(1, Appearance.animation.motion.scaled(Appearance.animation.motion.extraLarge)) // tokens
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
        onFinished: root.endTransition()
    }

    Process {
        id: cursorProc
        command: ["hyprctl", "cursorpos", "-j"]
        onStarted: { root.originX = -1; root.originY = -1 }
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const p = JSON.parse(this.text)
                    root.originX = p.x
                    root.originY = p.y
                } catch (e) {}
            }
        }
    }

    LazyLoader {
        active: root.transitionActive
        component: Variants {
            model: Screens.screens
            PanelWindow {
                id: win
                required property var modelData
                screen: modelData
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.namespace: "noanim" // Hyprland layer rule: no map/unmap animation
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                exclusionMode: ExclusionMode.Ignore
                anchors { top: true; bottom: true; left: true; right: true }
                color: "transparent"
                mask: Region {} // click-through

                // guards: modelData is briefly undefined while Variants removes a window (screen gone)
                readonly property bool hasOrigin: !!modelData && root.originX >= 0 && root.originX >= modelData.x
                    && root.originX < modelData.x + modelData.width && root.originY >= modelData.y
                    && root.originY < modelData.y + modelData.height
                readonly property real cx: hasOrigin ? root.originX - modelData.x : width / 2
                readonly property real cy: hasOrigin ? root.originY - modelData.y : height / 2
                readonly property real maxR: Math.sqrt(Math.pow(Math.max(cx, width - cx), 2) + Math.pow(Math.max(cy, height - cy), 2)) + 4
                // pattern: written from handlers, not bound to the animated root.wipeProgress;
                // a frame during a hot reload re-ran the binding in the old, interrupted engine ("[undefined] to double")
                property real r: 0
                function updateR() { win.r = (isFinite(win.maxR) ? win.maxR : 0) * root.wipeProgress; }
                onMaxRChanged: win.updateR()
                // the circle is an invisible mask: moving it alone does not always redraw the window, and the still picture
                // then stood until the end and vanished without a circle
                onRChanged: win.contentItem.Window.window?.update()
                Component.onCompleted: win.updateR()
                Connections {
                    target: root
                    function onWipeProgressChanged() { win.updateR(); }
                }

                ScreencopyView {
                    id: shot
                    anchors.fill: parent
                    // only a screen still in Quickshell.screens (this build lacks upstream 95a1f91,
                    // so a gone/fallback screen would be dereferenced as null)
                    captureSource: win.modelData && Quickshell.screens.includes(win.modelData) ? win.modelData : null
                    live: false
                    visible: hasContent
                    onHasContentChanged: if (hasContent) { captureTimeout.restart(); picture.left = 2; win.contentItem.Window.window?.update(); }
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskInverted: true
                        maskSource: holeMask
                        maskThresholdMin: 0.5
                        maskSpreadAtMin: 1.0
                    }
                }

                // Having the picture is not showing it: without this wait the bar was recoloured one or two frames before
                // the picture covered it. The second swap comes only after the compositor has taken the first one.
                Connections {
                    id: picture
                    property int left: 0
                    target: picture.left > 0 ? win.contentItem.Window.window : null
                    function onFrameSwapped() {
                        if (picture.left > 0 && --picture.left === 0) root.screenCaptured();
                        else picture.target?.update();
                    }
                }

                Item {
                    id: holeMask
                    anchors.fill: parent
                    visible: false
                    layer.enabled: true
                    layer.smooth: true
                    Rectangle {
                        x: win.cx - win.r
                        y: win.cy - win.r
                        width: win.r * 2
                        height: win.r * 2
                        radius: win.r
                        color: "black"
                    }
                }
            }
        }
    }

    GlobalShortcut {
        name: "toggleLightDark"
        description: "Toggles between dark theme and light theme"

        onPressed: {
            root.toggleLightDark();
        }
    }

    IpcHandler {
        target: "theme"

        function toggleLightDark(): void {
            root.toggleLightDark();
        }
        function setMode(mode: string): void {
            root.setDarkMode(mode === "dark");
        }
    }
}
