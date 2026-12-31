// node volume.test.mjs [quickshell folder] : the volume keys (scripts/media/volume.sh) with stand-ins for wpctl, pactl and the shell
import { execFileSync } from "node:child_process";
import { chmodSync, existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { Q, eq, end } from "./lib.mjs";
const dir = mkdtempSync(`${tmpdir()}/nexus-volume-`), log = `${dir}/log`;
const tool = (name, body) => { writeFileSync(`${dir}/${name}`, `#!/bin/bash\n${body}\n`); chmodSync(`${dir}/${name}`, 0o755); };
tool("wpctl", 'echo "wpctl $*" >> "$LOG"');
tool("qs", 'echo "qs $*" >> "$LOG"');
tool("pactl", '[ "$1" = get-sink-volume ] || { echo "pactl $*" >> "$LOG"; exit; }\necho "Volume: front-left: $LEFT /  50% / -18 dB,   front-right: $RIGHT /  50% / -18 dB"');
const all = 65536;
function press(key, left, right = left, limit = "1") { // what was called; "answer": the shell was told to show its message
    rmSync(log, { force: true });
    execFileSync("bash", ["-c", 'bash "$@"; sleep 0.15', "-", `${Q}/nexus/scripts/media/volume.sh`, key, "2", limit], { env: { PATH: `${dir}:${process.env.PATH}`, LOG: log, LEFT: left, RIGHT: right } });
    const calls = existsSync(log) ? readFileSync(log, "utf8").trim().split("\n") : [];
    return { answer: calls.some(c => c.startsWith("qs ") && c.endsWith("osdVolume trigger")), set: calls.filter(c => /set-volume|set-sink-volume/.test(c)).map(c => c.replace(/^.*?@ /, "")) };
}
eq("up in the middle", press("up", all / 2), { answer: false, set: ["2%+ -l 1"] });
eq("down in the middle", press("down", all / 2), { answer: false, set: ["2%-"] });
eq("up at the top is answered", press("up", all).answer, true);
eq("down at the top changes the volume, which is the answer", press("down", all).answer, false);
eq("down at 0 is answered", press("down", 0).answer, true);
eq("up at 0 is not", press("up", 0).answer, false);
eq("a limit of 150 %: 100 % is not the top", [press("up", all, all, "1.5").answer, press("up", all * 1.5, all * 1.5, "1.5").answer], [false, true]);
eq("a balance stays", press("down", all / 2, all / 4).set, [`${all / 2 - 1310} ${Math.floor(all / 4 * (all / 2 - 1310) / (all / 2))}`]);
rmSync(dir, { recursive: true });
end();
