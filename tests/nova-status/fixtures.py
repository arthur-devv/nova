"""Builders for /sys and /proc fixture trees (used under NOVA_STATUS_ROOT)."""
from pathlib import Path


def write(root, rel, text):
    path = Path(root) / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(str(text) + "\n")


def add_battery(root, name="BAT0", *, status="Discharging", capacity=50, energy=None,
                charge=None, power=None, current=None, scope=None):
    base = f"sys/class/power_supply/{name}"
    write(root, f"{base}/type", "Battery")
    write(root, f"{base}/status", status)
    if capacity is not None:
        write(root, f"{base}/capacity", capacity)
    if energy:
        write(root, f"{base}/energy_now", energy[0])
        write(root, f"{base}/energy_full", energy[1])
    if charge:
        write(root, f"{base}/charge_now", charge[0])
        write(root, f"{base}/charge_full", charge[1])
    if power is not None:
        write(root, f"{base}/power_now", power)
    if current is not None:
        write(root, f"{base}/current_now", current)
    if scope:
        write(root, f"{base}/scope", scope)


def add_ac(root, online=1, name="AC"):
    write(root, f"sys/class/power_supply/{name}/type", "Mains")
    write(root, f"sys/class/power_supply/{name}/online", online)


def set_proc(root, cpu=(100, 0, 50, 850, 0, 0, 0, 0), total_kib=16000000, avail_kib=4000000):
    write(root, "proc/stat", "cpu  " + " ".join(map(str, cpu)) + "\ncpu0 1 2 3 4 5 6 7 8")
    write(root, "proc/meminfo",
          f"MemTotal:       {total_kib} kB\nMemFree:        1 kB\nMemAvailable:   {avail_kib} kB")


def add_hwmon(root, index, chip, temps):
    """temps: list of (label or None, millidegrees)."""
    base = f"sys/class/hwmon/hwmon{index}"
    write(root, f"{base}/name", chip)
    for n, (label, milli) in enumerate(temps, 1):
        write(root, f"{base}/temp{n}_input", milli)
        if label:
            write(root, f"{base}/temp{n}_label", label)


def add_platform_profile(root, value, choices="low-power balanced performance"):
    write(root, "sys/firmware/acpi/platform_profile", value)
    write(root, "sys/firmware/acpi/platform_profile_choices", choices)


def laptop(root):
    add_battery(root, energy=(30000000, 60000000), power=15000000, capacity=50)
    add_ac(root, 0)
    set_proc(root)
    add_hwmon(root, 0, "coretemp", [("Package id 0", 55000)])
    add_platform_profile(root, "balanced")
    return root


def desktop(root):
    set_proc(root)
    add_hwmon(root, 0, "k10temp", [("Tctl", 41500)])
    return root


if __name__ == "__main__":  # regenerate the static fixture trees
    import shutil, sys
    out = Path(sys.argv[1])
    for name, build in (("laptop", laptop), ("desktop", desktop)):
        shutil.rmtree(out / name, ignore_errors=True)
        build(out / name)
