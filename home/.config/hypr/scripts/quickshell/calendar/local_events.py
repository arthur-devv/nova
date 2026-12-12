"""Nova's offline calendar. Local wall times, exclusive ends, whole-series edits."""
import json
import os
import sqlite3
import subprocess
import sys
import uuid
from datetime import date, datetime, timedelta
from pathlib import Path

DAY = timedelta(days=1)
GROUPS = ("Personal", "Work", "Study")
REPEATS = ("Never", "Daily", "Weekly", "Monthly", "Yearly")
ALERTS = (-1, 0, 5, 10, 15, 30, 60, 1440)


def connect():
    base = Path(os.getenv("XDG_DATA_HOME") or Path.home() / ".local/share")
    folder = base / "nova/calendar"
    folder.mkdir(parents=True, exist_ok=True, mode=0o700)
    db = sqlite3.connect(folder / "events.sqlite3")
    db.execute("CREATE TABLE IF NOT EXISTS events (id TEXT PRIMARY KEY, data TEXT NOT NULL)")
    db.execute("CREATE TABLE IF NOT EXISTS sent (id TEXT, occurrence TEXT, PRIMARY KEY(id, occurrence))")
    return db


def validate(data):
    title = data["summary"].strip()
    if not title or len(title) > 200:
        raise ValueError("Enter a title of up to 200 characters.")
    try:
        day = date.fromisoformat(data["date"])
        if data.get("allDay"):
            data = dict(data, **{"from":"00:00","to":"00:00"})
        start = datetime.strptime(f"{day} {data['from']}", "%Y-%m-%d %H:%M")
        end = datetime.strptime(f"{day} {data['to']}", "%Y-%m-%d %H:%M")
    except ValueError:
        raise ValueError("Use YYYY-MM-DD for the date and HH:MM for times.") from None
    if data.get("allDay"):
        start = datetime.combine(day, datetime.min.time())
        end = start + DAY
    if end <= start:
        raise ValueError("End time must be after start time.")
    if data["calendar"] not in GROUPS or data["repeat"] not in REPEATS or data["reminder"] not in ALERTS:
        raise ValueError("Invalid calendar, repeat or reminder.")
    return dict(summary=title, location=data.get("location", "").strip()[:300],
                calendar=data["calendar"], repeat=data["repeat"], reminder=data["reminder"],
                allDay=bool(data.get("allDay")), start=start.isoformat(), end=end.isoformat())


def change(db, request):
    key = request.get("id")
    if request["action"] == "delete":
        if not db.execute("DELETE FROM events WHERE id=?", (key,)).rowcount:
            raise ValueError("Event no longer exists.")
        db.execute("DELETE FROM sent WHERE id=?", (key,))
    elif request["action"] == "save":
        data = json.dumps(validate(request))
        if key:
            if not db.execute("UPDATE events SET data=? WHERE id=?", (data, key)).rowcount:
                raise ValueError("Event no longer exists.")
        else:
            db.execute("INSERT INTO events VALUES (?,?)", (uuid.uuid4().hex, data))


def occurs(first, day, repeat):
    if day < first:
        return False
    return (day == first or repeat == "Daily" or
            repeat == "Weekly" and day.weekday() == first.weekday() or
            repeat == "Monthly" and day.day == first.day or
            repeat == "Yearly" and (day.month, day.day) == (first.month, first.day))


def instances(db, days):
    for key, raw in db.execute("SELECT id, data FROM events"):
        event = json.loads(raw)
        first = datetime.fromisoformat(event["start"])
        duration = datetime.fromisoformat(event["end"]) - first
        for day in days:
            if occurs(first.date(), day, event["repeat"]):
                start = datetime.combine(day, first.time())
                yield dict(event, localId=key, originalDate=first.date().isoformat(),
                           start=start.isoformat(), end=(start + duration).isoformat())


def notify(event):
    return subprocess.run(["notify-send", "-a", "Nova Calendar", "--",
                           event["summary"], "All day" if event["allDay"] else event["start"][11:16]],
                          timeout=5, check=False).returncode == 0


def reminders(db, now, send=notify):
    db.execute("DELETE FROM sent WHERE occurrence < ?", (now.date().isoformat(),))
    for event in instances(db, [now.date(), now.date() + DAY]):
        minutes = event["reminder"]
        if minutes < 0:
            continue
        due = datetime.fromisoformat(event["start"]) - timedelta(minutes=minutes)
        if not due <= now < due + timedelta(minutes=2):
            continue
        key = event["localId"], event["start"]
        if not db.execute("INSERT OR IGNORE INTO sent VALUES (?,?)", key).rowcount:
            continue
        try:
            if send(event):
                continue
        except (OSError, subprocess.TimeoutExpired):
            pass
        db.execute("DELETE FROM sent WHERE id=? AND occurrence=?", key)


def handle(db, request, now):
    first = date.fromisoformat(request.get("month") or now.date().isoformat()).replace(day=1)
    days = {first + i * DAY for i in range(-7, 43)}
    days.update(now.date() + i * DAY for i in range(8))
    with db:
        change(db, request)
        reminders(db, now)
        return sorted(instances(db, days), key=lambda e: e["start"])


if __name__ == "__main__":
    os.umask(0o077)
    try:
        print(json.dumps({"events": handle(connect(), json.load(sys.stdin), datetime.now())}))
    except ValueError as error:
        print(json.dumps({"error": str(error)}))
    except (KeyError, TypeError, OSError, sqlite3.Error):
        print(json.dumps({"error": "Could not access the local calendar. Check your data folder."}))
