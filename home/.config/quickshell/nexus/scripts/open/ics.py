"""Reads calendar (.ics) and contact (.vcf) files: enough to show them. No program behind it."""
import datetime as dt, json, os, quopri, re, zoneinfo

ZONES = json.load(open(os.path.join(os.path.dirname(os.path.realpath(__file__)), "zones.json")))  # Outlook's names -> tz database (Unicode CLDR)
UTC, DAY = dt.timezone.utc, dt.timedelta(days=1)


def local(t):
    """The time on the clock here. With the zone itself, not with its offset of that day: a weekly event keeps its hour when the clocks change."""
    try:
        if name := os.environ.get("TZ", "").lstrip(":"):
            return t.replace(tzinfo=zoneinfo.ZoneInfo(name))
        with open("/etc/localtime", "rb") as f:
            return t.replace(tzinfo=zoneinfo.ZoneInfo.from_file(f))
    except (zoneinfo.ZoneInfoNotFoundError, ValueError, OSError):
        return t.astimezone()


def decode(raw):
    if raw[:2] in (b"\xff\xfe", b"\xfe\xff"):
        return raw.decode("utf-16", "replace")
    try:
        return raw.decode("utf-8-sig")
    except UnicodeDecodeError:
        return raw.decode("cp1252", "replace")


def lines(text):
    """(name, params, value) of each content line, long lines joined (RFC 5545 3.1), old quoted-printable values decoded."""
    text = re.sub(r"\r\n?", "\n", text)
    text = re.sub(r"\n[ \t]", "", text)
    joined, wait = [], False
    for l in text.split("\n"):
        if wait:
            joined[-1] = joined[-1][:-1] + l
        else:
            joined.append(l)
        wait = "QUOTED-PRINTABLE" in joined[-1].upper().split(":", 1)[0] and joined[-1].endswith("=")
    for l in joined:
        m = re.match(r'([A-Za-z0-9.\-]+)((?:;(?:"[^"]*"|[^":;])*)*):(.*)', l, re.S)
        if not m:
            continue
        params = {}
        for p in re.findall(r';((?:"[^"]*"|[^":;])*)', m[2]):
            k, eq, v = p.partition("=")
            k = k.upper()
            params[k if eq else "TYPE"] = ",".join(filter(None, [params.get(k if eq else "TYPE", ""), (v if eq else p).strip('"')]))
        v = m[3]
        if params.get("ENCODING", "").upper() == "QUOTED-PRINTABLE" or "QUOTED-PRINTABLE" in params.get("TYPE", "").upper():
            v = quopri.decodestring(v.encode("latin-1", "replace")).decode(params.get("CHARSET") or "utf-8", "replace") if ok_charset(params.get("CHARSET")) else v
        yield m[1].upper().split(".")[-1], params, v


def ok_charset(c):
    try:
        "".encode(c or "utf-8"); return True
    except LookupError:
        return False


def plain(v):
    return re.sub(r"\\(.)", lambda m: "\n" if m[1] in "nN" else m[1], v).strip()


def when(value, params):
    """-> (aware datetime or date, name of an unknown time zone or "")"""
    value = value.strip()
    if m := re.fullmatch(r"(\d{4})(\d\d)(\d\d)", value):
        return dt.date(*map(int, m.groups())), ""
    m = re.fullmatch(r"(\d{4})(\d\d)(\d\d)T(\d\d)(\d\d)(\d\d)?(Z?)", value)
    if not m:
        raise ValueError(value)
    t = dt.datetime(*(int(x or 0) for x in m.groups()[:6]))
    if m[7]:
        return t.replace(tzinfo=UTC), ""
    name = params.get("TZID", "")
    if not name:
        return local(t), ""  # "floating": the time on the clock wherever you are
    for n in (name, ZONES.get(name, ""), "/".join(name.split("/")[-2:]), ZONES.get(re.sub(r"^\(.*?\)\s*", "", name), "")):
        try:
            if n:
                return t.replace(tzinfo=zoneinfo.ZoneInfo(n)), ""
        except (zoneinfo.ZoneInfoNotFoundError, ValueError, OSError):
            pass
    return local(t), name


def duration(v):
    m = re.fullmatch(r"([+-]?)P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?", v.strip())
    if not m:
        return None
    w, d, h, mi, s = (int(x or 0) for x in m.groups()[1:])
    return dt.timedelta(weeks=w, days=d, hours=h, minutes=mi, seconds=s) * (-1 if m[1] == "-" else 1)


def events(text):
    out, stack, e = [], [], None
    method = ""
    for n, p, v in lines(text):
        if n == "BEGIN":
            stack.append(v.strip().upper())
            if stack[-1] == "VEVENT":
                e = {"title": "", "place": "", "who": "", "text": "", "url": "", "start": None, "end": None, "rule": "", "zone": "", "cancelled": False, "except": set(), "uid": "", "instead": None}
        elif n == "END":
            if v.strip().upper() == "VEVENT" and e:
                if e["start"]:
                    out.append(finish(e))
                e = None
            if stack:
                stack.pop()
        elif n == "METHOD":
            method = v.strip().upper()
        elif e is not None and stack and stack[-1] == "VEVENT":
            try:
                if n == "SUMMARY": e["title"] = plain(v)
                elif n == "LOCATION": e["place"] = plain(v)
                elif n == "DESCRIPTION": e["text"] = plain(v)
                elif n == "URL": e["url"] = v.strip()
                elif n == "ORGANIZER": e["who"] = p.get("CN") or re.sub(r"(?i)^mailto:", "", v.strip())
                elif n == "STATUS": e["cancelled"] = v.strip().upper() == "CANCELLED"
                elif n == "DTSTART": e["start"], e["zone"] = when(v, p)
                elif n == "DTEND": e["end"], _ = when(v, p)
                elif n == "DURATION": e["length"] = duration(v)
                elif n == "UID": e["uid"] = v.strip()
                elif n == "RECURRENCE-ID": e["instead"], _ = when(v, p)
                elif n == "RRULE": e["rule"] = v.strip().upper()
                elif n == "EXDATE": e["except"] |= {when(x, p)[0] for x in v.split(",")}
            except (ValueError, OverflowError):
                pass
    for x in out:  # one date of a series that was moved or cancelled: the series does not have it any more
        if x["instead"]:
            for s in out:
                if s["uid"] == x["uid"] and s["rule"]:
                    s["except"].add(x["instead"])
        x["cancelled"] = x["cancelled"] or method == "CANCEL"
    return out


def finish(e):
    s = e["start"]
    e["allday"] = not isinstance(s, dt.datetime)
    if e["end"] is None or type(e["end"]) is not type(s):
        try:
            e["end"] = s + (e.get("length") or (DAY if e["allday"] else dt.timedelta(0)))
        except OverflowError:
            e["end"] = s
    if e["end"] < s:
        e["end"] = s
    return e


def upcoming(e, now, running=False):
    """The start of the first occurrence still to come, with `running` also of one that has begun and is not over;
    None when it is all past, "?" when the rule is too special to say."""
    today = now.astimezone().date()
    length = e["end"] - e["start"]
    if e["allday"]:  # the end is the day after the last one
        over = lambda s: s < today and not (running and s + length > today)
    else:
        over = lambda s: s < now and not (running and s + length > now)
    if not e["rule"]:
        return None if over(e["start"]) else e["start"]
    r = dict(x.split("=", 1) for x in e["rule"].split(";") if "=" in x)
    freq, step = r.get("FREQ", ""), max(1, int(i) if (i := r.get("INTERVAL", "1")).isdecimal() and len(i) < 5 else 1)
    days = [d for d in r.get("BYDAY", "").split(",") if d]
    names = ["MO", "TU", "WE", "TH", "FR", "SA", "SU"]
    simple = set(r) <= {"FREQ", "INTERVAL", "COUNT", "UNTIL", "WKST", "BYDAY", "BYMONTHDAY", "BYMONTH"} and all(d in names for d in days)
    start = e["start"]
    if freq in ("MONTHLY", "YEARLY"):
        simple = simple and not days and r.get("BYMONTHDAY", str(start.day)) == str(start.day) and r.get("BYMONTH", str(start.month)) == str(start.month) and not (freq == "MONTHLY" and "BYMONTH" in r)
    elif freq not in ("DAILY", "WEEKLY") or "BYMONTHDAY" in r or "BYMONTH" in r or (freq == "DAILY" and days):
        simple = False
    if not simple:
        return "?" if over(start) else start
    until = None
    if "UNTIL" in r:
        try:
            until, _ = when(r["UNTIL"], {})
        except ValueError:
            pass
    left = int(r["COUNT"]) if r.get("COUNT", "").isdecimal() else None
    wd = sorted(names.index(d) for d in days) or [start.weekday()]
    monday = start - DAY * start.weekday()
    i = 0
    while i < 40000:
        if freq == "DAILY":
            c = [start + DAY * step * i]
        elif freq == "WEEKLY":
            c = [monday + DAY * (7 * step * i + d) for d in wd]
        else:
            m = start.month - 1 + (step * i if freq == "MONTHLY" else 0)
            y = start.year + (step * i if freq == "YEARLY" else 0) + m // 12
            try:
                c = [start.replace(year=y, month=m % 12 + 1)]
            except ValueError:
                c = []
                if y > 9998:
                    return None
        i += 1
        for s in c:
            if s < start:
                continue
            if left is not None:
                if left <= 0:
                    return None
                left -= 1
            if until is not None:
                a, b = (s.date() if isinstance(s, dt.datetime) else s, until.date() if isinstance(until, dt.datetime) else until) if e["allday"] or not isinstance(until, dt.datetime) else (s, until)
                if a > b:
                    return None
            if not over(s) and s not in e["except"]:
                return s
    return "?"


def contacts(text):
    out, c = [], None
    for n, p, v in lines(text):
        if n == "BEGIN" and v.strip().upper() == "VCARD":
            c = {"name": "", "org": "", "phones": [], "mails": [], "place": ""}
        elif n == "END" and v.strip().upper() == "VCARD" and c is not None:
            c["name"] = c["name"] or c.pop("n", "") or c["org"] or (c["mails"] or c["phones"] or [""])[0]
            out.append(c)
            c = None
        elif c is None:
            continue
        elif n == "FN": c["name"] = plain(v)
        elif n == "N":
            f = [plain(x) for x in re.split(r"(?<!\\);", v)] + ["", ""]
            c["n"] = " ".join(x for x in (f[1], f[0]) if x)
        elif n == "ORG": c["org"] = ", ".join(x for x in (plain(x) for x in re.split(r"(?<!\\);", v)) if x)
        elif n == "TEL": c["phones"].append(re.sub(r"(?i)^tel:", "", plain(v)))
        elif n == "EMAIL": c["mails"].append(plain(v))
        elif n == "ADR": c["place"] = c["place"] or ", ".join(x for x in (plain(x) for x in re.split(r"(?<!\\);", v)) if x)
    return out
