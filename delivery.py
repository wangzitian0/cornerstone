#!/usr/bin/env python3
"""Ask each installed client what it would send a model, and compare that with this repository.

A server here stands in for the model, so there is no account and no token. It answers "does the
client receive the rules and skills", not "does the agent obey them".

    delivery.py --home DIR     an install into DIR, seen with a clean environment
    delivery.py                your own setup, as a session started in this folder would see it

Exit 0: everything arrives. 1: something is missing, or an --absent text arrives. 2: cannot tell.
"""

import argparse
import html
import http.server
import json
import os
import pathlib
import pwd
import re
import shutil
import subprocess
import sys
import tempfile
import threading

REPO = pathlib.Path(__file__).resolve().parent
received = []


def events(*items):
    lines = []
    for name, data in items:
        lines.append(("event: %s\n" % name if name else "") + "data: %s\n\n" % json.dumps(data))
    return "".join(lines).encode(), "text/event-stream"


def answer(path):
    """The shortest reply that ends a turn, in the protocol that the path belongs to."""
    if "count_tokens" in path:
        return b'{"input_tokens":1}', "application/json"
    if "generateContent" in path or "streamGenerateContent" in path:  # Gemini: Antigravity
        reply = {"candidates": [{"content": {"role": "model", "parts": [{"text": "done"}]}, "finishReason": "STOP"}]}
        return events((None, reply)) if "stream" in path else (json.dumps(reply).encode(), "application/json")
    if path.startswith("/v1/responses"):  # OpenAI Responses: Codex
        item = {"type": "message", "role": "assistant", "id": "m1", "content": [{"type": "output_text", "text": "done"}]}
        usage = {"input_tokens": 1, "input_tokens_details": None, "output_tokens": 1,
                 "output_tokens_details": None, "total_tokens": 2}
        steps = [("response.created", {"response": {"id": "r1"}}),
                 ("response.output_item.done", {"output_index": 0, "item": item}),
                 ("response.completed", {"response": {"id": "r1", "usage": usage}})]
    else:  # Anthropic Messages: Claude Code
        message = {"id": "m1", "type": "message", "role": "assistant", "model": "fake", "content": [],
                   "stop_reason": None, "usage": {"input_tokens": 1, "output_tokens": 1}}
        steps = [("message_start", {"message": message}),
                 ("content_block_start", {"index": 0, "content_block": {"type": "text", "text": ""}}),
                 ("content_block_delta", {"index": 0, "delta": {"type": "text_delta", "text": "done"}}),
                 ("content_block_stop", {"index": 0}),
                 ("message_delta", {"delta": {"stop_reason": "end_turn"}, "usage": {"output_tokens": 1}}),
                 ("message_stop", {})]
    return events(*[(name, dict(data, type=name)) for name, data in steps])


class Model(http.server.BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def send(self, body, kind):
        self.send_response(200)
        self.send_header("content-type", kind)
        self.send_header("content-length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_HEAD(self):
        self.send(b"", "text/plain")

    def do_GET(self):
        self.send(b"{}", "application/json")

    def do_POST(self):
        received.append(self.rfile.read(int(self.headers.get("content-length") or 0)))
        self.send(*answer(self.path))


def commands(url):
    """How each client is pointed at the server, for this one run only."""
    provider = {"name": '"fake"', "base_url": '"%s/v1"' % url, "env_key": '"FAKE_KEY"', "wire_api": '"responses"'}
    overrides = ['model_provider="fake"'] + ["model_providers.fake.%s=%s" % pair for pair in provider.items()]
    return {
        # --settings: an env block in your settings would otherwise send the request elsewhere.
        "claude": (["claude", "-p", "hello", "--no-session-persistence",
                    "--settings", json.dumps({"env": {"ANTHROPIC_BASE_URL": url}})],
                   {"ANTHROPIC_BASE_URL": url, "ANTHROPIC_API_KEY": "unused",
                    "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC": "1"}),
        "codex": (["codex", "exec", "--skip-git-repo-check", "--ephemeral"]
                  + [word for value in overrides for word in ("-c", value)] + ["hello"], {"FAKE_KEY": "unused"}),
        "agy": (["agy", "--no-server", "--print-timeout", "30s", "-p", "hello"],
                {"AGY_LLM_GATEWAY_URL": url, "AGY_LLM_GATEWAY_API_KEY": "unused"}),
    }


def strings(value):
    if isinstance(value, str):
        yield value
    elif isinstance(value, dict):
        for item in value.values():
            yield from strings(item)
    elif isinstance(value, list):
        for item in value:
            yield from strings(item)


def sent_text():
    text = []
    for raw in received:
        try:
            text.extend(strings(json.loads(raw)))
        except ValueError:
            pass
    return html.unescape("\n".join(text))  # some clients send < as &lt;


def rule_files(home):
    files = [REPO / "process/PRINCIPLES.md", REPO / "process/RULES.md", home / ".config/cornerstone/rules.local.md"]
    return [path for path in files if path.is_file()]


def uncommented(text):
    """Without comment blocks, which a client may drop; the line numbers stay."""
    return re.sub(r"(?ms)^[ \t]*<!--.*?-->[ \t]*$", lambda found: "\n" * found.group().count("\n"), text)


def checks(home, claude_home):
    """{group: {name: test of (client, text)}}, built from the files, so it cannot go stale."""
    lines = {}
    for source in rule_files(home):
        for number, line in enumerate(uncommented(source.read_text()).splitlines(), 1):
            if line.strip():
                lines["%s:%d" % (source.name, number)] = lambda client, text, line=line: line in text
    skills = sorted(path for path in (REPO / "process/skills").iterdir() if path.is_dir())
    folders = {"claude": claude_home / "skills", "codex": home / ".agents/skills", "agy": home / ".gemini/skills"}
    listed, described, same = {}, {}, {}
    for skill in skills:
        name, body = skill.name, (skill / "SKILL.md").read_bytes()
        start = re.search(r"^description:\s*(.+)$", body.decode(), re.M).group(1).strip().strip("\"'")[:40]
        listed[name] = lambda client, text, name=name: re.search(r"^- %s(:| \()" % re.escape(name), text, re.M)
        described[name] = lambda client, text, start=start: start in text
        same[name] = lambda client, text, name=name, body=body: (
            (folders[client] / name / "SKILL.md").is_file() and (folders[client] / name / "SKILL.md").read_bytes() == body)
    return {"rule-lines": lines, "skills-listed": listed, "skills-described": described, "skill-files": same}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--home", type=pathlib.Path, help="an install to check instead of your own setup")
    parser.add_argument("--absent", action="append", default=[], help="a text that no client may receive")
    args = parser.parse_args()
    if args.home:
        home = args.home.resolve()
        # A client also reads folders above its own, so a test HOME inside yours would see your files.
        if home.is_relative_to(pwd.getpwuid(os.getuid()).pw_dir):
            print("cannot tell: put the test HOME outside your own home directory")
            return 2
        env = {"PATH": os.environ["PATH"], "HOME": str(home), "TERM": "dumb"}
        work = tempfile.mkdtemp()
    else:
        home, env, work = pathlib.Path.home(), dict(os.environ), os.getcwd()
    env["NO_PROXY"] = "127.0.0.1"
    claude_home = pathlib.Path(env.get("CLAUDE_CONFIG_DIR") or home / ".claude")
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Model)
    threading.Thread(target=server.serve_forever, daemon=True).start()

    expected = checks(home, claude_home)
    # Codex and Antigravity read a copy: it must be what the installer writes now, or a removed rule lives on.
    codex_home = pathlib.Path(env.get("CODEX_HOME") or home / ".codex")
    copies = {"codex": codex_home / "AGENTS.md", "agy": home / ".gemini/GEMINI.md"}
    whole = "\n".join(path.read_text() for path in rule_files(home))
    checked, blind, failed = 0, 0, 0
    for client, (command, extra) in commands("http://127.0.0.1:%d" % server.server_address[1]).items():
        if not shutil.which(client):
            print("SKIPPED: %s not installed" % client)
            continue
        received.clear()
        try:
            subprocess.run(command, env={**env, **extra}, cwd=work, stdin=subprocess.DEVNULL,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=90)  # no pipe to hang on
        except subprocess.TimeoutExpired:
            pass
        text = sent_text()
        if not text:
            print("%-6s cannot tell: it sent nothing" % client)
            blind += 1
            continue
        checked += 1
        counts, lost = [], []
        for group, items in expected.items():
            missing = [name for name, arrived in items.items() if not arrived(client, text)]
            counts.append("%s %d/%d" % (group, len(items) - len(missing), len(items)))
            lost.extend("%s %s" % (group, name) for name in missing)
        lost[:0] = ["--absent %r arrives" % word for word in args.absent if word in text]  # first: the list is cut
        copy = copies.get(client)
        if copy and not (copy.is_file() and copy.read_text() == whole):
            lost.insert(0, "%s is out of date: run process/install.sh" % copy)
        print("%-6s %s" % (client, "  ".join(counts)))
        if lost:
            failed += 1
            print("       %d wrong: %s" % (len(lost), "; ".join(lost[:6])))
    server.shutdown()
    if args.home:
        shutil.rmtree(work, ignore_errors=True)
    if blind or not checked:
        return 2
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
