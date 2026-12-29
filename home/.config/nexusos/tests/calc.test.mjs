// node calc.test.mjs [Calc.js]   what Spotlight hands to qalc (home/.config/quickshell/spotlight/Calc.js); with qalc installed also its answers
import fs from "node:fs"
import os from "node:os"
import path from "node:path"
import { spawnSync } from "node:child_process"
const file = process.argv[2] ?? path.join(import.meta.dirname, "../../quickshell/spotlight/Calc.js")
const C = new Function(fs.readFileSync(file, "utf8").replace(/^\.pragma.*$/m, "") + "\nreturn { looksQalc, qalcExpr }")()

// [typed, given to qalc, its answer (left out: changes from day to day)]
const CASES = [
    ["log(100)", "log10(100)", "2"], ["LOG(1000)", "log10(1000)", "3"], ["log (100)", "log10 (100)", "2"], ["2*log(100)", "2*log10(100)", "4"], ["log(1,000)", "log10(1000)", "3"],
    ["log10(100)", "log10(100)", "2"], ["log2(8)", "log2(8)", "3"], ["log(8, 2)", "log(8, 2)", "3"], ["ln(1)", "ln(1)", "0"], ["log(log(10^10))", "log10(log10(10^10))", "1"],
    ["100 km/h to mph", "100 km/h to mph", "62.13711922 mph"], ["100km/h to m/s", "100km/h to m/s", "27.77777778 m/s"], ["60 mph to km/h", "60 mph to km/h", "96.56064 km/h"], ["100 kmh to mph", "100 km/h to mph", "62.13711922 mph"], ["9.8 m/s2 to ft/s2", "9.8 m/s2 to ft/s2", "32.15223097 ft/s²"],
    ["-5 c to f", "-5 °C to °F", "23 °F"], ["−5 c to f", "-5 °C to °F", "23 °F"], ["-40f in c", "-40 °F to °C", "−40 °C"], ["100 f to c", "100 °F to °C", "37.77777778 °C"],
    ["5 km to m", "5 km to m", "5000 m"], ["1,500 g to kg", "1500 g to kg", "1.5 kg"], ["500 kb to mb", "500 kB to MB", "0.5 MB"], ["15% of 1,200", "15% * 1200", "180"], ["$20 to eur", "$20 to eur"],
]
const NOT = ["log", "km/h", "24/7 to go", "how to", "-5", "and/or to x", "kitty"]
let bad = 0, n = 0
const check = (what, got, want) => { n++; if (got !== want) { bad++; console.log(`FAIL ${what}: ${JSON.stringify(got)}, not ${JSON.stringify(want)}`) } }
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "calc-"))
const env = { ...process.env, XDG_CONFIG_HOME: tmp, XDG_DATA_HOME: tmp, LC_ALL: "C.UTF-8" }
const have = !spawnSync("qalc", ["--version"], { env }).error
for (const [q, ex, v] of CASES) {
    check(`"${q}" is for qalc`, C.looksQalc(q), true)
    check(`"${q}"`, C.qalcExpr(q, false), ex)
    if (have && v) check(`qalc "${ex}"`, spawnSync("qalc", ["-t", "-s", "angle 2", " " + ex], { env, encoding: "utf8", timeout: 10000 }).stdout.trim().split("\n").pop().trim(), v)
}
for (const q of NOT) check(`"${q}" is not for qalc`, C.looksQalc(q), false)
check("decimal comma", C.qalcExpr("7,5 km to m", true), "7.5 km to m")
fs.rmSync(tmp, { recursive: true })
console.log(`${n - bad} of ${n} right${have ? "" : " (qalc is not installed: its answers are left out)"}`)
process.exit(bad ? 1 : 0)
