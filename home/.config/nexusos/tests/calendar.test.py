#!/usr/bin/env python3
"""python3 calendar.test.py [quickshell folder]: reading calendars (repeating events, time zones, broken files) and fetching them."""
import datetime as dt, gzip, http.server, json, os, pathlib, ssl, subprocess, sys, tempfile, threading, time, unittest

os.environ["TZ"] = "Europe/Berlin"
time.tzset()
Q = pathlib.Path(sys.argv.pop(1) if len(sys.argv) > 1 and os.path.isdir(sys.argv[1]) else pathlib.Path(__file__).resolve().parents[2] / "quickshell")
TOOL = Q / "nexus/scripts/calendar/calendars.py"
sys.dont_write_bytecode = True
sys.path.insert(0, str(TOOL.parent))
import calendars, ical

D = dt.date


def cal(*events, extra=""):
    body = "".join("BEGIN:VEVENT\r\n" + e.strip().replace("\n", "\r\n") + "\r\nEND:VEVENT\r\n" for e in events)
    return f"BEGIN:VCALENDAR\r\nVERSION:2.0\r\n{extra}{body}END:VCALENDAR\r\n"


def run(text, low=D(2026, 1, 1), high=D(2027, 1, 1)):
    return ical.expand(text, low, high)["events"]


def local(e, k="start"):
    return e[k] if e["allday"] else dt.datetime.fromtimestamp(e[k] / 1000).strftime("%Y-%m-%d %H:%M")


def starts(event, low=D(2026, 1, 1), high=D(2027, 1, 1), extra=""):
    return [local(e) for e in run(cal(event, extra=extra), low, high)]


def days(rule, start="20260101", **k):
    return starts(f"UID:a\nDTSTART;VALUE=DATE:{start}\nRRULE:{rule}", **k)


class Text(unittest.TestCase):
    def test_changed_by_day_or_without_zone(self):
        row = "UID:a\nDTSTART;TZID=America/New_York:20260105T100000\nDURATION:PT1H\nRRULE:FREQ=WEEKLY;COUNT=3\nSUMMARY:Row"
        for at in ("RECURRENCE-ID;VALUE=DATE:20260112", "RECURRENCE-ID:20260112T100000"):
            got = run(cal(row, f"UID:a\n{at}\nDTSTART;TZID=America/New_York:20260113T120000\nDURATION:PT1H\nSUMMARY:One"))
            self.assertEqual([local(e) for e in got], ["2026-01-05 16:00", "2026-01-13 18:00", "2026-01-19 16:00"])
        self.assertEqual(starts(row + "\nEXDATE:20260112T100000"), ["2026-01-05 16:00", "2026-01-19 16:00"])

    def test_this_and_following_changed(self):
        row = "UID:a\nDTSTART;TZID=Europe/Berlin:20260105T100000\nDURATION:PT1H\nRRULE:FREQ=WEEKLY;COUNT=4\nSUMMARY:Row"
        later = "UID:a\nRECURRENCE-ID;RANGE=THISANDFUTURE:20260112T090000Z\nDTSTART;TZID=Europe/Berlin:20260113T150000\nDURATION:PT2H\nSUMMARY:Later"
        got = run(cal(row, later))
        self.assertEqual([local(e) for e in got], ["2026-01-05 10:00", "2026-01-13 15:00", "2026-01-20 15:00", "2026-01-27 15:00"])
        self.assertEqual([e["title"] for e in got], ["Row", "Later", "Later", "Later"])

    def test_long_lines_and_escapes(self):
        e = run(cal("UID:a\nDTSTART:20260105T080000Z\nSUMMARY:One\\, two\\; thr\n ee\\nfour \\\\ five\nLOCATION:Room\n\t 2"))[0]
        self.assertEqual((e["title"], e["place"]), ("One, two; three four \\ five", "Room 2"))

    def test_encodings(self):
        t = cal("UID:a\nDTSTART:20260105T080000Z\nSUMMARY:Café ü")
        for raw in (t.encode(), b"\xef\xbb\xbf" + t.encode(), t.encode("utf-16"), t.encode("cp1252")):
            self.assertEqual(run(ical.decode(raw))[0]["title"], "Café ü")
        q = cal("UID:a\nDTSTART:20260105T080000Z\nSUMMARY;ENCODING=QUOTED-PRINTABLE;CHARSET=UTF-8:Caf=C3=A9 =\nround the corner")
        self.assertEqual(run(q)[0]["title"], "Café round the corner")

    def test_one_broken_letter(self):
        raw = cal("UID:a\nDTSTART:20260105T080000Z\nSUMMARY:Müller", "UID:b\nDTSTART:20260106T080000Z\nSUMMARY:X~").encode().replace(b"~", b"\xc3")
        self.assertEqual(run(ical.decode(raw))[0]["title"], "Müller")

    def test_place_that_is_a_link(self):
        e = [run(cal(f"UID:a\nDTSTART:20260105T080000Z\nLOCATION:{x}"))[0] for x in ("https://acme.webex.com/meet/x", "https://meet.jit.si/Room")]
        self.assertEqual([(x["place"], x["link"]) for x in e], [("https://acme.webex.com/meet/x", ""), ("", "https://meet.jit.si/Room")])

    def test_ends(self):  # 24:00 is midnight; an end that makes no sense does not cost the event
        e = run(cal("UID:a\nDTSTART:20260105T220000\nDTEND:20260105T240000", "UID:b\nDTSTART:20260106T220000\nDURATION:-PT1H"))
        self.assertEqual([(local(x), local(x, "end")) for x in e], [("2026-01-05 22:00", "2026-01-06 00:00"), ("2026-01-06 22:00", "2026-01-06 22:00")])

    def test_whole_day_in_utc(self):  # midnight in Berlin
        e = run(cal("UID:a\nDTSTART:20260104T230000Z\nDTEND:20260105T230000Z\nX-MICROSOFT-CDO-ALLDAYEVENT:TRUE"))[0]
        self.assertEqual((e["allday"], e["start"], e["end"]), (True, "2026-01-05", "2026-01-06"))

    def test_control_characters_go(self):
        self.assertEqual(run(cal("UID:a\nDTSTART:20260105T080000Z\nSUMMARY:a\x07b\u202ec"))[0]["title"], "a bc")
        self.assertEqual(len(run(cal("UID:a\nDTSTART:20260105T080000Z\nSUMMARY:" + "x" * 5000))[0]["title"]), 300)

    def test_colon_inside_quotes(self):
        self.assertEqual(ical.split('ATTENDEE;CN="A: B; C";ROLE=X:mailto:a@example.org'), ("ATTENDEE", {"CN": "A: B; C", "ROLE": "X"}, "mailto:a@example.org"))

    def test_video_calls(self):
        ok = {"Join https://meet.google.com/abc-defg-hij now": "https://meet.google.com/abc-defg-hij",
              "<a href=\"https://example.zoom.us/j/123?pwd=a&amp;b=1\">x</a>": "https://example.zoom.us/j/123?pwd=a&b=1",
              "https://teams.microsoft.com/l/meetup-join/19%3a.\\nNext": "https://teams.microsoft.com/l/meetup-join/19%3a",
              "(https://meet.jit.si/Room)": "https://meet.jit.si/Room"}
        for t, link in ok.items():
            self.assertEqual(ical.meeting(t), link)
        for t in ("http://meet.google.com/abc", "https://meet.google.com.example.org/abc", "https://user@zoom.us/j/1", "https://example.org/?https://zoom.us",
                  "https://meet.google.com/", "https://notzoom.us/j/1", "https://zoom.us:444/j/1", "javascript:https"):
            self.assertEqual(ical.meeting(t), "", t)

    def test_not_a_calendar(self):
        for t in ("", "<html></html>", "BEGIN:VCARD\nEND:VCARD", "\0" * 50):
            with self.assertRaises(ical.NotCalendar):
                run(t)
        self.assertEqual(run("\r\n" + cal()), [])


class Times(unittest.TestCase):
    def test_utc_floating_zone(self):
        for start, want in {"DTSTART:20260105T080000Z": "09:00", "DTSTART:20260105T080000": "08:00", "DTSTART;TZID=America/New_York:20260105T080000": "14:00",
                            "DTSTART;TZID=Eastern Standard Time:20260105T080000": "14:00", "DTSTART;TZID=/example.org/2026/Asia/Tokyo:20260105T200000": "12:00",
                            "DTSTART;TZID=\"(UTC-05:00) Eastern Time (US & Canada)\":20260105T080000": "14:00", "DTSTART;TZID=GMT+0300:20260105T080000": "06:00"}.items():
            got = starts(f"UID:a\n{start}")
            self.assertEqual(len(got), 1)
            self.assertEqual(got[0], f"2026-01-05 {want}", start)

    ZONE = ("BEGIN:VTIMEZONE\r\nTZID:Our office\r\nBEGIN:STANDARD\r\nDTSTART:16010101T030000\r\nTZOFFSETFROM:-0400\r\nTZOFFSETTO:-0500\r\nRRULE:FREQ=YEARLY;BYMONTH=11;BYDAY=1SU\r\nEND:STANDARD\r\n"
            "BEGIN:DAYLIGHT\r\nDTSTART:16010101T020000\r\nTZOFFSETFROM:-0500\r\nTZOFFSETTO:-0400\r\nRRULE:FREQ=YEARLY;BYMONTH=3;BYDAY=2SU\r\nEND:DAYLIGHT\r\nEND:VTIMEZONE\r\n")

    def test_zone_from_the_file(self):
        for day in ("20260105", "20260315", "20260701", "20261031", "20261102"):
            one = starts(f"UID:a\nDTSTART;TZID=Our office:{day}T120000", extra=self.ZONE)
            self.assertEqual(one, starts(f"UID:a\nDTSTART;TZID=America/New_York:{day}T120000"), day)

    def test_zone_that_stopped_changing(self):
        zone = ("BEGIN:VTIMEZONE\r\nTZID:Old\r\nBEGIN:DAYLIGHT\r\nDTSTART:20000326T020000\r\nTZOFFSETFROM:+0100\r\nTZOFFSETTO:+0200\r\nRRULE:FREQ=YEARLY;BYMONTH=3;BYDAY=-1SU;UNTIL=20100401T000000Z\r\nEND:DAYLIGHT\r\n"
                "BEGIN:STANDARD\r\nDTSTART:19991031T030000\r\nTZOFFSETFROM:+0200\r\nTZOFFSETTO:+0100\r\nRRULE:FREQ=YEARLY;BYMONTH=10;BYDAY=-1SU;UNTIL=20101101T000000Z\r\nEND:STANDARD\r\nEND:VTIMEZONE\r\n")
        self.assertEqual(starts("UID:a\nDTSTART;TZID=Old:20260701T120000", extra=zone), ["2026-07-01 13:00"])

    def test_summer_time(self):
        got = run(cal("UID:a\nDTSTART;TZID=Europe/Berlin:20260327T090000\nDTEND;TZID=Europe/Berlin:20260327T100000\nRRULE:FREQ=DAILY;COUNT=4"))
        self.assertEqual([local(e)[11:] for e in got], ["09:00"] * 4)
        self.assertEqual({e["end"] - e["start"] for e in got}, {3600000})
        got = starts("UID:a\nDTSTART;TZID=America/New_York:20260306T090000\nRRULE:FREQ=WEEKLY;COUNT=5")  # both sides change on different days
        self.assertEqual([g[11:] for g in got], ["15:00", "14:00", "14:00", "14:00", "15:00"])
        self.assertEqual(starts("UID:a\nDTSTART;TZID=Europe/Berlin:20260329T023000"), ["2026-03-29 03:30"])  # an hour that does not exist

    def test_length(self):
        at = "UID:a\nDTSTART;TZID=Europe/Berlin:20260328T120000\n"
        self.assertEqual(local(run(cal(at + "DURATION:P1D"))[0], "end"), "2026-03-29 12:00")
        self.assertEqual(local(run(cal(at + "DURATION:PT24H"))[0], "end"), "2026-03-29 13:00")
        self.assertEqual(local(run(cal(at + "DTEND;TZID=America/New_York:20260328T090000"))[0], "end"), "2026-03-28 14:00")
        e = run(cal(at + "DTEND;TZID=Europe/Berlin:20260327T090000"))[0]
        self.assertEqual(e["start"], e["end"])

    def test_whole_days(self):
        e = run(cal("UID:a\nDTSTART;VALUE=DATE:20260105\nDTEND;VALUE=DATE:20260108"))[0]
        self.assertEqual((e["allday"], e["start"], e["end"]), (True, "2026-01-05", "2026-01-08"))
        self.assertEqual(run(cal("UID:a\nDTSTART;VALUE=DATE:20260105"))[0]["end"], "2026-01-06")
        self.assertEqual(run(cal("UID:a\nDTSTART;VALUE=DATE:20260105\nDURATION:P2D"))[0]["end"], "2026-01-07")
        e = run(cal("UID:a\nDTSTART:20260105T000000\nDTEND:20260106T000000\nX-MICROSOFT-CDO-ALLDAYEVENT:TRUE"))[0]
        self.assertEqual((e["allday"], e["start"], e["end"]), (True, "2026-01-05", "2026-01-06"))

    def test_window(self):
        long = cal("UID:a\nDTSTART;VALUE=DATE:20251220\nDTEND;VALUE=DATE:20260103")
        self.assertEqual(len(run(long)), 1)
        self.assertEqual(run(long, D(2026, 1, 3)), [])
        self.assertEqual(run(cal("UID:a\nDTSTART:20251231T220000\nDTEND:20260101T000000")), [])
        self.assertEqual(len(run(cal("UID:a\nDTSTART:20200101T220000\nDTEND:20200103T220000\nRRULE:FREQ=YEARLY"), D(2026, 1, 3), D(2026, 1, 4))), 1)


class Repeating(unittest.TestCase):
    def test_daily(self):
        self.assertEqual(days("FREQ=DAILY;INTERVAL=10;COUNT=3"), ["2026-01-01", "2026-01-11", "2026-01-21"])
        self.assertEqual(days("FREQ=DAILY;UNTIL=20260103"), ["2026-01-01", "2026-01-02", "2026-01-03"])
        self.assertEqual(days("FREQ=DAILY;INTERVAL=3", start="20000101", high=D(2026, 1, 8)), ["2026-01-02", "2026-01-05"])
        self.assertEqual(len(days("FREQ=DAILY;BYMONTH=2")), 29)  # the start, then every day of February

    def test_until_is_a_moment(self):
        rule = "UID:a\nDTSTART;TZID=Europe/Berlin:20260105T090000\nRRULE:FREQ=DAILY;UNTIL="
        self.assertEqual(len(starts(rule + "20260107T080000Z")), 3)
        self.assertEqual(len(starts(rule + "20260107T075959Z")), 2)
        self.assertEqual(len(starts(rule + "20260107")), 3)

    def test_weekly(self):
        self.assertEqual(days("FREQ=WEEKLY;BYDAY=TU,TH;COUNT=4", start="20260106"), ["2026-01-06", "2026-01-08", "2026-01-13", "2026-01-15"])
        # RFC 5545: the first day of the week changes the result
        self.assertEqual(days("FREQ=WEEKLY;INTERVAL=2;COUNT=4;BYDAY=TU,SU;WKST=MO", start="19970805", low=D(1997, 1, 1), high=D(1998, 1, 1)), ["1997-08-05", "1997-08-10", "1997-08-19", "1997-08-24"])
        self.assertEqual(days("FREQ=WEEKLY;INTERVAL=2;COUNT=4;BYDAY=TU,SU;WKST=SU", start="19970805", low=D(1997, 1, 1), high=D(1998, 1, 1)), ["1997-08-05", "1997-08-17", "1997-08-19", "1997-08-31"])

    def test_monthly(self):
        self.assertEqual(days("FREQ=MONTHLY;COUNT=4", start="20260131"), ["2026-01-31", "2026-03-31", "2026-05-31", "2026-07-31"])
        self.assertEqual(days("FREQ=MONTHLY;BYDAY=-1SU;COUNT=3", start="20260125"), ["2026-01-25", "2026-02-22", "2026-03-29"])
        self.assertEqual(days("FREQ=MONTHLY;BYDAY=2TU;COUNT=3", start="20260113"), ["2026-01-13", "2026-02-10", "2026-03-10"])
        self.assertEqual(days("FREQ=MONTHLY;BYMONTHDAY=-1;COUNT=3", start="20260131"), ["2026-01-31", "2026-02-28", "2026-03-31"])
        self.assertEqual(days("FREQ=MONTHLY;BYDAY=FR;BYMONTHDAY=13", start="20260213"), ["2026-02-13", "2026-03-13", "2026-11-13"])
        self.assertEqual(days("FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=-1;COUNT=3", start="20260130"), ["2026-01-30", "2026-02-27", "2026-03-31"])
        self.assertEqual(days("FREQ=MONTHLY;INTERVAL=5", start="20100101"), ["2026-04-01", "2026-09-01"])

    def test_yearly(self):
        self.assertEqual(days("FREQ=YEARLY", start="19800229", high=D(2030, 1, 1)), ["2028-02-29"])
        self.assertEqual(days("FREQ=YEARLY;BYMONTH=11;BYDAY=4TH", start="20201126"), ["2026-11-26"])
        self.assertEqual(days("FREQ=YEARLY;BYDAY=20MO", start="19970519"), ["2026-05-18"])
        self.assertEqual(days("FREQ=YEARLY;BYYEARDAY=1,100,-1", start="20260101"), ["2026-01-01", "2026-04-10", "2026-12-31"])
        self.assertEqual(days("FREQ=YEARLY;INTERVAL=4;BYMONTH=11;BYDAY=TU;BYMONTHDAY=2,3,4,5,6,7,8", start="19961105", high=D(2030, 1, 1)), ["2028-11-07"])

    def test_a_jump_ahead_changes_nothing(self):
        for rule in ("FREQ=DAILY;INTERVAL=7", "FREQ=WEEKLY;INTERVAL=3;BYDAY=MO,SU;WKST=SU", "FREQ=MONTHLY;INTERVAL=5;BYDAY=-2WE", "FREQ=MONTHLY;INTERVAL=7;BYMONTHDAY=30", "FREQ=YEARLY;INTERVAL=3;BYMONTH=1,6;BYDAY=1MO"):
            far = days(rule, start="20070314", low=D(2007, 1, 1), high=D(2028, 1, 1))
            self.assertEqual([d for d in far if d >= "2026"], days(rule, start="20070314", low=D(2026, 1, 1), high=D(2028, 1, 1)), rule)
            self.assertEqual(far, days(rule + ";COUNT=9999", start="20070314", low=D(2007, 1, 1), high=D(2028, 1, 1)), rule)

    def test_extra_and_left_out(self):
        base = "UID:a\nDTSTART;TZID=Europe/Berlin:20260105T090000\nRRULE:FREQ=DAILY;COUNT=5\n"
        self.assertEqual([s[8:10] for s in starts(base + "EXDATE;TZID=Europe/Berlin:20260106T090000,20260107T090000\nEXDATE:20260108T080000Z")], ["05", "09"])
        self.assertEqual([s[8:10] for s in starts(base + "EXDATE;VALUE=DATE:20260106")], ["05", "07", "08", "09"])
        self.assertEqual(starts("UID:a\nDTSTART:20260105T090000\nRDATE:20260201T100000,20260105T090000\nRDATE;VALUE=PERIOD:20260301T100000/PT2H"), ["2026-01-05 09:00", "2026-02-01 10:00", "2026-03-01 10:00"])
        self.assertEqual(days("FREQ=DAILY;COUNT=3\nEXDATE;VALUE=DATE:20260102"), ["2026-01-01", "2026-01-03"])

    def test_changed_and_cancelled(self):
        base = "UID:a\nSUMMARY:Old\nDTSTART;TZID=Europe/Berlin:20260105T090000\nRRULE:FREQ=DAILY;COUNT=3"
        moved = "UID:a\nSUMMARY:New\nRECURRENCE-ID:20260106T080000Z\nDTSTART;TZID=Europe/Berlin:20260120T150000"
        gone = "UID:a\nRECURRENCE-ID;TZID=Europe/Berlin:20260107T090000\nDTSTART;TZID=Europe/Berlin:20260107T090000\nSTATUS:CANCELLED"
        for order in ((base, moved, gone), (gone, moved, base)):
            self.assertEqual([(local(e), e["title"]) for e in run(cal(*order))], [("2026-01-05 09:00", "Old"), ("2026-01-20 15:00", "New")])
        self.assertEqual(run(cal(base + "\nSTATUS:CANCELLED", moved)), [])
        self.assertEqual([e["title"] for e in run(cal(moved))], ["New"])
        self.assertEqual(run(cal(base, extra="METHOD:CANCEL\r\n")), [])
        newer = moved.replace("New", "Newest") + "\nSEQUENCE:2"
        self.assertEqual([e["title"] for e in run(cal(newer, base, moved))], ["Old", "Old", "Newest"])

    def test_alarm_inside_an_event(self):
        self.assertEqual(run(cal("UID:a\nDTSTART:20260105T080000Z\nSUMMARY:One\nBEGIN:VALARM\nSUMMARY:Two\nTRIGGER:-PT5M\nEND:VALARM"))[0]["title"], "One")


class OpenedFile(unittest.TestCase):
    """The window for a calendar file (scripts/open/ics.py) names the same next time as the calendar."""
    NOW = dt.datetime(2026, 12, 30, 12, tzinfo=dt.timezone.utc)

    def next(self, *lines):
        sys.path.append(str(Q / "nexus/scripts/open"))
        import ics
        n = ics.upcoming(ics.events(cal("\n".join(lines)))[0], self.NOW)
        return n.isoformat() if type(n) is dt.date else n.strftime("%Y-%m-%d %H:%M") if n and n != "?" else n

    def test_rules(self):
        for want, *lines in (
            ("2027-01-12 09:00", "DTSTART:20261208T090000", "RRULE:FREQ=MONTHLY;BYDAY=2TU"),
            ("2026-12-31 09:00", "DTSTART:20261031T090000", "RRULE:FREQ=MONTHLY;BYMONTHDAY=-1"),
            ("2026-12-31 09:00", "DTSTART:20261201T090000", "RRULE:FREQ=DAILY;BYDAY=MO,TU,WE,TH,FR"),
            ("2027-01-03 09:00", "DTSTART:20261221T090000", "RRULE:FREQ=WEEKLY;INTERVAL=2;WKST=SU;BYDAY=SU,MO"),
            ("2027-01-07 09:00", "DTSTART:20261224T090000", "RRULE:FREQ=WEEKLY", "EXDATE;VALUE=DATE:20261231"),
            ("2027-01-05 09:00", "DTSTART:20261201T090000", "RDATE:20261205T090000,20270105T090000"),
            ("2026-12-31", "DTSTART:20261231T000000", "DTEND:20270101T000000", "X-MICROSOFT-CDO-ALLDAYEVENT:TRUE"),
            ("2028-02-29", "DTSTART;VALUE=DATE:20240229", "RRULE:FREQ=YEARLY"),
            (None, "DTSTART:20261201T090000", "RRULE:FREQ=MONTHLY;COUNT=2", "EXDATE:20270101T090000"),
            (None, "DTSTART:20261201T090000"), ("?", "DTSTART:20261201T090000", "RRULE:FREQ=YEARLY;BYWEEKNO=1")):
            self.assertEqual(self.next(*lines), want, lines)

    def test_line_folded_inside_a_letter(self):
        sys.path.append(str(Q / "nexus/scripts/open"))
        import ics
        raw = cal("DTSTART:20261231T090000\nSUMMARY:Müller größer").encode().replace("ü".encode(), b"\xc3\r\n \xbc")
        self.assertEqual(ics.events(ics.decode(raw))[0]["title"], "Müller größer")


class Broken(unittest.TestCase):
    def quick(self, text, most=20):
        t = time.monotonic()
        out = ical.expand(text, D(2026, 1, 1), D(2027, 3, 1))
        self.assertLess(time.monotonic() - t, most)
        self.assertLessEqual(len(out["events"]), ical.MAX_OUT)
        return out

    def test_nonsense_is_skipped(self):
        good = "UID:g\nDTSTART:20260105T080000Z\nSUMMARY:Good"
        for bad in ("DTSTART:nonsense", "DTSTART:20261345T990000", "SUMMARY:no start", "DTSTART:99991231T235959Z\nDURATION:P9999W", "DTSTART:00010101T000000Z\nRRULE:FREQ=DAILY;COUNT=5",
                    "DTSTART:20260101T000000Z\nRRULE:FREQ=SOMETIMES", "DTSTART;TZID=../../etc/passwd:20250101T000000", "DTSTART:20250101T000000Z\nRRULE:;;=;FREQ=YEARLY;BYMONTH=99;INTERVAL=0;COUNT=0",
                    "DTSTART;VALUE=DATE:20250101\nRRULE:FREQ=YEARLY;BYMONTH=2;BYMONTHDAY=30", "DTSTART:20250101T000000Z\nDURATION:-P1D"):
            self.assertIn("Good", [e["title"] for e in self.quick(cal(bad, good), 3)["events"]], bad)
        cut = cal(good, good)
        for i in range(20, len(cut), 7):
            self.quick(cut[:i], 3)

    def test_too_much(self):
        every = "UID:{}\nDTSTART:00010101T000000Z\nRRULE:FREQ=DAILY;COUNT=999999999"
        self.assertTrue(self.quick(cal(*(every.format(i) for i in range(2000))))["more"])
        self.assertTrue(self.quick(cal(*(f"UID:{i}\nDTSTART:20200101T000000Z\nRRULE:FREQ=DAILY" for i in range(3000))))["more"])
        self.quick(cal("UID:a\nDTSTART:20260101T000000Z\nSUMMARY:" + "x\n " * 1000000))
        self.quick("BEGIN:VCALENDAR\n" + "BEGIN:VEVENT\n" * 40 + "A" * 5000000)
        self.quick(cal("UID:a\nDTSTART:20260101T000000Z\nEXDATE:" + "20260101T000000Z," * 200000))


class Fetching(unittest.TestCase):
    """The real program against a server on this computer, with a certificate made for the occasion."""
    BODY = cal("UID:a\nSUMMARY:Lunch\nDTSTART:20990105T080000Z", f"UID:b\nSUMMARY:Today\nDTSTART:{dt.date.today():%Y%m%d}T120000", extra="X-WR-CALNAME:Work\r\n").encode()

    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        t = pathlib.Path(cls.tmp.name)
        subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "2", "-subj", "/CN=localhost", "-addext", "subjectAltName=DNS:localhost",
                        "-keyout", t / "key.pem", "-out", t / "cert.pem"], check=True, capture_output=True)
        cls.seen = []

        class Handler(http.server.BaseHTTPRequestHandler):
            def log_message(self, *_):
                pass

            def do_GET(self):
                cls.seen.append((self.path, self.headers.get("If-None-Match")))
                kind = self.path.strip("/").split("?")[0]
                body, code, head = b"", 200, {}
                if kind in ("ok", "etag"):
                    body, head = cls.BODY, {"ETag": '"1"'} if kind == "etag" else {}
                    if kind == "etag" and self.headers.get("If-None-Match") == '"1"':
                        body, code = b"", 304
                elif kind == "gzip": body, head = gzip.compress(cls.BODY), {"Content-Encoding": "gzip"}
                elif kind == "bomb": body, head = gzip.compress(b"\0" * (64 << 20)), {"Content-Encoding": "gzip"}
                elif kind == "big": body = b"BEGIN:VCALENDAR\n" + b"X" * (21 << 20)
                elif kind == "html": body = b"<!DOCTYPE html><title>Sign in</title>"
                elif kind == "go": code, head = 302, {"Location": "/ok"}
                elif kind == "plain": code, head = 302, {"Location": "http://localhost:1/ok"}
                elif kind == "local": code, head = 302, {"Location": "file:///etc/hostname"}
                elif kind == "round": code, head = 302, {"Location": "/round"}
                elif kind == "cut": body, head = cls.BODY[:50], {"Content-Length": "5000"}
                else: code = int(kind)
                self.send_response(code)
                for k, v in ({"Content-Length": str(len(body))} | head).items():
                    self.send_header(k, v)
                self.end_headers()
                try:
                    self.wfile.write(body)
                except OSError:
                    pass
        cls.server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        ctx.load_cert_chain(t / "cert.pem", t / "key.pem")
        cls.server.socket = ctx.wrap_socket(cls.server.socket, server_side=True)
        threading.Thread(target=cls.server.serve_forever, daemon=True).start()
        cls.at = f"https://localhost:{cls.server.server_port}/"

    @classmethod
    def tearDownClass(cls):
        cls.server.shutdown()
        cls.server.server_close()
        cls.tmp.cleanup()

    def setUp(self):
        self.home = tempfile.TemporaryDirectory(dir=self.tmp.name)
        self.addCleanup(self.home.cleanup)
        self.folder = pathlib.Path(self.home.name) / "nexus/calendars"

    def go(self, *cals, fetch=True, keep=None, trust=True):
        env = {"PATH": os.environ["PATH"], "HOME": self.home.name, "XDG_CACHE_HOME": self.home.name, "TZ": "Europe/Berlin", "PYTHONDONTWRITEBYTECODE": "1"}
        if trust:
            env["SSL_CERT_FILE"] = f"{self.tmp.name}/cert.pem"
        r = subprocess.run([sys.executable, TOOL], input=json.dumps({"fetch": fetch, "keep": keep or [c["id"] for c in cals], "calendars": cals}), env=env, text=True, capture_output=True, timeout=90)
        self.assertEqual((r.returncode, r.stderr), (0, ""))
        for c in cals:
            if c.get("url"):
                self.assertNotIn(c["url"].split("/")[-1] + "?key", r.stdout)
        return json.loads(r.stdout)["calendars"]

    def one(self, path, **k):
        return self.go({"id": "a", "url": self.at + path}, **k)["a"]

    def titles(self):
        c = json.loads((self.folder / "events.json").read_text())["calendars"]
        return {i: [e["title"] for e in v["events"]] for i, v in c.items()}

    def test_answers(self):
        for path, error in {"ok?key=1": "", "gzip": "", "go": "", "webcal": "", "bomb": "big", "big": "big", "html": "notcalendar", "404": "link", "410": "link", "403": "login", "401": "login",
                            "500": "server", "429": "server", "plain": "https", "local": "link", "round": "link", "cut": "network"}.items():
            a = self.go({"id": "a", "url": self.at.replace("https", "webcal") + "ok" if path == "webcal" else self.at + path, "fresh": True})["a"]
            self.assertEqual(a["error"], error, path)
            if not error:
                self.assertEqual((a["name"], a["count"]), ("Work", 1))

    def test_links_that_are_refused(self):
        for link, error in {"http://localhost/a": "https", "ftp://localhost/a": "link", "file:///etc/hostname": "link", "nonsense": "link", "https://": "link",
                            "https://a b/": "link", "https://user:word@localhost/a": "link", "https://localhost:99999/": "link", "https://localhost:1/": "network"}.items():
            self.assertEqual(self.go({"id": "a", "url": link})["a"]["error"], error, link)
        self.assertEqual(self.one("ok", trust=False)["error"], "certificate")

    def test_unchanged_is_not_sent_again(self):
        self.one("etag")
        self.seen.clear()
        a = self.one("etag")
        self.assertEqual((a["error"], a["count"], self.seen), ("", 1, [("/etag", '"1"')]))

    def test_a_failure_keeps_the_events(self):
        self.one("ok")
        for path in ("404", "html", "500"):
            a = self.one(path)
            self.assertTrue(a["error"])
            self.assertEqual(self.titles(), {"a": ["Today"]})

    def test_rights_and_leftovers(self):
        self.go({"id": "a", "url": self.at + "ok?key=secret"}, {"id": "b", "url": self.at + "ok"})
        self.assertEqual(self.folder.stat().st_mode & 0o777, 0o700)
        for f in self.folder.iterdir():
            self.assertEqual(f.stat().st_mode & 0o777, 0o600, f)
            self.assertNotIn(b"secret", f.read_bytes())
        self.go(fetch=False, keep=["b"])
        self.assertEqual({f.name for f in self.folder.iterdir()}, {"b.ics", "b.json", "events.json"})

    def test_saved_copy_without_network(self):
        self.one("ok")
        self.seen.clear()
        self.assertEqual(self.go({"id": "a"}, fetch=False)["a"]["count"], 1)
        self.assertEqual(self.go({"id": "z"}, fetch=False)["z"]["error"], "missing")
        self.assertEqual(self.seen, [])

    def test_file(self):
        f = pathlib.Path(self.home.name) / "my own.ics"
        f.write_bytes(self.BODY)
        self.assertEqual(self.go({"id": "f", "path": str(f)})["f"]["count"], 1)
        self.assertEqual(self.go({"id": "f", "path": str(f) + "x", "fresh": True})["f"]["error"], "file")
        self.assertEqual(self.go({"id": "f", "path": "/dev/zero", "fresh": True})["f"]["error"], "file")
        self.assertEqual(self.go({"id": "../x", "path": str(f)}), {})


if __name__ == "__main__":
    unittest.main()
