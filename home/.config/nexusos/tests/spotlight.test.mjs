// node spotlight.test.mjs [quickshell folder] : places and their time zone (Zones.js), the file with the snippets (Snippets.js)
import { spawnSync } from "node:child_process";
import { load, eq, end } from "./lib.mjs";

const Z = load("spotlight/Zones.js", "place, FIND");
const zone = q => spawnSync("sh", ["-c", Z.FIND, "sh", Z.place(q), "%H:%M"], { encoding: "utf8" }).stdout.trim().split("|")[1]?.split(" ")[0] ?? "";
for (const [q, want] of [["au", "Australia/Sydney"], ["austral", "Australia/Sydney"], ["ca", "America/Toronto"], ["br", "America/Sao_Paulo"], ["russi", "Europe/Moscow"], ["Russia", "Europe/Moscow"], ["bangladesh", "Asia/Dhaka"], ["de", "Europe/Berlin"], ["paris", "Europe/Paris"], ["adelaide", "Australia/Adelaide"], ["sri lanka", "Asia/Colombo"], ["qqqq", ""]]) eq(`time in ${q}`, zone(q), want);
eq("place names as they are typed", ["São Paulo?", "the netherlands", " New  Delhi ", "Atlantis"].map(Z.place), ["sao paulo", "Europe/Amsterdam", "Asia/Kolkata", "atlantis"]);

const S = load("spotlight/Snippets.js", "parse, format, cleanName, put, remove");
const raw = "my notes\n\n## Address\nStreet 1\nTown\n\n## Code\n\\## not a name\n", data = S.parse(raw);
eq("snippets are read", data, { notes: "my notes", list: [{ name: "Address", text: "Street 1\nTown" }, { name: "Code", text: "## not a name" }] });
eq("written and read again: the same", [S.format(data), S.parse(S.format(data))], [raw, data]);
eq("lines from Windows, a name without text", S.parse("## A\r\nx\r\n## Empty\n\n").list, [{ name: "A", text: "x" }]); eq("no file yet", S.parse(""), { notes: "", list: [] });
const names = d => d.list.map(s => `${s.name}=${s.text}`), two = { notes: "", list: [{ name: "A", text: "1" }, { name: "B", text: "2" }] };
eq("new, replaced (Aa alike), renamed in its place, renamed onto another", [S.put(two, "C", "3"), S.put(two, "a", "9"), S.put(two, "Z", "1", "A"), S.put(two, "B", "1", "A")].map(names), [["A=1", "B=2", "C=3"], ["a=9", "B=2"], ["Z=1", "B=2"], ["B=1"]]);
eq("removed", names(S.remove(two, "A")), ["B=2"]); eq("a name is one line, 60 letters at most", [S.cleanName("  a \n b "), S.cleanName("x".repeat(99)).length], ["a b", 60]);
end();
