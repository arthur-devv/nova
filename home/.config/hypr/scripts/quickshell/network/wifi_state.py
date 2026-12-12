#!/usr/bin/env python3
"""Read Wi-Fi state without rescanning or caching stale IP addresses."""
import glob
import json
import os
import subprocess


def fields(line):
    result, value, escaped = [], '', False
    for ch in line:
        if escaped:
            value += ch
            escaped = False
        elif ch == '\\':
            escaped = True
        elif ch == ':':
            result.append(value)
            value = ''
        else:
            value += ch
    if escaped:
        value += '\\'
    return result + [value]


def run(*args):
    return subprocess.check_output(args, text=True, stderr=subprocess.DEVNULL,
                                   timeout=4, env=dict(os.environ, LC_ALL='C')).strip()


def networks(raw):
    connected, found = None, {}
    for line in raw.splitlines():
        row = fields(line)
        if len(row) != 4 or not row[1]:
            continue
        active, ssid, signal, security = row
        try:
            strength = int(signal)
        except ValueError:
            continue
        icon = '󰤨' if strength >= 80 else '󰤥' if strength >= 60 else '󰤢' if strength >= 40 else '󰤟' if strength >= 20 else '󰤯'
        item = dict(id=ssid, ssid=ssid, signal=str(strength), security=security, icon=icon)
        if active == 'yes':
            connected = dict(item, ip='No IP', freq='Unknown')
        if ssid not in found or strength > int(found[ssid]['signal']):
            found[ssid] = item
    if connected:
        found.pop(connected['ssid'], None)
    return connected, sorted(found.values(), key=lambda e: -int(e['signal']))[:24]


def main():
    present = bool(glob.glob('/sys/class/net/*/wireless'))
    result = dict(present=present, power='off', connected=None, networks=[])
    if not present:
        return result
    try:
        result['power'] = 'on' if run('nmcli', 'radio', 'wifi') == 'enabled' else 'off'
        if result['power'] == 'off':
            return result
        result['connected'], result['networks'] = networks(run('nmcli', '-t', '-f', 'ACTIVE,SSID,SIGNAL,SECURITY', 'device', 'wifi', 'list', '--rescan', 'no'))
        if result['connected']:
            devices = [fields(line) for line in run('nmcli', '-t', '-f', 'DEVICE,TYPE,STATE', 'device').splitlines()]
            iface = next((d[0] for d in devices if len(d) == 3 and d[1] == 'wifi' and d[2] == 'connected'), None)
            if iface:
                result["connected"]["device"] = iface
                ips = run('nmcli', '-g', 'IP4.ADDRESS', 'device', 'show', iface).splitlines()
                result['connected']['ip'] = ips[0].split('/')[0] if ips else 'No IP'
                try:
                    for line in run('iw', 'dev', iface, 'link').splitlines():
                        if line.strip().startswith('freq:'):
                            result['connected']['freq'] = line.split(':', 1)[1].strip() + ' MHz'
                except (OSError, subprocess.SubprocessError):
                    pass
    except (OSError, subprocess.SubprocessError):
        result['error'] = 'Wi-Fi status unavailable. Try again.'
    return result


if __name__ == '__main__':
    print(json.dumps(main(), ensure_ascii=False))
