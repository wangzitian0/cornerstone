#!/usr/bin/env python3
"""A PreToolUse gate for Claude Code, Codex and Antigravity CLI. Three things, nothing else:

  ask   before a command that can change production (deny where the host cannot ask)
  deny  a command that would put a secret value into the transcript
  deny  an agent's write to a secret file

Anything else gets no verdict, so the host decides as it would without the gate.
It reads command text: it stops mistakes, not someone who means to get around it.

  python3 gate.py --host claude|codex|agy   < the hook's JSON
"""
from __future__ import annotations

import json
import os
import re
import shlex
import sys


def words(text):
    return frozenset(text.split())


# ------------------------------------------------------------------ what counts as secret

# Files whose content is a secret. Samples, templates and public keys are not.
SECRET_FILE = re.compile(r"""(?:^|/)(?:
    \.env(?:\.[^/]*)? | [^/]*\.env | [^/]*\.(?:pem|key|p12|pfx|pkcs12|token) | id_(?:rsa|dsa|ecdsa|ed25519)(?:_sk)?
  | [^/]*\.(?:tfstate|tfvars)(?:\.[^/]*)? | \.netrc | \.pypirc | \.git-credentials | \.credentials\.json
  | \.aws/credentials | \.kube/config | \.codex/auth\.json | gh/hosts\.yml | cornerstone/(?:env|op-token)
)$|^/proc/[^/]+/environ$""", re.X | re.I)
SAMPLE = re.compile(r"\.(?:example|sample|template|dist|tpl|pub)$", re.I)
SECRET_NAME = re.compile(r"(?:TOKEN|SECRET|PASSWORD|PASSWD|API_?KEY|PRIVATE_KEY|ACCESS_KEY)$", re.I)
# Commands that print a secret, matched against Command.line().
SECRET_OUTPUT = re.compile(r"""^(?:
    op\b(?=.*\ (?:read|inject|document\ get)\b)(?!.*\ (?:-o|--out-file)\b)
  | op\b(?=.*\ item\ get\b)(?=.*\ (?:--reveal\b|--format[\ =]json\b))
  | gh\ auth\ (?:token\b|status\b.*\ (?:--show-token|-t)\b)
  | (?:kubectl|oc)\b(?=.*\ get\b.*\bsecrets?\b).*\ (?:-o|--output)[\ =]?(?:yaml|json|go-template|template)
  | aws\ .*(?:secretsmanager\ get-secret-value|ssm\ get-parameter.*\ --with-decryption)\b
  | gcloud\ .*(?:secrets\ versions\ access|auth\ .*print-(?:access|identity)-token)\b
  | az\ (?:keyvault\ secret\ show|account\ get-access-token)\b
  | vault\ (?:read|kv\ get)\b
  | security\ find-(?:generic|internet)-password\b.*\ -[a-z]*[wg]\b
)""", re.X)

# ------------------------------------------------------------------ what can change production

PROD = r"(?i:(?<![a-z])(?<!non[-_])(?<!pre[-_])prod(?:uction)?(?![a-z]))"
NONPROD = re.compile(r"(?<![a-z])(?:staging|stage|dev|development|test|testing|preview|sandbox|local|qa)(?![a-z])", re.I)
VERB = re.compile(r"(?<![a-z])(?:re)?(?:deploy|promote|release|rollout|rollback|migrate|publish|apply|upgrade|provision)(?![a-z])", re.I)
GH = r"^gh(?: -\S+(?: [^- ]\S*)?)* "
PROD_INPUT = r"(?=.*(?:\b(?:type|env|environment|target|stage|deploy_to)\]?=<prod>|<prod>[\w-]*\]?=(?i:true)\b))"


def rules(*table):
    return tuple((re.compile(p.replace("<prod>", PROD)), why) for p, why in table)


# Each is matched against Command.line().
RULES = rules(
    (r"^(?:terraform|tofu|terragrunt)(?: -\S+)*(?: run-all)? (?:apply|destroy|import|taint|untaint|force-unlock|state (?:rm|mv|push)|workspace delete)\b", "changes infrastructure"),
    (r"^(?:pulumi\b.* (?:up|destroy)|cdk (?:deploy|destroy))(?: |$)", "changes infrastructure"),
    (r"^ansible(?:-playbook)? (?=.*<prod>)(?!.*(?:--check|--syntax-check|--list-))", "changes production hosts"),
    (r"^(?:kubectl|helm|oc) (?!(?:diff|template|lint) )(?=.*<prod>)(?=(?:.* )?(?:apply|delete|scale|patch|replace|create|edit|set|drain|cordon|uncordon|upgrade|install|uninstall|rollback|rollout (?:restart|undo|pause|resume))(?: |$))", "changes a production cluster"),
    (r"^(?:kubectl|oc)(?=.* delete )(?=.* (?:pv|pvc|persistentvolume\S*|namespace|ns)(?:[ /]|$))", "destroys cluster data"),
    (r"^(?:docker|podman)(?:-compose)?\b.*? down(?=.* (?:-v|--volumes)(?: |$))", "destroys volumes"),
    (r"^(?:docker|podman) (?:volume (?:rm|remove|prune)\b|system prune\b(?=.* --volumes\b))", "destroys volumes"),
    (r"^(?:docker|podman)(?:-compose)? (?=.*<prod>)(?=(?:.* )?(?:up|down|restart|stop|rm|push)(?: |$))", "changes production containers"),
    (r"^(?:dropdb|dropuser)\b|^redis-cli\b.* (?i:flushall|flushdb)\b", "destroys data"),
    (r"^redis-cli\b(?=.*<prod>).* (?i:set|del|unlink|expire|rename|hset|hdel|lpush|rpush|sadd|srem|zadd|zrem)(?: |$)", "writes production data"),
    (r"^(?:aws|gcloud|az|doctl|hcloud|fly|flyctl|wrangler|heroku|neonctl|pscale|gsutil)\b.*? (?:\S+:)?(?:(?:batch-)?(?:delete|destroy|terminate|purge|remove|deregister)(?:-\S+)?|rm|rb|reset)(?: |$)", "destroys cloud resources or data"),
    (r"^supabase (?=.*(?:--linked|--db-url)\b)db reset\b|^supabase (?:projects|secrets|functions|branches) (?:delete|unset)\b", "destroys cloud resources or data"),
    (r"^(?:aws route53 (?:change|create|delete)-|gcloud dns\b.* (?:create|update|delete|import|add|remove)\b|az network (?:private-)?dns\b.* (?:create|update|delete|add-record|remove-record|set-record|import)\b|flarectl (?:dns|zone) (?:create|update|delete)|doctl compute domain\b.* (?:create|update|delete)\b|cloudflared tunnel route\b|nsupdate\b)", "changes DNS"),
    (r"^curl\b(?=.* (?:(?:-X ?|--request[ =])(?:POST|PUT|PATCH|DELETE)\b|(?:-d|-F|-T|--data\S*|--json|--form|--upload-file)(?: |=|$)))(?=.*(?:<prod>|api\.cloudflare\.com/client/v4/zones))", "writes to a production or DNS API"),
    (r"^(?:scp|rsync)\b.* [^ :]*<prod>[^ :]*:\S*$", "writes to a production host"),
    (r"^(?:aws s3 (?:cp|mv|sync)|gsutil(?: -m)? (?:cp|mv|rsync)|gcloud storage (?:cp|mv|rsync))\b.* (?:s3|gs)://\S*<prod>\S*(?: --?[\w-]+(?:=\S+)?)*$", "writes production data"),
    (r"^git(?: -C \S+)? push(?: -\S+)* (?:prod|production)\b", "pushes to a production remote"),
    (GH + r"workflow run\b" + PROD_INPUT, "dispatches a production workflow"),
    (GH + r"api\b(?!.* (?:-X ?|--method[ =])GET\b)(?=.* (?:-f|-F|--field|--raw-field)[ =])" + PROD_INPUT, "dispatches a production workflow"),
    (GH + r"workflow run\b(?=.* \S*<prod>\S*\.ya?ml)", "dispatches a production workflow"),
    (r"^(?:(?:npm|pnpm|bun|yarn(?: npm)?|cargo|uv|poetry|flit|hatch) publish|twine upload|gem push)\b", "publishes a release that cannot be recalled"),
    (r"^gh repo (?:delete\b|(?:create|edit)\b(?=.*(?:--public\b|--visibility[ =]public\b)))", "deletes a repository or makes one public"),
)
# The same, except that a command which names only another environment passes.
UNLESS_NONPROD = rules(
    (r"^(?:wrangler (?:deploy|publish)|firebase deploy|(?:fly|flyctl) deploy|kamal (?:deploy|redeploy|rollback)|gcloud (?:app|run|functions) deploy|railway up|vercel promote)\b|^(?:vercel|netlify)\b.* --prod(?: |$)", "deploys to production"),
    (r"^(?:gh secret (?:set|delete|remove)|op (?:item|document) (?:edit|delete)|aws secretsmanager (?:put|update|delete|create)-|aws ssm (?:put|delete)-parameter|gcloud secrets (?:create|delete|versions (?:add|destroy|disable))|az keyvault secret (?:set|delete|purge)|vault (?:kv )?(?:put|patch|write|delete|destroy)|(?:fly|flyctl) secrets (?:set|unset|import)|wrangler secret (?:put|delete|bulk)|vercel env (?:add|rm|remove))", "writes a secret that production may use"),
)
# A deploy by any other tool or script: a deploy verb in its first words, and production named.
# The programs below only read, edit or carry text, or have their own rules above.
NOT_DEPLOYERS = words("""git gh glab grep egrep fgrep rg ag echo printf cat bat ls cd pushd head tail less more find fd sed
    awk diff wc tree stat file test [ man which type history vim vi nvim nano code open mkdir touch cp mv rm ln jq yq
    sort uniq cut tar zip unzip chmod chown du df export pytest ruff mypy shellcheck pylint eslint prettier
    tsc curl wget ssh scp rsync docker podman docker-compose kubectl helm oc terraform tofu terragrunt pulumi ansible
    ansible-playbook""")
READ_ONLY = words("get describe logs log list ls show status view diff plan validate lint test build check history inspect search help pytest")
SQL_CLIENTS = words("psql mysql mariadb sqlite3 sqlcmd clickhouse clickhouse-client mongosh mongo cockroach bq duckdb usql pgcli mycli")
SQL_DESTROY = re.compile(r"""\b(?:drop\s+(?:database|schema|table)\b|truncate\s+(?:table\s+)?[\w."`]+|dropDatabase\s*\()""", re.I)
SQL_WRITE = re.compile(r"""\b(?:insert\s+into|update\s+[\w."`]+\s+set|delete\s+from|(?:alter|create)\s+(?:table|database|schema|role|user|index)|grant\s|revoke\s|(?:insert|update|delete)(?:One|Many)\()""", re.I)
ON_PRODUCTION_HOST = re.compile(r"(?:rm|mv|dd|truncate|shred|mkfs\S*|useradd|userdel|usermod|(?:apt|apt-get|dnf|yum|apk)(?: -\S+)* (?:install|remove|purge|upgrade|add|del)|(?:docker|podman)(?:-compose)?(?: compose)? (?:up|down|restart|stop|rm|kill))(?: |$)")
ON_ANOTHER_HOST = re.compile(r"(?:systemctl(?: -\S+)* (?:restart|stop|start|reload|enable|disable|mask)|service \S+ (?:restart|stop|start|reload)|reboot|shutdown|poweroff)\b")

# ------------------------------------------------------------------ reading a shell script
# shlex splits the words. Before it: heredoc bodies are lifted out, comments and fd copies dropped,
# `2>` kept apart from `>`, and a $ or backtick that is only text is hidden from the rules.

HEREDOC = re.compile(r"""(?<!<)<<(?!<)-?[ \t]*\\?(['"]?)([\w.-]+)\1([^\n]*)\n(.*?)^\t*\2$\n?""", re.M | re.S)
SOURCE = re.compile(r"""(?P<ansi>\$'(?:\\.|[^'\\])*')
    |(?P<double>"(?:\\.|\$\((?:"(?:\\.|[^"\\])*"|'[^']*'|\((?:"[^"]*"|'[^']*'|[^()"'])*\)|[^()"'])*\)|\$(?!\()|[^"\\$])*")
    |(?P<single>'[^']*')|(?P<escape>\\.)|(?P<tick>`(?:\\.|[^`\\])*`)
    |(?P<drop>(?<![^\s;&|()])\#[^\n]*|\d*>&[\d-])|(?P<stderr>(?<![^\s;&|()])2>>?)""", re.X | re.S)
OPERATOR = re.compile(r"<<<|&>>|&&|\|\||\|&|&>|>>|>\||>&|<<|<&|<>|<\(|>\(|\(\)|[;&|()<>\n]")
PUNCTUATION = frozenset("();<>|&\n")
REDIRECTS = frozenset("< > >> >| &> &>> >& <> << <<<".split())
SUBSTITUTION = re.compile(r"\$\((.*)\)|`([^`]*)`", re.S)  # inside one quoted word
SHOWN = re.compile(r"\$\{?(\w+)(?!\w|:?\+)")  # not ${#NAME} or ${NAME:+set}: those show no value


def as_text(part):
    return part.replace("$", "\0").replace("`", "\1")


def as_read(match):
    kind, text = match.lastgroup, match[0]
    if kind == "ansi":
        return shlex.quote(as_text(text[2:-1].replace("\\'", "'")))
    if kind == "single":
        return as_text(text)
    if kind == "double":  # quotes inside a $(...) inside quotes must not end the outer ones
        kept = {"\\$": "\0", "\\`": "\1", '"': '\\"'}
        return '"' + re.sub(r'\\.|"', lambda m: kept.get(m[0], m[0]), text[1:-1], flags=re.S) + '"'
    if kind == "escape":
        return {"\\$": "\0", "\\`": "\1"}.get(text, text)
    if kind == "tick":
        return "$(" + text[1:-1] + ")"
    return "" if kind == "drop" else "<>"


def tokenize(script, docs):
    """-> words and operators. A heredoc body moves to docs, and `<<< \\2N` stands where it was."""
    def lift(match):
        docs.append(match[4])
        return f"<<< \2{len(docs) - 1}{match[3]}\n"

    lex = shlex.shlex(SOURCE.sub(as_read, HEREDOC.sub(lift, script.replace("\\\n", ""))), posix=True,
                      punctuation_chars="();<>|&\n")
    lex.whitespace, lex.whitespace_split, lex.commenters = " \t\r", True, ""
    for token in lex:
        yield from OPERATOR.findall(token) if token and set(token) <= PUNCTUATION else [token]


# ------------------------------------------------------------------ one command

KEYWORDS = words("! { } if elif then else while until do fi done coproc")
# What only runs another command, and which of its options take a value.
WRAPPERS = {name: words(options) for name, options in {
    "sudo": "-u -g -h -p -C -D -R -T -U --user --group", "doas": "-u -C", "env": "-u -C --unset --chdir",
    "nice": "-n", "stdbuf": "-i -o -e", "timeout": "-s -k --signal --kill-after", "xargs": "-n -I -P -L -d -E -s -a",
    "command": "", "builtin": "", "watch": "-n --interval", "exec": "-a", "nohup": "", "time": "", "setsid": "", "noglob": "",
    "with-env": "", "npx": "-p --package", "bunx": "", "uvx": "--from --with",
    "uv run": "--with --python -p --project --directory --env-file --group --extra", "poetry run": "",
    "pipenv run": "", "pnpm exec": "", "pnpm dlx": "", "asdf exec": "", "mise exec": "", "direnv exec": "",
    "op run": "--env-file --account"}.items()}
SHELLS = words("sh bash zsh dash ksh ash su")
SSH_VALUES = words("-i -p -l -o -F -J -L -R -D -b -c -e -m -O -Q -S -W -w -B -E -I")
DOCKER_VALUES = words("-e -u -w -v -p --env --user --workdir --volume --publish --name --network --entrypoint --env-file")


class Command:
    def __init__(self, captured, remote):
        self.argv, self.redirs, self.docs, self.next, self.assigned = [], [], [], None, []
        self.captured, self.remote, self.name, self.raw, self.wrote = captured, remote, "", "", False

    def line(self):
        """`name args VAR=value`, where a word that holds a space (a message, a title, a body) is _."""
        return " ".join([self.name, *("_" if re.search(r"\s", w) else w for w in [*self.argv[1:], *self.assigned])])


def program(word):
    return word.rsplit("/", 1)[-1]


def after_options(args, values):
    i = 0
    while i < len(args) and args[i].startswith("-"):
        if args[i] == "--":
            return args[i + 1:]
        i += 2 if args[i] in values else 1
    return args[i:]


def unwrap(argv):
    """-> (argv without what only runs it, the VAR=value words that stood before it)."""
    assigned, last = [], ""
    while argv:
        if argv[0] in KEYWORDS:
            argv = argv[1:]
        elif re.match(r"[A-Za-z_]\w*\+?=", argv[0]):
            assigned.append(argv[0])
            argv = argv[1:]
        else:
            name = " ".join([program(argv[0]), *argv[1:2]])
            name = name if name in WRAPPERS else program(argv[0])
            if name not in WRAPPERS or (name == "command" and argv[1:2] in (["-v"], ["-V"])):
                return argv, assigned
            if name == "env" and argv[1:2] == ["-S"]:  # one word that holds the whole command
                argv = ["env", *" ".join(argv[2:3]).split(), *argv[3:]]
            argv = after_options(argv[len(name.split()):], WRAPPERS[name])
            argv = argv[1:] if name in ("timeout", "direnv exec") else argv  # the duration, the directory
            last = name
    return (["env"] if last == "env" else []), assigned


def handed_on(command):
    """-> [(script, where)] that this command gives to a shell. where: "" here, "another" host, "production"."""
    name, args, docs = command.name, command.argv[1:], command.docs
    if name in SHELLS:
        for k, arg in enumerate(args):
            if re.fullmatch(r"-[a-z]*c[a-z]*", arg):
                return [(script, command.remote) for script in args[k + 1:k + 2]]
        return [(d, command.remote) for d in docs] if all(a.startswith("-") for a in args) else []
    if name == "eval":
        return [(" ".join(args), command.remote)]
    if name == "ssh":
        target, *rest = after_options(args, SSH_VALUES) or [""]
        where = "production" if re.search(PROD, target) else "another"
        return [(script, where) for script in ([" ".join(rest)] if rest else docs)]
    rest = []
    if name in ("docker", "podman", "kubectl", "oc") and "exec" in args and "--" in args:
        rest = args[args.index("--") + 1:]
    elif name in ("docker", "podman"):
        at = next((k for k, a in enumerate(args) if a in ("exec", "run")), None)
        rest = after_options(args[at + 1:], DOCKER_VALUES)[1:] if at is not None else []
    return [(script, command.remote) for script in [shlex.join(rest), *docs]] if rest else []


def commands(script, captured=False, remote="", depth=0, docs=None):
    """Every command the script runs, also inside $(...), bash -c, eval, ssh and docker exec."""
    if depth > 6:
        raise ValueError("commands nested too deep")
    docs = [] if docs is None else docs
    current, outer = Command(captured, remote), []
    found, tokens = [current], iter(tokenize(script, docs))
    for token in tokens:
        if not token or not set(token) <= PUNCTUATION:
            current.argv.append(token)
        elif token in REDIRECTS:
            current.redirs.append((token, next(tokens, "")))
        elif token == ")" and outer:
            current = outer.pop()  # the command around a substitution goes on
        else:
            inside = current.captured
            if token in ("(", "<(", ">("):
                substituted = token != "(" or current.argv[-1:] and current.argv[-1].endswith("$")
                opener = program(current.argv[0]) if current.argv else ""
                printed = opener in ("echo", "printf") or (token == "<(" and opener in PASS_ON)  # it shows what it gets
                inside = inside or bool(substituted) and not printed
                outer.append(current)
            after = Command(inside, remote)
            if token in ("|", "|&"):
                current.next = after
            current = after
            found.append(current)
    nested = []
    for command in found:
        command.docs = [docs[int(t[1:])] if t[:1] == "\2" else t for op, t in command.redirs if op == "<<<"]
        for word in command.argv + [target for _, target in command.redirs]:
            for groups in SUBSTITUTION.findall(word):
                nested += commands("".join(groups), True, remote, depth + 1, docs)
        command.raw = " ".join(command.argv)
        command.argv, command.assigned = unwrap(command.argv)
        command.name = program(command.argv[0]) if command.argv else ""
        command.wrote = any(op in TO_FILE and not t.startswith("/dev/") for op, t in command.redirs)  # its own
        for text, elsewhere in handed_on(command):
            inner = commands(text, command.captured, elsewhere, depth + 1, docs)
            for each in inner:  # where this command's output goes, theirs goes too
                if each.next is None:
                    each.next, each.redirs = command.next, each.redirs + command.redirs
            nested += inner
    return found + nested


# ------------------------------------------------------------------ the three judgements

READERS = words("cat less more head tail bat batcat nl tac xxd od hexdump strings base64 sed awk cut sort uniq grep egrep fgrep rg diff jq yq")
SEARCHERS = words("grep egrep fgrep rg")
PASS_ON = READERS | words("tee tr column rev fold")  # they print what is piped into them
TO_FILE = (">", ">>", ">|", "&>", "&>>")


def secret(path, cwd):
    path = re.sub(r"^\$\{?HOME\}?(?=/|$)", "~", str(path)).rstrip("*?")
    if not path:
        return False
    full = os.path.normpath(os.path.join(cwd, os.path.expanduser(path)))
    return any(SECRET_FILE.search(p) and not SAMPLE.search(p) for p in (full, os.path.realpath(full)))


def values_of(args, *options):
    return [args[k + 1] for k, a in enumerate(args[:-1]) if a in options] + \
           [a.split("=", 1)[1] for a in args for o in options if o[:2] == "--" and a.startswith(o + "=")]


def writes(command, cwd):
    """The paths this command writes."""
    name, args = command.name, command.argv[1:]
    out = [t for op, t in command.redirs
           if op in (*TO_FILE, "2>", "<>") or (op == ">&" and not re.fullmatch(r"\d*-?", t))]
    plain = [a for a in args if not a.startswith("-")]
    if name in ("tee", "truncate", "shred"):
        out += plain
    elif name in ("cp", "mv", "install", "ln", "rsync", "scp"):
        into = values_of(args, "-t", "--target-directory")
        sources = plain if into else plain[:-1]
        for target in (into or plain[-1:]) if sources else []:
            out.append(target)
            if target in (".", "..") or target.endswith("/") or os.path.isdir(os.path.join(cwd, os.path.expanduser(target))):
                out += [os.path.join(target, program(s)) for s in sources]
    elif name == "dd":
        out += [a[3:] for a in args if a.startswith("of=")]
    elif name == "sed" and any(a.startswith(("-i", "--in-place")) for a in args):
        out += plain if "-e" in args else plain[1:]
    elif name in ("curl", "op"):
        out += values_of(args, "-o", "--output", "--out-file")
    elif name == "wget":
        out += values_of(args, "-O", "--output-document")
    return out


NAMES_ONLY = re.compile(r"cut (?=.*-d ?=)(?=.*-f ?1(?: |$))|sed (?:-E )?s/=\.\*//g?(?: |$)|awk -F ?= \{ ?print \$1 ?\}")


def quiet(command):
    """Reports a count, a yes or the names, never a value."""
    return NAMES_ONLY.match(" ".join(command.argv).replace("\0", "$")) or command.name in SEARCHERS and any(
        re.fullmatch(r"-[a-zA-Z]*[cqlL][a-zA-Z]*|--(?:count|quiet|silent|files-with.*)", a) for a in command.argv[1:])


def visible(command):
    """Does what this command prints reach the transcript?"""
    if command.captured:
        return False
    while command:
        if any(op in TO_FILE and not t.startswith(("/dev/std", "/dev/tty")) for op, t in command.redirs):
            return False
        command = command.next
        if command and command.name and (command.name not in PASS_ON or quiet(command)):
            return False
    return True


def leak(command, cwd, depth=0):
    """Why this command would put a secret value into the transcript, or None."""
    name, args = command.name, command.argv[1:]
    if not command.raw and any(op == "<" for op, _ in command.redirs):
        name = "cat"  # $(<file)
    if not visible(command):
        return None
    if name == "printenv" or command.argv == ["env"]:
        return "prints environment values. To check that one is set: test -n \"$NAME\" && echo set"
    if (name == "set" and not args) or (name in ("export", "declare", "typeset") and set(args) <= words("-p -x -px -xp")):
        return "prints every variable with its value"
    if name in ("declare", "typeset") and "-p" in args and any(SECRET_NAME.search(a) for a in args):
        return "prints the value of a secret variable"
    if name in ("echo", "printf", "print"):
        for arg in args:
            if any(SECRET_NAME.search(v) for v in SHOWN.findall(arg)):
                return "prints the value of a secret variable. To check that it is set: test -n \"$NAME\" && echo set"
            for inner in [c for g in SUBSTITUTION.findall(arg) for c in commands("".join(g))] if depth < 3 else []:
                if why := leak(inner, cwd, depth + 1):
                    return why
    if SECRET_OUTPUT.search(command.line()) or re.match(r"(?:\S*/)?op run\b.* --no-masking\b", command.raw):
        return "prints a secret. Capture it with $(...) or pipe it to the program that needs it"
    if name in READERS and not quiet(command):
        globbed = values_of(args, "-g", "--glob", "--include", "--exclude")
        paths = [a for a in args if not a.startswith("-") and a not in globbed]
        if name in SEARCHERS | {"sed", "awk", "jq", "yq"} and not words("-e -f --regexp --file") & set(args):
            paths = paths[1:]  # the first word is the pattern or program, not a file
        for path in paths + [t for op, t in command.redirs if op == "<"]:
            if secret(path, cwd):
                return f"prints the secret file {path}. To look for a name: grep -c '^NAME=' FILE"
    return None


def production(command):
    """Why this command can change production, or None."""
    if not command.name or any(a in ("--help", "--dry-run", "--dry-run=client", "--dry-run=server") for a in command.argv):
        return None
    line = command.line()
    other_only = NONPROD.search(line) and not re.search(PROD, line)
    for pattern, why in RULES if other_only else RULES + UNLESS_NONPROD:
        if pattern.search(line):
            return why
    if command.remote and ON_ANOTHER_HOST.match(line):
        return "stops, starts or restarts something on another host"
    if command.remote == "production" and (command.wrote or ON_PRODUCTION_HOST.match(line)):
        return "changes a production host"
    plain = [w for w in line.split()[1:] if not w.startswith("-")]
    if command.name not in NOT_DEPLOYERS and not (plain and plain[0] in READ_ONLY):
        if VERB.search(" ".join([command.name, *plain[:3]])) and re.search(PROD, line):
            return "deploys or changes production"
    return None


def judge_script(script, cwd):
    found = commands(script)
    for command in found:
        for path in writes(command, cwd):
            if secret(path, cwd):
                return "deny", f"writes the secret file {path}. A person edits secret files."
        if why := leak(command, cwd):
            return "deny", why
    for command in found:
        if why := production(command):
            return "ask", why
    clients = [c for c in found if c.name in SQL_CLIENTS]
    if clients and SQL_DESTROY.search(script):
        return "ask", "drops or empties a database object"
    for client in clients:
        from_file = any(op == "<" for op, _ in client.redirs) or any(a.startswith(("-f", "--file")) for a in client.argv[1:])
        if re.search(PROD, client.line()) and (from_file or SQL_WRITE.search(script)):
            return "ask", "writes production data"
    return None, ""


def judge(payload):
    """-> ("ask" | "deny" | None, why) for one hook payload of any of the three hosts."""
    call = payload.get("toolCall")
    tool, args = (call.get("name"), call.get("args")) if call else (payload.get("tool_name"), payload.get("tool_input"))
    tool, args = str(tool or "").lower(), args or {}
    cwd = str(payload.get("cwd") or os.getcwd())
    path = next((str(args[k]) for k in ("file_path", "notebook_path", "Path", "TargetFile", "path") if args.get(k)), "")
    if tool in ("bash", "monitor", "run_command"):
        return judge_script(str(args.get("command") or args.get("CommandLine") or ""), cwd)
    if tool in ("read", "read_file") or (tool == "grep" and args.get("output_mode") == "content"):
        return ("deny", f"reads the secret file {path} into the transcript") if secret(path, cwd) else (None, "")
    if tool == "apply_patch":
        patch = str(args.get("command") or args.get("input") or "")
        paths = re.findall(r"^\s*\*\*\* (?:Add File|Update File|Delete File|Move to): (.+?)\s*$", patch, re.M)
    elif tool in words("write edit multiedit notebookedit write_file edit_file write_to_file replace_file_content multi_replace_file_content"):
        paths = [path]
    else:
        paths = []
    for target in paths:
        if secret(target, cwd):
            return "deny", f"writes the secret file {target}. A person edits secret files."
    return None, ""


def answer(host, verdict, why, subagent=False):
    """The hook's output for this host, or "" for no verdict."""
    if verdict == "ask" and host == "claude" and subagent:
        verdict, why = "deny", why + ". A subagent does not run this: hand it back to the main session."
    elif verdict == "ask" and host not in ("claude", "agy"):
        verdict, why = "deny", why + ". This client cannot ask: a person runs this command."
    if host == "agy":  # "allow" sends the call on to Antigravity's own permission checks
        decision = {"ask": "force_ask", "deny": "deny", None: "allow"}[verdict]
        return json.dumps({"decision": decision, "reason": "gate: " + why} if verdict else {"decision": decision})
    if not verdict:
        return ""
    return json.dumps({"hookSpecificOutput": {
        "hookEventName": "PreToolUse", "permissionDecision": verdict, "permissionDecisionReason": "gate: " + why}})


def main(argv):
    host = argv[1] if argv[:1] == ["--host"] and len(argv) == 2 else "unknown"
    subagent = False
    try:
        payload = json.loads(sys.stdin.read())
        subagent = bool(payload.get("agent_id"))
        verdict, why = judge(payload)
    except Exception as error:  # a call the gate cannot judge is refused, whatever the reason
        verdict, why = "deny", f"cannot judge this call, so it is refused ({type(error).__name__}: {error})"
    if out := answer(host, verdict, why, subagent):
        print(out)


if __name__ == "__main__":
    main(sys.argv[1:])
