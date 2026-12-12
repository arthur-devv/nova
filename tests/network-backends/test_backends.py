import json, os, stat, subprocess, sys, tempfile, time, unittest, shutil

HERE = os.path.dirname(os.path.abspath(__file__))
NET = os.path.normpath(os.path.join(HERE, "..", "..", "home/.config/hypr/scripts/quickshell/network"))
BT = os.path.join(NET, "bluetooth_state.py")
ETH = os.path.join(NET, "ethernet_state.py")

FAKE_BT = r'''#!/bin/sh
d="$FAKE_DIR"
echo "$*" >> "$d/log"
[ -f "$d/hang" ] && exec sleep 30
cmd="$1"; mac="$2"
case "$cmd" in
  show) [ -f "$d/show_rc" ] && { cat "$d/show.txt" 2>/dev/null; exit 1; }; cat "$d/show.txt";;
  devices) cat "$d/devices.txt";;
  info) [ -f "$d/info_$mac" ] || { echo "Device $mac not available"; exit 1; }; cat "$d/info_$mac";;
  *) [ -f "$d/after_${cmd}_$mac" ] && cp "$d/after_${cmd}_$mac" "$d/info_$mac"; exit 0;;
esac
'''
FAKE_NM = r'''#!/bin/sh
d="$FAKE_DIR"
echo "$*" >> "$d/log"
case "$*" in
  *"device show"*) cat "$d/show_$6" 2>/dev/null;;
  *) cat "$d/list.txt";;
esac
'''

def write(p, s, exe=False):
    with open(p, "w") as f:
        f.write(s)
    if exe:
        os.chmod(p, 0o755)

def info(name, paired, connected, icon=None, batt=None):
    s = "Device X\n\tName: %s\n\tAlias: %s\n\tPaired: %s\n\tTrusted: no\n\tConnected: %s\n" % (
        name, name, paired, connected)
    if icon: s += "\tIcon: %s\n" % icon
    if batt is not None: s += "\tBattery Percentage: 0x%02x (%d)\n" % (batt, batt)
    return s

SHOW_ON = "Controller 00:11:22:33:44:55 (public)\n\tPowered: yes\n"
SHOW_OFF = "Controller 00:11:22:33:44:55 (public)\n\tPowered: no\n"

class Base(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.bin = os.path.join(self.t, "bin"); os.mkdir(self.bin)
        self.d = os.path.join(self.t, "fake"); os.mkdir(self.d)
        self.sys = os.path.join(self.t, "sys"); os.mkdir(self.sys)
        write(os.path.join(self.bin, "bluetoothctl"), FAKE_BT, True)
        write(os.path.join(self.bin, "nmcli"), FAKE_NM, True)
    def tearDown(self):
        shutil.rmtree(self.t)
    def f(self, name, s): write(os.path.join(self.d, name), s)
    def log(self):
        p = os.path.join(self.d, "log")
        return open(p).read().splitlines() if os.path.exists(p) else []
    def run_cmd(self, script, *args, path=None, extra=None):
        env = {"PATH": path if path is not None else self.bin + ":/usr/bin:/bin",
               "HOME": self.t, "FAKE_DIR": self.d, "NOVA_SYSFS_NET": self.sys}
        env.update(extra or {})
        t = time.time()
        p = subprocess.run([sys.executable, "-I", script, *args], env=env, capture_output=True,
                           text=True, timeout=30)
        self.elapsed = time.time() - t
        return p
    def status(self, **kw):
        p = self.run_cmd(BT, "--status", **kw)
        self.assertEqual(p.returncode, 0, p.stderr)
        return json.loads(p.stdout)
    def devs(self, rows):
        self.f("devices.txt", "".join("Device %s %s\n" % (m, n) for m, n, _ in rows))
        for m, _, i in rows: self.f("info_" + m.upper(), i)

DEVKEYS = {"id", "mac", "name", "action", "battery", "icon"}
TOP = {"present", "power", "connected", "devices"}

class BluetoothTests(Base):
    def test_AT01_no_controller(self):
        self.f("show.txt", "No default controller available\n"); self.f("show_rc", "")
        r = self.status()
        self.assertEqual(r, {"present": False, "power": "off", "connected": [], "devices": []})
        self.f("show.txt", "No default controller available\n"); os.remove(os.path.join(self.d, "show_rc"))
        self.assertFalse(self.status()["present"])

    def standard(self):
        self.devs([
            ("aa:bb:cc:dd:ee:01", "Headset", info("Headset", "yes", "yes", "audio-headset", 85)),
            ("AA:BB:CC:DD:EE:02", "Mouse", info("Mouse", "yes", "no", "input-mouse")),
            ("AA:BB:CC:DD:EE:03", "zeta", info("zeta", "no", "no")),
            ("AA:BB:CC:DD:EE:04", "Alpha", info("Alpha", "no", "no")),
            ("AA:BB:CC:DD:EE:05", "AA-BB-CC-DD-EE-05", info("AA-BB-CC-DD-EE-05", "no", "no")),
        ])

    def test_AT02_shapes(self):
        self.f("show.txt", SHOW_ON); self.standard()
        r = self.status()
        self.assertEqual(r["power"], "on"); self.assertTrue(r["present"])
        self.assertEqual(r["connected"], [{"id": "AA:BB:CC:DD:EE:01", "mac": "AA:BB:CC:DD:EE:01",
            "name": "Headset", "action": "Connect", "battery": 85, "icon": "\U000f02cb"}])
        self.assertEqual([(d["name"], d["action"]) for d in r["devices"]],
                         [("Mouse", "Connect"), ("Alpha", "Pair"), ("zeta", "Pair")])
        self.assertEqual(r["devices"][0]["icon"], "\U000f037d")
        self.assertNotIn("battery", r["devices"][0])
        macs = [d["mac"] for d in r["connected"] + r["devices"]]
        self.assertEqual(len(macs), len(set(macs)))
        self.assertTrue(all(m == m.upper() for m in macs))

    def test_AT03_power_off(self):
        self.f("show.txt", SHOW_OFF); self.standard()
        r = self.status()
        self.assertEqual(r["power"], "off"); self.assertEqual(r["connected"], [])
        self.assertEqual([d["name"] for d in r["devices"]], ["Headset", "Mouse"])

    def test_AT04_odd_name(self):
        self.f("show.txt", SHOW_ON)
        name = 'Q"uo\\te é中\x01\x07\x1b[31m\x85'
        self.devs([("AA:BB:CC:DD:EE:01", "x", info(name, "yes", "no"))])
        p = self.run_cmd(BT, "--status"); r = json.loads(p.stdout)
        self.assertEqual(r["devices"][0]["name"], 'Q"uo\\te é中[31m')

    def test_AT05_invalid_mac(self):
        for bad in ["", "AA:BB", "AA:BB:CC:DD:EE:GG", "AA:BB:CC:DD:EE:FF;x", "-h"]:
            for flag in ["--connect", "--pair-connect", "--disconnect"]:
                p = self.run_cmd(BT, flag, bad)
                self.assertEqual(p.returncode, 2, (flag, bad))
        self.assertEqual(self.run_cmd(BT, "--status", "x").returncode, 2)
        self.assertEqual(self.run_cmd(BT).returncode, 2)
        self.assertEqual(self.run_cmd(BT, "--connect").returncode, 2)
        self.assertEqual(self.run_cmd(BT, "--connect", "AA:BB:CC:DD:EE:FF", "x").returncode, 2)
        self.assertEqual(self.log(), [])

    MAC = "AA:BB:CC:DD:EE:01"
    def setup_dev(self, paired, connected):
        self.f("info_" + self.MAC, info("Dev", paired, connected))

    def test_AT06_connect(self):
        self.setup_dev("yes", "no")
        self.f("after_connect_" + self.MAC, info("Dev", "yes", "yes"))
        p = self.run_cmd(BT, "--connect", self.MAC.lower())
        self.assertEqual((p.returncode, p.stdout), (0, ""))
        self.assertIn("connect " + self.MAC, self.log())
        self.setup_dev("yes", "no"); os.remove(os.path.join(self.d, "after_connect_" + self.MAC))
        p = self.run_cmd(BT, "--connect", self.MAC)
        self.assertEqual(p.returncode, 1); self.assertEqual(p.stdout, "")
        self.assertEqual(len(p.stderr.strip().splitlines()), 1)

    def test_AT07_pair_connect(self):
        self.setup_dev("no", "no")
        self.f("after_pair_" + self.MAC, info("Dev", "yes", "no"))
        self.f("after_connect_" + self.MAC, info("Dev", "yes", "yes"))
        p = self.run_cmd(BT, "--pair-connect", self.MAC)
        self.assertEqual((p.returncode, p.stdout), (0, ""), p.stderr)
        acts = [l.split()[0] for l in self.log() if l.split()[0] in ("pair", "trust", "connect")]
        self.assertEqual(acts, ["pair", "trust", "connect"])
        open(os.path.join(self.d, "log"), "w").close()
        self.setup_dev("yes", "no")
        p = self.run_cmd(BT, "--pair-connect", self.MAC)
        self.assertEqual(p.returncode, 0)
        acts = [l.split()[0] for l in self.log() if l.split()[0] in ("pair", "trust", "connect")]
        self.assertEqual(acts, ["trust", "connect"])
        # pairing fails
        self.setup_dev("no", "no"); os.remove(os.path.join(self.d, "after_pair_" + self.MAC))
        self.assertEqual(self.run_cmd(BT, "--pair-connect", self.MAC).returncode, 1)
        # unknown device
        os.remove(os.path.join(self.d, "info_" + self.MAC))
        self.assertEqual(self.run_cmd(BT, "--pair-connect", self.MAC).returncode, 1)

    def test_AT08_disconnect(self):
        self.setup_dev("yes", "yes")
        self.f("after_disconnect_" + self.MAC, info("Dev", "yes", "no"))
        self.assertEqual(self.run_cmd(BT, "--disconnect", self.MAC).returncode, 0)
        self.setup_dev("yes", "yes"); os.remove(os.path.join(self.d, "after_disconnect_" + self.MAC))
        p = self.run_cmd(BT, "--disconnect", self.MAC)
        self.assertEqual(p.returncode, 1); self.assertEqual(len(p.stderr.strip().splitlines()), 1)

    def test_AT09_missing_and_hang(self):
        empty = os.path.join(self.t, "empty"); os.mkdir(empty)
        p = self.run_cmd(BT, "--status", path=empty)
        self.assertEqual(p.returncode, 0)
        self.assertEqual(json.loads(p.stdout), {"error": "Bluetooth is not available"})
        self.assertEqual(self.run_cmd(BT, "--connect", self.MAC, path=empty).returncode, 1)
        write(os.path.join(self.d, "hang"), "")
        p = self.run_cmd(BT, "--status", extra={"NOVA_NET_TIMEOUT": "1"})
        self.assertEqual(p.returncode, 0); self.assertIn("error", json.loads(p.stdout))
        self.assertLess(self.elapsed, 5)
        p = self.run_cmd(BT, "--connect", self.MAC, extra={"NOVA_NET_TIMEOUT": "1"})
        self.assertEqual(p.returncode, 1); self.assertLess(self.elapsed, 5)
        self.assertNotIn("Traceback", p.stderr)

    def test_AT14_bt_keys(self):
        self.f("show.txt", SHOW_ON); self.standard()
        r = self.status()
        self.assertEqual(set(r), TOP)
        for d in r["connected"] + r["devices"]:
            self.assertTrue({"id", "mac", "name", "action"} <= set(d) <= DEVKEYS)

LIST_ETH = "enp1s0:ethernet:connected:Office\nwlan0:wifi:connected:Home\nlo:loopback:unmanaged:--\n"
ETHKEYS = {"present", "device", "connected", "connectionState", "carrier"}

class EthernetTests(Base):
    def car(self, dev, v): 
        os.makedirs(os.path.join(self.sys, dev), exist_ok=True)
        write(os.path.join(self.sys, dev, "carrier"), v)
    def eth(self):
        p = self.run_cmd(ETH); self.assertEqual(p.returncode, 0, p.stderr)
        r = json.loads(p.stdout); self.assertEqual(set(r), ETHKEYS); return r

    def test_AT10_connected(self):
        self.f("list.txt", LIST_ETH); self.f("show_enp1s0", "IP4.ADDRESS[1]:192.0.2.10/24\n"); self.car("enp1s0", "1\n")
        r = self.eth()
        self.assertEqual(r["connected"], {"id": "enp1s0", "device": "enp1s0", "name": "Office", "ip": "192.0.2.10"})
        self.assertEqual((r["connectionState"], r["carrier"], r["present"], r["device"]), ("connected", True, True, "enp1s0"))

    def test_AT11_states(self):
        self.f("list.txt", "enp1s0:ethernet:disconnected:--\n"); self.car("enp1s0", "0\n")
        r = self.eth()
        self.assertEqual((r["connected"], r["connectionState"], r["carrier"]), (None, "disconnected", False))
        self.f("list.txt", "enp1s0:ethernet:connecting (getting IP configuration):Office\n")
        self.assertEqual(self.eth()["connectionState"], "connecting")
        self.f("list.txt", "enp1s0:ethernet:unmanaged:--\n")
        r = self.eth()
        self.assertEqual((r["present"], r["device"], r["connectionState"], r["carrier"]), (False, None, "unavailable", None))
        # no ip, no name, unreadable carrier
        self.f("list.txt", "enp1s0:ethernet:connected:--\n"); self.f("show_enp1s0", ""); os.remove(os.path.join(self.sys, "enp1s0", "carrier"))
        r = self.eth()
        self.assertEqual((r["connected"]["name"], r["connected"]["ip"], r["carrier"]), ("Wired connection", "No IP", None))

    def test_AT12_second_chosen(self):
        self.f("list.txt", "eth0:ethernet:disconnected:--\neth1:ethernet:connected:Lab\n")
        self.f("show_eth1", "IP4.ADDRESS[1]:198.51.100.7/24\n")
        r = self.eth(); self.assertEqual(r["device"], "eth1"); self.assertEqual(r["connected"]["ip"], "198.51.100.7")

    def test_AT13_missing_and_args(self):
        empty = os.path.join(self.t, "empty"); os.mkdir(empty)
        p = self.run_cmd(ETH, path=empty)
        self.assertEqual((p.returncode, json.loads(p.stdout)), (0, {"error": "NetworkManager is not available"}))
        self.assertEqual(self.run_cmd(ETH, "x").returncode, 2)

    def test_AT14_eth_keys(self):
        self.f("list.txt", LIST_ETH); self.assertEqual(set(self.eth()), ETHKEYS)

class StaticTests(unittest.TestCase):
    def test_AT15_static(self):
        import re
        for p in (BT, ETH):
            src = open(p).read()
            self.assertTrue(src.startswith("#!/usr/bin/env python3\n"))
            self.assertTrue(os.stat(p).st_mode & stat.S_IXUSR)
            code = "\n".join(l for l in src.splitlines() if not l.strip().startswith("#"))
            for bad in (r"shell\s*=\s*True", r"os\.system", r"\beval\s*\(", r"\bexec\s*\("):
                self.assertIsNone(re.search(bad, code), (p, bad))

if __name__ == "__main__":
    unittest.main()
