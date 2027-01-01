#!/usr/bin/python3
"""updates.test.py [home folder]: the news before an update (everything in it comes from outside) and the settings files an update left."""
import importlib.machinery, importlib.util, json, os, subprocess, sys, tempfile

HOME = os.path.realpath(sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.realpath(__file__)), "../../.."))
NEWS, REPAIR = HOME + "/.config/quickshell/nexus/scripts/packages/news.py", HOME + "/.local/bin/nexus-repair"
bad = 0


def eq(what, got, want):
    global bad
    if got != want:
        bad += 1
        print(f"{what}\n  got  {got!r}\n  want {want!r}")


def item(title, link="https://archlinux.org/news/a/", text="", date="Fri, 01 Jan 2027 08:00:00 +0000"):
    return f"<item><title>{title}</title><link>{link}</link><description>{text}</description><pubDate>{date}</pubDate></item>"


def news(body, since="2026-12-20T10:00"):
    with tempfile.NamedTemporaryFile("w", suffix=".xml") as f:
        f.write(body); f.flush()
        r = subprocess.run(["python3", "-I", NEWS, since], capture_output=True, text=True, env={**os.environ, "NEXUS_NEWS_URL": "file://" + f.name})
    return (r.returncode, json.loads(r.stdout) if r.stdout else None)


feed = "<rss><channel>%s</channel></rss>"
rc, got = news(feed % (item("Old", date="Mon, 01 Jan 2024 08:00:00 +0000") + item("Step &lt;b&gt;now&lt;/b&gt;", text="&lt;p&gt;Run &lt;code&gt;x&lt;/code&gt;.&lt;/p&gt;")))
eq("news: only what is newer, without tags", (rc, [(n["title"], n["text"], n["link"]) for n in got]), (0, [("Step now", "Run x.", "https://archlinux.org/news/a/")]))
rc, got = news(feed % (item("&amp;#27;[2J\u202eEvil &lt;img src=x&gt;", "javascript:alert(1)", "y" * 9000) + item("b", "https://archlinux.org.evil.com/") + item("c", "https://archlinux.org/a?b") + item("") + item("d", date="soon") + item("e") * 20))
eq("news: no foreign links", {n["link"] for n in got[:3]}, {""})
eq("news: no control characters, no tags", all(n["title"].isprintable() and "<" not in n["title"] for n in got), True)
eq("news: cut to size", (len(got), max(len(n["text"]) for n in got) <= 501), (5, True))
eq("news: entities are refused", news('<!DOCTYPE l [<!ENTITY a "aa">]>' + feed % item("&a;")), (1, None))
eq("news: a login page instead of the feed", news("<html><p>Log in"), (1, None))

argv, sys.argv = sys.argv, ["nexus-repair", "help"]
loader = importlib.machinery.SourceFileLoader("repair", REPAIR)
repair = importlib.util.module_from_spec(importlib.util.spec_from_loader("repair", loader))
out, sys.stdout = sys.stdout, open(os.devnull, "w")
try:
    sys.dont_write_bytecode = True
    loader.exec_module(repair)
except SystemExit:
    pass
sys.stdout = out
ran = []
repair.root = lambda script, *args: ran.append(args) or 0
for p in ("/etc/passwd.pacnew", "/etc/shadow.pacnew", "/etc/sudoers.d/x.pacnew", "/etc/pam.d/greetd.dpkg-dist", "/etc/fstab.pacnew", "/etc/ssh/sshd_config.pacnew", "/etc/gone.conf.pacsave", "/etc/../root/a.pacnew", "/root/a.pacnew", "/etc/a"):
    try:
        repair.settle("use", p)
    except SystemExit:
        pass
eq("settings files: these never take the place of yours", ran, [])
repair.settle("use", "/etc/a b.conf.pacnew")
repair.settle("keep", "/etc/passwd.pacnew")
eq("settings files: the others do", ran, [("use", "/etc/a b.conf.pacnew", "/etc/a b.conf"), ("keep", "/etc/passwd.pacnew", "/etc/passwd")])
sys.exit(bad > 0)
