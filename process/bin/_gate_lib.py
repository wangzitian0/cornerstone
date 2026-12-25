"""Shared stdlib-only subprocess and evaluation primitives for stateless delivery gates."""
from __future__ import annotations

import argparse
import contextlib
import datetime as dt
import json
import os
import shutil
import signal
import subprocess
import sys
import threading
import time
from pathlib import Path
from typing import Iterator, NamedTuple, Sequence

TIMEOUT_CODE = 124
_NO_ASKPASS = shutil.which("false") or "/usr/bin/false"
NO_PROMPT = {
    "GIT_TERMINAL_PROMPT": "0",
    "GH_PROMPT_DISABLED": "1",
    "GCM_INTERACTIVE": "never",
    "GIT_ASKPASS": _NO_ASKPASS,
    "SSH_ASKPASS": _NO_ASKPASS,
    "SSH_ASKPASS_REQUIRE": "never",
}
STOP_SIGNALS = (signal.SIGINT, signal.SIGHUP, signal.SIGTERM)
GIT_LOCATION = (
    "GIT_DIR",
    "GIT_WORK_TREE",
    "GIT_COMMON_DIR",
    "GIT_INDEX_FILE",
    "GIT_PREFIX",
    "GIT_OBJECT_DIRECTORY",
    "GIT_ALTERNATE_OBJECT_DIRECTORIES",
)
POLL_SECONDS, STOP_GRACE = 0.1, 0.3
EXIT = {"pass": 0, "wait": 1, "act": 3, "unevaluable": 4}
COLOR = {
    "cyan": "\033[96m",
    "green": "\033[92m",
    "yellow": "\033[93m",
    "red": "\033[91m",
    "bold": "\033[1m",
    "dim": "\033[2m",
    "off": "\033[0m",
}


class Proc(NamedTuple):
    code: int
    out: str
    err: str


class Unevaluable(Exception):
    def __init__(self, detail: str, kind: str = "unevaluable"):
        super().__init__(detail)
        self.kind, self.detail = kind, detail


class Reason(NamedTuple):
    verdict: str
    kind: str
    detail: str


class Facts(dict):
    __getattr__ = dict.get
    __setattr__ = dict.__setitem__

    def public(self) -> dict:
        return {k: v for k, v in self.items() if not k.startswith("_")}


class CliParser(argparse.ArgumentParser):
    def error(self, message: str):
        self.print_usage(sys.stderr)
        print(f"{self.prog}: error: {message}", file=sys.stderr)
        sys.exit(EXIT["unevaluable"])


def now_utc() -> dt.datetime:
    return dt.datetime.now(dt.timezone.utc)


def exit_for_signal(signum: int) -> int:
    if not 0 < signum < signal.NSIG:
        raise ValueError(f"{signum} is not a signal number")
    return 128 + signum


def _no_prompt(env: dict | None) -> dict:
    child = {**(os.environ if env is None else env), **NO_PROMPT}
    ssh = child.get("GIT_SSH_COMMAND") or "ssh"
    for opt in ("BatchMode=yes", "ConnectTimeout=10"):
        if opt.split("=")[0] + "=" not in ssh:
            ssh += f" -o {opt}"
    child["GIT_SSH_COMMAND"] = ssh
    return child


@contextlib.contextmanager
def _signals_held() -> Iterator[None]:
    blocked = signal.pthread_sigmask(signal.SIG_BLOCK, STOP_SIGNALS)
    try:
        yield
    finally:
        signal.pthread_sigmask(signal.SIG_SETMASK, blocked)


@contextlib.contextmanager
def _stop_signals() -> Iterator[list]:
    received: list[int] = []
    if threading.current_thread() is not threading.main_thread():
        yield received
        return
    with _signals_held():
        previous = {
            s: signal.signal(s, lambda n, _f: received.append(n))
            for s in STOP_SIGNALS
            if signal.getsignal(s) not in (signal.SIG_IGN, None)
        }
    try:
        yield received
    finally:
        with _signals_held():
            for signum, handler in previous.items():
                signal.signal(signum, handler)
        for signum in dict.fromkeys(received):
            signal.raise_signal(signum)


def _stop(child: subprocess.Popen) -> None:
    if child.returncode is None:
        for signum in (signal.SIGTERM, signal.SIGKILL):
            with contextlib.suppress(ProcessLookupError, PermissionError):
                os.killpg(child.pid, signum)
            if signum == signal.SIGTERM:
                time.sleep(STOP_GRACE)
        with contextlib.suppress(subprocess.TimeoutExpired):
            child.wait(timeout=5.0)
        deadline = time.monotonic() + 5.0
        while time.monotonic() < deadline:
            try:
                os.killpg(child.pid, 0)
            except (ProcessLookupError, PermissionError):
                break
            time.sleep(0.02)
    for pipe in filter(None, (child.stdin, child.stdout, child.stderr)):
        pipe.close()


def run(
    cmd: Sequence,
    *,
    cwd=None,
    env: dict | None = None,
    timeout: float | None = 30.0,
    check: bool = False,
    input: str | None = None,
) -> Proc:
    with _stop_signals() as received:
        child = subprocess.Popen(
            [str(p) for p in cmd],
            cwd=cwd,
            env=_no_prompt(env),
            text=True,
            errors="replace",
            stdin=subprocess.DEVNULL if input is None else subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            start_new_session=True,
        )
        try:
            deadline, out, err = None if timeout is None else time.monotonic() + timeout, "", ""
            while True:
                if received:
                    _stop(child)
                    code = exit_for_signal(received[0])
                    err += f"stopped by {signal.Signals(received[0]).name}\n"
                    break
                step = POLL_SECONDS if deadline is None else max(0.0, min(POLL_SECONDS, deadline - time.monotonic()))
                try:
                    out, err = child.communicate(input, timeout=step)
                    code = exit_for_signal(-child.returncode) if child.returncode < 0 else child.returncode
                    break
                except subprocess.TimeoutExpired as exc:
                    input = None
                    out = exc.stdout.decode(errors="replace") if isinstance(exc.stdout, bytes) else exc.stdout or ""
                    err = exc.stderr.decode(errors="replace") if isinstance(exc.stderr, bytes) else exc.stderr or ""
                    if deadline is not None and time.monotonic() >= deadline:
                        _stop(child)
                        code = TIMEOUT_CODE
                        err += f"timed out after {timeout:g} s\n"
                        break
        except BaseException:
            _stop(child)
            raise
    if check and code:
        raise subprocess.CalledProcessError(code, list(cmd), out, err)
    return Proc(code, out, err)


def git(cwd: Path | str, *args: str, timeout: float = 30.0, check: bool = True) -> str:
    return run(
        ["git", "-C", str(cwd), *args],
        env={k: v for k, v in os.environ.items() if k not in GIT_LOCATION},
        timeout=timeout,
        check=check,
    ).out.rstrip("\n")


def gh_json(args: Sequence[str], *, cwd=None, timeout: float = 30.0):
    return json.loads(run(["gh", *args], cwd=cwd, timeout=timeout, check=True).out)


def unread(exc: Exception, *, kind: str | None = "unexpected-answer") -> Reason:
    if isinstance(exc, Unevaluable):
        return Reason("unevaluable", exc.kind if kind else "unevaluable", exc.detail)
    if isinstance(exc, subprocess.CalledProcessError):
        return Reason(
            "unevaluable",
            "command-failed" if kind else "unevaluable",
            f"{' '.join(map(str, exc.cmd[:4]))} exited {exc.returncode}: {(exc.stderr or exc.stdout or '').strip()[:400]}",
        )
    if isinstance(exc, OSError):
        return Reason("unevaluable", "command-failed" if kind else "unevaluable", str(exc))
    return Reason("unevaluable", kind or "unevaluable", f"{type(exc).__name__}: {exc}")


def porcelain_v2_z(raw: str) -> list[dict[str, str]]:
    entries, fields, i = [], raw.split("\0"), 0
    while i < len(fields):
        rec, i = fields[i], i + 1
        if not rec or rec[0] == "#":
            continue
        if (tag := rec[0]) in "?!":
            entries.append({"type": "untracked" if tag == "?" else "ignored", "xy": tag * 2, "sub": "N...", "path": rec[2:], "head_sha": ""})
            continue
        kind, pat_idx, sha_idx = {"1": ("changed", 8, 6), "2": ("renamed", 9, 6), "u": ("unmerged", 10, 7)}.get(tag, (None,) * 3)
        if kind is None:
            raise ValueError(f"unknown porcelain v2 record: {rec[:80]!r}")
        parts = rec.split(" ", pat_idx)
        entries.append({"type": kind, "xy": parts[1], "sub": parts[2], "path": parts[pat_idx], "head_sha": parts[sha_idx]})
        i += tag == "2"
    return entries
