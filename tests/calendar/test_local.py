import os
import sys
import unittest
import tempfile
from datetime import datetime, date
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "home/.config/hypr/scripts/quickshell/calendar"))
import local_events as cal


class TestCalendar(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        env = patch.dict(os.environ, XDG_DATA_HOME=folder.name)
        env.start()
        self.addCleanup(env.stop)
        self.db = cal.connect()
        self.addCleanup(self.db.close)
        self.now = datetime(2026, 12, 12, 9)
        self.event = {"action":"save", "summary":"Team review", "calendar":"Work",
                      "date":"2026-12-12", "from":"12:00", "to":"13:00", "repeat":"Never", "reminder":-1}

    def run_action(self, **options):
        return cal.handle(self.db, dict(self.event, **options), self.now)

    def test_crud_and_persistence(self):
        event, = self.run_action()
        key = event["localId"]
        with cal.connect() as other:
            self.assertEqual(cal.handle(other, {"action":"list"}, self.now), [event])
        updated, = self.run_action(id=key, summary="Updated", allDay=True)
        self.assertEqual(updated["summary"], "Updated")
        self.assertEqual(updated["end"], "2026-12-13T00:00:00")
        self.assertEqual(self.run_action(id=key, action="delete"), [])

    def test_series(self):
        events = self.run_action(repeat="Weekly")
        self.assertEqual(events[1]["start"], "2026-12-19T12:00:00")
        self.assertEqual(events[1]["originalDate"], "2026-12-12")
        self.assertTrue(any(e["start"].startswith("2027-02") for e in self.run_action(action="list", month="2027-02-01")))
        self.assertEqual(self.run_action(action="delete", id=events[0]["localId"]), [])

    def test_month_end_and_leap_day(self):
        self.assertFalse(cal.occurs(date(2026,1,31), date(2026,2,28), "Monthly"))
        self.assertTrue(cal.occurs(date(2024,2,29), date(2028,2,29), "Yearly"))
        self.assertFalse(cal.occurs(date(2026,2,1), date(2026,1,31), "Daily"))

    def test_reject_invalid(self):
        for changes in [{"summary":" "}, {"date":"2026-02-30"}, {"to":"09:00"}, {"reminder":42}]:
            with self.assertRaises(ValueError):
                self.run_action(**changes)
        self.assertEqual(self.run_action(action="list"), [])

    def test_reminder_once_per_occurrence(self):
        self.run_action(repeat="Daily", reminder=15)
        sent = []
        for day in (12,12,13):
            with self.db:
                cal.reminders(self.db, datetime(2026,12,day,11,45), lambda e: sent.append(e) or True)
        self.assertEqual(len(sent), 2)
