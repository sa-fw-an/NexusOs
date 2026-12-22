.pragma library
// gap-nightlight-sun: sunrise / sunset for "Sunset to sunrise" night light (GNOME Settings › Displays › Night Light).
// sunTimes() is the NOAA General Solar Position approximation, copied from NexusOS services/MaterialThemeLoader.qml
// (automatic light/dark), itself after https://gml.noaa.gov/grad/solcalc/solareqns.PDF. Location = the time zone's
// reference city from /usr/share/zoneinfo/zone1970.tab (no GPS / geoclue needed; same as the theme schedule).

// prints the time zone on line 1 and its zone1970.tab coordinates (±DDMM±DDDMM[SS]) on line 2
var tzCommand = "tz=$(timedatectl show -p Timezone --value 2>/dev/null); [ -n \"$tz\" ] || tz=$(readlink /etc/localtime | sed 's|.*/zoneinfo/||'); echo \"$tz\"; awk -F'\\t' -v tz=\"$tz\" '$3 == tz { print $2; exit }' /usr/share/zoneinfo/zone1970.tab";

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
    var utcMidnight = Date.UTC(date.getFullYear(), date.getMonth(), date.getDate());
    return { sunrise: new Date(utcMidnight + (720 - 4 * (lon + ha) - eqt) * 60000),
             sunset: new Date(utcMidnight + (720 - 4 * (lon - ha) - eqt) * 60000) };
}

function hhmm(d) { // local "HH:mm"
    var h = d.getHours(), m = d.getMinutes();
    return (h < 10 ? "0" : "") + h + ":" + (m < 10 ? "0" : "") + m;
}
