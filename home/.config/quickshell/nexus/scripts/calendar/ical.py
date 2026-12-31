"""Reads iCalendar text (RFC 5545) and lists what happens inside a window of days. Only the standard library.
A calendar comes from outside, so every loop has a limit: a broken or hostile file gives fewer events, never a stuck program."""
import bisect, datetime as dt, html, json, os, quopri, re, urllib.parse, zoneinfo

with open(os.path.join(os.path.dirname(os.path.realpath(__file__)), "../open/zones.json")) as f:
    WINDOWS = json.load(f)  # Outlook's names -> tz database (Unicode CLDR)
UTC, DAY = dt.timezone.utc, dt.timedelta(days=1)
WEEKDAYS = ["MO", "TU", "WE", "TH", "FR", "SA", "SU"]
MAX_ENTRIES = 60000     # VEVENTs read from one file
MAX_OUT = 4000          # events of one calendar in the window
MAX_FOUND = 30000       # events looked at to find the nearest ones
MAX_STEPS = 1500000     # days looked at while repeating rules are worked out
MAX_LINE = 200000       # characters of one unfolded line that are kept
MAX_DATES = 5000        # RDATE / EXDATE values of one event


class NotCalendar(Exception):
    pass


class Budget:
    def __init__(self, steps=MAX_STEPS):
        self.left = steps

    def take(self, n=1):
        self.left -= n
        return self.left >= 0


# ---------------------------------------------------------------- text
def decode(raw):
    if raw[:2] in (b"\xff\xfe", b"\xfe\xff"):
        return raw.decode("utf-16", "replace")
    for whole in (raw, re.sub(rb"\r?\n[ \t]", b"", raw)):  # a line may be folded in the middle of a letter
        try:
            return whole.decode("utf-8-sig")
        except UnicodeDecodeError:
            pass
    text = whole.decode("utf-8-sig", "replace")  # one broken letter must not cost all others
    bad = text.count("\ufffd")
    return text if sum(c > "\x7f" for c in text) - bad >= bad else raw.decode("cp1252", "replace")


def unfold(text):
    """Content lines; a line that starts with a space or a tab belongs to the one before."""
    parts, size, soft = None, 0, False
    for m in re.finditer(r"[^\r\n]+", text):
        s, folded = m[0], False
        if parts is not None:
            if s[0] in " \t":
                s, folded = s[1:], True
            elif soft:  # vCalendar 1.0: a quoted-printable value goes on after "="
                parts[-1], folded = parts[-1][:-1], True
        if folded:
            if size < MAX_LINE:
                parts.append(s)
                size += len(s)
        else:
            if parts is not None:
                yield "".join(parts)
            parts, size = [s], len(s)
            soft_line = "QUOTED-PRINTABLE" in s[:200].upper().split(":", 1)[0]
        soft = soft_line and parts[-1].endswith("=")
    if parts is not None:
        yield "".join(parts)


def split(line):
    """-> (NAME, {PARAM: value}, value); None when it is not a content line"""
    end, quoted = -1, False
    for i, c in enumerate(line[:4000]):
        if c == '"':
            quoted = not quoted
        elif c == ":" and not quoted:
            end = i
            break
    if end < 1:
        return None
    head, value = line[:end], line[end + 1:]
    bits = re.findall(r'(?:"[^"]*"|[^";])+', head)
    params = {}
    for b in bits[1:]:
        k, _, v = b.partition("=")
        params[k.strip().upper()] = v.replace('"', "").strip()
    if params.get("ENCODING", "").upper() == "QUOTED-PRINTABLE":
        raw = quopri.decodestring(value.encode("utf-8", "replace"))
        try:
            value = raw.decode(params.get("CHARSET") or "utf-8", "replace")
        except LookupError:
            value = raw.decode("utf-8", "replace")
    return bits[0].strip().upper(), params, value


def plain(v, most=300):
    """One line of readable text: escapes undone, no control characters and none that turn the writing direction."""
    v = re.sub(r"\\(.)", lambda m: "\n" if m[1] in "nN" else m[1], v[:most * 4], flags=re.S)
    v = re.sub(r"[\x00-\x1f\x7f-\x9f\u2028\u2029]+", " ", v)
    v = re.sub(r"[\u200e\u200f\u202a-\u202e\u2066-\u2069\ufeff\ud800-\udfff]", "", v)
    v = re.sub(r" {2,}", " ", v).strip()
    return v if len(v) <= most else v[:most - 1].rstrip() + "…"


MEETING_HOSTS = ("meet.google.com", "zoom.us", ".zoom.us", ".zoom.com", "zoomgov.com", ".zoomgov.com",
                 "teams.microsoft.com", "teams.live.com", "teams.cloud.microsoft", "meet.jit.si", "8x8.vc")


def meeting(text):
    """The first link to a video call in the text, "" when there is none."""
    text = re.sub(r"\\([,;\\])", r"\1", text[:60000]).replace("\\n", "\n").replace("\\N", "\n")
    for m in re.finditer(r"https://[^\s<>\"'\\`^{}|\x00-\x20\x7f-\uffff]{4,1500}", text):
        link = html.unescape(m[0]).rstrip(".,;:!?)]")
        try:
            u = urllib.parse.urlsplit(link)
            host, port = (u.hostname or "").lower(), u.port
        except ValueError:
            continue
        if u.username is None and u.password is None and port in (None, 443) and len(u.path) > 1 \
                and any(host == h or h[0] == "." and host.endswith(h) for h in MEETING_HOSTS):
            return link
    return ""


# ---------------------------------------------------------------- time zones
class Rules:
    """A VTIMEZONE of the file: used when its name says nothing to the tz database."""
    def __init__(self, parts):
        self.parts, self.years = parts, {}

    def onsets(self, year):
        if year not in self.years:
            out = []
            for start, before, after, rule, last, dates in self.parts:
                days = [d for d in dates if d.year <= year]
                if start.year <= year:
                    days.append(start)
                    if rule:  # a rule that has ended still says what was set last
                        y = min(year, last.year)
                        for d in repeat(start, rule, dt.date(max(1, y - 1), 1, 1), dt.date(y, 12, 31), Budget(3000), lambda d: d > last):
                            days.append(dt.datetime.combine(d, start.time()))
                out += [(d, after) for d in days]
            self.years[year] = sorted(out, key=lambda x: x[0]) if len(self.years) < 400 else []
        return self.years[year]

    def aware(self, wall):
        found = self.onsets(wall.year)
        i = bisect.bisect_right(found, wall, key=lambda x: x[0])
        offset = found[i - 1][1] if i else min(self.parts, key=lambda p: p[0])[1] if self.parts else dt.timedelta(0)
        return wall.replace(tzinfo=dt.timezone(offset))


class Zones:
    def __init__(self):
        self.own, self.known = {}, {}

    def get(self, name):
        """A ZoneInfo, Rules, or None for the time of this computer."""
        if name not in self.known:
            if len(self.known) > 2000:
                return None
            self.known[name] = self.find(name)
        return self.known[name]

    def find(self, name):
        own = self.own.get(name, {})
        bare = re.sub(r"^\(.*?\)\s*", "", name)
        for n in (name, WINDOWS.get(name), WINDOWS.get(bare), "/".join(name.split("/")[-2:]), "/".join(name.split("/")[-3:]), own.get("location")):
            try:
                if n and len(n) < 100:
                    return zoneinfo.ZoneInfo(n.lstrip("/"))
            except (zoneinfo.ZoneInfoNotFoundError, ValueError, OSError):
                pass
        if own.get("parts"):
            return Rules(own["parts"])
        if m := re.match(r"\(?(?:UTC|GMT)([+-])(\d{1,2}):?(\d\d)?(?!\d)", name.strip(), re.I):  # better than nothing: no summer time
            if int(m[2]) < 15:
                off = dt.timedelta(hours=int(m[2]), minutes=int(m[3] or 0))
                return dt.timezone(-off if m[1] == "-" else off)
        return None


def aware(wall, zone):
    if zone is None:
        return wall.astimezone()
    return zone.aware(wall) if isinstance(zone, Rules) else wall.replace(tzinfo=zone)


def between(start, zone, end, end_zone):
    """-> (time on the wall clock, the rest). In one zone an event ends at the time that was written, also when the clocks change in between."""
    if zone is end_zone:
        return end - start, dt.timedelta(0)
    return dt.timedelta(0), aware(end, end_zone).astimezone(UTC) - aware(start, zone).astimezone(UTC)


def offset(v):
    m = re.fullmatch(r"([+-])(\d\d):?(\d\d):?(\d\d)?", v.strip())
    if not m or int(m[2]) > 23 or int(m[3]) > 59:
        raise ValueError(v)
    d = dt.timedelta(hours=int(m[2]), minutes=int(m[3]), seconds=int(m[4] or 0))
    return -d if m[1] == "-" else d


# ---------------------------------------------------------------- values
def moment(value, params, zones):
    """-> (date or naive datetime, zone); zone None = the time of this computer"""
    value = value.strip()
    if m := re.fullmatch(r"(\d{4})(\d\d)(\d\d)", value):
        return dt.date(*map(int, m.groups())), None
    m = re.fullmatch(r"(\d{4})-?(\d\d)-?(\d\d)T(\d\d):?(\d\d):?(\d\d)?(?:\.\d+)?(Z?)", value)
    if not m:
        raise ValueError(value)
    y, mo, d, h, mi, s = (int(x or 0) for x in m.groups()[:6])
    if whole := h == 24 and mi == s == 0:  # 24:00 is the midnight that ends the day
        h = 0
    t = dt.datetime(y, mo, d, h, mi, min(s, 59)) + DAY * whole
    if params.get("VALUE", "").upper() == "DATE":
        return t.date(), None
    return t, UTC if m[7] else zones.get(params["TZID"]) if params.get("TZID") else None


def duration(v):
    """-> (whole days, the rest)"""
    m = re.fullmatch(r"([+-]?)P(?:(\d{1,6})W)?(?:(\d{1,6})D)?(?:T(?:(\d{1,7})H)?(?:(\d{1,7})M)?(?:(\d{1,9})S)?)?", v.strip().upper())
    if not m or m[1] == "-":
        raise ValueError(v)
    w, d, h, mi, s = (int(x or 0) for x in m.groups()[1:])
    return dt.timedelta(weeks=w, days=d), dt.timedelta(hours=h, minutes=mi, seconds=s)


def parse_rule(v):
    r = {k: x for k, _, x in (p.partition("=") for p in v.strip().upper().split(";")) if x}
    numbers = lambda k, most: sorted({int(x) for x in r.get(k, "").split(",") if re.fullmatch(r"[+-]?\d{1,3}", x) and 0 < abs(int(x)) <= most})
    out = {"freq": r.get("FREQ", ""), "step": 1, "count": None, "until": r.get("UNTIL", ""), "wkst": 0,
           "days": [], "monthdays": numbers("BYMONTHDAY", 31), "months": [m for m in numbers("BYMONTH", 12) if m > 0],
           "yeardays": numbers("BYYEARDAY", 366), "pos": numbers("BYSETPOS", 366)}
    if out["freq"] not in ("DAILY", "WEEKLY", "MONTHLY", "YEARLY") or r.get("BYWEEKNO"):
        return None
    if r.get("INTERVAL", "1").isdecimal():
        out["step"] = max(1, min(100000, int(r.get("INTERVAL", "1")[:9])))
    if r.get("COUNT", "").isdecimal():
        out["count"] = int(r["COUNT"][:9])
    if r.get("WKST") in WEEKDAYS:
        out["wkst"] = WEEKDAYS.index(r["WKST"])
    for x in r.get("BYDAY", "").split(",")[:400]:
        if m := re.fullmatch(r"([+-]?\d{1,2})?(MO|TU|WE|TH|FR|SA|SU)", x):
            out["days"].append((int(m[1] or 0), WEEKDAYS.index(m[2])))
    return out


def month_length(y, m):
    return (dt.date(y + m // 12, m % 12 + 1, 1) - DAY).day if y < 9999 or m < 12 else 31


def on_weekdays(first, last, days):
    """The days from `first` to `last` that BYDAY names; 2TU, -1SU count inside that stretch."""
    out = set()
    for n, wd in days:
        a = first + DAY * ((wd - first.weekday()) % 7)
        z = last - DAY * ((last.weekday() - wd) % 7)
        if n == 0:
            while a <= last:
                out.add(a)
                if last - a < DAY * 7:
                    break
                a += DAY * 7
        else:
            d = (a - first).days + 7 * (n - 1) if n > 0 else (z - first).days + 7 * (n + 1)
            if 0 <= d <= (last - first).days:
                out.add(first + DAY * d)
    return out


def period(r, start, i):
    """The days that period number `i` of the rule gives; None = the calendar ends there."""
    freq, step = r["freq"], r["step"]
    if freq == "DAILY":
        d = start + DAY * (i * step)
        n = month_length(d.year, d.month)
        ok = (not r["months"] or d.month in r["months"]) and (not r["monthdays"] or d.day in r["monthdays"] or d.day - n - 1 in r["monthdays"]) \
            and (not r["days"] or any(wd == d.weekday() for _, wd in r["days"]))
        return {d} if ok else set()
    if freq == "WEEKLY":
        first = start - DAY * ((start.weekday() - r["wkst"]) % 7) + DAY * (7 * i * step)
        out = {first + DAY * ((wd - r["wkst"]) % 7) for wd in ({wd for _, wd in r["days"]} or {start.weekday()})}
        return {d for d in out if not r["months"] or d.month in r["months"]}

    def month(y, m):
        n = month_length(y, m)
        a, z = dt.date(y, m, 1), dt.date(y, m, n)
        if r["monthdays"]:
            got = {dt.date(y, m, d if d > 0 else n + 1 + d) for d in r["monthdays"] if -n <= d <= n}
            return got & on_weekdays(a, z, r["days"]) if r["days"] else got
        if r["days"]:
            return on_weekdays(a, z, r["days"])
        return {dt.date(y, m, start.day)} if start.day <= n else set()

    if freq == "MONTHLY":
        k = start.month - 1 + i * step
        y, m = start.year + k // 12, k % 12 + 1
        if y > 9998:
            return None
        return month(y, m) if not r["months"] or m in r["months"] else set()
    y = start.year + i * step
    if y > 9998:
        return None
    a, z = dt.date(y, 1, 1), dt.date(y, 12, 31)
    if r["yeardays"]:
        n = (z - a).days + 1
        got = {a + DAY * (d - 1 if d > 0 else n + d) for d in r["yeardays"] if -n <= d <= n}
        return {d for d in got if (not r["months"] or d.month in r["months"]) and (not r["days"] or any(wd == d.weekday() for _, wd in r["days"]))}
    if r["months"]:
        return set().union(*(month(y, m) for m in r["months"]))
    if r["monthdays"]:
        return set().union(*(month(y, m) for m in range(1, 13)))
    if r["days"]:
        return on_weekdays(a, z, r["days"])
    return {dt.date(y, start.month, start.day)} if start.day <= month_length(y, start.month) else set()


def repeat(start, r, low, high, budget, over=None):
    """The days of a rule from `low` to `high`, `start` included. over(day) = past UNTIL."""
    first = start.date() if isinstance(start, dt.datetime) else start
    i = 0
    if r["count"] is None and low > first:  # nothing to count: begin just before the window
        gone = (low - first).days
        i = max(0, {"DAILY": gone, "WEEKLY": gone // 7, "MONTHLY": gone // 31, "YEARLY": gone // 366}[r["freq"]] // r["step"] - 1)
    left = r["count"]
    seen_first = i > 0
    while True:
        try:
            days = period(r, first, i)
        except (OverflowError, ValueError):
            return
        i += 1
        if days is None or not budget.take(1 + len(days)):
            return
        days = sorted(days)
        if r["pos"]:
            days = sorted({days[p - 1 if p > 0 else p] for p in r["pos"] if -len(days) <= p <= len(days)})
        if not seen_first:  # the start counts even when the rule does not name it
            days = [first] + [d for d in days if d > first]
            seen_first = True
        for d in days:
            if d < first:
                continue
            if left is not None:
                if left <= 0:
                    return
                left -= 1
            if d > high or over and over(d):
                return
            if d >= low:
                yield d
        if not days:  # a rule may pick nothing for a while; where the period lies says when to stop
            far = {"DAILY": 1, "WEEKLY": 7, "MONTHLY": 28, "YEARLY": 365}[r["freq"]] * (i - 1) * r["step"]
            if far > (high - first).days + 366:
                return


# ---------------------------------------------------------------- events
TEXT_LINKS = ("X-GOOGLE-CONFERENCE", "X-MICROSOFT-SKYPETEAMSMEETINGURL", "X-MICROSOFT-ONLINEMEETINGEXTERNALLINK", "CONFERENCE", "URL", "LOCATION", "DESCRIPTION", "X-ALT-DESC")


def read(text):
    """-> (name of the calendar, zones, list of raw events); raises NotCalendar"""
    if not re.match(r"[\s\ufeff]*BEGIN:VCALENDAR", text[:4000], re.I):
        raise NotCalendar
    name, zones, raw, stack, e = "", Zones(), [], [], None
    zone, part, method = None, None, ""
    for line in unfold(text):
        got = split(line)
        if not got:
            continue
        n, p, v = got
        if n == "BEGIN":
            what = v.strip().upper()
            stack.append(what)
            if len(stack) > 50:
                raise NotCalendar
            if what == "VEVENT" and len(raw) < MAX_ENTRIES:
                e = {"rdate": [], "exdate": [], "links": {}}
            elif what == "VTIMEZONE":
                zone = {"parts": []}
            elif what in ("STANDARD", "DAYLIGHT") and zone is not None:
                part = {"rdate": []}
        elif n == "END":
            what = v.strip().upper()
            if what == "VEVENT" and e is not None:
                if "DTSTART" in e:
                    raw.append(e)
                e = None
            elif what in ("STANDARD", "DAYLIGHT") and part is not None:
                try:
                    start = moment(part["DTSTART"], {}, zones)[0]
                    dates = [moment(x, {}, zones)[0] for x in part["rdate"][:400]]
                    rule = parse_rule(part["RRULE"]) if "RRULE" in part else None
                    last = moment(rule["until"], {}, zones)[0] if rule and rule["until"] else dt.date.max
                    zone["parts"].append((start, offset(part["TZOFFSETFROM"]), offset(part["TZOFFSETTO"]), rule, last.date() if isinstance(last, dt.datetime) else last,
                                          [d for d in dates if isinstance(d, dt.datetime)]))
                except (KeyError, ValueError, OverflowError):
                    pass
                part = None
            elif what == "VTIMEZONE" and zone is not None:
                if zone.get("id") and len(zones.own) < 500:
                    zone["parts"] = [x for x in zone["parts"][:200] if isinstance(x[0], dt.datetime)]
                    zones.own[zone["id"]] = zone
                zone = None
            if stack:
                stack.pop()
        elif e is not None and stack and stack[-1] == "VEVENT":
            if n in ("RDATE", "EXDATE"):
                if len(e[n.lower()]) < MAX_DATES:
                    e[n.lower()] += [(x, p) for x in v.split(",")[:MAX_DATES]]
            elif n in ("DTSTART", "DTEND", "DURATION", "RECURRENCE-ID"):
                e[n] = (v, p)
            elif n in ("SUMMARY", "UID", "RRULE", "STATUS", "SEQUENCE", "X-MICROSOFT-CDO-ALLDAYEVENT"):
                e[n] = v[:4000]
            if n in TEXT_LINKS and "https://" in v:
                e["links"].setdefault(n, v)
            if n == "LOCATION":
                e[n] = v[:4000]
        elif part is not None and n in ("DTSTART", "TZOFFSETFROM", "TZOFFSETTO", "RRULE"):
            part[n] = v[:1000]
        elif part is not None and n == "RDATE":
            part["rdate"] += v.split(",")[:400]
        elif zone is not None and n == "TZID":
            zone["id"] = v.strip()
        elif zone is not None and n == "X-LIC-LOCATION":
            zone["location"] = v.strip()
        elif stack == ["VCALENDAR"]:
            if n in ("X-WR-CALNAME", "NAME"):
                name = name or plain(v, 80)
            elif n == "METHOD":
                method = v.strip().upper()
    if method == "CANCEL":
        raw = []
    return name, zones, raw


def whole_day(start, zone):
    """The day of an event that is marked as a whole day but has a time. In UTC its midnight can be on the evening before."""
    return (start + DAY / 2).date() if zone is UTC else start.date()


def build(e, zones):
    """The raw event with its times worked out; raises ValueError when they make no sense."""
    start, zone = moment(*e["DTSTART"], zones)
    allday = not isinstance(start, dt.datetime)
    whole, rest = dt.timedelta(0), dt.timedelta(0)
    try:
        end, end_zone = moment(*e["DTEND"], zones) if "DTEND" in e else (None, None)
        if "DURATION" in e and end is None:
            whole, rest = duration(e["DURATION"][0])
    except (ValueError, OverflowError):  # an end that makes no sense: the event still begins
        end = None
    if end is not None:
        if allday:
            whole = (end.date() if isinstance(end, dt.datetime) else end) - start
        elif isinstance(end, dt.datetime):
            whole, rest = between(start, zone, end, end_zone)
    if not allday and e.get("X-MICROSOFT-CDO-ALLDAYEVENT", "").strip().upper() == "TRUE":
        allday, whole, rest, start = True, dt.timedelta(days=round((whole + rest) / DAY)), dt.timedelta(0), whole_day(start, zone)
    if allday:
        whole, rest = max(DAY, whole + DAY * rest.days), dt.timedelta(0)
    link = ""
    for k in TEXT_LINKS:
        link = link or (meeting(e["links"][k]) if k in e["links"] else "")
    place = plain(e.get("LOCATION", ""))
    return {"uid": plain(e.get("UID", ""), 500), "start": start, "zone": zone, "allday": allday, "whole": max(whole, dt.timedelta(0)), "rest": max(rest, dt.timedelta(0)),
            "title": plain(e.get("SUMMARY", "")), "place": "" if re.match(r"https?://\S+$", place) and meeting(e["LOCATION"]) else place, "link": link,
            "cancelled": e.get("STATUS", "").strip().upper() == "CANCELLED",
            "sequence": int(e["SEQUENCE"]) if re.fullmatch(r"\s*\d{1,9}\s*", e.get("SEQUENCE", "")) else 0}


def key(value, zone, allday):
    """What an occurrence is found by: the day, or the moment."""
    if allday or not isinstance(value, dt.datetime):
        return (value.date() if isinstance(value, dt.datetime) else value).toordinal()
    return aware(value, zone).timestamp()


def names(value, zone, x):
    """The key of the occurrence of `x` that a RECURRENCE-ID or EXDATE means. Some programs write the day alone, or leave the zone out."""
    if x["allday"] or isinstance(value, dt.datetime):
        return key(value, zone or x["zone"], x["allday"])
    return "day", value.toordinal()


def day_in(value, zone, own):
    """The day of that moment on the calendar of the zone `own`."""
    if not isinstance(value, dt.datetime):
        return value
    if zone is None or zone is own:
        return value.date()
    t = aware(value, zone)
    if isinstance(own, Rules):
        t = t.astimezone(UTC)
        return (t + own.aware(t.replace(tzinfo=None)).utcoffset()).date()
    return t.astimezone(own).date()


def occurrences(e, x, zones, low, high, budget):
    """(start, zone, whole, rest) of every time the event takes place near the window; EXDATE is left out."""
    start, zone, allday = x["start"], x["zone"], x["allday"]
    day = start if allday else start.date()
    gone = set()
    for v, p in e["exdate"][:MAX_DATES]:
        try:
            d, z = moment(v, p, zones)
            gone.add(names(d, z, x))
        except (ValueError, OverflowError):
            pass
    reach = (low - x["whole"] - x["rest"] - DAY * 2) if (low - dt.date.min) > x["whole"] + x["rest"] + DAY * 3 else dt.date.min
    at = lambda d: d if allday else dt.datetime.combine(d, start.time())
    rule = parse_rule(e["RRULE"]) if "RRULE" in e else None
    found = {}
    if rule:
        over = None
        if rule["until"]:
            try:
                last, last_zone = moment(rule["until"], {}, zones)
                if allday or not isinstance(last, dt.datetime):
                    last_day = last.date() if isinstance(last, dt.datetime) else last
                    over = lambda d: d > last_day
                else:
                    stop = aware(last, last_zone or zone)
                    over = lambda d: aware(at(d), zone) > stop
            except (ValueError, OverflowError):
                pass
        for d in repeat(start, rule, reach, high + DAY * 2, budget, over):
            found[key(at(d), zone, allday)] = (at(d), zone, x["whole"], x["rest"])
    elif reach <= day <= high + DAY * 2:
        found[key(start, zone, allday)] = (start, zone, x["whole"], x["rest"])
    for v, p in e["rdate"][:MAX_DATES]:
        try:
            v, _, tail = v.partition("/")
            d, z = moment(v, p, zones)
            if allday:
                d = d.date() if isinstance(d, dt.datetime) else d
            elif not isinstance(d, dt.datetime):
                d, z = at(d), zone
            whole, rest = x["whole"], x["rest"]
            if tail and not allday:
                whole, rest = duration(tail) if tail.strip().upper().startswith("P") else between(d, z, *moment(tail, p, zones))
            if reach <= (d if allday else d.date()) <= high + DAY * 2:
                found.setdefault(key(d, z, allday), (d, z, whole, max(rest, dt.timedelta(0))))
        except (ValueError, OverflowError):
            pass
    for k, o in found.items():
        if k in gone or ("day", (o[0] if allday else o[0].date()).toordinal()) in gone:
            continue
        yield k, o


def expand(text, low, high, budget=None):
    """-> { name, events, more }: what takes place from the day `low` to the day before `high`, in the time of this computer.
    An event: { uid, title, place, link, allday, start, end }; whole days as "2026-01-31" (end = the day after), else milliseconds."""
    budget = budget or Budget()
    name, zones, raw = read(text)
    masters, changed = [], {}
    for e in raw:
        try:
            x = build(e, zones)
            if "RECURRENCE-ID" in e:
                changed.setdefault(x["uid"], []).append((moment(*e["RECURRENCE-ID"], zones), x, e))
            else:
                masters.append((x, e))
        except (ValueError, OverflowError, KeyError):
            pass
    begin, finish = aware(dt.datetime.combine(low, dt.time()), None), aware(dt.datetime.combine(high, dt.time()), None)
    out = {}

    def put(x, start, zone, whole, rest):
        if x["cancelled"]:
            return
        if x["allday"]:
            end = start + whole
            if end <= low or start >= high:
                return
            a, z = max(start, dt.date(1000, 1, 1)).isoformat(), end.isoformat()
        else:
            s = aware(start, zone)
            t = (aware(start + whole, zone) if whole else s).astimezone(UTC) + rest
            if s >= finish or t < begin or t == begin and s < begin:
                return
            a, z = round(s.timestamp() * 1000), round(t.timestamp() * 1000)
        out.setdefault((x["uid"], a, x["title"]), {"uid": x["uid"], "title": x["title"], "place": x["place"], "link": x["link"], "allday": x["allday"], "start": a, "end": z})

    for x, e in masters:
        if len(out) >= MAX_FOUND:
            break
        try:
            replaced, onward = {}, []
            for (value, zone), y, z in changed.get(x["uid"], []) if x["uid"] else []:
                k = names(value, zone, x)
                if k not in replaced or y["sequence"] >= replaced[k]["sequence"]:
                    replaced[k] = y
                if z["RECURRENCE-ID"][1].get("RANGE", "").upper() == "THISANDFUTURE":
                    onward.append((day_in(value, zone, x["zone"]), y))
            onward.sort(key=lambda c: (c[0], c[1]["sequence"]))
            if x["cancelled"]:
                changed.pop(x["uid"], None)
                continue
            for k, o in occurrences(e, x, zones, low, high, budget):
                day = o[0].date() if isinstance(o[0], dt.datetime) else o[0]
                if k in replaced or ("day", day.toordinal()) in replaced:
                    continue
                since, y = next((c for c in reversed(onward) if c[0] <= day), (None, None))
                if y:  # "this and all following" were changed
                    day += (y["start"].date() if isinstance(y["start"], dt.datetime) else y["start"]) - since
                    put(y, day if y["allday"] else dt.datetime.combine(day, y["start"].time()), y["zone"], y["whole"], y["rest"])
                else:
                    put(x, *o)
        except (ValueError, OverflowError):
            pass
    for uid, list_ in changed.items():
        latest = {}
        for (value, zone), y, _ in list_:
            try:
                k = key(value, zone, y["allday"])
                if k not in latest or y["sequence"] >= latest[k]["sequence"]:
                    latest[k] = y
            except (ValueError, OverflowError):
                pass
        for y in latest.values():
            try:
                put(y, y["start"], y["zone"], y["whole"], y["rest"])
            except (ValueError, OverflowError):
                pass
    today = dt.datetime.now().timestamp() * 1000
    when = lambda v: v["start"] if not v["allday"] else dt.datetime.combine(dt.date.fromisoformat(v["start"]), dt.time()).timestamp() * 1000
    events = sorted(out.values(), key=when)
    more = len(events) > MAX_OUT
    if more:  # the nearest ones are the ones that get looked at
        events = sorted(sorted(events, key=lambda v: abs(when(v) - today))[:MAX_OUT], key=when)
    return {"name": name, "events": events, "more": more or budget.left < 0}
