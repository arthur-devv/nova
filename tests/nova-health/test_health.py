"""Tests for Nova Health (novahealth.py) with a fake command runner."""
import io
import json
import os
import sys
import tempfile
import unittest
from unittest.mock import patch
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "home/.local/lib/nova"))
import novahealth as nh  # noqa: E402


class FakeRunner:
    def __init__(self, answers=None, have=("paccache", "checkupdates", "yay", "flatpak", "busctl")):
        self.answers = answers or {}
        self.have = set(have)
        self.calls = []

    def run(self, argv, timeout=30, env=None):
        self.calls.append(list(argv))
        key = " ".join(argv)
        for prefix, answer in self.answers.items():
            if key.startswith(prefix):
                return answer
        return 1, "", ""

    def which(self, name):
        return f"/usr/bin/{name}" if name in self.have else None


class Stat:
    def __init__(self, total, free):
        self.f_frsize, self.f_blocks, self.f_bfree, self.f_bavail = 1, total, free, free


class T(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        os.environ["XDG_STATE_HOME"] = self.tmp.name + "/state"
        os.environ["XDG_CACHE_HOME"] = self.tmp.name + "/cache"
        os.environ["XDG_DATA_HOME"] = self.tmp.name + "/data"
        os.environ.pop("XDG_RUNTIME_DIR", None)

    def tearDown(self):
        self.tmp.cleanup()

    def test_disks_and_levels(self):
        mounts = ("/dev/a / ext4 rw 0 0\n/dev/a /home ext4 rw 0 0\n/dev/b /data xfs rw 0 0\n"
                  "tmpfs /tmp tmpfs rw 0 0\n/dev/c /boot/efi vfat rw 0 0\n/dev/d /small ext4 rw 0 0\n")
        sizes = {"/": Stat(1000 * 1024 ** 3, 100 * 1024 ** 3), "/data": Stat(100 * 1024 ** 3, 2 * 1024 ** 3),
                 "/small": Stat(10 ** 6, 10 ** 5)}
        disks = nh.check_disks(mounts, statvfs=lambda m: sizes[m])
        self.assertEqual([d["mount"] for d in disks], ["/", "/data"])  # same device once, no tmpfs/boot/tiny
        issues = nh.disk_issues(disks)
        self.assertEqual([(i["id"], i["level"]) for i in issues], [("disk:/", "warn"), ("disk:/data", "critical")])
        self.assertIn("Your main drive is 90% full", issues[0]["title"])
        self.assertEqual(issues[0]["actions"], [])
        self.assertEqual(nh.disk_issues(disks, has_cleanup=True)[0]["actions"][0]["id"], "open-space")
        self.assertEqual(nh.disk_issues([dict(disks[0], percent=40.0, free=600 * 1024 ** 3)]), [])

    def test_updates_parse_cache_and_issue(self):
        r = FakeRunner({"checkupdates": (0, "linux 7.3.5-1 -> 7.3.6-1\nfirefox 1 -> 2\nbad line\n", ""),
                        "yay -Qua": (0, "some-aur 1.0 -> 1.1\n", ""),
                        "flatpak remote-ls": (0, "org.x.App\t2.0\tstable\norg.x.Platform\t\t25.08\n", "")})
        cache = Path(self.tmp.name) / "u.json"
        u = nh.check_updates(r, cache, now=1000)
        self.assertEqual([x["name"] for x in u["pacman"]], ["linux", "firefox"])
        self.assertEqual(u["aur"][0]["new"], "1.1")
        self.assertEqual([(x["name"], x["new"]) for x in u["flatpak"]],
                         [("org.x.App", "2.0"), ("org.x.Platform", "25.08")])  # no version: branch
        n = len(r.calls)
        nh.check_updates(r, cache, now=1000 + 60)  # cached: no new commands
        self.assertEqual(len(r.calls), n)
        nh.check_updates(r, cache, now=1000 + nh.UPDATE_TTL + 1)
        self.assertGreater(len(r.calls), n)
        issue = nh.update_issues(u)[0]
        self.assertEqual(issue["level"], "warn")  # kernel included
        self.assertIn("5 software updates", issue["title"])
        self.assertEqual(nh.update_issues({"pacman": [], "aur": [], "flatpak": []}), [])
        # no updates at all: checkupdates exits 2, which is not an error
        r2 = FakeRunner({"checkupdates": (2, "", "")}, have=("checkupdates",))
        self.assertEqual(nh.check_updates(r2, Path(self.tmp.name) / "v.json", now=5)["errors"], [])

    def test_services(self):
        r = FakeRunner({"systemctl --failed": (0, "bad.service loaded failed failed Bad\n", ""),
                        "systemctl --user --failed": (0, "x;rm -rf.service failed\nmine.service loaded failed failed M\n", "")})
        found = nh.check_services(r)
        self.assertEqual(found, [{"unit": "bad.service", "scope": "system"}, {"unit": "mine.service", "scope": "user"}])
        issues = nh.service_issues(found)
        self.assertTrue(issues[0]["actions"][1]["root"])
        self.assertFalse(issues[1]["actions"][1]["root"])
        self.assertIn("bad", issues[0]["title"])

    def test_restart(self):
        with tempfile.TemporaryDirectory() as mods:
            r = FakeRunner({"uname -r": (0, "7.3.6-arch1-2\n", "")})
            self.assertTrue(nh.check_restart(r, mods)["needed"])
            os.mkdir(os.path.join(mods, "7.3.6-arch1-2"))
            self.assertFalse(nh.check_restart(r, mods)["needed"])

    def test_drives(self):
        path = "/org/freedesktop/UDisks2/drives/D1"
        def prop(v): return (0, json.dumps({"type": "x", "data": v}), "")
        r = FakeRunner({"busctl --system --json=short tree": (0, json.dumps([path]), ""),
                        f"busctl --system --json=short get-property org.freedesktop.UDisks2 {path} org.freedesktop.UDisks2.Drive Model": prop("Disk One"),
                        f"busctl --system --json=short get-property org.freedesktop.UDisks2 {path} org.freedesktop.UDisks2.NVMe.Controller SmartCriticalWarning": prop(["spare"]),
                        f"busctl --system --json=short get-property org.freedesktop.UDisks2 {path} org.freedesktop.UDisks2.NVMe.Controller SmartTemperature": prop(315)})
        drives = nh.check_drives(r)
        self.assertEqual(drives[0]["temperatureC"], 42)
        issue = nh.drive_issues(drives)[0]
        self.assertEqual(issue["level"], "critical")
        self.assertIn("spare space is running out", issue["detail"])

    def test_space_and_safe_actions(self):
        home = Path(self.tmp.name) / "home"
        (Path(os.environ["XDG_CACHE_HOME"]) / "thumbnails").mkdir(parents=True)
        trash = Path(os.environ["XDG_DATA_HOME"]) / "Trash"
        (trash / "files").mkdir(parents=True)
        (trash / "files" / "old.txt").write_text("x")
        old = Path(self.tmp.name) / "old.pkg.tar.zst"
        with old.open("wb") as f:
            f.truncate(900000000)
        r = FakeRunner({"/usr/bin/paccache -dvv -k1": (0, f"==> Candidate packages:\n{old}\n", ""),
                        "du -sb -- " + os.environ["XDG_CACHE_HOME"] + "/thumbnails": (0, "60000000\t/x\n", ""),
                        "du -sb -- " + str(trash): (0, "10\t/x\n", ""),
                        "journalctl --disk-usage": (0, "Archived and active journals take up 2.0G in the file system.", ""),
                        "pacman -Qdtq": (0, "libold\nbad;name\n", ""),
                        "pacman -Qi": (0, "Installed Size  : 100.00 MiB\n", "")})
        items = nh.check_space(r, home=home)
        ids = [i["id"] for i in items]
        self.assertEqual(ids, ["journal", "pkg-cache", "orphans", "user-cache"])  # largest first, tiny trash hidden
        self.assertEqual(items[2]["packages"], ["libold"])
        self.assertTrue(items[0]["action"]["root"])
        res = nh.do_action("empty-trash", [], runner=r, home=home)
        self.assertTrue(res["ok"])
        self.assertEqual(list((trash / "files").iterdir()), [])

    def test_package_cache_only_counts_removable_files_once(self):
        cache = Path(self.tmp.name) / "package cache"
        cache.mkdir()
        old, removed, kept = (cache / name for name in ("old", "removed", "kept"))
        for path, size in ((old, 60000000), (removed, 70000000), (kept, 5200000000)):
            with path.open("wb") as f:
                f.truncate(size)
        r = FakeRunner({
            "/usr/bin/paccache -dvv -k1": (0, f"==> Candidates:\n{old}\n{cache}/gone\n", ""),
            "/usr/bin/paccache -dvv -uk0": (0, f"{old}\n{removed}\n==> finished\n", ""),
            "du -sb -- /var/cache/pacman/pkg": (0, "5200000000 /cache", ""),
        })
        with patch.object(nh.os.path, "isdir", return_value=True):
            self.assertEqual(nh.check_space(r)[0]["bytes"], 130000000)
            for rule in ("-k1", "-uk0"):
                r.answers["/usr/bin/paccache -dvv " + rule] = (0, "==> no candidates", "")
            self.assertEqual(nh.check_space(r), [])
        self.assertTrue(kept.exists())
        self.assertFalse(any(call[0] == "pkexec" for call in r.calls))

    def test_package_cache_second_pass_cancelled(self):
        r = FakeRunner({"pkexec /usr/bin/paccache -r -k1": (0, "done", ""),
                        "pkexec /usr/bin/paccache -r -uk0": (126, "", "Cancelled")})
        result = nh.do_action("clean-pkg-cache", [], runner=r)
        self.assertFalse(result["ok"])
        self.assertEqual(result["message"], "Cancelled.")

    def test_root_actions_use_pkexec_and_cancel(self):
        r = FakeRunner({"pkexec /usr/bin/journalctl": (126, "", "Error executing command as another user: Not authorized")})
        res = nh.do_action("vacuum-journal", [], runner=r)
        self.assertEqual(r.calls[0][:2], ["pkexec", "/usr/bin/journalctl"])
        self.assertEqual(res["message"], "Cancelled.")
        r = FakeRunner({"pacman -Qdtq": (0, "liba\n", ""), "pkexec": (0, "", "")})
        self.assertTrue(nh.do_action("remove-orphans", [], runner=r)["ok"])
        self.assertEqual(r.calls[-1], ["pkexec", "/usr/bin/pacman", "-Rns", "--noconfirm", "liba"])
        # service names are checked before they reach a command
        self.assertFalse(nh.do_action("restart-service", ["x; reboot"], runner=r)["ok"])
        r = FakeRunner({"systemctl --user restart": (0, "", "")})
        self.assertTrue(nh.do_action("restart-service", ["a.service", "--user"], runner=r)["ok"])
        self.assertEqual(r.calls[-1], ["systemctl", "--user", "restart", "a.service"])
        self.assertFalse(nh.do_action("no-such", [], runner=r)["ok"])

    def test_notify_once_and_when_worse(self):
        r = FakeRunner()
        rep = {"issues": [nh.issue("disk:/", "warn", "T", "D"), nh.issue("updates", "info", "U", "D")]}
        self.assertEqual(nh.notify(rep, r, now=100), ["disk:/"])
        self.assertEqual(nh.notify(rep, r, now=200), [])  # same level: quiet
        rep["issues"][0]["level"] = "critical"
        self.assertEqual(nh.notify(rep, r, now=300), ["disk:/"])  # worse: again
        sends = [c for c in r.calls if c[0] == "notify-send"]
        self.assertEqual(len(sends), 2)
        self.assertNotIn("U", [c[-2] for c in sends])  # info level never notifies


class StatusSourceTest(unittest.TestCase):
    """The bar reads the last report through nova-status (novastatus/health.py)."""

    def test_reads_report(self):
        from novastatus.health import HealthSource
        with tempfile.TemporaryDirectory() as d:
            path = Path(d) / "report.json"
            src = HealthSource(path)
            src.refresh(0)
            self.assertFalse(src.snapshot()["available"])  # no report yet
            path.write_text(json.dumps({"generated": 5, "overall": "warn", "issues": [
                {"level": "info", "title": "x"}, {"level": "warn", "title": "Your main drive is 91% full"}]}))
            src.refresh(1)
            snap = src.snapshot()
            self.assertEqual((snap["available"], snap["overall"], snap["count"], snap["headline"], snap["generated"]),
                             (True, "warn", 1, "Your main drive is 91% full", 5))
            path.write_text(json.dumps({"overall": "bogus", "issues": "nope"}))
            src.refresh(2)
            self.assertEqual((src.snapshot()["overall"], src.snapshot()["count"]), ("ok", 0))
            path.write_text("[1]")
            src.refresh(3)
            self.assertEqual(src.snapshot()["overall"], "ok")  # keeps the last good value, reports the error
            self.assertTrue(src.snapshot()["error"])


class UpdateProgressTest(unittest.TestCase):
    def test_live_terminal_and_parallel_totals(self):
        output = io.StringIO()
        command = [sys.executable, "-c",
                   "import os; assert os.isatty(1); print('\\033[1F Total (3/5) 63 MiB 2 MiB/s 00:18 [###--] 63%\\r"
                   "other 10 MiB 2 MiB/s 00:00 [#####] 100%')"]
        self.assertEqual(nh.stream_pacman(command, output), 0)
        rows = ["Total Download Size: 100 MiB", ":: Retrieving packages..."]
        self.assertNotIn("percent", nh.update_progress(rows))
        progress = nh.update_progress(rows + output.getvalue().splitlines())
        self.assertEqual(progress, dict(stage="Downloading packages", detail="3 of 5 packages",
                                        amount="63 MiB", total="100 MiB", percent=63,
                                        rate="2 MiB/s", eta="00:18"))

    def test_percentage_and_fill_agree(self):
        import shutil
        import subprocess
        with tempfile.TemporaryDirectory() as d:
            home = Path(d)
            runtime = home / "run"
            runtime.mkdir(mode=0o700)
            shell = home / "shell"
            shutil.copytree(ROOT / "home/.config/hypr/scripts/quickshell", shell)
            fake = home / ".local/bin/nova-health"
            fake.parent.mkdir(parents=True)
            fake.write_text('#!/bin/sh\necho \'{"running":true,"lines":[],"progress":{"percent":63}}\'\n')
            fake.chmod(0o755)
            entry = shell / "Test.qml"
            entry.write_text("""
import QtQuick
import Quickshell
import "premium" as Premium
ShellRoot {
    Window { id: win;
        width: 690; height: 420; visible: true
        Premium.HealthPage { id: page; anchors.fill: parent; activeMode: "updates" }
        function find(item, name) {
            if (item.objectName === name) return item
            for (let child of item.children) {
                let result = find(child, name)
                if (result) return result
            }
            return null
        }
        Timer {
            running: true; repeat: true; interval: 50
            onTriggered: {
                if (!page.updating) return
                const fill = win.find(page, "measuredFill")
                const label = win.find(page, "measuredPercent")
                if (!fill || !label || fill.parent.width <= 0) return
                if (label.visible && label.text === "63%" && fill.visible &&
                        Math.abs(fill.width / fill.parent.width - 0.63) < 0.001)
                    console.log("PASS measured progress")
                Qt.quit()
            }
        }
    }
}
""")
            env = dict(PATH=os.environ["PATH"], HOME=d, XDG_RUNTIME_DIR=str(runtime),
                       QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software")
            result = subprocess.run(["quickshell", "-n", "-p", str(entry)], env=env,
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=15)
            self.assertIn("PASS measured progress", result.stdout)

    def test_install_and_hooks(self):
        self.assertEqual(nh.update_progress(["( 3/10) upgrading test 50%"])["percent"], 25)
        self.assertEqual(nh.update_progress([":: Running post-transaction hooks...",
                                             "( 9/20) Updating caches..."])["percent"], 40)
        with tempfile.TemporaryDirectory() as d:
            log = Path(d) / "pacman.log"
            log.write_text("[PACMAN] Running '/usr/bin/pacman -Syu --noconfirm'\\n"
                           "[ALPM] transaction started\\n[ALPM] upgraded test\\n")
            self.assertEqual(nh.installed_progress(["Packages (4)"], log)["percent"], 25)

    def test_flatpak_counts_only_deployed_items(self):
        with tempfile.TemporaryDirectory() as d:
            sd = Path(d)
            nh.write_json(sd / "updates.json", {"flatpak": [{"name": "one"}, {"name": "two"}]})
            rows = ["NOVA-UPDATE-START 1234", "Updating app/one/x86_64/stable",
                    "Installing runtime/extra/x86_64/1"]
            with patch.object(nh.subprocess, "check_output", return_value="deploy update\tone\tstable\n"):
                self.assertEqual(nh.flatpak_progress(sd, rows)["percent"], 33)

    def test_flatpak_failure_is_not_success(self):
        log = io.StringIO()
        with patch.object(nh, "stream_pacman", return_value=0), \
             patch.object(nh.shutil, "which", return_value="/usr/bin/flatpak"), \
             patch.object(nh.subprocess, "Popen") as command:
            command.return_value.stdout = []
            command.return_value.wait.return_value = 1
            self.assertEqual(nh.run_update(log), 1)
        self.assertIn("NOVA-UPDATE-FAILED flatpak", log.getvalue())
        self.assertNotIn("NOVA-UPDATE-DONE", log.getvalue())


class UpdateLockTest(unittest.TestCase):
    def test_one_update_at_a_time(self):
        with tempfile.TemporaryDirectory() as d:
            sd = Path(d)
            self.assertFalse(nh.update_running(sd))
            held = nh.update_lock(sd)
            self.assertTrue(nh.update_running(sd))
            self.assertEqual(nh.run_logged_update(sd), 3)  # refused while one runs
            self.assertEqual(nh.update_state(sd)["result"], "")  # running: no result yet
            held.close()
            self.assertFalse(nh.update_running(sd))
            log = sd / "update.log"
            self.assertEqual(nh.update_state(sd), {"running": False, "result": "", "lines": [], "changed": 0, "progress": {}})
            log.write_text("$ pkexec pacman -Syu\nupgrading x\n\nNOVA-UPDATE-DONE\n")
            st = nh.update_state(sd)
            self.assertEqual((st["result"], st["lines"]), ("done", ["$ pkexec pacman -Syu", "upgrading x"]))
            self.assertGreater(st["changed"], 0)
            log.write_text("$ pkexec pacman -Syu\nError executing command as another user: Request dismissed\n"
                           "\nNOVA-UPDATE-FAILED 126\n")
            self.assertEqual(nh.update_state(sd)["result"], "cancelled")
            log.write_text("$ pkexec pacman -Syu\nupgrading x\n")  # stopped without a marker
            self.assertEqual(nh.update_state(sd)["result"], "failed")


if __name__ == "__main__":
    unittest.main()
