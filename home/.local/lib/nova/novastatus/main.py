"""Command line: run the service, print state, switch profile."""

import json
import socket
import sys
from pathlib import Path

from .service import AlreadyRunning, Service, install_signal_handlers
from .power import PowerSource
from .profile import ProfileSource
from .system import SystemSource
from .network import NetworkSource
from .bluetooth import BluetoothSource
from .keyboard import KeyboardSource
from .audio import AudioSource
from .health import HealthSource
from .util import Runner, no_exec_from_env, root_from_env

USAGE = ("usage: nova-status run | get [power|profile|system|network|bluetooth|keyboard|audio|health]"
         " | set-profile <name>\n"
         "       nova-status volume [sink|source] (set N|up N|down N)"
         " | mute [sink|source] (on|off|toggle)\n"
         "       nova-status bluetooth (on|off) | wifi (on|off)")
AREA = "status"


def status_dir() -> Path:
    import novapaths  # Nova Paths (CR-001)
    return novapaths.runtime(AREA)


def build_sources(root: Path, runner: Runner):
    return [PowerSource(root, runner), ProfileSource(root, runner), SystemSource(root),
            NetworkSource(runner), BluetoothSource(runner), KeyboardSource(runner),
            AudioSource(runner), HealthSource()]


def cmd_run() -> int:
    try:
        directory = status_dir()
    except Exception as exc:  # PathsError, ImportError, ValueError
        print(f"nova-status: cannot use the runtime folder: {exc}", file=sys.stderr)
        return 1
    runner = Runner(no_exec_from_env())
    service = Service(directory, build_sources(root_from_env(), runner))
    install_signal_handlers(service)
    try:
        service.serve_forever()
    except AlreadyRunning as exc:
        print(f"nova-status: {exc}; exiting", file=sys.stderr)
        return 0
    except OSError as exc:
        print(f"nova-status: {exc}", file=sys.stderr)
        return 1
    return 0


def cmd_get(args) -> int:
    if len(args) > 1:
        print(USAGE, file=sys.stderr)
        return 2
    try:
        text = (status_dir() / "state.json").read_text(encoding="utf-8")
        document = json.loads(text)
        sources = document["sources"]
    except (Exception,) as exc:
        print(f"nova-status: no usable state ({type(exc).__name__}); is the service running?",
              file=sys.stderr)
        return 1
    if args:
        if args[0] not in sources:
            print(f"nova-status: unknown source {args[0]!r}", file=sys.stderr)
            return 1
        document = sources[args[0]]
    print(json.dumps(document, indent=2, sort_keys=True))
    return 0


def request(directory: Path, payload: dict, timeout: float = 5.0) -> dict:
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as sock:
        sock.settimeout(timeout)
        sock.connect(str(directory / "control.sock"))
        sock.sendall(json.dumps(payload).encode() + b"\n")
        data = b""
        while not data.endswith(b"\n"):
            chunk = sock.recv(4096)
            if not chunk:
                break
            data += chunk
    return json.loads(data.decode("utf-8"))


def send(payload: dict) -> int:
    """One request to the running service; 0 on ok, 1 otherwise."""
    try:
        reply = request(status_dir(), payload)
    except (Exception,) as exc:
        print(f"nova-status: cannot reach the service ({type(exc).__name__})", file=sys.stderr)
        return 1
    if reply.get("ok"):
        return 0
    print(f"nova-status: {reply.get('error')}", file=sys.stderr)
    return 1


def cmd_set_profile(args) -> int:
    if len(args) != 1:
        print(USAGE, file=sys.stderr)
        return 2
    return send({"op": "set-profile", "value": args[0]})


def _target_and_rest(args):
    if args and args[0] in ("sink", "source"):
        return args[0], args[1:]
    return "sink", args


def _number(text: str, low: int, high: int):
    if not text.isascii() or not text.isdigit():
        return None
    value = int(text)
    return value if low <= value <= high else None


def build_volume(args):
    target, rest = _target_and_rest(args)
    if len(rest) != 2:
        return None
    action, text = rest
    if action == "set" and _number(text, 0, 150) is not None:
        return {"op": "volume", "target": target, "set": int(text)}
    if action in ("up", "down") and _number(text, 0, 100) is not None:
        amount = int(text)
        return {"op": "volume", "target": target, "step": amount if action == "up" else -amount}
    return None


def build_mute(args):
    target, rest = _target_and_rest(args)
    values = {"on": True, "off": False, "toggle": "toggle"}
    if len(rest) != 1 or rest[0] not in values:
        return None
    return {"op": "mute", "target": target, "value": values[rest[0]]}


def build_switch(op: str, args):
    if len(args) != 1 or args[0] not in ("on", "off"):
        return None
    return {"op": op, "value": args[0] == "on"}


def cmd_request(command: str, args) -> int:
    builders = {"volume": build_volume, "mute": build_mute,
                "bluetooth": lambda a: build_switch("bluetooth-power", a),
                "wifi": lambda a: build_switch("wifi", a)}
    payload = builders[command](args)
    if payload is None:
        print(USAGE, file=sys.stderr)
        return 2
    return send(payload)


def main(argv=None) -> int:
    argv = list(sys.argv[1:] if argv is None else argv)
    if not argv:
        print(USAGE, file=sys.stderr)
        return 2
    command, args = argv[0], argv[1:]
    if command == "run" and not args:
        return cmd_run()
    if command == "get":
        return cmd_get(args)
    if command == "set-profile":
        return cmd_set_profile(args)
    if command in ("volume", "mute", "bluetooth", "wifi"):
        return cmd_request(command, args)
    print(USAGE, file=sys.stderr)
    return 2
