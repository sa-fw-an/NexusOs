#!/usr/bin/env python3
"""python3 app-bars.test.py [nexus-app-bars]: the title bar switches of installed apps, each in a home folder of its own"""
import importlib.machinery, importlib.util, json, os, pathlib, random, shutil, stat, subprocess, sys, tempfile, time, unittest

here = pathlib.Path(__file__).resolve()
TOOL = pathlib.Path(sys.argv.pop(1) if len(sys.argv) > 1 and os.path.isfile(sys.argv[1]) else here.parents[3] / ".local/bin/nexus-app-bars").resolve()
sys.dont_write_bytecode = True
loader = importlib.machinery.SourceFileLoader("app_bars", str(TOOL))
bars = importlib.util.module_from_spec(importlib.util.spec_from_loader("app_bars", loader)); loader.exec_module(bars)

CODE, BRAVE, FOX, OBS = ".config/Code/User/settings.json", ".config/BraveSoftware/Brave-Browser/Default/Preferences", ".mozilla/firefox/ab.default", ".config/obsidian/obsidian.json"
VS = '{\r\n    // mine\r\n    "editor.fontSize": 14, /* big */\r\n    "a": ["}", "//", {"window.titleBarStyle": 1},],\r\n}\r\n'
PREFS = '// Mozilla User Preferences\n\nuser_pref("app.name", "x \\"y\\");");\nuser_pref("zoom", 1);\n'


# the program with a process list of its own: an app that is open on this computer must not count
RUN = """import importlib.machinery as m, importlib.util as u, sys
l = m.SourceFileLoader("app_bars", sys.argv[1]); b = u.module_from_spec(u.spec_from_loader("app_bars", l)); l.exec_module(b); b.PROC = sys.argv[2]; sys.exit(b.main(sys.argv[3:]))"""


class Home(unittest.TestCase):
    def setUp(self):
        self.dir = pathlib.Path(tempfile.mkdtemp()); self.home = self.dir / "home"; self.apps = self.home / ".local/share/applications"
        self.apps.mkdir(parents=True); (self.home / ".config/hypr/custom").mkdir(parents=True)
        (self.dir / "bin").mkdir(); (self.dir / "proc").mkdir(); self.cmd = [sys.executable, "-c", RUN, str(TOOL), str(self.dir / "proc")]; self.calls = self.dir / "calls"; self.procs = []
        for n in ("systemctl", "hyprctl"):
            f = self.dir / "bin" / n; f.write_text(f'#!/bin/sh\necho {n} "$@" >> {self.calls}\n'); f.chmod(0o755)
        self.env = {"HOME": str(self.home), "PATH": f"{self.dir}/bin:/usr/bin:/bin", "XDG_DATA_DIRS": f"{self.dir}/none", "LANG": "C.UTF-8", "PYTHONDONTWRITEBYTECODE": "1"}

    def tearDown(self):
        for p in self.procs: p.kill(); p.communicate()
        shutil.rmtree(self.dir)

    def app(self, program, name=None): (self.apps / f"{name or os.path.basename(program)}.desktop").write_text(f"[Desktop Entry]\nExec=env A=b {program} %U\n")
    def put(self, path, text):
        f = self.home / path; f.parent.mkdir(parents=True, exist_ok=True); f.write_bytes(text.encode() if isinstance(text, str) else text); return f
    def get(self, path): return (self.home / path).read_bytes().decode()
    def run_(self, *args, bad=False):
        r = subprocess.run([*self.cmd, *args], env=self.env, capture_output=True, text=True, timeout=60)
        self.assertEqual(r.stderr, ""); self.assertEqual(r.returncode, 2 if bad else 0); return r.stdout
    def start(self, name):
        exe = self.dir / name; shutil.copy(os.path.realpath("/bin/sh"), exe) # a shell that waits for a line, under the name of the app
        p = subprocess.Popen(["sh", "-c", "read x"], executable=str(exe), stdin=subprocess.PIPE); self.procs.append(p); self.listed(p.pid); time.sleep(0.1); return p
    def listed(self, pid): (self.dir / "proc" / str(pid)).symlink_to(f"/proc/{pid}")
    def told(self): return self.calls.read_text() if self.calls.exists() else ""

    def cycle(self, program, path, before, after, back=None):
        """set, set again, undo, set again after the undo"""
        self.app(program); f = self.put(path, before)
        self.run_("--auto"); self.assertEqual(self.get(path), after); at = f.stat()
        self.run_("--auto"); self.assertEqual(self.get(path), after); self.assertEqual((f.stat().st_ino, f.stat().st_mtime_ns), (at.st_ino, at.st_mtime_ns))
        self.run_("--undo"); self.assertEqual(self.get(path), back or before)
        self.run_("--auto"); self.assertEqual(self.get(path), back or before)
        self.run_(); self.assertEqual(self.get(path), after)

    # ---- each family: absent, present
    def test_vscode_with_comments(self):
        self.cycle("/usr/bin/code", CODE, VS, VS.replace("{", '{\r\n    "window.titleBarStyle": "native",\r\n    "window.customTitleBarVisibility": "never",', 1))
    def test_vscode_other_value(self):
        self.cycle("codium", ".config/VSCodium/User/settings.json", '{"window.titleBarStyle": "custom", "b": 1.50}',
                   '{"window.customTitleBarVisibility": "never","window.titleBarStyle": "native", "b": 1.50}')
    def test_vscode_no_file(self):
        self.app("code"); self.run_("--auto"); self.assertEqual(json.loads(self.get(CODE)), {"window.titleBarStyle": "native", "window.customTitleBarVisibility": "never"})
        self.run_("--undo"); self.assertFalse((self.home / CODE).exists())
    def test_chromium_family(self):
        long = '{"account":{"n":1.0,"t":"\\u00e9é"},"browser":{"window":{"x":1}},"z":12345678901234567890}'
        self.cycle("brave", BRAVE, long, long.replace('"browser":{', '"browser":{"custom_chrome_frame":false,'))
        for d, p in ((".config/google-chrome", "google-chrome-stable"), (".config/chromium", "chromium")):
            with self.subTest(p): self.run_(); self.cycle(p, d + "/Profile 1/Preferences", '{"a":1}', '{"browser":{"custom_chrome_frame":false},"a":1}')
    def test_chromium_all_profiles_true(self):
        self.app("brave"); a, b, c = BRAVE, BRAVE.replace("Default", "Profile 2"), BRAVE.replace("Default", "System Profile")
        for f in (a, b, c): self.put(f, '{"browser":{"custom_chrome_frame":true}}')
        self.run_("--auto"); self.assertEqual([self.get(f)[34:-2] for f in (a, b, c)], ["false", "false", "true"])
    def test_firefox_family(self):
        for program, root in (("firefox", ".mozilla/firefox"), ("firefox", ".config/mozilla/firefox"), ("librewolf", ".librewolf")):
            with self.subTest(root):
                self.put(root + "/profiles.ini", "[Profile0]\nName=x\nIsRelative=1\nPath=ab.default\n"); self.run_()
                self.cycle(program, root + "/ab.default/prefs.js", PREFS, PREFS.replace('user_pref("app', 'user_pref("browser.tabs.inTitlebar", 0);\nuser_pref("app'))
    def test_thunderbird(self):
        self.put(".thunderbird/profiles.ini", "[Profile0]\nPath=q\n"); line = 'user_pref("mail.tabs.drawInTitlebar", %s);\n'
        self.cycle("thunderbird", ".thunderbird/q/prefs.js", PREFS + line % "true", PREFS + line % "false")
    def test_firefox_user_js_is_yours(self):
        self.app("firefox"); self.put(".mozilla/firefox/profiles.ini", "[Profile0]\nPath=ab.default\n"); self.put(FOX + "/prefs.js", PREFS)
        self.put(FOX + "/user.js", 'user_pref("browser.tabs.inTitlebar", 1);\n'); self.run_("--auto"); self.assertEqual(self.get(FOX + "/prefs.js"), PREFS)
    def test_other_json(self):
        for program, path, key, want, old in (("obsidian", OBS, "frame", '"native"', '"hidden"'), ("vesktop", ".config/vesktop/settings.json", "nativeTitleBar", "true", "false"),
                ("legcord", ".config/legcord/storage/settings.json", "windowStyle", '"native"', '"overlay"'), ("zeditor", ".config/zed/settings.json", "window_decorations", '"server"', '"client"')):
            with self.subTest(program):
                self.run_(); self.cycle(program, path, '{\n  "v": {},\n  "%s": %s\n}' % (key, old), '{\n  "v": {},\n  "%s": %s\n}' % (key, want))
                (self.home / path).unlink(); shutil.rmtree(self.home / ".local/state")
                self.cycle(program, path, '{\n  "v": {}\n}', '{\n  "%s": %s,\n  "v": {}\n}' % (key, want))
    def test_logseq(self):
        self.cycle("logseq", ".config/Logseq/configs.edn", '{:a "} :window/native-titlebar? x", :b 1}', '{:window/native-titlebar? true, :a "} :window/native-titlebar? x", :b 1}')
        shutil.rmtree(self.home / ".local/state")
        self.cycle("logseq", ".config/Logseq/configs.edn", "{:window/native-titlebar? false, :b 1}", "{:window/native-titlebar? true, :b 1}")
    def test_hermes(self):
        p = ".hermes/desktop-plugins/nexus-window/plugin.js"; bare = ".config/hypr/custom/bare.lua"
        self.app("/x/hermes desktop"); self.run_("--auto"); self.assertFalse((self.home / ".hermes").exists()); self.assertNotIn("hermes\"]", self.get(bare))
        (self.home / ".hermes").mkdir(); self.run_("--auto"); self.assertEqual(self.get(p), bars.HERMES); self.assertIn('["com.nousresearch.hermes"]', self.get(bare))
        self.assertIn("hyprctl eval if NXBAR", self.told())
        self.run_("--undo"); self.assertFalse((self.home / p).parent.exists()); self.assertNotIn("hermes\"]", self.get(bare))
        self.run_(); (self.home / p).write_text("// mine\n"); self.run_("--auto"); self.assertEqual(self.get(p), "// mine\n")
        (self.home / p).unlink(); self.run_("--auto"); self.assertFalse((self.home / p).exists()) # taken away by you
    def test_hermes_already_there(self):
        self.app("hermes"); p = ".hermes/desktop-plugins/nexus-window/plugin.js"; self.put(p, bars.HERMES); self.run_(); self.run_("--undo"); self.assertEqual(self.get(p), bars.HERMES)
    def test_flatpak(self):
        d = self.home / ".local/share/flatpak/exports/share/applications"; d.mkdir(parents=True); (d / "md.obsidian.Obsidian.desktop").write_text("[Desktop Entry]\nExec=/usr/bin/flatpak run x\n")
        inside, own = ".var/app/md.obsidian.Obsidian/config/obsidian/obsidian.json", OBS
        for f in (inside, own): self.put(f, '{"a":1}')
        self.run_("--auto"); self.assertEqual((self.get(inside), self.get(own)), ('{"frame":"native","a":1}', '{"a":1}'))
    def test_appimage(self):
        self.app("/data/x/Apps/Obsidian-1.16.2.AppImage", "o"); self.put(OBS, '{"a":1}'); self.run_("--auto"); self.assertIn("native", self.get(OBS))

    # ---- your own value, broken files
    def test_yours_stays(self):
        self.app("code"); self.put(CODE, "{}"); self.run_("--auto")
        mine = self.get(CODE).replace("native", "custom"); self.put(CODE, mine)
        for _ in range(2): self.run_("--auto"); self.assertEqual(self.get(CODE), mine)
        self.run_("--undo"); self.assertIn('"custom"', self.get(CODE))
    def test_back_to_the_default_is_yours(self): # stored as no value at all
        for before in ("{}", '{"window.titleBarStyle": "native", "window.customTitleBarVisibility": "never"}'):
            with self.subTest(before):
                self.app("code"); self.put(CODE, before); self.run_(); mine = '{"window.customTitleBarVisibility": "never"}'; self.put(CODE, mine)
                for _ in range(2): self.run_("--auto"); self.assertEqual(self.get(CODE), mine)
                shutil.rmtree(self.home / ".local/state")
        self.app("thunderbird"); self.put(".thunderbird/profiles.ini", "[Profile0]\nPath=q\n"); p = ".thunderbird/q/prefs.js"; self.put(p, PREFS)
        self.run_("--auto"); self.assertIn("drawInTitlebar", self.get(p)); self.put(p, PREFS); self.run_("--auto"); self.assertEqual(self.get(p), PREFS)
    def test_new_chromium_profile_is_set_again(self):
        self.app("brave")
        for _ in range(2): self.put(BRAVE, '{"a":1}'); self.run_("--auto"); self.assertIn("custom_chrome_frame", self.get(BRAVE))
    def test_yours_after_it_was_already_there(self):
        self.app("brave"); self.put(BRAVE, '{"browser":{"custom_chrome_frame":false}}'); self.run_("--auto"); mine = '{"browser":{"custom_chrome_frame":true}}'
        self.put(BRAVE, mine); self.run_("--auto"); self.assertEqual(self.get(BRAVE), mine)
    def test_undo_keeps_what_came_later(self):
        self.app("brave"); self.put(BRAVE, '{"browser":{"custom_chrome_frame":true}}'); self.run_("--auto")
        self.put(BRAVE, '{"new":[1],"browser":{"custom_chrome_frame":false}}'); self.run_("--undo"); self.assertEqual(self.get(BRAVE), '{"new":[1],"browser":{"custom_chrome_frame":true}}')
    def test_undo_leaves_what_was_there_before(self):
        self.app("code"); f = '{"window.titleBarStyle": "native", "window.customTitleBarVisibility": "never"}'; self.put(CODE, f); self.run_("--auto"); self.run_("--undo"); self.assertEqual(self.get(CODE), f)
    def test_broken_files(self):
        for program, path, texts in (("code", CODE, ('{"a": 1', '{"a" 1}', "[1]", "\0\0\0", '{"a": 1} x', "{" * 5000)), ("brave", BRAVE, ("", '{"a":1,}', '{"browser":7}', "// x\n{}")),
                ("obsidian", OBS, ("null", '{"a":"x\ny"}', b'{"a":\xff')), ("logseq", ".config/Logseq/configs.edn", ("", "[1]"))):
            self.app(program)
            for t in texts:
                with self.subTest(program, t=t[:20]):
                    f = self.put(path, t); self.assertIn("left alone", self.run_()); self.assertEqual(f.read_bytes(), t.encode() if isinstance(t, str) else t)
            (self.home / path).unlink()

    # ---- while it runs
    def test_running(self):
        for program, exe, path in (("brave", "brave", BRAVE), ("code", "code", CODE), ("obsidian", "obsidian", OBS)):
            with self.subTest(program):
                self.app(program); self.put(path, '{"a":1}'); p = self.start(exe)
                self.assertIn("waits until it is closed", self.run_()); self.assertEqual(self.get(path), '{"a":1}'); self.assertIn("restart nexus-app-bars-wait.service", self.told())
                w = subprocess.Popen([*self.cmd, "--wait"], env=self.env); self.procs.append(w); time.sleep(0.6)
                self.assertEqual(self.get(path), '{"a":1}'); self.assertIsNone(w.poll())
                p.kill(); p.wait(); self.assertEqual(w.wait(20), 0); self.assertNotEqual(self.get(path), '{"a":1}'); self.run_("--auto")
    def test_running_found_by_its_lock(self):
        self.app("obsidian"); self.put(OBS, "{}"); p = self.start("electron39"); lock = self.home / ".config/obsidian/SingletonLock"
        lock.symlink_to(f"some-host-{p.pid}"); self.run_("--auto"); self.assertEqual(self.get(OBS), "{}")
        lock.unlink(); self.listed(os.getpid()); lock.symlink_to(f"some-host-{os.getpid()}"); self.run_("--auto"); self.assertIn("native", self.get(OBS)) # left behind, the number is another program now
    def test_undo_waits(self):
        self.app("obsidian"); self.put(OBS, "{}"); self.run_(); new = self.get(OBS); p = self.start("obsidian"); self.run_("--undo"); self.assertEqual(self.get(OBS), new)
        p.kill(); p.wait(); self.run_("--auto"); self.assertEqual(self.get(OBS), "{}")
    def test_first_start(self):
        self.app("chromium"); self.assertIn("not started yet", self.run_()); self.assertNotIn("systemctl", self.told())
        p = self.start("chromium"); self.run_("--seen", "chromium"); self.assertIn("restart nexus-app-bars-wait.service", self.told())
        self.put(".config/chromium/Default/Preferences", '{"a":1}'); p.kill(); p.wait(); self.run_("--wait"); self.assertIn("custom_chrome_frame", self.get(".config/chromium/Default/Preferences"))
    def test_changed_or_started_meanwhile(self):
        for what in ("changed", "started"):
            f = self.put("f", "old"); p = bars.Pass(dry=True); bars.STATE = str(self.home / "state")
            if what == "changed": f.write_text("newer")
            self.assertFalse(p.replace(str(f), b"old", b"ours", lambda: 7 if what == "started" else None)); self.assertNotEqual(f.read_text(), "ours")

    # ---- care
    def test_dry_run_writes_nothing(self):
        self.app("code"); self.app("brave"); self.app("hermes"); (self.home / ".hermes").mkdir(); self.put(BRAVE, '{"secret":"s3cret"}'); look = lambda: sorted((str(f), f.stat().st_mtime_ns) for f in self.home.rglob("*"))
        before = look(); out = self.run_("--dry-run") + self.run_("--list"); self.assertEqual(look(), before); self.assertEqual(self.told(), ""); self.assertIn("would be set", out); self.assertNotIn("s3cret", out)
    def test_mode_link_and_original(self):
        self.app("brave"); f = self.put("dots/p", '{"a":1}'); f.chmod(0o600); link = self.home / BRAVE; link.parent.mkdir(parents=True); link.symlink_to(f)
        self.run_("--auto"); self.assertTrue(link.is_symlink()); self.assertEqual(stat.S_IMODE(f.stat().st_mode), 0o600); self.assertIn("frame", f.read_text())
        self.run_("--undo"); self.run_(); copies = [c for c in (self.home / ".local/state/nexusos/app-bars/original").iterdir()]
        self.assertEqual([(c.read_text(), stat.S_IMODE(c.stat().st_mode)) for c in copies], [('{"a":1}', 0o600)]); self.assertEqual(sorted(x.name for x in f.parent.iterdir()), ["p"])
    def test_not_installed(self):
        self.put(BRAVE, '{"a":1}'); self.run_("--auto"); self.assertEqual(self.get(BRAVE), '{"a":1}')
    def test_unknown_classes(self):
        for c in ("Some App", "some'x; touch y", "Some App", "cursor", "brave-abc-Default", "code", "a\nb", ""): self.run_("--seen", c)
        self.assertEqual(self.get(".cache/nexus/app-bars-unknown"), "Some App\nsome'x; touch y\nab\n")
    def test_wrong_word(self): self.assertIn("nexus-app-bars --list", self.run_("--nonsense", bad=True))

    # ---- the editor against Python's own reader
    def test_random_json(self):
        rnd = random.Random(7)
        def some(d=0):
            k = rnd.randrange(7 if d < 4 else 4)
            return [None, rnd.random(), rnd.choice(['a"b', "é\\", "//", "/*", "}{", ",", ""]), True][k] if k < 4 else [some(d + 1) for _ in range(rnd.randrange(4))] if k == 4 else {rnd.choice("abcdxy") + rnd.choice(["", "/", '"']): some(d + 1) for _ in range(rnd.randrange(5))}
        for n in range(1000):
            v = {str(i): some() for i in range(rnd.randrange(4))}; key = rnd.choice([("k",), ("p", "k"), ("p", "q", "k")])
            if rnd.random() < .5: v["p"] = {"q": {"z": 1}} if rnd.random() < .5 else {}
            if n % 5 == 0: v["k"] = 3
            t = json.dumps(v, indent=rnd.choice([None, 2, "\t"]), separators=rnd.choice([(",", ":"), (", ", ": ")]), ensure_ascii=False); f = bars.FORMAT[rnd.choice(["json", "jsonc"])]
            was = f.look(t, key); new, made = f.put(t, key, "false"); want = json.loads(t); o = want
            for k in key[:-1]: o = o.setdefault(k, {})
            o[key[-1]] = False
            self.assertEqual(json.loads(new), want); self.assertEqual(f.put(new, key, was)[0] if was else f.drop(new, key, made), t)
    def test_drop_beside_comments(self):
        f = bars.FORMAT["jsonc"]
        for t, want in (('{\n "a": 1, // x\n "k": 2, "b": 3\n}', {"a": 1, "b": 3}), ('{\n "a": 1, // x\n "k": 2\n}', {"a": 1}), ('{ // x\n "k": 2, // y\n}', {}), ('{"a": 1, "k": 2, "k": 3}', {"a": 1, "k": 2})):
            new = f.drop(t, ("k",), 0); self.assertEqual({k: json.loads(f.look(new, (k,))) for k in "abk" if f.look(new, (k,))}, want)


if __name__ == "__main__": unittest.main(argv=sys.argv[:1] + sys.argv[1:])
