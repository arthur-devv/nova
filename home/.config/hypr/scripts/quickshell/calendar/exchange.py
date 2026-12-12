"""Optional local iCalendar exchange. Never upload a file or replace an event."""
import json
import os
import subprocess
import sys
from datetime import datetime, timedelta
from pathlib import Path

from local_events import connect, validate, REPEATS, GROUPS, ALERTS

FREQUENCIES = {name.upper(): name for name in REPEATS[1:]}


def export_data(db):
    from icalendar import Calendar, Event
    result = Calendar()
    result.add("version", "2.0")
    result.add("prodid", "-//Nova//Calendar//EN")
    for key, raw in db.execute("SELECT id, data FROM events"):
        data = json.loads(raw)
        item = Event()
        item.add("uid", key + "@nova.local")
        item.add("dtstamp", datetime.now().astimezone())
        for field in ("summary", "location"):
            item.add(field, data[field])
        for field in ("start", "end"):
            value = datetime.fromisoformat(data[field])
            item.add("dt" + field, value.date() if data["allDay"] else value)
        if data["repeat"] != "Never":
            item.add("rrule", {"freq": data["repeat"].upper()})
        item.add("x-nova-calendar", data["calendar"])
        item.add("x-nova-reminder", str(data["reminder"]))
        result.add_component(item)
    return result.to_ical()


def local(dt):
    if isinstance(dt, datetime) and dt.tzinfo:
        return dt.astimezone().replace(tzinfo=None)
    return dt


def import_data(db, raw):
    from icalendar import Calendar
    import hashlib
    if len(raw) > 5_000_000:
        raise ValueError("File too large")
    added = skipped = 0
    with db:
        for item in Calendar.from_ical(raw).walk("VEVENT"):
            try:
                if any(k in item for k in ("EXDATE", "RDATE", "RECURRENCE-ID")) or item.get("STATUS") == "CANCELLED":
                    raise ValueError
                rule = item.get("RRULE")
                repeat = "Never"
                if rule:
                    if set(rule) != {"FREQ"}:
                        raise ValueError
                    repeat = FREQUENCIES[str(rule["FREQ"][0])]
                start = local(item.decoded("DTSTART"))
                timed = isinstance(start, datetime)
                end = local(item.decoded("DTEND")) if "DTEND" in item else start + item.decoded(
                    "DURATION", timedelta(hours=1) if timed else timedelta(days=1))
                if timed and start.date() != end.date() or not timed and end != start + timedelta(days=1):
                    raise ValueError
                group = str(item.get("X-NOVA-CALENDAR", "Personal"))
                mins = int(item.get("X-NOVA-REMINDER", -1))
                event = validate({"summary": str(item.get("SUMMARY", "")), "date": start.isoformat()[:10],
                                  "from": start.strftime("%H:%M"), "to": end.strftime("%H:%M"),
                                  "allDay": not timed, "location": str(item.get("LOCATION", "")),
                                  "calendar": group if group in GROUPS else "Personal", "repeat": repeat,
                                  "reminder": mins if mins in ALERTS else -1})
                uid = str(item.get("UID") or json.dumps(event))
                key = uid[:-11] if uid.endswith("@nova.local") else hashlib.sha256(uid.encode()).hexdigest()
                if not key or not db.execute("INSERT OR IGNORE INTO events VALUES (?,?)",
                                             (key, json.dumps(event))).rowcount:
                    raise ValueError
                added += 1
            except (KeyError, TypeError, ValueError, AttributeError, IndexError):
                skipped += 1
    return added, skipped


def main():
    os.umask(0o077)
    venv = Path.home() / ".local/share/quickshell-gcal/venv"
    if (venv / "bin/python").is_file() and Path(sys.prefix) != venv:
        os.execv(str(venv / "bin/python"), [str(venv / "bin/python"), *sys.argv])
    export = sys.argv[1] == "export"
    args = ["zenity", "--file-selection", "--file-filter=Calendar | *.ics"]
    if export:
        args += ["--save", "--filename=nova.ics"]
    choice = subprocess.run(args, capture_output=True, text=True)
    if choice.returncode:
        return
    path = Path(choice.stdout.rstrip("\n"))
    try:
        if export:
            raw = export_data(connect())
            path = path if path.suffix == ".ics" else path.with_name(path.name + ".ics")
            with path.open("xb") as out:
                out.write(raw)
            message = "Local events exported."
        else:
            with path.open("rb") as stream:
                count, skipped = import_data(connect(), stream.read(5_000_001))
            message = f"Imported {count} events. Skipped {skipped} duplicate or unsupported events."
    except FileExistsError:
        message = "Choose a new file name. Existing files are never overwritten."
    except ImportError:
        message = "Install the optional iCalendar dependencies listed in Nova’s installation guide."
    except Exception:
        message = "Could not process this calendar file."
    subprocess.run(["zenity", "--info", "--no-markup", "--text=" + message])


if __name__ == "__main__":
    main()
