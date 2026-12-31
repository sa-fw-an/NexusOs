#!/usr/bin/env python3
# From end4-pC (https://github.com/pctrade/end4-pC, GPL-3.0), scripts/lyrics/lyrics.py
# lyrics.py CACHE_FOLDER TITLE ARTIST SECONDS   Prints [[seconds, line], ...] as JSON, [] when there are none.
import hashlib
import json
import os
import re
import sys
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET

AGENT = {"User-Agent": "Mozilla/5.0"}


def fetch(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers=AGENT), timeout=15) as r:
        return json.loads(r.read().decode())


def parse_lrc(text):
    lines = []
    for raw in text.splitlines():
        m = re.match(r"\s*((?:\[\d+:\d+(?:\.\d+)?\]\s*)+)(.*)", raw)
        if m:  # a line sung more than once has a time for each
            for at in re.findall(r"\[(\d+):([\d.]+)\]", m[1]):
                lines.append([int(at[0]) * 60 + float(at[1]), m[2].strip()])
    return sorted(lines)


def is_match(d, title, artist):
    if not d.get("syncedLyrics"):
        return False

    def close(have, want, enough):
        have, want = (have or "").lower(), want.lower()
        words = [w in have for w in want.split() if len(w) > 3]
        return bool(have) and (want in have or have in want or bool(words) and enough(words))

    # one word in common is enough for the artist, not for the title: "Love Story" is not "Love Me Do"
    return close(d.get("trackName"), title, all) and close(d.get("artistName"), artist, any)


def from_lrclib(title, artist, seconds):
    q = urllib.parse.quote
    base = "https://lrclib.net/api"
    for url in (
        f"{base}/get?track_name={q(title)}&artist_name={q(artist)}&duration={seconds}",
        f"{base}/search?track_name={q(title)}&artist_name={q(artist)}",
        f"{base}/search?q={q(title + ' ' + artist)}",
    ):
        try:
            data = fetch(url)
            if isinstance(data, list):
                data = min((d for d in data if is_match(d, title, artist)), default=None,
                           key=lambda d: abs((d.get("duration") or 0) - seconds) if seconds > 0 else 0)  # the same recording has the same length
            lines = parse_lrc((data or {}).get("syncedLyrics") or "")
            if len(lines) >= 3:
                return lines
        except Exception:
            continue
    return []


def ttml_seconds(value):
    total = 0.0
    for part in value.replace("s", "").split(":"):
        total = total * 60 + float(part)
    return total


def parse_ttml(text):
    lines = []
    for p in ET.fromstring(text).iter():
        if p.tag.split("}")[-1] == "p" and p.get("begin"):
            lines.append([ttml_seconds(p.get("begin")), re.sub(r"\s+", " ", "".join(p.itertext())).strip()])
    return sorted(lines)


def from_betterlyrics(title, artist, seconds):
    query = "/getLyrics?" + urllib.parse.urlencode({"s": title, "a": artist, "d": seconds})
    for base in ("https://api.betterlyrics.org", "https://lyrics-api.boidu.dev"):
        try:
            lines = parse_ttml(fetch(base + query).get("ttml") or "")
            if len(lines) >= 3:
                return lines
        except Exception:
            continue
    return []


def main():
    folder, title, artist, seconds = sys.argv[1], sys.argv[2], sys.argv[3], int(float(sys.argv[4]))
    path = os.path.join(folder, hashlib.md5(f"{artist}\n{title}".encode()).hexdigest() + ".json")
    try:
        with open(path) as f:
            print(json.dumps(json.load(f)))
            return
    except (OSError, ValueError):
        pass
    lines = from_lrclib(title, artist, seconds) or from_betterlyrics(title, artist, seconds)
    print(json.dumps(lines), flush=True)
    if lines:
        os.makedirs(folder, exist_ok=True)
        with open(path + ".new", "w") as f:
            json.dump(lines, f)
        os.replace(path + ".new", path)


main()
