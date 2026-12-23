// Also: QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input ~/.config/nexusos/tests
// node place.test.mjs [path to place.js]: the widget placement rules, without a desktop.
import { readFileSync } from "node:fs";
import vm from "node:vm";
import { homedir } from "node:os";
const here = new URL(".", import.meta.url).pathname;
const file = process.argv[2] ?? `${homedir()}/.config/quickshell/nexus/modules/ii/background/widgets/place/place.js`;
const ctx = vm.createContext({ Math, JSON, Object, console });
vm.runInContext(readFileSync(file, "utf8").replace(/^\.pragma library.*$/m, ""), ctx);
vm.runInContext(readFileSync(`${here}place.cases.js`, "utf8"), ctx);
const r = vm.runInContext("run({ frame, spots, at, snap, nearest, drop, layout, carry, sizeAt, magnet, hits, same })", ctx);
console.log(`${r.passed} passed, ${r.failed.length} failed`);
for (const f of r.failed) console.log("FAIL", f);
process.exit(r.failed.length ? 1 : 0);
