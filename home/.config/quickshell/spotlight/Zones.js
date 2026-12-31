.pragma library
// "time in india": what people call a place -> its tzdata zone. Places not listed go on to the zone files themselves
// (FIND: exact name, then country, then the start of a word).

const ZONES = {
    "America/New_York": ["us", "usa", "u.s.", "u.s.a.", "america", "united states", "united states of america", "nyc", "washington", "washington dc", "boston", "miami", "atlanta", "philadelphia", "florida", "est", "edt", "et"],
    "America/Chicago": ["texas", "dallas", "houston", "austin", "cst", "cdt", "ct"],
    "America/Los_Angeles": ["la", "california", "san francisco", "sf", "seattle", "san diego", "san jose", "silicon valley", "las vegas", "pt", "pst", "pdt"],
    "America/Denver": ["mst", "mdt", "mt", "salt lake city"],
    "America/Phoenix": ["arizona"],
    "America/Anchorage": ["alaska"],
    "Pacific/Honolulu": ["hawaii"],
    "America/Toronto": ["canada", "ottawa", "montreal"],
    "America/Sao_Paulo": ["brazil", "brasil", "rio", "rio de janeiro", "brasilia"],
    "America/Mexico_City": ["mexico"],
    "America/Argentina/Buenos_Aires": ["argentina"],
    "America/Santiago": ["chile"],
    "Europe/London": ["uk", "u.k.", "england", "scotland", "wales", "britain", "great britain", "united kingdom", "manchester", "edinburgh", "bst"],
    "Europe/Moscow": ["russia"],
    "Europe/Berlin": ["germany", "munich", "frankfurt", "hamburg", "cologne", "koln", "cet", "cest"],
    "Europe/Madrid": ["spain", "barcelona"],
    "Europe/Lisbon": ["portugal"],
    "Europe/Kyiv": ["ukraine", "kiev"],
    "Europe/Amsterdam": ["holland", "netherlands"],
    "Europe/Rome": ["milan"],
    "Europe/Prague": ["czechia"],
    "Europe/Zurich": ["geneva"],
    "Asia/Kolkata": ["india", "delhi", "new delhi", "mumbai", "bombay", "chennai", "madras", "bangalore", "bengaluru", "hyderabad", "pune", "ist"],
    "Asia/Shanghai": ["china", "beijing", "shenzhen", "guangzhou"],
    "Asia/Dubai": ["uae", "u.a.e.", "emirates", "abu dhabi"],
    "Asia/Riyadh": ["saudi", "mecca", "jeddah"],
    "Asia/Seoul": ["korea", "south korea"],
    "Asia/Pyongyang": ["north korea"],
    "Asia/Tokyo": ["osaka", "kyoto", "jst"],
    "Asia/Jakarta": ["indonesia"],
    "Asia/Almaty": ["kazakhstan"],
    "Asia/Ulaanbaatar": ["mongolia"],
    "Asia/Ho_Chi_Minh": ["vietnam", "hanoi"],
    "Asia/Karachi": ["islamabad", "lahore"],
    "Australia/Sydney": ["australia", "canberra"],
    "Pacific/Auckland": ["new zealand", "nz", "wellington"],
    "Africa/Johannesburg": ["south africa", "cape town"],
    "Africa/Kinshasa": ["congo"],
    "Africa/Abidjan": ["ivory coast"],
    "Europe/Istanbul": ["turkiye"],
    "Pacific/Apia": ["samoa", "western samoa"], // the zone called Pacific/Samoa is American Samoa, a day behind
    "Pacific/Pago_Pago": ["american samoa"]
}
function place(q) {
    const t = q.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/\u2019/g, "'") // "são paulo": the names of the zones have no accents; those of the countries lose theirs in FIND
        .replace(/^the\s+/, "").replace(/[?!\s]+$/, "").replace(/\s+/g, " ").trim()
    const short = t.replace(/\./g, "") // u.s.a, washington d.c.
    for (const z in ZONES) if (ZONES[z].includes(t) || ZONES[z].includes(short)) return z
    return t
}
// countries whose first zone in zone.tab is a remote one: "time in au", or "austral" half typed
const MAIN = "AU=Australia/Sydney BR=America/Sao_Paulo CA=America/Toronto RU=Europe/Moscow"
// sh: $1 = place, $2 = time format -> "12:30  ·  Monday 1 June|Europe/Paris  ·  CEST (UTC+02:00)", nothing if unknown
const FIND = `cd /usr/share/zoneinfo || exit 0
q=$(printf %s "$1" | tr ' ' _)
all() { find . \\( -path ./posix -o -path ./right -o -path ./Etc \\) -prune -o \\( -type f -o -type l \\) -path './[A-Z]*' -print | cut -c3- | LC_ALL=C sort; }
z=$(all | awk -v q="$q" 'BEGIN { q = tolower(q) } { n = tolower($0); b = n; sub(/.*\\//, "", b); if (n == q || (b == q && f == "")) { f = $0; if (n == q) exit } } END { print f }')
[ -n "$z" ] || z=$(awk -F '\\t' -v q="$1" -v main="${MAIN}" 'BEGIN { q = tolower(q); n = split(main, a, "[ =]"); for (k = 1; k < n; k += 2) first[a[k]] = a[k + 1] }
    function plain(s) { gsub(/ & /, " and ", s); gsub(/\u2019/, "\\047", s); gsub(/\u00c5|\u00e5/, "a", s); gsub(/\u00f4/, "o", s); gsub(/\u00e9/, "e", s); gsub(/\u00e7/, "c", s); return tolower(s) }
    NR == 1 { q = plain(q) }
    /^#/ { next }
    FNR == NR { n = plain($2); if (n == q || index(n, "(" q ")") || (length(q) == 2 && tolower($1) == q)) c = $1; else if (length(q) > 3 && index(n, q) == 1 && p == "") p = $1; next }
    c == "" { c = p } c in first { print first[c]; exit } c != "" && $1 == c { print $3; exit }' iso3166.tab zone.tab)
[ -n "$z" ] || [ \${#q} -lt 3 ] || z=$(all | awk -v q="$q" 'BEGIN { q = tolower(q) } { n = "/" tolower($0); if (index(n, "/" q) || index(n, "_" q)) { print; exit } }')
[ -n "$z" ] && TZ="$z" date "+$2  ·  %A %-d %B|$z  ·  %Z (UTC%:z)"`
