#!/usr/bin/env python3
"""Turn what one 1Password service account token can read into this machine's setup.

In a vault the token reads, tag what belongs to a machine with `cornerstone`:
  - an item: each field named like a variable (GH_TOKEN) becomes a line of the env file, as a
    reference by ID that with-env reads when a command starts. No value is written to disk.
    The fields GIT_USER_NAME and GIT_USER_EMAIL go into ~/.gitconfig.local instead.
  - a document: it is this machine's own rules file.
No value is ever printed. CORNERSTONE_TAG names another tag.
"""

import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import time

HOME = pathlib.Path.home()
CONFIG = pathlib.Path(os.environ.get("XDG_CONFIG_HOME") or HOME / ".config") / "cornerstone"
TAG = os.environ.get("CORNERSTONE_TAG", "cornerstone")
VARIABLE = re.compile(r"[A-Z][A-Z0-9_]*")
BEGIN, END = "# >>> from 1Password, rewritten by init.sh", "# <<< from 1Password"


def op(*arguments):
    done = subprocess.run(["op", *arguments], capture_output=True, text=True, timeout=120)
    if done.returncode:
        # op's messages name items and reasons, never field values.
        sys.exit("1Password: `op %s` failed: %s" % (" ".join(arguments[:2]), done.stderr.strip()[-300:]))
    return done.stdout


def keep(path):
    """A copy of what is about to be replaced, under ~/.dotfiles-backup."""
    target = HOME / ".dotfiles-backup" / (time.strftime("%Y%m%d%H%M%S") + ".secrets") / path.name
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(path, target)


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_name(path.name + ".new")
    with open(os.open(temporary, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w") as handle:
        handle.write(text)
    os.replace(temporary, path)


def env_file(found):
    path = CONFIG / "env"
    old = path.read_text() if path.is_file() else ""
    yours = re.sub(re.escape(BEGIN) + r".*?" + re.escape(END) + r"\n?", "", old, flags=re.S)
    # A line you wrote yourself wins over the vault.
    taken = set(re.findall(r"(?m)^\s*(?:export\s+)?([A-Z][A-Z0-9_]*)=", yours))
    lines = [line for name, line in sorted(found.items()) if name not in taken]
    block = "\n".join([BEGIN, *lines, END]) + "\n" if lines else ""
    new = yours.rstrip("\n") + "\n" if yours.strip() else ""
    new += block
    if new != old:
        write(path, new)
        print("wrote %s: %s" % (path, ", ".join(name for name in sorted(found) if name not in taken) or "nothing"))


def git_identity(values):
    path = HOME / ".gitconfig.local"
    for key, value in values.items():
        have = subprocess.run(["git", "config", "--file", str(path), key], capture_output=True, text=True)
        if have.returncode and value:  # only where you have not set one
            subprocess.run(["git", "config", "--file", str(path), key, value], check=True)
            print("wrote %s: %s" % (path, key))


def rules_file(text):
    path = CONFIG / "rules.local.md"
    if path.is_file() and path.read_text() == text:
        return
    if path.is_file():
        keep(path)
    write(path, text)
    print("wrote %s" % path)


def main():
    if not os.environ.get("OP_SERVICE_ACCOUNT_TOKEN"):
        token = CONFIG / "op-token"
        if not (token.is_file() and token.stat().st_size):
            print("no 1Password token: nothing was fetched")
            return 0
        os.environ["OP_SERVICE_ACCOUNT_TOKEN"] = token.read_text().strip()
    items = json.loads(op("item", "list", "--tags", TAG, "--format", "json") or "[]")
    if not items:
        print("no item tagged %s in a vault this token reads: nothing was fetched" % TAG)
        return 0
    found, identity, documents = {}, {}, []
    for item in items:
        vault = item["vault"]["id"]
        if item.get("category") == "DOCUMENT":
            documents.append((vault, item["id"]))
            continue
        full = json.loads(op("item", "get", item["id"], "--vault", vault, "--format", "json"))
        for field in full.get("fields", []):
            label, value = field.get("label", ""), field.get("value")
            if not value or not VARIABLE.fullmatch(label):
                continue
            if label in ("GIT_USER_NAME", "GIT_USER_EMAIL"):
                identity["user.name" if label.endswith("NAME") else "user.email"] = value
                continue
            if label in found:
                sys.exit("two items tagged %s hold a field named %s: keep one" % (TAG, label))
            found[label] = "%s=op://%s/%s/%s" % (label, vault, item["id"], field["id"])
    if len(documents) > 1:
        sys.exit("%d documents are tagged %s: keep one" % (len(documents), TAG))
    env_file(found)
    git_identity(identity)
    for vault, item in documents:
        rules_file(op("document", "get", item, "--vault", vault))
    return 0


if __name__ == "__main__":
    sys.exit(main())
