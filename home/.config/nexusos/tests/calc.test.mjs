// node calc.test.mjs [quickshell folder] : what Spotlight hands to qalc (spotlight/Calc.js); with qalc installed also its answers
import fs from "node:fs"
import os from "node:os"
import path from "node:path"
import { spawnSync } from "node:child_process"
import { load, read, eq as check, end } from "./lib.mjs"
const C = load("spotlight/Calc.js", "looksQalc, qalcExpr, looksArithmetic, evaluate, short, local");
const Z = load("spotlight/Zones.js", "place, FIND");

// [typed, given to qalc, its answer (left out: changes from day to day)]
const CASES = [
    ["log(100)", "log10(100)", "2"], ["LOG(1000)", "log10(1000)", "3"], ["log (100)", "log10 (100)", "2"], ["2*log(100)", "2*log10(100)", "4"], ["log(1,000)", "log10(1000)", "3"],
    ["log10(100)", "log10(100)", "2"], ["log2(8)", "log2(8)", "3"], ["log(8, 2)", "log(8, 2)", "3"], ["ln(1)", "ln(1)", "0"], ["log(log(10^10))", "log10(log10(10^10))", "1"],
    ["100 km/h to mph", "100 km/h to mph", "62.13711922 mph"], ["100km/h to m/s", "100km/h to m/s", "27.77777778 m/s"], ["60 mph to km/h", "60 mph to km/h", "96.56064 km/h"], ["100 kmh to mph", "100 km/h to mph", "62.13711922 mph"], ["9.8 m/s2 to ft/s2", "9.8 m/s2 to ft/s2", "32.15223097 ft/s²"],
    ["-5 c to f", "-5 °C to °F", "23 °F"], ["−5 c to f", "-5 °C to °F", "23 °F"], ["-40f in c", "-40 °F to °C", "−40 °C"], ["100 f to c", "100 °F to °C", "37.77777778 °C"],
    ["5 km to m", "5 km to m", "5000 m"], ["1,500 g to kg", "1500 g to kg", "1.5 kg"], ["500 kb to mb", "500 kB to MB", "0.5 MB"], ["15% of 1,200", "15% * 1200", "180"],
    ["10 KM to miles", "10 km to miles", "6 mi + 376 yd + 4.787401575 in"], ["5 KG to LB", "5 kg to lb"], ["100 CM to M", "100 cm to m", "1 m"], ["5 KM/H to M/S", "5 km/h to m/s"], ["5 MW to kW", "5 MW to kW", "5000 kW"], ["20 °c to f", "20 °C to °F", "68 °F"], ["-10 °c in °f", "-10 °C to °F", "14 °F"], ["20°C to F", "20°C to °F", "68 °F"], ["$20 to eur", "$20 to eur"],
    // signs of money
    ["₹500 to usd", "₹500 to usd"], ["500₹ to eur", "500₹ to eur"], ["500 usd in ₹", "500 usd to ₹"], ["20 zł to eur", "20 zł to eur"], ["₩1,000 to usd", "₩1000 to usd"],
    // Mb = bits, MB and mb = bytes
    ["100 Mb to MB", "100 Mbit to MB", "12.5 MB"], ["8 GB to Gb", "8 GB to Gbit", "64 gigabits"], ["100 Mbps to MB/s", "100 Mbit/s to MB/s", "12.5 MB/s"], ["100 mbps to mb/s", "100 Mbit/s to MB/s", "12.5 MB/s"], ["10 MB/s to mbps", "10 MB/s to Mbit/s"],
    // two numbers, not 8.2
    ["log(8,2)", "log(8,2)", "3"], ["round(2.345,2)", "round(2.345,2)", "2.35"],
    // names that qalc takes apart: "lbs" as pounds times seconds
    ["5 lbs to kg", "5 lb to kg", "2.26796185 kg"], ["5 kw to hp", "5 kW to hp", "6.705109409 hp"], ["5 Km to m", "5 km to m", "5000 m"], ["12 st to kg", "12 stone to kg", "76.20351816 kg"], ["500 cal to kj", "500 cal to kJ", "2.092 kJ"],
    ["30 sec to min", "30 s to min", "0.5 min"], ["1 pint to ml", "1 liquid_pint to ml", "473.176473 mL"], ["5 mW to W", "5 mW to W", "0.005 W"],
    ["5 m² to ft²", "5 m² to ft²", "53.81955208 ft²"], ["5 µm to mm", "5 µm to mm", "0.005 mm"]
]
const NOT = ["log", "km/h", "24/7 to go", "how to", "-5", "and/or to x", "kitty"]
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "calc-"))
const env = { ...process.env, XDG_CONFIG_HOME: tmp, XDG_DATA_HOME: tmp, LC_ALL: "C.UTF-8" }
const have = !spawnSync("qalc", ["--version"], { env }).error
for (const [q, ex, v] of CASES) {
    check(`"${q}" is for qalc`, C.looksQalc(q), true)
    check(`"${q}"`, C.qalcExpr(q, false), ex)
    if (have && v) check(`qalc "${ex}"`, spawnSync("qalc", ["-t", "-s", "angle 2", " " + ex], { env, encoding: "utf8", timeout: 10000 }).stdout.trim().split("\n").pop().trim(), v)
}
for (const q of NOT) check(`"${q}" is not for qalc`, C.looksQalc(q), false)
// worked out without qalc
for (const [q, want] of [["100+10%", "110"], ["200 - 15%", "170"], ["100-10%-10%", "81"], ["100+10%+5", "115"], ["100+10%*2", "100.2"], ["10%+5%", "0.15"], ["50*10%", "5"], ["100*(1+10%)", "110"], ["(100+10%)*2", "220"], ["1,000-7,5%", "925"],
    ["−5+3", "-2"], ["10−4", "6"], ["7-2", "5"], ["100+(10)%", "100.1"], ["5+", null], ["2026-12-29", "not a sum"], ["29/12/2026", "not a sum"], ["2026/1/5", "not a sum"], ["2026-13-29", "1984"], ["2026 - 12 - 29", "1985"], ["12/5", "2.4"], ["2026-12", "2014"], ["10-5-2", "3"],
    ["2(3+4)", "14"], ["(1+2)(3+4)", "21"], ["+1 (555) 123-4567", null], ["+49(0)30-123", null],
    ["5 000+1", "5001"], ["1 234 567,5*2", "2469135"], ["10 20+5", null], ["+49 30 1234567", null]]) check(`"${q}"`, C.looksArithmetic(q) ? C.evaluate(q, false) : "not a sum", want)
for (const [v, want] of [["0.0000333333333333", "0.00003333"], ["0.000003106855961 mi", "0.000003107 mi"], ["6.213711922 mi", "6.2137 mi"], ["10.0000001", "10"], ["0.333333333333", "0.3333"], ["0.0012345678", "0.0012"], ["0.00000", "0"], ["3.33333333e-7", "3.3333e-7"], ["6,213711922 mi", "6,2137 mi"], ["0,333333333333", "0,3333"]]) check(`short "${v}"`, C.short(v), want)
for (const [q, want] of [["7,5 km to m", "7.5 km to m"], ["1.500 g to kg", "1500 g to kg"], ["1.234.567,5 m to km", "1234567.5 m to km"], ["1.5 kg to g", "1.5 kg to g"]]) check(`decimal comma: ${q}`, C.qalcExpr(q, true), want)
check("the answer with a decimal comma", ["0.6213711922 mi", "€17.5778", "4 mi + 3.59 in", "12 kg"].map(v => C.local(v, true)), ["0,6213711922 mi", "€17,5778", "4 mi + 3,59 in", "12 kg"])
check("qalc does not see the language: with a decimal comma it reads 7.5 as 75", /cmd\[0\] === "qalc" \? \{ LC_ALL: "C.UTF-8" \}/.test(read("spotlight/shell.qml")), true)
for (const [q, want] of [["1,234,567 m to km", "1234567 m to km"], ["1,00,000 m to km", "100000 m to km"], ["12,345.5 g to kg", "12345.5 g to kg"]]) check(`thousands: ${q}`, C.qalcExpr(q, false), want)
// "time in ...": names of countries as people write them. Pacific/Samoa is American Samoa, a day behind Samoa
if (fs.existsSync("/usr/share/zoneinfo/zone.tab")) for (const [q, want] of [["Samoa", "Pacific/Apia"], ["trinidad and tobago", "America/Port_of_Spain"], ["Côte d'Ivoire", "Africa/Abidjan"], ["türkiye", "Europe/Istanbul"], ["burma", "Asia/Yangon"], ["france", "Europe/Paris"]])
    check(`time in ${q}`, spawnSync("sh", ["-c", Z.FIND, "sh", Z.place(q), "%H:%M"], { encoding: "utf8" }).stdout.split("|")[1]?.split(" ")[0], want)
fs.rmSync(tmp, { recursive: true })
end(have ? "" : " (qalc is not installed: its answers are left out)")
