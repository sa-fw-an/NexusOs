#!/usr/bin/python3
"""mirrors.py: the fastest up-to-date download servers of Arch Linux for this place, as lines for /etc/pacman.d/mirrorlist.

Takes the status list of archlinux.org, looks which servers answer soonest, and then loads a real package list from the
best ones. Exit 1, and nothing printed, when fewer than three passed."""
import concurrent.futures as cf, json, os, re, socket, subprocess, sys, time, urllib.parse as up

STATUS = os.environ.get("NEXUS_MIRROR_STATUS") or "https://archlinux.org/mirrors/status/json/"
ANSWER, TRY, KEEP, LEAST = 1.5, 10, 6, 3


def fetch(url, seconds, most):
    return subprocess.run(["curl", "-sfL", "--connect-timeout", "3", "-m", str(seconds), "--max-filesize", str(most), "--", url], capture_output=True).stdout


def servers():
    for m in json.loads(fetch(STATUS, 20, 20_000_000)).get("urls") or []:
        url = str(m.get("url") or "")
        if (m.get("protocol") == "https" and m.get("active") and (m.get("completion_pct") or 0) >= 0.99 and (m.get("delay") or 1e9) < 6 * 3600
                and re.fullmatch(r"https://[A-Za-z0-9.-]+(:\d+)?/([\w.~-]+/)*", url, re.A)):
            yield url


def answer(url):
    """Seconds until the server takes a connection."""
    at = up.urlsplit(url)
    begin = time.monotonic()
    try:
        with socket.create_connection((at.hostname, at.port or 443), ANSWER):
            return time.monotonic() - begin
    except (OSError, UnicodeError):
        return None


def speed(url):
    """Bytes a second for the package list of "extra"; None when it is not one (an error page, a wrong folder)."""
    begin = time.monotonic()
    data = fetch(url + "extra/os/x86_64/extra.db", 12, 60_000_000)
    good = len(data) > 100_000 and (data[:2] == b"\x1f\x8b" or data[:4] == b"\x28\xb5\x2f\xfd" or data[:6] == b"\xfd7zXZ\0")
    return len(data) / (time.monotonic() - begin) if good else None


def main():
    try:
        every = list(dict.fromkeys(servers()))
    except ValueError:
        sys.exit("archlinux.org did not answer")
    with cf.ThreadPoolExecutor(32) as pool:
        near = sorted((s, u) for s, u in zip(pool.map(answer, every), every) if s is not None)[:TRY]
    best = sorted(((v, u) for v, u in ((speed(u), u) for _, u in near) if v), reverse=True)[:KEEP]  # one after the other: they share the line
    if len(best) < LEAST:
        sys.exit("not enough servers could be reached")
    for _, url in best:
        print(f"Server = {url}$repo/os/$arch")


main()
