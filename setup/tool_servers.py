#!/usr/bin/env python3
"""The tool servers every agent gets: browser control and documentation lookup.

  tool_servers.py           tell each installed client about them; an entry of yours is left alone
  tool_servers.py --check   change nothing, say what would change
  tool_servers.py --probe   start each server that a client lists from here and ask it to initialize,
                            with no account and no token. Exit 1 if one does not answer or is missing.
"""

import json
import os
import pathlib
import queue
import shutil
import subprocess
import sys
import threading

HOME = pathlib.Path.home()
HERE = pathlib.Path(__file__).resolve().parent
MISE = str(HOME / ".local/bin/mise")  # an absolute path: a client may start without your PATH


def versions():
    pairs = (line.split("=", 1) for line in (HERE / "versions.conf").read_text().splitlines() if "=" in line)
    return {name.strip(): value.strip() for name, value in pairs if not name.startswith("#")}


def servers():
    """By name: the package with its version, and the arguments that `mise` starts it with."""
    pinned = versions()
    # The listed Node, wherever the client starts: a project's own Node must not run these.
    # They have no use for the 1Password token that your shell exports, so they do not get it.
    launch = ["-C", str(HOME), "exec", "node@%s" % pinned["NODE_VERSION"], "--",
              "env", "-u", "OP_SERVICE_ACCOUNT_TOKEN", "npx", "-y"]
    listed = {
        "chrome-devtools": ("chrome-devtools-mcp@" + pinned["CHROME_DEVTOOLS_MCP_VERSION"], ["--headless", "--isolated"]),
        "context7": ("@upstash/context7-mcp@" + pinned["CONTEXT7_MCP_VERSION"], []),
    }
    return {name: (package, [*launch, package, *extra]) for name, (package, extra) in listed.items()}


def program(client):
    path = HOME / ".local/bin" / client
    return shutil.which(client) or (str(path) if path.exists() else None)


def configured(client):
    """The tool servers a client lists, by name. Raises if its file cannot be read."""
    if client == "claude":
        folder = os.environ.get("CLAUDE_CONFIG_DIR")
        path = pathlib.Path(folder) / ".claude.json" if folder else HOME / ".claude.json"
        return json.loads(path.read_text()).get("mcpServers", {}) if path.is_file() else {}
    if client == "codex":
        import tomllib  # Python 3.11 or newer, which the version list installs

        path = pathlib.Path(os.environ.get("CODEX_HOME") or HOME / ".codex") / "config.toml"
        return tomllib.loads(path.read_text()).get("mcp_servers", {}) if path.is_file() else {}
    path = HOME / ".gemini/config/mcp_config.json"
    return json.loads(path.read_text()).get("mcpServers", {}) if path.is_file() else {}


def add(client, binary, name, arguments):
    command = {
        "claude": [binary, "mcp", "add", "-s", "user", name, "--", MISE, *arguments],
        "codex": [binary, "mcp", "add", name, "--", MISE, *arguments],
        "agy": [binary, "mcp", "add", name, "--", MISE, *arguments],
    }[client]
    subprocess.run(command, check=True, capture_output=True, text=True, timeout=120)


def remove(client, binary, name):
    command = [binary, "mcp", "remove", name] + (["-s", "user"] if client == "claude" else [])
    subprocess.run(command, check=True, capture_output=True, text=True, timeout=120)


def setup(check):
    for client in ("claude", "codex", "agy"):
        binary = program(client)
        if not binary:
            print("SKIPPED: %s is not installed" % client)
            continue
        have = configured(client)
        for name, (package, wanted) in servers().items():
            entry = have.get(name)
            if entry is not None and entry.get("command") != MISE:
                print("left alone: %s has its own %s" % (client, name))
                continue
            if entry is not None and list(entry.get("args") or []) == wanted:
                continue
            if check:
                print("would tell %s about %s" % (client, package))
                continue
            if entry is not None:
                remove(client, binary, name)
            add(client, binary, name, wanted)
            print("told %s about %s" % (client, package))
    return 0


def initialize(command, arguments):
    """What the server answers to MCP's first message, or None."""
    message = {"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {
        "protocolVersion": "2025-06-18", "capabilities": {}, "clientInfo": {"name": "probe", "version": "0"}}}
    server = subprocess.Popen([command, *arguments], cwd=HOME, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                              stderr=subprocess.DEVNULL, text=True, start_new_session=True)
    lines = queue.Queue()
    threading.Thread(target=lambda: [lines.put(line) for line in server.stdout] + [lines.put("")], daemon=True).start()
    try:
        server.stdin.write(json.dumps(message) + "\n")
        server.stdin.flush()
        while True:
            line = lines.get(timeout=300)  # the first start downloads the package
            if not line:
                return None
            if line.startswith("{") and json.loads(line).get("id") == 1:
                return json.loads(line).get("result")
    except (queue.Empty, BrokenPipeError, ValueError):
        return None
    finally:
        os.killpg(server.pid, 9)  # the server is a child of a child
        server.wait()


def probe():
    failed, seen = 0, {}
    for client in ("claude", "codex", "agy"):
        if not program(client):
            print("SKIPPED: %s is not installed" % client)
            continue
        have = configured(client)
        for name, (package, wanted) in servers().items():
            entry = have.get(name) or {}
            if entry.get("command") != MISE or list(entry.get("args") or []) != wanted:
                print("FAIL: %s does not list %s" % (client, package))
                failed = 1
                continue
            key = (entry["command"], tuple(entry["args"]))
            if key not in seen:
                seen[key] = initialize(entry["command"], entry["args"])
            if seen[key] is None:
                print("FAIL: %s for %s does not answer" % (name, client))
                failed = 1
            else:
                print("%s: %s answers (%s)" % (client, name, seen[key].get("serverInfo", {}).get("version", "?")))
    return failed


if __name__ == "__main__":
    option = sys.argv[1] if len(sys.argv) > 1 else ""
    if option not in ("", "--check", "--probe"):
        sys.exit("usage: tool_servers.py [--check|--probe]")
    sys.exit(probe() if option == "--probe" else setup(option == "--check"))
