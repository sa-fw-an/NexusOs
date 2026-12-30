#!/usr/bin/env python3
"""Fetches the calendars of Settings > Calendars and writes what takes place into one file for the shell.
Reads one JSON object from stdin, because a calendar link is a secret and a program's arguments are not:
  { "fetch": bool, "keep": [id], "calendars": [{ "id", "url" | "path", "fresh": bool }] }
fetch: false works out the events again from the saved copies. keep: every calendar there is; copies of others go.
Answers with one JSON object: { "calendars": { id: { "error", "name", "count", "more" } } }. It never prints a link.
Copies are in ~/.cache/nexus/calendars, readable by the user alone."""
import datetime as dt, http.client, json, os, re, resource, signal, socket, ssl, stat, sys, tempfile, time, urllib.error, urllib.parse, urllib.request, zlib

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
import ical

FOLDER = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "nexus/calendars")
MOST = 20 * 1024 * 1024     # bytes of one calendar
WAIT = 15                   # seconds without an answer
TOTAL = 60                  # seconds for one calendar, all in all
BACK, AHEAD = 60, 400       # days
VERSION = 2


class Failed(Exception):
    """args[0]: network, link, https, login, server, certificate, big, slow, notcalendar, file, missing"""


class TooLong(Exception):
    pass


def clean(link):
    """The link as it is asked for; only https."""
    link = re.sub(r"(?i)^webcals?://", "https://", link.strip())
    if len(link) > 4000 or re.search(r"[\x00-\x20\x7f]", link):
        raise Failed("link")
    try:
        u = urllib.parse.urlsplit(link)
        host, port = u.hostname, u.port
        if u.scheme.lower() != "https":
            raise Failed("https" if u.scheme.lower() == "http" else "link")
        if not host or u.username is not None or u.password is not None:
            raise Failed("link")
        place = host if ":" not in host else f"[{host}]"
        place = place.encode("idna").decode("ascii") if not place.isascii() else place
    except (ValueError, UnicodeError):
        raise Failed("link") from None
    quote = lambda t: urllib.parse.quote(t, safe="/%:@!$&'()*+,;=~-._?")
    return urllib.parse.urlunsplit(("https", place + (f":{port}" if port else ""), quote(u.path) or "/", quote(u.query), ""))


class OnlyHttps(urllib.request.HTTPRedirectHandler):
    max_redirections = 5

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return super().redirect_request(req, fp, code, msg, headers, clean(newurl))


def download(link, etag, modified):
    """-> (bytes or None when nothing changed, etag, modified)"""
    head = {"User-Agent": "NexusOS", "Accept": "text/calendar, */*;q=0.5", "Accept-Encoding": "gzip"}
    if etag:
        head["If-None-Match"] = etag
    if modified:
        head["If-Modified-Since"] = modified
    opener = urllib.request.OpenerDirector()
    for h in (urllib.request.ProxyHandler(), urllib.request.HTTPSHandler(context=ssl.create_default_context()),
              urllib.request.HTTPDefaultErrorHandler(), urllib.request.HTTPErrorProcessor(), OnlyHttps(), urllib.request.UnknownHandler()):
        opener.add_handler(h)
    try:
        with opener.open(urllib.request.Request(clean(link), headers=head), timeout=WAIT) as r:
            unzip = zlib.decompressobj(31) if (r.headers.get("Content-Encoding") or "").strip().lower() == "gzip" else None
            parts, size = [], 0
            while chunk := r.read(65536):
                if unzip:
                    chunk = unzip.decompress(chunk, MOST + 1)
                size += len(chunk)
                if size > MOST or unzip and unzip.unconsumed_tail:
                    raise Failed("big")
                parts.append(chunk)
            if r.length or unzip and not unzip.eof:  # it ended too early
                raise Failed("network")
            return b"".join(parts), (r.headers.get("ETag") or "")[:500], (r.headers.get("Last-Modified") or "")[:100]
    except urllib.error.HTTPError as e:
        code = e.code
        e.close()
        if code == 304:
            return None, etag, modified
        raise Failed("login" if code in (401, 403) else "server" if code >= 500 or code in (408, 429) else "link") from None
    except urllib.error.URLError as e:
        raise Failed("certificate" if isinstance(e.reason, ssl.SSLCertVerificationError) else "slow" if isinstance(e.reason, TimeoutError) else "network") from None
    except ssl.SSLCertVerificationError:
        raise Failed("certificate") from None
    except TimeoutError:
        raise Failed("slow") from None
    except (OSError, http.client.HTTPException, zlib.error, ValueError):
        raise Failed("network") from None


def from_file(path):
    try:
        fd = os.open(os.path.expanduser(path), os.O_RDONLY | os.O_NONBLOCK | os.O_CLOEXEC)
        with open(fd, "rb") as f:
            if not stat.S_ISREG(os.fstat(fd).st_mode):
                raise Failed("file")
            raw = f.read(MOST + 1)
    except (OSError, ValueError):
        raise Failed("file") from None
    if len(raw) > MOST:
        raise Failed("big")
    return raw


def save(name, data):
    fd, tmp = tempfile.mkstemp(dir=FOLDER, prefix=".new-")  # 0600
    try:
        with open(fd, "wb") as f:
            f.write(data)
        os.replace(tmp, os.path.join(FOLDER, name))
    except BaseException:
        os.unlink(tmp)
        raise


def load(name, most=64 * 1024 * 1024):
    try:
        with open(os.path.join(FOLDER, name), "rb") as f:
            return f.read(most)
    except OSError:
        return None


def load_json(name):
    try:
        d = json.loads(load(name) or b"{}")
        return d if isinstance(d, dict) else {}
    except ValueError:
        return {}


def work(cal, fetch, day, zone):
    """Brings one calendar up to date. -> its answer; the saved events stay when something fails."""
    i = cal["id"]
    old = {} if cal.get("fresh") else load_json(i + ".json")
    raw = load(i + ".ics", MOST + 1) if old else None
    etag, modified, fetched = old.get("etag", ""), old.get("modified", ""), old.get("fetched", 0)
    changed, error = False, ""
    if fetch:
        try:
            if cal.get("path"):
                new = from_file(cal["path"])
            elif cal.get("url"):
                new, etag, modified = download(cal["url"], etag if raw else "", modified if raw else "")
            else:
                raise Failed("missing")
            fetched = round(time.time() * 1000)
            if new is not None and new != raw:
                raw, changed = new, True
        except Failed as e:
            error = e.args[0]
    if raw is None:
        raise Failed(error or "missing")
    if changed or old.get("version") != VERSION or old.get("day") != day or old.get("zone") != zone:
        today = dt.date.fromisoformat(day)
        try:
            if not re.search(rb"END:VCALENDAR", raw.replace(b"\0", b"")[-4096:], re.I):  # half a file: a copy still being written, or a broken transfer
                raise ical.NotCalendar
            got = ical.expand(ical.decode(raw), today - dt.timedelta(days=BACK), today + dt.timedelta(days=AHEAD))
        except ical.NotCalendar:
            if old.get("version") == VERSION:  # a sign-in page instead of the calendar: what was there stays
                return {"error": "notcalendar", "name": old.get("name", ""), "count": len(old.get("events", [])), "more": old.get("more", False), "fetched": old.get("fetched", 0)}
            raise Failed("notcalendar") from None
        old = dict(got, version=VERSION, day=day, zone=zone)
        if changed:
            save(i + ".ics", raw)
    old.update(etag=etag, modified=modified, fetched=fetched)
    save(i + ".json", json.dumps(old, ensure_ascii=False, separators=(",", ":")).encode("utf-8", "replace"))
    return {"error": error, "name": old["name"], "count": len(old["events"]), "more": old["more"], "fetched": fetched}


def too_long(*_):
    raise TooLong


def main():
    resource.setrlimit(resource.RLIMIT_AS, (1536 * 1024 * 1024,) * 2)
    resource.setrlimit(resource.RLIMIT_CORE, (0, 0))
    os.umask(0o077)
    job = json.loads(sys.stdin.buffer.read(4 * 1024 * 1024))
    good = lambda i: isinstance(i, str) and re.fullmatch(r"[a-z0-9]{1,40}", i)
    os.makedirs(FOLDER, mode=0o700, exist_ok=True)
    os.chmod(FOLDER, 0o700)
    now = dt.datetime.now().astimezone()
    day, zone = now.date().isoformat(), f"{time.tzname}{time.timezone}{time.altzone}"
    signal.signal(signal.SIGALRM, too_long)
    answer = {}
    for cal in job["calendars"][:50]:
        if not good(cal.get("id")):
            continue
        signal.alarm(TOTAL)
        try:
            answer[cal["id"]] = work(cal, job.get("fetch", True), day, zone)
        except Failed as e:
            answer[cal["id"]] = {"error": e.args[0]}
        except TooLong:
            answer[cal["id"]] = {"error": "slow"}
        except MemoryError:
            answer[cal["id"]] = {"error": "big"}
        except Exception:  # its text could hold the link
            answer[cal["id"]] = {"error": "unknown"}
        finally:
            signal.alarm(0)
    keep = {i for i in job.get("keep", []) if good(i)}
    every = {}
    for f in sorted(os.listdir(FOLDER)):
        stem, dot, kind = f.rpartition(".")
        if f.startswith(".new-") and time.time() - os.lstat(os.path.join(FOLDER, f)).st_mtime > 3600:
            os.unlink(os.path.join(FOLDER, f))
        elif stem in keep and kind == "json":
            c = load_json(f)
            every[stem] = {k: c.get(k) for k in ("name", "events", "more", "fetched")}
        elif stem not in keep and kind in ("json", "ics") and good(stem) and stem != "events":
            os.unlink(os.path.join(FOLDER, f))
    save("events.json", json.dumps({"day": day, "offset": round(now.utcoffset().total_seconds() / 60), "calendars": every}, ensure_ascii=False, separators=(",", ":")).encode("utf-8", "replace"))
    print(json.dumps({"calendars": answer}))


if __name__ == "__main__":
    try:
        main()
    except Exception as e:
        sys.exit(f"calendars: {type(e).__name__}")  # no traceback: it could hold a link
