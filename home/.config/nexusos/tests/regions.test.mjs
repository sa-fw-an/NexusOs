// node regions.test.mjs [quickshell folder] : Settings › Region & language: the list of languages, made by the command of the page itself (RegionConfig.qml).
import { execFileSync } from "node:child_process";
import { read, eq, ok, end } from "./lib.mjs";

const awk = read("nexus/modules/settings/RegionConfig.qml").match(/2>\/dev\/null \| (awk '.*?' \| sort -u); echo ---/s);
ok("the command that lists the languages is where this test looks for it", awk);
if (!awk) end();
const command = new Function(`return \`${awk[1]}\``)(); // as QML reads it
const list = (have, supported) => execFileSync("bash", ["-c", command], { input: `${have.join("\n")}\n---\n${supported.join("\n")}\n`, encoding: "utf8" }).trim().split("\n").filter(Boolean);

const supported = ["en_IN UTF-8", "en_US.UTF-8 UTF-8", "en_US ISO-8859-1", "de_DE.UTF-8 UTF-8", "de_DE ISO-8859-1", "de_DE@euro ISO-8859-15", "ks_IN@devanagari UTF-8", "ks_IN UTF-8", "hi_IN UTF-8"];
eq("en_IN is UTF-8 without saying so; German is there in its old form only; Hindi is not installed", list(["C", "C.utf8", "POSIX", "en_IN", "en_US.utf8", "en_US", "de_DE", "ks_IN", "ks_IN@devanagari"], supported), ["en_IN.UTF-8", "en_US.UTF-8", "ks_IN.UTF-8", "ks_IN.UTF-8@devanagari"]);
eq("made by locale-gen: the same names with .utf8", list(["en_IN.utf8", "hi_IN.utf8", "de_DE.utf8"], supported), ["de_DE.UTF-8", "en_IN.UTF-8", "hi_IN.UTF-8"]);
eq("nothing but C", list(["C"], supported), []);
end();
