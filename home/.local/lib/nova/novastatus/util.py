"""Shared helpers: test-root paths, safe file reads and the command runner."""

import os
import signal
import socket
import subprocess
from pathlib import Path
from typing import NamedTuple, Optional


def root_from_env(env=None) -> Path:
    """Prefix for every /sys and /proc path (NOVA_STATUS_ROOT, tests only)."""
    env = os.environ if env is None else env
    value = env.get("NOVA_STATUS_ROOT", "")
    return Path(value) if value else Path("/")


def no_exec_from_env(env=None) -> bool:
    env = os.environ if env is None else env
    return env.get("NOVA_STATUS_NO_EXEC", "") == "1"


def read_text(path: Path) -> Optional[str]:
    """Stripped file text, or None when the file cannot be read."""
    try:
        return Path(path).read_text(encoding="utf-8", errors="replace").strip()
    except OSError:
        return None


def read_int(path: Path) -> Optional[int]:
    text = read_text(path)
    if text is None:
        return None
    try:
        return int(text)
    except ValueError:
        return None


class ExecDisabled(OSError):
    """Raised instead of starting a command when NOVA_STATUS_NO_EXEC=1."""


class CommandResult(NamedTuple):
    returncode: int
    stdout: str


class Runner:
    """Starts external commands from argument lists (never through a shell)."""

    def __init__(self, no_exec: bool = False):
        self.no_exec = no_exec

    def run(self, argv, timeout: float = 3.0) -> CommandResult:
        if self.no_exec:
            raise ExecDisabled("external commands are disabled")
        argv = [str(a) for a in argv]
        proc = subprocess.Popen(
            argv, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL, shell=False, start_new_session=True)
        try:
            out, _ = proc.communicate(timeout=timeout)
        except subprocess.TimeoutExpired:
            kill_group(proc)  # also children that hold the pipe open
            proc.communicate()
            raise
        return CommandResult(proc.returncode, out.decode("utf-8", "replace"))

    def stream(self, argv) -> "ProcessStream":
        """Start a long-running command whose stdout is an event stream."""
        if self.no_exec:
            raise ExecDisabled("external commands are disabled")
        argv = [str(a) for a in argv]
        proc = subprocess.Popen(
            argv, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL, shell=False, start_new_session=True)
        return ProcessStream(proc)


def kill_group(proc, sig=signal.SIGKILL) -> None:
    """Signal the child's whole process group (it leads its own session)."""
    try:
        os.killpg(proc.pid, sig)
    except (OSError, ProcessLookupError):
        try:
            proc.send_signal(sig)
        except OSError:
            pass


class ProcessStream:
    """Event stream backed by a child process: fileno(), read(), close()."""

    def __init__(self, proc):
        self.proc = proc

    def fileno(self) -> int:
        return self.proc.stdout.fileno()

    def read(self) -> bytes:
        """Bytes available now; b'' means the process ended."""
        return os.read(self.fileno(), 4096)

    def close(self) -> None:
        try:
            kill_group(self.proc, signal.SIGTERM)
            try:
                self.proc.wait(timeout=1)
            except subprocess.TimeoutExpired:
                kill_group(self.proc)
                self.proc.wait()
        except OSError:
            pass
        finally:
            try:
                self.proc.stdout.close()
            except OSError:
                pass


class SocketStream:
    """Event stream backed by a connected Unix socket (Hyprland's socket2)."""

    def __init__(self, path, timeout: float = 1.0):
        self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        try:
            self.sock.settimeout(timeout)
            self.sock.connect(str(path))
            self.sock.setblocking(False)
        except BaseException:
            self.sock.close()
            raise

    def fileno(self) -> int:
        return self.sock.fileno()

    def read(self) -> bytes:
        """Bytes available now; b'' means the peer closed the socket."""
        try:
            return self.sock.recv(4096)
        except (BlockingIOError, InterruptedError):
            return None  # nothing yet
        except OSError:
            return b""

    def close(self) -> None:
        try:
            self.sock.close()
        except OSError:
            pass
