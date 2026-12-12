#!/usr/bin/env python3
"""Google Calendar feed reader for the top bar.

Reads one or more iCal URLs (Google's "Secret address in iCal format"),
caches the raw feeds, expands recurrences, and emits either JSON or the
compact line format the bar's poller consumes.

Config: ~/.config/quickshell-gcal/calendars.conf   (one "Name = URL" per line)
Cache:  ~/.cache/quickshell/calendar/
"""

import fcntl
import subprocess
from urllib.parse import urlsplit

import gzip
import hashlib
import json
import os
import sys
import time
import urllib.error
import urllib.request
from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo
from pathlib import Path

# Optional calendar dependencies may be installed in a private environment.
venv = Path.home() / ".local/share/quickshell-gcal/venv"
if (venv / "bin/python").is_file() and Path(sys.prefix) != venv:
    os.execv(str(venv / "bin/python"), [str(venv / "bin/python"), *sys.argv])

try:
    import icalendar
    import recurring_ical_events
except ImportError:
    if "--manage" in sys.argv or "--reconnect" in sys.argv:
        subprocess.run(["zenity", "--info", "--no-markup",
                        "--text=Install the optional calendar dependencies in Nova’s installation guide."])
    sys.exit(1)
import google_calendar as google

os.umask(0o077)

HOME = os.path.expanduser("~")
CONF = os.path.join(HOME, ".config/quickshell-gcal/calendars.conf")
CACHE = os.path.join(HOME, ".cache/quickshell/calendar")
EVENTS_JSON = os.path.join(CACHE, "events.json")
STATE_FILE = os.path.join(CACHE, "state.json")

# Re-download a feed at most this often. Google caches the secret ICS feed
# server-side anyway, so polling harder buys nothing.
TTL = int(os.environ.get("QS_GCAL_TTL", "300"))
# How far ahead to expand recurring events.
HORIZON_DAYS = 62
NET_TIMEOUT = 15

# Bar accent colours, matching the HUD palette in TopBar.qml.
C_NOW = "#f38ba8"      # event in progress
C_SOON = "#fab387"     # starts within 15 min
C_UPCOMING = "#60a5fa" # later today
C_IDLE = "#94a3b8"     # nothing upcoming / not configured


def local_tz():
    try:
        return ZoneInfo.from_file(open("/etc/localtime", "rb"))
    except Exception:
        return ZoneInfo("UTC")


TZ = local_tz()


def read_config():
    """Return [(name, url)]. Missing or empty config yields []."""
    if not os.path.isfile(CONF):
        return []
    out = []
    with open(CONF, "r", encoding="utf-8") as fh:
        for raw in fh:
            line = raw.strip()
            if not line or line.startswith("#"):
                continue
            if "=" in line and not line.split("=", 1)[0].strip().lower().startswith(
                ("http", "webcal")
            ):
                name, url = line.split("=", 1)
                name, url = name.strip(), url.strip()
            else:
                name, url = "", line
            if url.startswith("webcal://"):
                url = "https://" + url[len("webcal://"):]
            if url.startswith("http"):
                out.append((name or "Calendar", url))
    return out


def fetch(url, force=False):
    """Download a feed, honouring the on-disk cache. Returns (text, is_stale)."""
    os.makedirs(CACHE, mode=0o700, exist_ok=True)
    key = hashlib.sha256(url.encode()).hexdigest()[:16]
    path = os.path.join(CACHE, f"feed-{key}.ics")
    fresh = (
        os.path.isfile(path)
        and (time.time() - os.path.getmtime(path)) < TTL
        and os.path.getsize(path) > 0
    )
    if fresh and not force:
        with open(path, "r", encoding="utf-8", errors="replace") as fh:
            return fh.read(), False

    req = urllib.request.Request(
        url,
        headers={
            "User-Agent": "quickshell-topbar-calendar/1.0",
            "Accept-Encoding": "gzip",
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=NET_TIMEOUT) as resp:
            blob = resp.read()
            if resp.headers.get("Content-Encoding") == "gzip":
                blob = gzip.decompress(blob)
        text = blob.decode("utf-8", errors="replace")
        if "BEGIN:VCALENDAR" not in text:
            raise ValueError("response was not an iCalendar feed")
        tmp = path + ".tmp"
        with open(tmp, "w", encoding="utf-8") as fh:
            fh.write(text)
        os.replace(tmp, path)
        return text, False
    except Exception:
        # Network down or Google hiccuping: fall back to the last good copy.
        if os.path.isfile(path) and os.path.getsize(path) > 0:
            with open(path, "r", encoding="utf-8", errors="replace") as fh:
                return fh.read(), True
        raise


def to_dt(value, end=False):
    """Normalise icalendar dates/datetimes to aware local datetimes."""
    if isinstance(value, datetime):
        return value.astimezone(TZ) if value.tzinfo else value.replace(tzinfo=TZ)
    if isinstance(value, date):
        return datetime.combine(value, datetime.min.time(), tzinfo=TZ)
    return None


def collect(force=False):
    """Expand every configured feed into a flat, sorted event list."""
    if google.connected():
        return google.collect(TZ, force=force)
    cals = read_config()
    if not cals:
        return None, [], False

    now = datetime.now(TZ)
    window_start = now - timedelta(days=31)
    window_end = now + timedelta(days=HORIZON_DAYS)

    events, stale_any, errors = [], False, []
    for name, url in cals:
        try:
            text, stale = fetch(url, force=force)
            stale_any = stale_any or stale
        except Exception as exc:
            errors.append(f"{name}: could not download calendar. Check your connection or relink it.")
            continue

        try:
            cal = icalendar.Calendar.from_ical(text)
            for ev in recurring_ical_events.of(cal).between(window_start, window_end):
                raw_start = ev.get("DTSTART")
                if raw_start is None:
                    continue
                all_day = not isinstance(raw_start.dt, datetime)
                start = to_dt(raw_start.dt)
                raw_end = ev.get("DTEND")
                end = to_dt(raw_end.dt, end=True) if raw_end is not None else None
                if start is None:
                    continue
                if end is None:
                    end = start + timedelta(days=1 if all_day else 1 / 24)
                status = str(ev.get("STATUS", "")).upper()
                if status == "CANCELLED":
                    continue
                events.append(
                    {
                        "summary": str(ev.get("SUMMARY", "(no title)")),
                        "description": str(ev.get("DESCRIPTION", "")),
                        "location": str(ev.get("LOCATION", "")),
                        "start": start.isoformat(),
                        "end": end.isoformat(),
                        "allDay": all_day,
                        "calendar": name,
                    }
                )
        except Exception as exc:
            errors.append(f"{name}: calendar could not be read.")

    events.sort(key=lambda e: e["start"])
    return events, errors, stale_any


def write_cache(events, errors, stale):
    previous = load_cache() or {}
    successful_at = previous.get("last_success")
    if not errors and not stale:
        if google.connected():
            at = google.read(google.SNAPSHOT, {}).get("at")
            if at:
                successful_at = datetime.fromtimestamp(at, TZ).isoformat()
        else:
            timestamps = []
            for _, url in read_config():
                path = os.path.join(CACHE, "feed-" + hashlib.sha256(url.encode()).hexdigest()[:16] + ".ics")
                if os.path.isfile(path):
                    timestamps.append(os.path.getmtime(path))
            if timestamps:
                successful_at = datetime.fromtimestamp(min(timestamps), TZ).isoformat()
    os.makedirs(CACHE, exist_ok=True)
    payload = {
        "generated": datetime.now(TZ).isoformat(),
        "last_success": successful_at,
        "stale": stale,
        "errors": errors,
        "events": [dict(ev, emoji=event_emoji(ev)) for ev in (events or [])],
    }
    google.save(Path(EVENTS_JSON), payload)
    return payload


def load_cache():
    try:
        with open(EVENTS_JSON, "r", encoding="utf-8") as fh:
            return json.load(fh)
    except Exception:
        return None


def event_emoji(ev):
    """Use an existing calendar emoji or a restrained category fallback."""
    import re
    for value in (ev.get("summary", ""), ev.get("calendar", "")):
        match = re.match(r"^([\U0001F300-\U0001FAFF\u2600-\u27BF](?:[\ufe0f\u200d\U0001F3FB-\U0001F3FF]|[\U0001F300-\U0001FAFF\u2600-\u27BF])*)", value.strip())
        if match:
            return match.group(1)
    label = (ev.get("summary", "") + " " + ev.get("calendar", "")).lower()
    for words, icon in [(r"sleep|bedtime|nap", "🌙"), (r"gym|fitness|workout|exercise", "💪"),
                        (r"study|revision|reading|homework", "📚"), (r"school|class|lesson|lecture", "🎓"),
                        (r"lunch|dinner|breakfast|meal", "🍽️"), (r"meeting|call|interview", "💬"),
                        (r"work|business|project", "💼"), (r"birthday|celebration", "🎉"),
                        (r"travel|train|flight|commute", "🚆"), (r"break|rest|relax", "☕")]:
        if re.search(r"\b(?:" + words + r")\b", label):
            return icon
    return "📅"


def humanise(ev, now):
    """Return (label, when, accent) for the bar."""
    start = datetime.fromisoformat(ev["start"])
    end = datetime.fromisoformat(ev["end"])
    title = " ".join(ev["summary"].split()) or "(no title)"
    icon = event_emoji(ev)
    if not title.startswith(icon):
        title = icon + " " + title

    if start <= now < end:
        left = int((end - now).total_seconds() // 60)
        if ev["allDay"]:
            return title, "today", C_NOW
        when = f"Now · {left}m left" if left >= 1 else "Now · ending"
        return title, when, C_NOW

    delta = int((start - now).total_seconds() // 60)
    if ev["allDay"]:
        days = (start.date() - now.date()).days
        if days <= 0:
            return title, "today", C_UPCOMING
        if days == 1:
            return title, "tomorrow", C_UPCOMING
        return title, start.strftime("%a %-d %b"), C_UPCOMING

    if delta <= 15:
        return title, f"in {max(delta, 0)}m", C_SOON
    if delta < 90:
        return title, f"in {delta}m", C_UPCOMING
    if start.date() == now.date():
        return title, start.strftime("%H:%M"), C_UPCOMING
    if start.date() == (now.date() + timedelta(days=1)):
        return title, "tmrw " + start.strftime("%H:%M"), C_UPCOMING
    return title, start.strftime("%a %H:%M"), C_UPCOMING


def next_event(events, now):
    """The in-progress event if there is one, else the next timed/all-day one."""
    for ev in events:
        if datetime.fromisoformat(ev["start"]) <= now < datetime.fromisoformat(ev["end"]):
            if not ev["allDay"]:
                return ev
    for ev in events:
        if datetime.fromisoformat(ev["start"]) > now:
            return ev
    for ev in events:
        if datetime.fromisoformat(ev["start"]) <= now < datetime.fromisoformat(ev["end"]):
            return ev
    return None


def bar_output():
    """Four lines: label, when, accent hex, state."""
    if not read_config() and not google.connected():
        return "Link calendar", "setup", C_IDLE, "unconfigured"

    payload = load_cache()
    age = None
    if payload:
        try:
            age = (
                datetime.now(TZ) - datetime.fromisoformat(payload["generated"])
            ).total_seconds()
        except Exception:
            age = None

    if payload is None or age is None or age > TTL:
        try:
            events, errors, stale = collect()
            payload = write_cache(events, errors, stale)
        except Exception:
            payload = load_cache()

    if payload is None:
        return "Calendar", "unavailable", C_IDLE, "error"

    events = payload.get("events", [])
    if not events and payload.get("errors"):
        return "Calendar", "error", C_IDLE, "error"

    now = datetime.now(TZ)
    ev = next_event(events, now)
    if ev is None:
        errors = payload.get("errors") or []
        if errors or payload.get("stale"):
            signin = any(any(word in str(error).lower() for word in ("sign-in", "reconnect", "expired")) for error in errors)
            return "Calendar", "reconnect Google" if signin else "sync unavailable", C_IDLE, "error"
        return "No events", "clear", C_IDLE, "empty"

    title, when, accent = humanise(ev, now)
    if payload.get("errors") or payload.get("stale"):
        when += " · offline"
    return title, when, accent, "ok"



def dialog(*args):
    return subprocess.run(["zenity", *args], capture_output=True, text=True)


def valid_google_url(url):
    try:
        parsed = urlsplit(url)
        return (parsed.scheme == "https" and parsed.hostname == "calendar.google.com"
                and parsed.port in (None, 443) and not parsed.username and not parsed.password
                and parsed.path.startswith("/calendar/ical/") and parsed.path.endswith(".ics")
                and not any(c.isspace() for c in url))
    except ValueError:
        return False


def setup_ical():
    choice = dialog("--question", "--title=Link Google Calendar", "--width=520",
        "--no-markup", "--ok-label=Paste calendar link", "--cancel-label=Cancel",
        "--extra-button=Open Google Calendar settings",
        "--text=In Google Calendar settings, select your calendar under Settings for my calendars.\n"
        "Open Integrate calendar and copy Secret address in iCal format.\n\n"
        "Paste it in the next step to display your events in the top bar. "
        "The link is saved privately on this computer and gives read-only access to your calendar.")
    if choice.stdout.strip() == "Open Google Calendar settings":
        subprocess.Popen(["xdg-open", "https://calendar.google.com/calendar/u/0/r/settings"],
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    elif choice.returncode != 0:
        return
    while True:
        result = dialog("--entry", "--hide-text", "--title=Link Google Calendar", "--width=520",
                        "--text=Paste the Secret address in iCal format:", "--ok-label=Link calendar")
        if result.returncode != 0:
            return
        url = result.stdout.strip()
        if not valid_google_url(url):
            dialog("--error", "--text=Please paste the Google Calendar iCal link, starting with https://calendar.google.com/calendar/ical/ and ending in .ics.")
            continue
        try:
            feed, stale = fetch(url, force=True)
            if stale:
                raise ValueError("Offline")
            icalendar.Calendar.from_ical(feed)
        except Exception:
            dialog("--error", "--text=Could not read this calendar. Check your connection and copy the Secret address again.")
            continue
        break
    calendars = read_config()
    if not any(existing == url for _, existing in calendars):
        calendars.append(("Google Calendar", url))
    os.makedirs(os.path.dirname(CONF), mode=0o700, exist_ok=True)
    tmp = CONF + ".tmp"
    with open(tmp, "w", encoding="utf-8") as fh:
        for name, address in calendars:
            fh.write(f"{name} = {address}\n")
    os.chmod(tmp, 0o600)
    os.replace(tmp, CONF)
    events, errors, stale = collect(force=True)
    write_cache(events, errors, stale)
    dialog("--info", "--title=Calendar linked", "--text=Your Google Calendar is linked. Open Calendar → Settings → Refresh to see your events.")


def setup():
    choice = dialog("--question", "--title=Connect your calendars", "--width=460",
        "--text=Connect your Google account once, then show all your calendars together.",
        "--ok-label=Sign in with Google", "--cancel-label=Cancel", "--extra-button=Use an iCal link")
    if choice.stdout.strip() == "Use an iCal link":
        setup_ical()
    elif choice.returncode == 0:
        google.setup(dialog)
    if google.connected():
        events, errors, stale = collect(force=True)
        write_cache(events, errors, stale)


def manage_google():
    choice = dialog("--question", "--title=Google Calendar", "--width=460",
        "--text=Choose which calendars appear in your top bar.",
        "--ok-label=Choose calendars", "--cancel-label=Close", "--extra-button=Reconnect Google")
    try:
        if choice.stdout.strip() == "Reconnect Google":
            google.setup(dialog)
        elif choice.returncode == 0:
            google.choose(dialog)
        else:
            return
        events, errors, stale = collect(force=True)
        write_cache(events, errors, stale)
    except google.CalendarError as exc:
        dialog("--error", "--no-markup", "--text=" + str(exc))


def open_calendar():
    os.makedirs(CACHE, mode=0o700, exist_ok=True)
    # Repeated clicks should not open competing setup dialogs.
    with open(os.path.join(CACHE, "dialog.lock"), "w") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return
        if not read_config() and not google.connected():
            setup()
            return
        events, errors, stale = collect()
        write_cache(events, errors, stale)
        now = datetime.now(TZ)
        rows = []
        for event in events or []:
            start = datetime.fromisoformat(event["start"])
            end = datetime.fromisoformat(event["end"])
            if end <= now:
                continue
            rows.extend([start.strftime("%a %d %b"), "All day" if event["allDay"] else start.strftime("%H:%M"),
                         " ".join(event["summary"].split()), " ".join(event.get("calendar", "").split()), " ".join(event["location"].split())])
        message = "Upcoming events · next 14 days"
        if errors:
            message = "Some calendars could not be refreshed. " + " ".join(errors)
        elif stale:
            message += " · showing saved events (offline)"
        elif not rows:
            message = "No upcoming events in the next 14 days."
        result = dialog("--list", "--title=Google Calendar", "--width=780", "--height=440",
            "--no-markup", "--text=" + message, "--column=Date", "--column=Time",
            "--column=Event", "--column=Calendar", "--column=Location", "--ok-label=Open Google Calendar",
            "--cancel-label=Close", "--extra-button=" + ("Manage calendars" if google.connected() else "Link another calendar"), "--", *rows)
        if result.stdout.strip() == "Manage calendars":
            manage_google()
        elif result.stdout.strip() == "Link another calendar":
            setup()
        elif result.returncode == 0:
            subprocess.Popen(["xdg-open", "https://calendar.google.com/"],
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def main():
    args = sys.argv[1:]
    force = "--force" in args

    if "--reconnect" in args:
        google.setup(dialog)
        if google.connected():
            events, errors, stale = collect(force=True)
            write_cache(events, errors, stale)
        return

    if "--manage" in args:
        if google.connected():
            manage_google()
        else:
            setup()
        return

    if "--open" in args:
        open_calendar()
        return

    if "--bar" in args or not args or args == ["--force"]:
        label, when, accent, state = bar_output()
        print(label)
        print(when)
        print(accent)
        print(state)
        return

    if "--json" in args:
        events, errors, stale = collect(force=force)
        if events is None:
            print(json.dumps({"events": [], "errors": ["not configured"]}))
            return
        print(json.dumps(write_cache(events, errors, stale), indent=1))
        return

    if "--refresh" in args:
        events, errors, stale = collect(force=True)
        if events is None:
            print("not configured", file=sys.stderr)
            sys.exit(1)
        payload = write_cache(events, errors, stale)
        print(f"{len(payload['events'])} events cached")
        for err in errors:
            print("warning:", err, file=sys.stderr)
        return

    print(__doc__)


if __name__ == "__main__":
    main()
