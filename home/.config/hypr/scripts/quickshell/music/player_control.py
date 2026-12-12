#!/usr/bin/env python3
"""player_control.sh seek PERCENT LENGTH PLAYER — seek within the current track."""
import re
import subprocess
import sys
from decimal import ROUND_HALF_UP, Decimal

NUMBER_RE = re.compile(r"^[0-9]{1,12}(\.[0-9]{1,12})?$")
PLAYER_RE = re.compile(r"^[A-Za-z0-9._-]{1,100}$")


def fail(message, code=2):
    print(message, file=sys.stderr)
    return code


def main(argv):
    if len(argv) != 4 or argv[0] != "seek":
        return fail("Usage: player_control.sh seek PERCENT LENGTH PLAYER")
    _, percent_text, length_text, player = argv
    if not NUMBER_RE.match(percent_text) or not NUMBER_RE.match(length_text):
        return fail("PERCENT and LENGTH must be plain numbers.")
    percent, length = Decimal(percent_text), Decimal(length_text)
    if percent > 100 or length <= 0:
        return fail("PERCENT must be 0-100 and LENGTH positive.")
    if not PLAYER_RE.match(player):
        return fail("Invalid player name.")
    seconds = (percent / 100 * length).quantize(Decimal("0.1"), rounding=ROUND_HALF_UP)
    try:
        result = subprocess.run(
            ["playerctl", f"--player={player}", "position", str(seconds)],
            stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
            timeout=5,
        )
    except (OSError, subprocess.SubprocessError):
        return fail("Could not reach the player.", 1)
    return 0 if result.returncode == 0 else fail("The player refused to seek.", 1)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
