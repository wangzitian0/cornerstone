#!/usr/bin/env -S uv run
# /// script
# requires-python = ">=3.10"
# dependencies = ["z3-solver"]
# ///
"""Proofs for the two pieces of logic here that could destroy something or lie.

Z3 proves a property of a model, not of a shell script. So each model is also run side by side
with the real script, and a proof about a model that drifted from the code fails there.
A proof that nothing can break proves nothing, so each one must also catch a known-bad version.

  uv run prove.py
"""
import datetime
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile

import z3

HERE = pathlib.Path(__file__).resolve().parent
ROWS: list[tuple[str, str, str]] = []


def row(claim: str, how: str, result: str) -> None:
    ROWS.append((claim, how, result))


def solve(*facts):
    """-> ("unsat", None), ("sat", model) or ("unknown", None). Unknown is never a pass."""
    solver = z3.Solver()
    solver.set(timeout=60_000)
    solver.add(*facts)
    answer = str(solver.check())
    return answer, solver.model() if answer == "sat" else None


def proven(claim: str, *counterexample) -> None:
    answer, model = solve(*counterexample)
    row(claim, "Z3", {"unsat": "PROVEN", "sat": f"FAIL: {model}", "unknown": "FAIL: cannot tell"}[answer])


def caught(claim: str, *counterexample) -> None:
    answer, _ = solve(*counterexample)
    row(claim, "Z3 on a bad version", "CAUGHT" if answer == "sat" else f"FAIL: {answer}, the proof is blind")


# ---------------------------------------------------------------- lib.sh: link()
Node = z3.Datatype("Node")
Node.declare("absent")
Node.declare("data", ("content", z3.IntSort()))  # a file, folder or foreign link: anything that is yours
Node.declare("ours")  # already resolves to our source
Node = Node.create()


def link(dst, backups, slot):
    """The model of link(): -> (destination, backups). `slot` names the backup folder."""
    return Node.ours, z3.If(Node.is_data(dst), z3.Store(backups, slot, dst), backups)


def prove_link() -> None:
    first, user_then = z3.Consts("first user_then", Node)  # before install 1, and before install 2
    backups = z3.Array("backups", z3.IntSort(), Node)  # any number of earlier backups
    s1, s2, old, content = z3.Ints("s1 s2 old content")
    _, after1 = link(first, backups, s1)
    end, after2 = link(user_then, after1, s2)
    mine = Node.data(content)
    had = z3.Or(first == mine, backups[old] == mine, user_then == mine)
    kept = z3.Or(end == mine, after2[old] == mine, after2[s1] == mine, after2[s2] == mine)
    free_names = z3.And(backups[s1] == Node.absent, after1[s2] == Node.absent)  # the while loop in link()
    proven("nothing of yours is lost by installing twice", free_names, had, z3.Not(kept))
    caught("a backup named by the clock alone loses it", had, z3.Not(kept))


KINDS = ("absent", "file", "folder", "foreign-link", "dangling-link", "ours")


def put(kind: str, path: pathlib.Path, source: pathlib.Path, tag: str) -> None:
    if path.is_symlink() or path.is_file():
        path.unlink()
    if kind == "file":
        path.write_text(tag)
    elif kind == "folder":
        path.mkdir()
        (path / "SKILL.md").write_text(tag)
    elif kind in ("foreign-link", "dangling-link"):
        target = path.parent.parent / f"{tag}-{kind}"
        if kind == "foreign-link":
            target.write_text("elsewhere")
        path.symlink_to(target)
    elif kind == "ours":
        path.symlink_to(source)


def walk(root: pathlib.Path):
    """Every file and symlink under root, without following symlinks."""
    for folder, folders, files in os.walk(root):
        for name in folders + files:
            item = pathlib.Path(folder) / name
            if item.is_symlink() or item.is_file():
                yield item


def content(item: pathlib.Path) -> str:
    return item.readlink().name.split("-")[0] if item.is_symlink() else item.read_text()


def everything(box: pathlib.Path) -> set[str]:
    return {content(item) for item in walk(box) if item.parent.name != "bin"}


def run_link(box: pathlib.Path, source: pathlib.Path, dest: pathlib.Path) -> bool:
    return subprocess.run(
        ["bash", "-euo", "pipefail", "-c", '. "$1"; link "$2" "$3"', "-", str(HERE / "lib.sh"), str(source), str(dest)],
        capture_output=True,
        env={"HOME": str(box), "PATH": f"{box / 'bin'}:/usr/bin:/bin"},
    ).returncode == 0


def sandbox(tmp: str) -> pathlib.Path:
    box = pathlib.Path(tmp).resolve()
    (box / "bin").mkdir()
    (box / "bin" / "date").write_text("#!/bin/sh\necho 20260101000000\n")  # a frozen clock: the worst case for names
    (box / "bin" / "date").chmod(0o755)
    return box


def check_link_against_model() -> None:
    """Every starting state, twice over, on a machine that already has backups."""
    number = {"first": 1, "second": 2, "seed-old": 3, "seed-now": 4}
    seeds = {"seed-old": "20250101000000.1", "seed-now": "20260101000000.1"}  # the second one collides with the clock
    failures = []
    for first in KINDS:
        for second in KINDS:
            with tempfile.TemporaryDirectory() as tmp:
                box = sandbox(tmp)
                source = box / "source"
                source.write_text("ours")
                (box / "where").mkdir()
                dest = box / "where" / "dest"
                state = z3.K(z3.IntSort(), Node.absent)
                for slot, (tag, folder) in enumerate(seeds.items(), start=10):
                    (box / ".dotfiles-backup" / folder / "where").mkdir(parents=True)
                    (box / ".dotfiles-backup" / folder / "where" / "dest").write_text(tag)
                    state = z3.Store(state, slot, Node.data(number[tag]))
                problems = []
                for step, (tag, kind) in enumerate((("first", first), ("second", second))):
                    # "absent" before the second run means you deleted the link.
                    put(kind, dest, source, tag)
                    node = {"absent": Node.absent, "ours": Node.ours}.get(kind, Node.data(number[tag]))
                    _, state = link(node, state, step)
                    before = everything(box)
                    if not run_link(box, source, dest):
                        problems.append("link() failed")
                    if gone := before - everything(box):
                        problems.append(f"gone: {sorted(gone)}")
                predicted = {t for t, n in number.items() if z3.is_true(z3.simplify(z3.Or([state[k] == Node.data(n) for k in (0, 1, 10, 11)])))}
                backup = box / ".dotfiles-backup"
                real = {content(item) for item in walk(backup)}
                if real != predicted:
                    problems.append(f"backups hold {sorted(real)}, the model says {sorted(predicted)}")
                if any(item.relative_to(backup).parts[1:3] != ("where", "dest") for item in walk(backup)):
                    problems.append("a backup lost the path it came from")
                if sorted(p.name for p in (box / "where").iterdir()) != ["dest"] or dest.resolve() != source:
                    problems.append("the destination folder is not just the link")
                if problems:
                    failures.append(f"{first} then {second}: {problems[0]}")
    cases = len(KINDS) ** 2
    row("the real lib.sh behaves as the model and nothing disappears", f"run, {cases} cases",
        "PASS" if not failures else f"FAIL: {failures[0]} (+{len(failures) - 1} more)")

    with tempfile.TemporaryDirectory() as tmp:  # the destination's folder is itself a link into our source
        box = sandbox(tmp)
        (box / "src" / "skill").mkdir(parents=True)
        (box / "src" / "skill" / "SKILL.md").write_text("ours")
        (box / "skills").symlink_to(box / "src")
        ran = run_link(box, box / "src" / "skill", box / "skills" / "skill")
        intact = ran and (box / "src" / "skill" / "SKILL.md").is_file() and not (box / "src" / "skill").is_symlink()
    row("a parent folder linked into the source leaves the source alone", "run, 1 case", "PASS" if intact else "FAIL")

    with tempfile.TemporaryDirectory() as tmp:  # the source sits inside what would be moved away
        box = sandbox(tmp)
        (box / "dir" / "repo").mkdir(parents=True)
        (box / "dir" / "repo" / "file").write_text("ours")
        ran = run_link(box, box / "dir" / "repo", box / "dir")
        intact = not ran and (box / "dir" / "repo" / "file").is_file() and not (box / "dir").is_symlink()
    row("it refuses to move away a folder that holds the source", "run, 1 case", "PASS" if intact else "FAIL")


def run_lib(box: pathlib.Path, *call: str) -> bool:
    return subprocess.run(
        ["bash", "-euo", "pipefail", "-c", '. "$1"; shift; "$@"', "-", str(HERE / "lib.sh"), *call],
        capture_output=True,
        env={"HOME": str(box), "PATH": f"{box / 'bin'}:/usr/bin:/bin"},
    ).returncode == 0


LINE = "source the-shared-file"


def check_own_files_against_model() -> None:
    """include_file and copy_file move your data as link() does, and never write into the source."""
    for function, wanted in (("include_file", LINE + "\n"), ("copy_file", "ours")):
        failures = []
        for first in KINDS:
            for second in KINDS:
                with tempfile.TemporaryDirectory() as tmp:
                    box = sandbox(tmp)
                    source = box / "source"
                    source.write_text("ours")
                    (box / "where").mkdir()
                    dest = box / "where" / "dest"
                    call = (function, str(source), str(dest)) + ((LINE,) if function == "include_file" else ())
                    problems, mine = [], []
                    for tag, kind in (("first", first), ("second", second)):
                        put(kind, dest, source, tag)
                        if kind in ("file", "folder", "foreign-link", "dangling-link"):
                            mine.append(tag)
                        before = everything(box)
                        if not run_lib(box, *call):
                            problems.append("it failed")
                        # A link to the source, and the file this wrote before, are not your data.
                        if gone := before - everything(box) - {LINE + "\n", "source"}:
                            problems.append(f"gone: {sorted(gone)}")
                    backup = box / ".dotfiles-backup"
                    kept = {content(item) for item in walk(backup)} if backup.exists() else set()
                    if kept != set(mine):
                        problems.append(f"backups hold {sorted(kept)}, the model says {sorted(mine)}")
                    if dest.is_symlink() or dest.read_text() != wanted:
                        problems.append("the destination is not the file it should be")
                    if source.read_text() != "ours":
                        problems.append("the source was written into")
                    if [p.name for p in (box / "where").iterdir()] != ["dest"]:
                        problems.append("something was left beside the destination")
                    if problems:
                        failures.append(f"{first} then {second}: {problems[0]}")
        row(f"the real {function} behaves as the model, writes no source and loses nothing", f"run, {len(KINDS) ** 2} cases",
            "PASS" if not failures else f"FAIL: {failures[0]} (+{len(failures) - 1} more)")

    with tempfile.TemporaryDirectory() as tmp:  # lines added to your file since it was written
        box = sandbox(tmp)
        source, dest = box / "source", box / "dest"
        source.write_text("ours")
        ran = run_lib(box, "include_file", str(source), str(dest), LINE)
        with dest.open("a") as out:
            out.write("added by a tool\n")
        ran = ran and run_lib(box, "include_file", str(source), str(dest), LINE)
        intact = ran and dest.read_text() == LINE + "\nadded by a tool\n" and not (box / ".dotfiles-backup").exists()
    row("a file that already reads the source is left alone, with what was added", "run, 1 case", "PASS" if intact else "FAIL")

    with tempfile.TemporaryDirectory() as tmp:  # the destination's folder is a link into the source's
        box = sandbox(tmp)
        (box / "src").mkdir()
        (box / "src" / "config").write_text("ours")
        (box / "linked").symlink_to(box / "src")
        ran = run_lib(box, "include_file", str(box / "src" / "config"), str(box / "linked" / "config"), LINE)
        intact = ran and (box / "src" / "config").read_text() == "ours" and not (box / ".dotfiles-backup").exists()
    row("a destination that is the source through a linked folder is left alone", "run, 1 case", "PASS" if intact else "FAIL")

    with tempfile.TemporaryDirectory() as tmp:  # a path with quotes, a space and a $ in it
        box = sandbox(tmp)
        source = box / "it's a $HOME \"folder\"" / "rc"
        source.parent.mkdir()
        source.write_text("echo read\n")
        script = '. "$1"; printf "source %s\\n" "$(shell_quote "$2")" >"$3"'
        ran = subprocess.run(["bash", "-euo", "pipefail", "-c", script, "-", str(HERE / "lib.sh"), str(source), str(box / "stub")])
        got = [subprocess.run([shell, str(box / "stub")], capture_output=True, text=True).stdout
               for shell in ("bash", "zsh") if shutil.which(shell)]
    row("shell_quote keeps a path with quotes, spaces and $ one word", f"run, {len(got)} shells",
        "PASS" if ran.returncode == 0 and got and set(got) == {"read\n"} else f"FAIL: got {got!r}")


# ---------------------------------------------------------------- zshrc: _shift_hhmm
def shell_time(hour, minute, offset, pick=z3.If, div=lambda a, b: a / b, wrap_twice=True):
    """The model of _shift_hhmm. The shell's % truncates toward zero; z3's and Python's do not."""
    def rem(a, b):
        return pick(a >= 0, a % b, -((-a) % b))

    total = hour * 60 + minute + offset
    total = rem(rem(total, 1440) + 1440, 1440) if wrap_twice else rem(total, 1440)
    return div(total - total % 60, 60), total % 60


def prove_clock() -> None:
    hour, minute, offset = z3.Ints("hour minute offset")
    accepted = z3.And(hour >= 0, hour <= 99, minute >= 0, minute <= 99)  # what the input pattern lets through

    def wrong(**kw):
        h, m = shell_time(hour, minute, offset, **kw)
        return z3.Not(z3.And(h >= 0, h < 24, m >= 0, m < 60, (h * 60 + m - (hour * 60 + minute + offset)) % 1440 == 0))

    proven("the clock helpers are right for every accepted time and any offset", accepted, wrong())
    caught("wrapping the minutes once is wrong for negative offsets", accepted, wrong(wrap_twice=False))


def check_clock_against_model() -> None:
    claim = "the real p8 and p9 agree with the model on every accepted input"
    other = "tt prints UTC dates, and p8 and p9 reject malformed input"
    if not shutil.which("zsh"):
        row(claim, "run", "SKIPPED: zsh not installed")
        row(other, "run", "SKIPPED: zsh not installed")
        return
    hours = [str(h) for h in range(10)] + [f"{h:02d}" for h in range(100)]
    inputs = [f"{h}:{m:02d}" for h in hours for m in range(100)]
    script = 'source "$1" >/dev/null 2>&1; while read -r t; do p8 "$t"; p9 "$t"; done'
    with tempfile.TemporaryDirectory() as home:
        out = subprocess.run(["zsh", "-f", "-c", script, "-", str(HERE / "setup" / "zsh" / "zshrc")], input="\n".join(inputs) + "\n",
                             capture_output=True, text=True, env={"HOME": home, "PATH": "/usr/bin:/bin"}, check=True).stdout.split()
    expected = []
    for text in inputs:
        h, m = (int(part) for part in text.split(":"))
        for offset in (510, 570):
            eh, em = shell_time(h, m, offset, pick=lambda c, a, b: a if c else b, div=lambda a, b: a // b)
            expected.append(f"{eh:02d}:{em:02d}")
    wrong = sum(a != b for a, b in zip(out, expected)) + abs(len(out) - len(expected))
    row(claim, f"run, {len(expected)} calls", "PASS" if not wrong else f"FAIL: {wrong} differ")

    # p8 and p9 only add; the claim is about any offset, so call the real function with others.
    offsets = [-100000, -1441, -1440, -30, -1, 0, 1, 1439, 1440, 100000]
    sample = [(f"{h}:{m:02d}", o) for h in hours for m in (0, 29, 59, 99) for o in offsets]
    script = 'source "$1" >/dev/null 2>&1; while read -r t o; do _shift_hhmm "$t" "$o"; done'
    with tempfile.TemporaryDirectory() as home:
        out = subprocess.run(["zsh", "-f", "-c", script, "-", str(HERE / "setup" / "zsh" / "zshrc")], input="".join(f"{t} {o}\n" for t, o in sample),
                             capture_output=True, text=True, env={"HOME": home, "PATH": "/usr/bin:/bin"}, check=True).stdout.split()
    expected = []
    for text, offset in sample:
        h, m = (int(part) for part in text.split(":"))
        eh, em = shell_time(h, m, offset, pick=lambda c, a, b: a if c else b, div=lambda a, b: a // b)
        expected.append(f"{eh:02d}:{em:02d}")
    wrong = sum(a != b for a, b in zip(out, expected)) + abs(len(out) - len(expected))
    row("the real _shift_hhmm agrees with the model for offsets of either sign", f"run, {len(expected)} calls",
        "PASS" if not wrong else f"FAIL: {wrong} differ")

    stamps = [0, 1, 59, 86400, 951782400, 1234567890, 2147483647, 4102444800]
    rejected = ["", "x", "1:2", "123:00", "12:3", "12-30", "a1:00"]
    script = 'source "$1" >/dev/null 2>&1; for t in ${=2}; do tt $t; done; shift 2; for t; do p8 "$t"; print $?; p9 "$t"; print $?; done'
    with tempfile.TemporaryDirectory() as home:
        out = subprocess.run(["zsh", "-f", "-c", script, "-", str(HERE / "setup" / "zsh" / "zshrc"), " ".join(map(str, stamps)), *rejected],
                             capture_output=True, text=True, env={"HOME": home, "PATH": "/usr/bin:/bin"}).stdout.splitlines()
    expected = [datetime.datetime.fromtimestamp(t, datetime.timezone.utc).strftime("%Y\u5e74%m\u6708%d\u65e5 %H:%M:%S") for t in stamps]
    expected += ["Usage: _shift_hhmm <HH:MM> <minutes>", "1"] * (2 * len(rejected))
    row(other, f"run, {len(stamps) + 2 * len(rejected)} calls", "PASS" if out == expected else f"FAIL: got {out[:3]}")


def main() -> int:
    prove_link()
    check_link_against_model()
    check_own_files_against_model()
    prove_clock()
    check_clock_against_model()
    width = max(len(c) for c, _, _ in ROWS)
    for claim, how, result in ROWS:
        print(f"{claim:<{width}}  {how:<20}  {result}")
    return int(any(result.startswith("FAIL") for _, _, result in ROWS))


if __name__ == "__main__":
    sys.exit(main())
