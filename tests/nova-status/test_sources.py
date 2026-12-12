"""AT-01 .. AT-05, AT-07: power, profile and system sources."""
import unittest

import fixtures as fx
from support import FakeRunner, TempCase
from novastatus.power import PowerSource
from novastatus.profile import ProfileSource, SWITCH_NEEDS_PPD
from novastatus.system import SystemSource


def read_power(root):
    source = PowerSource(root)
    source.start(0.0)
    return source.snapshot()


class TestPower(TempCase):
    def test_at01_laptop_energy_variant(self):  # AT-01
        self.copy_fixture("laptop")
        snap = read_power(self.root)
        self.assertTrue(snap["available"])
        self.assertIsNone(snap["error"])
        self.assertIs(snap["onAc"], False)
        battery = snap["batteries"][0]
        self.assertEqual(battery["id"], "BAT0")
        self.assertEqual((battery["percent"], battery["state"]), (50, "discharging"))
        self.assertEqual(battery["minutesRemaining"], 120)  # 30 Wh at 15 W
        self.assertEqual(snap["combinedPercent"], 50)

    def test_at01_charge_variant_and_charging(self):  # AT-01
        fx.add_battery(self.root, status="Charging", capacity=40,
                       charge=(2000000, 5000000), current=1500000)
        fx.add_ac(self.root, 1)
        snap = read_power(self.root)
        self.assertIs(snap["onAc"], True)
        battery = snap["batteries"][0]
        self.assertEqual(battery["state"], "charging")
        self.assertEqual(battery["minutesRemaining"], 120)  # 3 Ah to go at 1.5 A

    def test_at01_states_and_percent_from_energy(self):  # AT-01
        fx.add_battery(self.root, status="Not charging", capacity=None,
                       energy=(25, 100), power=10)
        snap = read_power(self.root)
        self.assertEqual(snap["batteries"][0]["state"], "not-charging")
        self.assertEqual(snap["batteries"][0]["percent"], 25)
        self.assertIsNone(snap["batteries"][0]["minutesRemaining"])
        self.assertIsNone(snap["onAc"])  # no mains device at all

    def test_at02_energy_weighted_and_mean(self):  # AT-02
        fx.add_battery(self.root, "BAT0", capacity=100, energy=(10000000, 10000000), power=1)
        fx.add_battery(self.root, "BAT1", capacity=0, energy=(0, 30000000), power=1)
        self.assertEqual(read_power(self.root)["combinedPercent"], 25)

    def test_at02_mean_without_energy(self):  # AT-02
        fx.add_battery(self.root, "BAT0", capacity=80)
        fx.add_battery(self.root, "BAT1", capacity=41)
        self.assertEqual(read_power(self.root)["combinedPercent"], 61)  # 60.5 rounds up

    def test_at03_desktop_unavailable(self):  # AT-03
        self.copy_fixture("desktop")
        snap = read_power(self.root)
        self.assertEqual(snap, {"available": False, "error": None})

    def test_at03_mouse_battery_ignored(self):  # AT-03
        fx.add_battery(self.root, "hidpp_battery_0", capacity=70, scope="Device")
        self.assertFalse(read_power(self.root)["available"])
        fx.add_battery(self.root, "BAT0", capacity=20)
        snap = read_power(self.root)
        self.assertEqual([b["id"] for b in snap["batteries"]], ["BAT0"])

    def test_at04_minutes_null_cases(self):  # AT-04
        cases = {
            "zero power": dict(energy=(30000000, 60000000), power=0),
            "missing power": dict(energy=(30000000, 60000000)),
            "over 48 h": dict(energy=(60000000, 60000000), power=1000000),
            "negative current": dict(charge=(1000000, 2000000), current=0),
        }
        for label, kwargs in cases.items():
            with self.subTest(label):
                root = self.tmp / label.replace(" ", "-")
                fx.add_battery(root, capacity=50, **kwargs)
                self.assertIsNone(read_power(root)["batteries"][0]["minutesRemaining"])

    def test_at04_exactly_48h_is_kept(self):  # AT-04
        fx.add_battery(self.root, capacity=50, energy=(48000000, 60000000), power=1000000)
        self.assertEqual(read_power(self.root)["batteries"][0]["minutesRemaining"], 2880)

    def test_garbage_values_do_not_break_other_batteries(self):
        fx.add_battery(self.root, "BAT0", capacity="abc")
        fx.add_battery(self.root, "BAT1", capacity=55)
        snap = read_power(self.root)
        self.assertEqual([b["id"] for b in snap["batteries"]], ["BAT1"])


PPD = {
    ("powerprofilesctl", "get"): (0, "balanced\n"),
    ("powerprofilesctl", "list"): (0, "  performance:\n    Driver: x\n\n* balanced:\n    Driver: y\n\n  power-saver:\n    Driver: z\n"),
}


class TestProfile(TempCase):
    def test_at05_platform_profile_maps_all_values(self):  # AT-05
        for raw, expected in (("low-power", "power-saver"), ("balanced", "balanced"),
                              ("performance", "performance")):
            with self.subTest(raw):
                fx.add_platform_profile(self.root, raw)
                source = ProfileSource(self.root)
                source.start(0.0)
                snap = source.snapshot()
                self.assertEqual(snap["active"], expected)
                self.assertEqual(snap["choices"], ["power-saver", "balanced", "performance"])

    def test_at05_ppd_path_and_reread_after_set(self):  # AT-05
        state = {"active": "balanced"}
        runner = FakeRunner({
            ("powerprofilesctl", "get"): lambda: (0, state["active"] + "\n"),
            ("powerprofilesctl", "list"): PPD[("powerprofilesctl", "list")],
            ("powerprofilesctl", "set", "performance"): lambda: (state.update(active="performance") or 0, ""),
        })
        source = ProfileSource(self.root, runner)
        source.start(0.0)
        self.assertEqual(source.snapshot()["active"], "balanced")
        ok, error = source.set_profile("performance", 1.0)
        self.assertEqual((ok, error), (True, None))
        self.assertEqual(source.snapshot()["active"], "performance")  # no 30 s wait
        self.assertIn(["powerprofilesctl", "set", "performance"], runner.calls)

    def test_at05_set_refused_with_only_platform_profile(self):  # AT-05
        fx.add_platform_profile(self.root, "balanced")
        runner = FakeRunner({})  # no powerprofilesctl
        source = ProfileSource(self.root, runner)
        source.start(0.0)
        self.assertEqual(source.set_profile("performance", 1.0), (False, SWITCH_NEEDS_PPD))
        self.assertEqual(SWITCH_NEEDS_PPD, "profile switching needs power-profiles-daemon")
        self.assertFalse(any(c[:2] == ["powerprofilesctl", "set"] for c in runner.calls))

    def test_at05_neither_source_unavailable(self):  # AT-05
        source = ProfileSource(self.root, FakeRunner({}))
        source.start(0.0)
        self.assertEqual(source.snapshot(), {"available": False, "error": None})

    def test_at05_invalid_value_never_reaches_runner(self):  # AT-05
        runner = FakeRunner(dict(PPD))
        source = ProfileSource(self.root, runner)
        source.start(0.0)
        for bad in ("turbo", "", "--help", "balanced; reboot", None):
            self.assertFalse(source.set_profile(bad, 1.0)[0])
        self.assertFalse(any(c[:2] == ["powerprofilesctl", "set"] for c in runner.calls))

    def test_unsupported_firmware_value_is_an_error_not_unavailable(self):
        fx.add_platform_profile(self.root, "cool")
        source = ProfileSource(self.root)
        source.start(0.0)
        self.assertFalse(source.snapshot()["available"])  # never worked
        self.assertIsNotNone(source.snapshot()["error"])


class TestSystem(TempCase):
    def test_at07_cpu_memory_from_fixtures(self):  # AT-07
        fx.set_proc(self.root, cpu=(100, 0, 100, 800, 0, 0, 0, 0),
                    total_kib=8 * 1024 * 1024, avail_kib=2 * 1024 * 1024)
        source = SystemSource(self.root)
        source.add_watcher(0.0)
        fx.set_proc(self.root, cpu=(200, 0, 200, 1500, 100, 0, 0, 0),
                    total_kib=8 * 1024 * 1024, avail_kib=2 * 1024 * 1024)
        source.refresh(3.0)
        snap = source.snapshot()
        # delta: total 1000, idle 700 + 100 -> 20 % busy
        self.assertEqual(snap["cpuPercent"], 20.0)
        self.assertEqual(snap["memoryPercent"], 75.0)
        self.assertEqual((snap["memoryUsedMiB"], snap["memoryTotalMiB"]), (6144, 8192))

    def test_at07_values_are_clamped_and_one_decimal(self):  # AT-07
        fx.set_proc(self.root, cpu=(0, 0, 0, 0, 0, 0, 0, 0), total_kib=3000000, avail_kib=1000000)
        source = SystemSource(self.root)
        source.add_watcher(0.0)
        fx.set_proc(self.root, cpu=(1, 0, 0, 2, 0, 0, 0, 0), total_kib=3000000, avail_kib=1000000)
        source.refresh(3.0)
        snap = source.snapshot()
        self.assertEqual(snap["cpuPercent"], 33.3)
        self.assertEqual(snap["memoryPercent"], 66.7)

    def temperature(self, *hwmons, thermal=()):
        root = self.tmp / f"t{len(list(self.tmp.iterdir()))}"
        fx.set_proc(root)
        for index, (chip, temps) in enumerate(hwmons):
            fx.add_hwmon(root, index, chip, temps)
        for index, (kind, milli) in enumerate(thermal):
            fx.write(root, f"sys/class/thermal/thermal_zone{index}/type", kind)
            fx.write(root, f"sys/class/thermal/thermal_zone{index}/temp", milli)
        source = SystemSource(root)
        source.add_watcher(0.0)
        snap = source.snapshot()
        return snap["temperatureC"], snap["temperatureSource"]

    def test_at07_temperature_preference_order(self):  # AT-07
        k10 = ("k10temp", [("Tccd1", 70000), ("Tctl", 61250)])
        core = ("coretemp", [("Core 0", 80000), ("Package id 0", 58000)])
        zen = ("zenpower", [("Tdie", 52000)])
        thermal = (("acpitz", 90000), ("x86_pkg_temp", 65000))
        self.assertEqual(self.temperature(core, zen, k10, thermal=thermal)[0], 61.2)  # k10temp wins
        self.assertEqual(self.temperature(zen, core, thermal=thermal)[0], 58.0)      # then coretemp
        self.assertEqual(self.temperature(zen, thermal=thermal)[0], 52.0)            # then zenpower
        value, source = self.temperature(("nvme", [("Composite", 40000)]), thermal=thermal)
        self.assertEqual((value, source), (90.0, "thermal/acpitz"))                   # hottest zone

    def test_at07_no_temperature_is_null(self):  # AT-07
        self.assertEqual(self.temperature(("nvme", [("Composite", 40000)])), (None, None))

    def test_at07_missing_meminfo_is_an_error(self):  # AT-07
        source = SystemSource(self.tmp / "nothing")
        source.add_watcher(0.0)
        snap = source.snapshot()
        self.assertFalse(snap["available"])
        self.assertTrue(snap["error"])


if __name__ == "__main__":
    unittest.main()
