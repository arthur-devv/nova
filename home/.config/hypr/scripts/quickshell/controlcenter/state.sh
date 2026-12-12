#!/usr/bin/env bash
set +e

wifi="unknown"
ssid=""
wifi_present="unknown"
ethernet="unknown"
if command -v nmcli >/dev/null 2>&1; then
  devices="$(LC_ALL=C timeout 2 nmcli -t -f TYPE,STATE device 2>/dev/null)"
  if [[ -n "$devices" ]]; then
    wifi_present="0"
    [[ "$devices" == *wifi:* ]] && wifi_present="1"
    ethernet="off"
    [[ "$devices" == *ethernet:connected* ]] && ethernet="on"
  fi
  radio="$(timeout 2 nmcli -t -f WIFI g 2>/dev/null | head -n1)"
  [[ "$radio" == "enabled" ]] && wifi="on"
  [[ "$radio" == "disabled" ]] && wifi="off"
  ssid="$(timeout 2 nmcli -t -f ACTIVE,SSID dev wifi 2>/dev/null | awk -F: '$1=="yes" {sub(/^yes:/,""); print; exit}')"
fi

bt="unknown"
btdev=""
if command -v bluetoothctl >/dev/null 2>&1; then
  info="$(timeout 2 bluetoothctl show 2>/dev/null)"
  grep -q 'Powered: yes' <<<"$info" && bt="on"
  grep -q 'Powered: no' <<<"$info" && bt="off"
  btdev="$(timeout 2 bluetoothctl devices Connected 2>/dev/null | sed -E 's/^Device [^ ]+ //' | head -n1)"
fi

volume="unknown"
muted="0"
if [[ "${1:-}" != "--connectivity-only" ]] && command -v wpctl >/dev/null 2>&1; then
  vline="$(timeout 2 wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null)"
  [[ "$vline" == Volume:* ]] && volume="$(awk '{printf "%d", $2*100}' <<<"$vline" 2>/dev/null)"
  grep -q '\[MUTED\]' <<<"$vline" && muted="1"
fi

weather=""
weather_icon=""

quiet="0"
[[ "$(cat "$HOME/.cache/quickshell/quiet-mode/state" 2>/dev/null)" == "1" ]] && quiet="1"

printf 'wifi=%s\n' "$wifi"
printf 'wifi_present=%s\n' "$wifi_present"
printf 'ethernet=%s\n' "$ethernet"
printf 'ssid=%s\n' "$ssid"
printf 'bt=%s\n' "$bt"
printf 'btdev=%s\n' "$btdev"
printf 'volume=%s\n' "$volume"
printf 'muted=%s\n' "$muted"
printf 'weather=%s\n' "$weather"
printf 'weather_icon=%s\n' "$weather_icon"
printf 'quiet=%s\n' "$quiet"

if [[ "${1:-}" != "--connectivity-only" ]]; then
output_name="$(timeout 2 pactl -f json list sinks 2>/dev/null | python3 -c 'import json,sys,subprocess
try:
 name=subprocess.check_output(["pactl","get-default-sink"],text=True,timeout=2).strip()
 print(next((s.get("description", "") for s in json.load(sys.stdin) if s.get("name")==name),""))
except Exception:
 pass' 2>/dev/null)"
printf 'output=%s\n' "$output_name"

mic_volume="$(timeout 2 wpctl get-volume @DEFAULT_AUDIO_SOURCE@ 2>/dev/null)"
mic_known="0"
mic_muted="0"
[[ "$mic_volume" == Volume:* ]] && mic_known="1"
[[ "$mic_volume" == *"[MUTED]"* ]] && mic_muted="1"
printf 'mic_known=%s\nmic_muted=%s\n' "$mic_known" "$mic_muted"

fi
