pragma Singleton
pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import Quickshell.Networking as Net // it has a Network type of its own; plain Network below is services/Network.qml
import QtQuick

import qs.modules.common

Singleton {
    id: root
    // 10 minute
    readonly property int fetchInterval: Config.options.bar.weather.fetchInterval * 60 * 1000
    // Location: the laptop's own (GeoClue, below) when it can be trusted, else the City from Settings
    // (bar.weather.city), else the city of the system time zone.
    // The time-zone city is written into bar.weather.city once when that is empty, so Settings shows it.
    readonly property string city: Config.options.bar.weather.city || root.tzCity
    property string tzCity: ""
    Process {
        id: tzProc
        running: true
        // the /etc/localtime link first (what timedated itself writes); `timedatectl` D-Bus-activates
        // systemd-timedated (a system service, 30 s) on every shell start / reload, so it is only the fallback now
        command: ["bash", "-c", "tz=$(readlink /etc/localtime 2>/dev/null | sed -n 's|.*/zoneinfo/||p'); [ -n \"$tz\" ] || tz=$(timedatectl show -p Timezone --value 2>/dev/null); echo \"$tz\""]
        stdout: StdioCollector {
            onStreamFinished: {
                const tz = this.text.trim();
                if (!tz.includes("/") || tz.startsWith("Etc/")) return;
                root.tzCity = tz.split("/").pop().replace(/_/g, " ");
                if (Config.ready && !Config.options.bar.weather.city) Config.options.bar.weather.city = root.tzCity;
            }
        }
    }
    // ---- one condition mapping for every view (lock glance, Dashboard, widgets): the wttr.in code
    // gives a kind; icon + text come from the kind, sun/moon variants by today's sunrise / sunset.
    function kindOf(code) {
        // the full wttr.in / WWO code list (125 to 161 = haze, smoke, smog, dust: treated as fog; the page shows the word); unknown codes read as cloudy,
        // never as a confident "Clear"
        const c = parseInt(code);
        if ([200, 386, 389, 392, 395].includes(c)) return "thunder";
        if ([179, 182, 185, 227, 230, 281, 284, 311, 314, 317, 320, 323, 326, 329, 332, 335, 338, 350, 362, 365, 368, 371, 374, 377].includes(c)) return "snow";
        if ([176, 263, 266, 293, 296, 299, 302, 305, 308, 353, 356, 359].includes(c)) return "rain";
        if ([125, 143, 146, 149, 152, 155, 158, 161, 248, 260].includes(c)) return "fog";
        if (c === 116) return "partly";
        if (c === 119 || c === 122) return "cloud";
        if (c === 113) return "clear";
        return isNaN(c) ? "clear" : "cloud";
    }
    function minutesOf(s, fallback) {
        const m = /^(\d{1,2}):(\d{2})\s*(AM|PM)?/i.exec(s ?? "");
        if (!m) return fallback;
        let h = parseInt(m[1]);
        const ap = (m[3] ?? "").toUpperCase();
        if (ap === "PM" && h < 12) h += 12;
        if (ap === "AM" && h === 12) h = 0;
        return h * 60 + parseInt(m[2]);
    }
    readonly property bool isNight: root.nightAt(DateTime.hours * 60 + DateTime.minutes) // reload-safe copy of the clock, see DateTime.now
    function nightAt(minute) { // of the day here. In the far north the summer sun sets after midnight: then sunset is the smaller number
        minute = (minute + (root.data?.ahead ?? 0) + 2880) % 1440; // sunrise and sunset are in the time of the place
        const rise = root.minutesOf(root.data?.sunrise, 390), set = root.minutesOf(root.data?.sunset, 1080);
        return set < rise ? minute >= set && minute < rise : minute < rise || minute >= set;
    }
    function conditionFor(kind, night) {
        switch (kind) {
        case "thunder": return { kind: kind, icon: "thunderstorm", text: Translation.tr("Thunderstorm") };
        case "snow": return { kind: kind, icon: "weather_snowy", text: Translation.tr("Snow") };
        case "rain": return { kind: kind, icon: "rainy", text: Translation.tr("Rain") };
        case "fog": return { kind: kind, icon: "foggy", text: Translation.tr("Fog") };
        case "partly": return { kind: kind, icon: night ? "partly_cloudy_night" : "partly_cloudy_day", text: Translation.tr("Partly cloudy") };
        case "cloud": return { kind: kind, icon: "cloud", text: Translation.tr("Cloudy") };
        default: return { kind: "clear", icon: night ? "clear_night" : "clear_day", text: Translation.tr("Clear") };
        }
    }
    readonly property var condition: root.conditionFor(root.kindOf(root.data?.wCode), root.isNight)
    // what the weather is, in words: haze and smoke share the fog icon, so there the service's own word is the honest one
    readonly property string conditionText: root.condition.kind === "fog" && (root.data?.desc ?? "") !== "" ? Translation.tr(root.data.desc) : root.condition.text

    // "cached" = the reading on show is older than 30 minutes (a fresh fetch clears it)
    readonly property int staleAfter: Math.max(30 * 60 * 1000, root.fetchInterval + 5 * 60 * 1000)
    Connections {
        target: DateTime
        function onNowChanged() {
            if (root.hasData && !root.data.cached && Math.abs(Date.now() - (root.data.fetchedAt ?? 0)) > root.staleAfter) root.data = Object.assign({}, root.data, { cached: true });
            // the fetch timer stands still while the computer sleeps, so the clock asks too (only when it is due)
            if (root.wanted && root.hasData && root.data.cached && !fetcher.running && !retryTimer.running) root.fetchIfDue();
        }
    }
    readonly property bool useUSCS: Config.options.bar.weather.useUSCS
    // ---- the laptop's location: one short GeoClue lookup (scripts/weather/locate.sh) when the weather is shown and the
    // last one is old, or after a network change. Never more than maxLookups in 24 h, nothing stays running.
    // A fix from nearby Wi-Fi is good to some hundred metres; without known networks GeoClue only has the IP address
    // (25 km and more, and it can name the wrong city). So a rough fix counts only when it agrees with the saved city.
    property bool gpsGaveUp: false // no fix came: the address-based place is used until the setting is switched again
    readonly property bool gpsActive: Config.options.bar.weather.enableGPS && !root.gpsGaveUp
    Connections {
        target: Config.options.bar.weather
        function onEnableGPSChanged() { root.gpsGaveUp = false; }
    }
    readonly property int preciseWithin: 5000    // metres
    readonly property real sameCityWithin: 50    // km
    readonly property int maxLookups: 6
    property var fix: null                       // { lat, lon, acc, t }
    property var savedPoint: null                // { city, lat, lon }: where wttr.in puts the saved city
    property var lookups: []                     // start times (ms) of the last 24 h
    property string lookupNetwork: ""            // the network of the last lookup
    readonly property var location: root.fix ? ({ valid: true, lat: root.fix.lat, lon: root.fix.lon }) : ({ valid: false, lat: 0, lon: 0 })
    readonly property bool nearSaved: !!root.fix && !!root.savedPoint && root.savedPoint.city === root.city && root.kmBetween(root.fix, root.savedPoint) <= root.sameCityWithin
    // true = the place on show was found by the laptop, false = it is the saved city
    readonly property bool placeFound: root.gpsActive && !!root.fix && (!root.city || root.fix.acc <= root.preciseWithin || root.nearSaved)
    readonly property bool byCoordinates: root.placeFound && !root.nearSaved
    readonly property string placeText: root.placeFound ? Translation.tr("Found automatically") : Translation.tr("Saved city")
    readonly property string placeName: root.hasData ? String(root.data.city) : root.city
    // what wttr.in is asked for
    readonly property string query: root.byCoordinates ? `${root.fix.lat.toFixed(2)},${root.fix.lon.toFixed(2)}` : root.city ? root.formatCityName(root.city) : ""
    onQueryChanged: if (root.wanted && root.cacheChecked) root.getData(); // at start-up fetchIfDue decides
    function kmBetween(a, b) {
        const r = Math.PI / 180;
        const h = Math.pow(Math.sin((b.lat - a.lat) * r / 2), 2) + Math.cos(a.lat * r) * Math.cos(b.lat * r) * Math.pow(Math.sin((b.lon - a.lon) * r / 2), 2);
        return 12742 * Math.asin(Math.min(1, Math.sqrt(h)));
    }
    function locate(networkChanged) {
        if (!root.gpsActive || !root.wanted || locateProc.running) return;
        // without a network it finds nothing, and the place found before would be given up for the saved city
        if (!Network.ethernet && ["disconnected", "disabled", "connecting"].includes(Network.wifiStatus) && Network.routeDevice() === "") return;
        const now = Date.now();
        const recent = root.lookups.filter(t => t <= now && now - t < 24 * 3600 * 1000);
        const last = recent.length > 0 ? recent[recent.length - 1] : 0;
        if (recent.length >= root.maxLookups || now - last < (networkChanged ? 5 * 60 * 1000 : 6 * 3600 * 1000)) return;
        root.lookups = [...recent, now];
        root.lookupNetwork = Network.networkName;
        locateProc.running = true;
    }
    function saveLocation() {
        locationFile.setText(JSON.stringify({ fix: root.fix, savedPoint: root.savedPoint, lookups: root.lookups, network: root.lookupNetwork }));
    }
    Process {
        id: locateProc
        command: ["sh", Quickshell.shellPath("scripts/weather/locate.sh")]
        stdout: StdioCollector {
            onStreamFinished: {
                const [lat, lon, acc] = text.trim().split(" ").map(parseFloat);
                const ok = [lat, lon, acc].every(n => isFinite(n)) && Math.abs(lat) <= 90 && Math.abs(lon) <= 180;
                root.fix = ok ? { lat: lat, lon: lon, acc: acc, t: Date.now() } : null;
                root.saveLocation();
                if (ok && root.city && root.savedPoint?.city !== root.city) root.getData(); // learns where the saved city is, to compare
                console.info(ok ? `[WeatherService] Location found, accurate to ${Math.round(acc / 100) / 10} km` : "[WeatherService] No location found, using the saved city");
            }
        }
    }
    FileView {
        id: locationFile
        path: `${Quickshell.env("HOME")}/.local/state/nexus/location.json`
        blockLoading: true
        printErrors: false
        onLoaded: {
            try {
                const s = JSON.parse(text());
                root.savedPoint = s.savedPoint ?? null;
                root.lookups = Array.isArray(s.lookups) ? s.lookups : [];
                root.lookupNetwork = s.network ?? "";
                root.fix = s.fix ?? null;
            } catch (e) {}
        }
    }
    // another network usually means another place; the same one again counts only after a lookup that found nothing
    Connections {
        target: Network
        function onNetworkNameChanged() { if (Network.networkName !== "") networkSettled.restart(); }
    }
    Timer {
        id: networkSettled
        interval: 5000
        onTriggered: if (Network.networkName !== "" && (Network.networkName !== root.lookupNetwork || !root.fix)) root.locate(true)
    }
    function openPlaceSetting() { Quickshell.execDetached(["qs", "-c", "nexus", "ipc", "call", "settings", "open", "Desktop"]); }

    // only poll while someone shows the weather. Views that display it do `Weather.users++`
    // on creation and `--` on destruction (Dashboard overview/weather tab, desktop Sky/Weather widgets);
    // the bar pill counts while enabled. Last good reading is cached in ~/.cache/nexus/weather.json and
    // shown at once (data.cached = true) until a fresh one arrives.
    property int users: 0
    // Nothing is asked before the first-run setup has been finished (its page "Your place" shows the city and the switch),
    // unless a place was chosen elsewhere: until then the city is only the guess from the time zone.
    readonly property bool allowed: FirstRunExperience.finished || Config.options.bar.weather.enableGPS
        || (Config.options.bar.weather.city !== "" && !tzProc.running && Config.options.bar.weather.city !== root.tzCity)
    readonly property bool wanted: root.allowed && (root.users > 0 || Config.options.bar.weather.enable)
    onWantedChanged: {
        if (wanted) root.fetchIfDue();
    }
    // every shell start / reload fetched wttr.in again (curl + jq), even with a reading from a minute
    // ago in the cache. The cache's fetchedAt now counts as the last fetch; a fetch happens only when it is due.
    property bool cacheChecked: false
    function fetchIfDue() {
        if (!root.cacheChecked) { cacheWait.restart(); return; } // the cache file answers within a moment
        if (!HyprlandData.screensOn) return; // asked again when the screen is on
        root.locate(Network.networkName !== "" && Network.networkName !== root.lookupNetwork);
        // after a failed try whose own retry was dropped, because nobody looked any more, it is due as well
        // the place may have been changed while nobody looked, and the clock may have been set back since
        if (!root.hasData || root.data.query !== root.query || root.lastError !== "" && !retryTimer.running || Math.abs(Date.now() - root.lastFetch) > root.fetchInterval - 5000) root.getData();
    }
    Connections {
        target: HyprlandData
        function onScreensOnChanged() { if (HyprlandData.screensOn && root.wanted) root.fetchIfDue(); }
    }
    Timer { id: cacheWait; interval: 1500; onTriggered: { root.cacheChecked = true; if (root.wanted) root.fetchIfDue(); } }
    property double lastFetch: 0
    readonly property string cachePath: `${Directories.home.toString().replace("file://", "")}/.cache/nexus/weather.json`
    FileView {
        id: cacheFile
        path: root.cachePath
        printErrors: false
        onLoadFailed: root.cacheChecked = true
        onLoaded: {
            root.cacheChecked = true;
            if (root.data.lastRefresh) return; // a live reading won the race
            try {
                const c = JSON.parse(text());
                if (c && c.temp) root.data = Object.assign(c, { cached: !c.fetchedAt || Math.abs(Date.now() - c.fetchedAt) > root.staleAfter });
                if (c && c.temp && c.fetchedAt > 0 && c.fetchedAt <= Date.now() && c.query === root.query) root.lastFetch = Math.max(root.lastFetch, c.fetchedAt);
            } catch (e) {}
        }
    }
    Timer { id: placeMoved; interval: 200; onTriggered: if (root.wanted) root.getData() }

    onUseUSCSChanged: {
        if (root.wanted && root.cacheChecked) root.getData(); // at start-up the cached reading has the right unit already
        else if (root.cacheChecked) root.lastFetch = 0; // the next one to look gets it anew
    }
    property var data: ({
        uv: 0,
        humidity: 0,
        sunrise: 0,
        sunset: 0,
        windDir: 0,
        wCode: 0,
        city: 0,
        wind: 0,
        precip: 0,
        visib: 0,
        press: 0,
        temp: 0,
        tempFeelsLike: 0,
        lastRefresh: 0,
    })

    // how many minutes the clocks of the place are ahead of the ones here: the reply has the same moment in both, UTC without a date
    function minutesAhead(now, ms) {
        const there = /^(\d+)-(\d+)-(\d+) (.+)$/.exec(now?.localObsDateTime ?? ""), utc = root.minutesOf(now?.observation_time, -1), local = root.minutesOf(there?.[4], -1);
        if (utc < 0 || local < 0) return 0;
        const day = Math.round((Date.UTC(+there[1], +there[2] - 1, +there[3], 0, local) - ms) / 60000 - (local - utc)) / 1440;
        return local - utc + 1440 * Math.round(day) + new Date(ms).getTimezoneOffset();
    }
    function refineData(data) {
        let temp = {};
        temp.uv = data?.current?.uvIndex || 0;
        temp.humidity = (data?.current?.humidity || 0) + "%";
        temp.sunrise = data?.astronomy?.sunrise || "0.0";
        temp.sunset = data?.astronomy?.sunset || "0.0";
        temp.windDir = data?.current?.winddir16Point || "N";
        temp.wCode = data?.current?.weatherCode || "113";
        // by city: show the city as named (wttr.in's nearest area can be a neighbourhood)
        const byCity = root.city && root.sentQuery === root.formatCityName(root.city);
        const area = data?.location;
        temp.city = byCity ? root.city : (area?.areaName?.[0]?.value || root.city || "City");
        temp.query = root.sentQuery;
        if (byCity && isFinite(parseFloat(area?.latitude)) && isFinite(parseFloat(area?.longitude))) {
            const p = { city: root.city, lat: parseFloat(area.latitude), lon: parseFloat(area.longitude) };
            if (JSON.stringify(p) !== JSON.stringify(root.savedPoint)) { root.savedPoint = p; root.saveLocation(); }
        }
        temp.temp = "";
        temp.desc = `${data?.current?.weatherDesc?.[0]?.value ?? ""}`.trim(); // the service's own words ("Haze")
        temp.tempFeelsLike = "";
        if (root.useUSCS) {
            temp.wind = (data?.current?.windspeedMiles || 0) + " mph";
            temp.precip = (data?.current?.precipInches || 0) + " in";
            temp.visib = (data?.current?.visibilityMiles || 0) + " mi";
            temp.press = (data?.current?.pressureInches || 0) + " inHg";
            temp.temp += (data?.current?.temp_F || 0);
            temp.tempFeelsLike += (data?.current?.FeelsLikeF || 0);
            temp.temp += "°F";
            temp.tempFeelsLike += "°F";
        } else {
            temp.wind = (data?.current?.windspeedKmph || 0) + " km/h";
            temp.precip = (data?.current?.precipMM || 0) + " mm";
            temp.visib = (data?.current?.visibility || 0) + " km";
            temp.press = (data?.current?.pressure || 0) + " hPa";
            temp.temp += (data?.current?.temp_C || 0);
            temp.tempFeelsLike += (data?.current?.FeelsLikeC || 0);
            temp.temp += "°C";
            temp.tempFeelsLike += "°C";
        }
        temp.ahead = root.minutesAhead(data?.current, Date.now());
        // forecast; ts = ms of the slot ("2026-12-10" + "900" = 09:00 there)
        const dayTs = (d, hour = 0) => { const m = /^(\d+)-(\d+)-(\d+)/.exec(d ?? ""); return m ? new Date(+m[1], +m[2] - 1, +m[3], hour).getTime() : 0; };
        temp.hours = (data?.hours ?? []).filter(h => h.c && h.f).map(h => ({ ts: dayTs(h.d, Math.floor(parseInt(h.t || "0") / 100)) - temp.ahead * 60000,
            temp: `${root.useUSCS ? h.f : h.c}°`, code: h.code, rain: parseInt(h.r) || 0 })).filter(h => h.ts > 0);
        temp.days = (data?.days ?? []).filter(d => d.maxC && d.maxF).map(d => ({ ts: dayTs(d.d), max: `${root.useUSCS ? d.maxF : d.maxC}°`,
            min: `${root.useUSCS ? d.minF : d.minC}°`, code: d.code, rain: d.r ?? 0 })).filter(d => d.ts > 0);
        temp.lastRefresh = DateTime.time + " · " + DateTime.date; // the "·" used everywhere
        temp.cached = false;
        temp.fetchedAt = Date.now();
        root.data = temp;
        Quickshell.execDetached(["mkdir", "-p", root.cachePath.replace(/\/[^/]*$/, "")]);
        cacheFile.setText(JSON.stringify(temp));
    }

    // ---- fetch states (DMS Services/WeatherService.qml: weather.loading, lastFetchError,
    // retry 3x then a persistent retry with backoff 1, 2, 4 .. 5 min). Views show three states:
    // loading (a fetch is running and nothing is on show), offline (lastError, retryAt), no city.
    property bool loading: false
    // what the views say about it: a try by itself that is over within 300 ms says nothing (the words flashed for one picture at
    // every retry without a connection); once said, it stays 600 ms. A retry by hand and the very first try say it at once
    property bool loadingSaid: false
    function sayLoading() { sayLate.stop(); root.loadingSaid = true; sayLeast.restart(); }
    onLoadingChanged: {
        if (root.loading) { if (!root.loadingSaid) sayLate.restart(); return; }
        sayLate.stop();
        if (!sayLeast.running) root.loadingSaid = false;
    }
    Timer { id: sayLate; interval: 300; onTriggered: root.sayLoading() }
    Timer { id: sayLeast; interval: 600; onTriggered: root.loadingSaid = root.loading }
    property string lastError: ""   // "" = the last fetch worked; "offline" | "bad-reply" | "no-city"
    property double retryAt: 0      // Date.now() of the next automatic retry after a failure (0 = none)
    property int retryAttempts: 0
    property int persistentRetryCount: 0
    // the one readiness flag for every view: a reading (live or cached) is on show
    readonly property bool hasData: typeof root.data?.temp === "string" && root.data.temp !== ""
    // what a view shows while there is no reading: "loading" | "offline" | "nocity" ("ok" = hasData)
    readonly property string fetchState: root.hasData ? "ok" : !root.allowed ? "nocity" : root.loadingSaid ? "loading"
        : root.lastError === "bad-reply" ? "nocity" : root.lastError !== "" ? "offline" : "loading"
    readonly property string stateIcon: root.fetchState === "offline" ? "cloud_off" : root.fetchState === "nocity" ? "location_off" : "cloud_sync"
    readonly property string stateText: root.fetchState === "offline" ? Translation.tr("No connection · tap to retry")
        : root.fetchState === "nocity" ? (root.city && root.allowed ? Translation.tr("No weather for “%1” · set a city").arg(root.city) : Translation.tr("Set a city"))
        : Translation.tr("Fetching the weather…")
    // a view's tap on the no-reading state: retry, or Settings › Desktop for the city
    function stateAction() {
        if (root.fetchState === "nocity") Quickshell.execDetached(["qs", "-c", "nexus", "ipc", "call", "settings", "open", "Desktop"]);
        else root.retry();
    }
    function fetchFailed(reason) {
        root.loading = false;
        root.lastError = reason;
        root.retryAttempts++;
        if (root.retryAttempts < 3) {
            retryTimer.interval = 5000;
        } else {
            root.retryAttempts = 0;
            retryTimer.interval = Math.min(60000 * Math.pow(2, root.persistentRetryCount), 300000);
            root.persistentRetryCount++;
        }
        root.retryAt = Date.now() + retryTimer.interval;
        if (root.wanted) retryTimer.restart();
    }
    // back online after an "offline" failure: fetch now instead of waiting out the back-off (up to 5 min)
    Connections {
        target: Net.Networking
        function onConnectivityChanged() {
            if (Net.Networking.connectivity === Net.NetworkConnectivity.Full && root.lastError === "offline" && root.wanted) root.retry();
        }
    }
    Timer {
        id: retryTimer
        onTriggered: { root.retryAt = 0; if (root.wanted && HyprlandData.screensOn) root.getData(); }
    }
    // a manual retry from a view (tap on the offline state)
    function retry() { retryTimer.stop(); root.retryAt = 0; root.retryAttempts = 0; root.getData(); if (root.loading) root.sayLoading(); }

    property string sentQuery: ""  // the place the running / last fetch asked for
    function getData() {
        if (fetcher.running || !root.allowed) return;
        root.lastFetch = Date.now();
        // bounded: on a network that drops packets (Wi-Fi up, no route, captive portal) curl would hang for
        // minutes with `fetcher.running` true, and every later getData() returned early
        let command = "reply=$(curl -s --connect-timeout 8 --max-time 20 'https://wttr.in";

        if (root.query) {
            command += `/${root.query}`;
        } else if (tzProc.running) {
            return; // the time-zone city is on its way (onCityChanged fetches)
        } else if (!Config.options.bar.weather.enableGPS) {
            root.lastError = "bad-reply"; // shown as "Set a city". The location is not allowed: without a city wttr.in would guess the place from the IP address
            return;
        } // else wttr.in's own IP guess, the last resort

        // format as json
        command += "?format=j1'); ";
        command += "case $reply in *'location not found'*|*nknown' location'*) echo '{}'; exit;; esac; printf %s \"$reply\" | ";
        // only take the current weather, location, astronomy data
        // plus the 3-hourly slots of today + tomorrow and the 3-day outlook (same j1 reply, no extra fetch)
        command += "jq '{current: .current_condition[0], location: .nearest_area[0], astronomy: .weather[0].astronomy[0], "
            + "hours: [.weather[0:2][]? | .date as $d | .hourly[]? | {d: $d, t: .time, c: .tempC, f: .tempF, code: .weatherCode, r: .chanceofrain}], "
            + "days: [.weather[]? | {d: .date, maxC: .maxtempC, minC: .mintempC, maxF: .maxtempF, minF: .mintempF, code: .hourly[4].weatherCode, r: ([.hourly[]?.chanceofrain | tonumber?] | max)}]}'";
        root.sentQuery = root.query;
        fetcher.command[2] = command;
        root.loading = true;
        if (!root.hasData && root.lastError === "") root.sayLoading();
        fetcher.running = true;
    }

    function formatCityName(cityName) {
        return cityName.trim().split(/\s+/).map(w => encodeURIComponent(w).replace(/'/g, "%27")).join('+');
    }

    Process {
        id: fetcher
        command: ["bash", "-c", ""]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim().length === 0) { root.fetchFailed("offline"); return; } // curl -s: no network / wttr.in down
                try {
                    const parsedData = JSON.parse(text);
                    if (!parsedData?.current) { root.fetchFailed("bad-reply"); return; } // unknown city, wttr.in error page
                    root.refineData(parsedData);
                    root.loading = false;
                    root.lastError = "";
                    root.retryAttempts = 0;
                    root.persistentRetryCount = 0;
                    root.retryAt = 0;
                    if (root.sentQuery !== root.query) placeMoved.restart(); // the place changed while this ran
                } catch (e) {
                    console.warn(`[WeatherService] ${e.message}`);
                    root.fetchFailed("bad-reply");
                }
            }
        }
    }

    Timer {
        running: root.wanted
        repeat: true
        interval: root.fetchInterval
        triggeredOnStart: true
        onTriggered: root.fetchIfDue()
    }
}
