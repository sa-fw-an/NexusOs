#!/usr/bin/env python3
"""tests/report-test.py: the file of "install.sh report" holds what helps and no personal data. Made-up names in a temporary home folder; changes nothing else."""
import os, re, stat, subprocess, sys, tempfile

R = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); bad = 0
def ok(name, good, more=""):
    global bad; bad += not good; print(("PASS: " if good else "FAIL: ") + name + ("" if good else "\n" + str(more)))
with tempfile.TemporaryDirectory() as W:
    H, B = W + "/zacharias", W + "/bin"; L = H + "/.cache/nexus"; os.makedirs(L); os.makedirs(B)
    secret = "sk-" + "a1B2" * 9
    private = ["zacharias", "Quillfeather", "Attic Router 5G", "Holiday song", secret, "quill@example.org", "aa:bb:cc:dd:ee:ff", "192.168.7.31", "Tax 2025"]
    def tool(name, text): open(f"{B}/{name}", "w").write("#!/bin/sh\n" + text); os.chmod(f"{B}/{name}", 0o755)
    tool("nmcli", "echo 'Attic Router 5G'\n"); tool("qs", "echo 'Quickshell 0.3.2 (revision x)'\n"); tool("hyprctl", "sleep 60\n")
    open(L + "/qs-nexus.log", "w").write(f"""2026-12-30 05:00:00   WARN scene: @services/Weather.qml[59:5]: TypeError: Cannot read property 'temp' of undefined
2026-12-30 05:00:01   WARN scene: @services/Weather.qml[59:5]: TypeError: Cannot read property 'temp' of undefined
2026-12-30 05:00:02   WARN scene: @services/Notes.qml[12:5]: TypeError: Property 'Tax 2025' of object "Quillfeather" is not a function
2026-12-30 05:00:03   WARN qml: [Network] can't join Attic Router 5G for quill@example.org at aa:bb:cc:dd:ee:ff
2026-12-30 05:00:04  ERROR: Could not open {H}/Documents/Tax 2025.pdf {secret}
2026-12-30 05:00:05   WARN scene: file://{H}/.config/quickshell/nexus/services/media/MediaIsland.qml:44: Error: Holiday song 192.168.7.31
2026-12-30 05:00:06   INFO qml: Holiday song
""")
    open(L + "/qs-exit.log", "w").write("2026-12-30_06:32:25 pid=786 exit=137 (signal 9: KILL)\n")
    env = {"HOME": H, "PATH": B + ":" + os.environ["PATH"], "USER": "zacharias"}
    p = subprocess.run([sys.executable, "-I", R + "/lib/report.py", R], input=f"  missing: {H}/.config/hypr/hyprland.lua\n", capture_output=True, text=True, env=env, timeout=60)
    f = p.stdout.strip(); ok("a program that does not answer does not stop it; it says where the file is", p.returncode == 0 and os.path.isfile(f), p.stdout + p.stderr)
    t = open(f).read() if os.path.isfile(f) else ""
    ok("only you can read it", stat.S_IMODE(os.stat(f).st_mode) == 0o600)
    ok("nothing personal", not [x for x in private if x.lower() in t.lower()], [x for x in private if x.lower() in t.lower()])
    for name, word in (("versions", "Quickshell starts: Quickshell 0.3.2"), ("doctor", "missing: ~/.config/hypr/hyprland.lua"), ("the way the shell ended", "exit 137 (signal 9: KILL)"),
                       ("an error with its place and number", "2 times, last 2026-12-30 05:00:01: WARN scene services/Weather.qml[59:5]: TypeError: Cannot read property 'temp' of undefined"),
                       ("the place without the text", "services/media/MediaIsland.qml:44\n"), ("the memory", "memory: ")): ok(name, word in t, t)
sys.exit(bad > 0)
