#!/usr/bin/python3
"""news.py [--text] [SINCE]: the news of Arch Linux since the last upgrade (SINCE: 2026-12-09T23:26, local time).

JSON, newest first: [{"date", "title", "text", "link"}], or with --text lines for a terminal. Exit 1: no answer.
Everything in the feed comes from outside: it is cut to size, without tags and control characters, and only links to archlinux.org stay."""
import datetime as dt, email.utils, html, json, os, re, subprocess, sys
import xml.etree.ElementTree as ET

URL = os.environ.get("NEXUS_NEWS_URL") or "https://archlinux.org/feeds/news/"
MAX, MANY = 1_000_000, 5


def clean(text, n):
    text = html.unescape(re.sub(r"<[^>]*>", " ", text or ""))
    text = " ".join("".join(c if c.isprintable() else " " for c in text).split())
    text = re.sub(r" ([.,;:!?])(?= |$)", r"\1", text)
    return text if len(text) <= n else text[:n].rsplit(" ", 1)[0] + "…"


def read(data, since):
    if re.search(rb"<!(DOCTYPE|ENTITY)", data, re.I):
        raise ValueError("unexpected content")
    found = []
    for item in ET.fromstring(data).iter("item"):
        try:
            when = email.utils.parsedate_to_datetime(item.findtext("pubDate") or "")
            when = when if when.tzinfo else when.replace(tzinfo=dt.timezone.utc)
            title = clean(item.findtext("title"), 160)
            if when <= since or not title:
                continue
            link = (item.findtext("link") or "").strip()
            found.append((when, {"date": when.astimezone().strftime("%Y-%m-%d"), "title": title, "text": clean(html.unescape(item.findtext("description") or ""), 500),
                                 "link": link if re.fullmatch(r"https://archlinux\.org/[\w./%-]*", link, re.A) else ""}))
        except (ValueError, TypeError, OverflowError):
            continue  # one without a proper date
    return [n for _, n in sorted(found, key=lambda x: x[0], reverse=True)][:MANY]


def main(args):
    text = "--text" in args
    args = [a for a in args if a != "--text"]
    try:
        since = dt.datetime.fromisoformat(args[0]).astimezone()
    except (IndexError, ValueError):
        since = dt.datetime.now().astimezone() - dt.timedelta(days=60)  # never upgraded here
    got = subprocess.run(["curl", "-sfL", "-m", "10", "--max-filesize", str(MAX), "--", URL], capture_output=True)
    if got.returncode:
        sys.exit("archlinux.org did not answer")
    try:
        news = read(got.stdout[:MAX], since)
    except (ET.ParseError, ValueError) as e:
        sys.exit(f"the news of archlinux.org can't be read: {e}")
    if not text:
        print(json.dumps(news, ensure_ascii=False))
    for n in news if text else []:
        print(f"{n['date']}  {n['title']}", *([f"            {n['link']}"] if n["link"] else []), sep="\n")


main(sys.argv[1:])
