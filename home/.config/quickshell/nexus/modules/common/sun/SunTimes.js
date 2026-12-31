.pragma library
// sunrise / sunset for the night light and the automatic light / dark theme. sunTimes() is the NOAA General Solar
// Position approximation (https://gml.noaa.gov/grad/solcalc/solareqns.PDF). Location = the time zone's
// reference city from /usr/share/zoneinfo/zone.tab (no GPS / geoclue needed).

// The /etc/localtime link first: timedatectl starts systemd-timedated over D-Bus.
// prints the time zone on line 1 and its coordinates (±DDMM±DDDMM[SS]) on line 2. zone.tab names every country's own
// zone (zone1970.tab leaves out Amsterdam, Oslo, Stockholm); an old name (Asia/Calcutta) is looked up in tzdata.zi
var tzCommand = "tz=$(readlink /etc/localtime 2>/dev/null | sed -n 's|.*/zoneinfo/||p'); [ -n \"$tz\" ] || tz=$(timedatectl show -p Timezone --value 2>/dev/null); echo \"$tz\"; cd /usr/share/zoneinfo || exit; at() { cat zone.tab zone1970.tab 2>/dev/null | awk -F'\\t' -v tz=\"$1\" '$3 == tz { print $2; exit }'; }; c=$(at \"$tz\"); [ -n \"$c\" ] || c=$(at \"$(awk -v tz=\"$tz\" '$1 == \"L\" && $3 == tz { print $2; exit }' tzdata.zi 2>/dev/null)\"); echo \"$c\"";

function parseCoord(s, degDigits) { // ±DDMM[SS] / ±DDDMM[SS]
    var sign = s[0] === "-" ? -1 : 1;
    var d = s.slice(1);
    var deg = Number(d.slice(0, degDigits)), min = Number(d.slice(degDigits, degDigits + 2)), sec = Number(d.slice(degDigits + 2) || 0);
    return sign * (deg + min / 60 + sec / 3600);
}

// the output of tzCommand -> { zone, lat, lon } or null
function parseTz(text) {
    var l = String(text).trim().split("\n");
    var m = /^([+-]\d{4,6})([+-]\d{5,7})$/.exec(l[1] || "");
    if (!m) return null;
    return { zone: l[0] || "", lat: parseCoord(m[1], 2), lon: parseCoord(m[2], 3) };
}

function sunTimes(date, lat, lon) { // NOAA approximation; null in polar day/night
    var rad = Math.PI / 180;
    var start = new Date(date.getFullYear(), 0, 0);
    var n = Math.floor((date - start) / 86400000);
    var g = 2 * Math.PI / 365 * (n - 1);
    var eqt = 229.18 * (0.000075 + 0.001868 * Math.cos(g) - 0.032077 * Math.sin(g) - 0.014615 * Math.cos(2 * g) - 0.040849 * Math.sin(2 * g));
    var decl = 0.006918 - 0.399912 * Math.cos(g) + 0.070257 * Math.sin(g) - 0.006758 * Math.cos(2 * g)
        + 0.000907 * Math.sin(2 * g) - 0.002697 * Math.cos(3 * g) + 0.00148 * Math.sin(3 * g);
    var cosH = (Math.cos(90.833 * rad) - Math.sin(lat * rad) * Math.sin(decl)) / (Math.cos(lat * rad) * Math.cos(decl));
    if (cosH > 1 || cosH < -1) return null;
    var ha = Math.acos(cosH) / rad;
    var utcMidnight = Date.UTC(date.getFullYear(), date.getMonth(), date.getDate())
        - Math.round((-date.getTimezoneOffset() - 4 * lon) / 1440) * 86400000; // Apia, Tonga: the clock is a day ahead of the sun
    return { sunrise: new Date(utcMidnight + (720 - 4 * (lon + ha) - eqt) * 60000),
             sunset: new Date(utcMidnight + (720 - 4 * (lon - ha) - eqt) * 60000) };
}

function polarDay(date, lat) { // when sunTimes() is null: up all day (true) or down all day
    var m = date.getMonth();
    return (m >= 3 && m < 9) === (lat > 0);
}

function hhmm(d) { // local "HH:mm"
    var h = d.getHours(), m = d.getMinutes();
    return (h < 10 ? "0" : "") + h + ":" + (m < 10 ? "0" : "") + m;
}
