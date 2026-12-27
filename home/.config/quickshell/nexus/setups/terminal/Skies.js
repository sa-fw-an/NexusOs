.pragma library
// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/ansi/modules/Skies.js).
// wttr's skies: the drawings are Igor Chubin's (github.com/chubin/wttr.in, Apache-2.0), shortened to five rows. `hue` is
// the terminal colour each is drawn in: 0 red, 1 green, 2 yellow, 3 blue, 4 magenta, 5 cyan.
var skies = {
    sun: { hue: 2, art: ["    \\   /    ", "     .-.     ", "  - (   ) -  ", "     `-'     ", "    /   \\    "] },
    moon: { hue: 4, art: ["     _.._    ", "   .' .-'`   ", "  /  /       ", "  \\  '.___.  ", "   `._   _.  "] },
    partly: { hue: 2, art: ["   \\  /      ", " _ /\"\".-.    ", "   \\_(   ).  ", "   /(___(__) ", "             "] },
    cloud: { hue: 5, art: ["             ", "     .--.    ", "  .-(    ).  ", " (___.__)__) ", "             "] },
    fog: { hue: 5, art: ["             ", " _ - _ - _ - ", "  _ - _ - _  ", " _ - _ - _ - ", "             "] },
    rain: { hue: 3, art: ["     .-.     ", "    (   ).   ", "   (___(__)  ", "   ' ' ' '   ", "  ' ' ' '    "] },
    snow: { hue: 5, art: ["     .-.     ", "    (   ).   ", "   (___(__)  ", "    *  *  *  ", "   *  *  *   "] },
    storm: { hue: 2, art: ["     .-.     ", "    (   ).   ", "   (___(__)  ", "    /_  /_   ", "     /   /   "] }
}
var kinds = { clear: "sun", sunny: "sun", partly: "partly", cloudy: "cloud", overcast: "cloud", cloud: "cloud", fog: "fog", mist: "fog", rain: "rain", drizzle: "rain", showers: "rain", snow: "snow", sleet: "snow", thunder: "storm", storm: "storm" }
function of(kind, night) { return kinds[kind] === "sun" && night ? skies.moon : skies[kinds[kind] || "cloud"] }
