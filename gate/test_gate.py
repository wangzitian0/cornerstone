#!/usr/bin/env python3
"""What the gate blocks and what it lets through. Nothing here is run: the gate only reads it.

  python3 gate/test_gate.py
"""
import json
import os
import pathlib
import subprocess
import sys
import tempfile
import time
import unittest

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.dont_write_bytecode = True
import gate  # noqa: E402

# ------------------------------------------------------------------ 1: production changes ask

ASK = [
    "gh workflow run deploy.yml -f type=prod",
    'gh -R owner/repo workflow run deploy.yml -f type="prod"',
    "gh workflow run release.yml -f promote_prod='true'",
    "gh workflow run x.yml --field environment=production",
    "gh api repos/o/r/actions/workflows/x.yml/dispatches -f ref=main -f inputs[type]=prod",
    "gh workflow run deploy-prod.yml",
    "vercel --prod",
    "netlify deploy --prod",
    "firebase deploy",
    "npx wrangler deploy",
    "fly deploy",
    "terraform apply -auto-approve",
    "terraform -chdir=infra destroy",
    "tofu state rm module.db",
    "cd infra && with-env terraform apply",
    "op run --env-file=.env.tpl -- terraform apply",
    "pulumi up --yes",
    "kubectl --context prod apply -f k8s/",
    "kubectl delete deployment web -n production",
    "kubectl delete namespace shop",
    "helm upgrade web ./chart -f values-prod.yaml",
    "ansible-playbook -i inventory/prod site.yml",
    "./deploy.sh prod",
    "ENV=production ./scripts/deploy.sh",
    "make deploy-prod",
    "npm run deploy:prod",
    "uv run python -m tools.deploy --type prod",
    "docker compose down -v",
    "docker-compose -f x.yml down --volumes",
    "podman volume rm db",
    "docker system prune -af --volumes",
    "docker compose -f compose.prod.yml up -d",
    "psql -c 'DROP TABLE users'",
    'mysql -e "drop database shop"',
    "echo 'TRUNCATE TABLE orders;' | psql shop",
    "psql shop <<'SQL'\nDROP SCHEMA public CASCADE;\nSQL",
    "docker exec db psql -c 'DROP TABLE users'",
    "dropdb shop",
    "redis-cli -h cache FLUSHALL",
    "aws s3 rm s3://bucket/path --recursive",
    "aws ec2 terminate-instances --instance-ids i-1",
    "gcloud sql instances delete main",
    "aws route53 change-resource-record-sets --hosted-zone-id Z --change-batch file://c.json",
    "gcloud dns record-sets update www --type=A --zone=z",
    "curl -X DELETE https://api.cloudflare.com/client/v4/zones/z/dns_records/r",
    "curl -d @body.json https://deploy.prod.example.com/hook",
    "scp app.conf web-prod:/etc/app.conf",
    "ssh box 'sudo systemctl restart web'",
    "ssh box <<EOF\nterraform apply\nEOF",
    "bash -lc 'terraform apply'",
    "eval 'terraform apply'",
    "sudo timeout 30 terraform apply",
    "git status\nterraform apply",
    "if true; then terraform apply; fi",
    "echo $(terraform apply)",
    "git push production main",
    "npm publish",
    "gh api repos/o/r/deployments -f ref=main -f environment=production",
    "aws s3 sync ./site s3://web-prod --delete",
    "gsutil -m cp dump.sql gs://backups-prod/",
    "psql \"$PROD_DATABASE_URL\" -c 'DELETE FROM users'",
    "PGHOST=db-prod psql -c 'update users set active = false'",
    "psql -h db.prod.internal -f fix.sql",
    "mongosh mongodb://prod-db/app --eval 'db.users.deleteMany({})'",
    "redis-cli -h cache-prod set flag 1",
    "ssh web-prod 'rm -rf /srv/data'",
    "ssh deploy@db.prod.internal 'apt-get install -y nginx'",
    "ssh web-prod 'echo x > /etc/app.conf'",
    "ssh web-prod docker compose down",
    "watch -n 5 terraform apply",
    "source ./deploy.sh prod",
    'gh pr comment 1 --body "run `terraform apply`"',
    "supabase db reset --linked",
    "uv publish",
    "twine upload dist/*",
    "gh repo delete owner/repo --yes",
    "gh repo edit --visibility public",
    "gh secret set API_TOKEN",
    "op item edit abc field=value",
    "vault kv put secret/prod/db password=x",
    "flyctl secrets set KEY=v -a web-prod",
]
PASS = [
    "git status && pytest -q",
    "git reset --hard HEAD~1",
    "git push --force origin my-branch",
    "rm -rf /tmp/scratch/*",
    "kill -9 4242",
    'git commit -m "deploy to prod with terraform apply"',
    "git commit -m \"$(cat <<'EOF'\nfix: don't DROP TABLE, run terraform apply in prod\nEOF\n)\"",
    'git commit -m "$(echo "a b; terraform apply")"',
    'gh pr create --title "Deploy to production" --body "runs terraform destroy"',
    "gh pr comment 1 --body-file - <<'EOF'\nterraform apply\nEOF",
    "cat <<EOF > notes.md\nvercel --prod\nEOF",
    "echo terraform apply",
    "grep -rn 'kubectl delete' docs/",
    "# don't run terraform apply here\nls",
    "terraform plan -var-file=prod.tfvars",
    "terraform init && terraform validate",
    "gh workflow run deploy.yml -f type=staging",
    "gh workflow view deploy-prod.yml",
    "gh run list --workflow deploy.yml",
    "vercel deploy",
    "netlify deploy",
    "fly deploy -a web-staging",
    "wrangler deploy --env staging",
    "kubectl get pods -n production",
    "kubectl logs deploy/web -n prod",
    "kubectl rollout status deploy/web -n prod",
    "helm diff upgrade web ./chart -f values-prod.yaml",
    "kubectl apply -f k8s/dev/",
    "./deploy.sh staging",
    "make build ENV=prod",
    "npm run build:prod",
    "npm test -- --env=production",
    "pytest tests/test_deploy_prod.py",
    "cat deploy/prod.yaml",
    "make deploy-nonprod",
    "python manage.py migrate",
    "docker compose down",
    "docker compose -f compose.prod.yml logs -f",
    "docker build -t app:prod .",
    "docker compose up -d",
    "psql -c 'select * from users'",
    "grep -r 'drop table' migrations/",
    "aws s3 ls s3://bucket",
    "gcloud config list",
    "curl -s https://api.prod.example.com/health",
    "curl -X POST http://localhost:8000/api/items -d '{}'",
    "scp web-prod:/var/log/app.log .",
    "ssh web-prod 'systemctl status web'",
    "systemctl --user restart dev-server",
    "npm publish --dry-run",
    "terraform destroy --help",
    "command -v terraform",
    "gh release create v1.2.0 --generate-notes",
    "gh secret list",
    "gh secret set TOKEN --env staging",
    "vercel env pull",
    "gh api 'repos/o/r/deployments?environment=production'",
    "gh api -X GET repos/o/r/deployments -f environment=production",
    "aws s3 cp s3://web-prod/logs/a.log ./a.log",
    "psql -h db.prod.internal -c 'select * from users'",
    "psql -c 'delete from users'",
    "psql -h staging-db -f fix.sql",
    "redis-cli -h cache-prod get flag",
    "ssh web-prod 'cat /var/log/app.log' > app.log",
    "ssh web-prod 'docker ps && df -h'",
    "ssh devbox 'rm -rf /tmp/x'",
    "supabase db reset",
    "gh pr comment 1 --body \"run \\`terraform apply\\`\"",
    "gh pr comment 1 --body 'run `terraform apply`'",
    "printf %s $'it\\'s terraform apply'",
    "op item get abc",
]

# ------------------------------------------------------------------ 2: nothing prints a secret

LEAK = [
    "printenv",
    "printenv DATABASE_URL",
    "env",
    "env | grep TOKEN",
    "sudo env",
    "set",
    "export -p",
    "declare -x",
    "cd /tmp && printenv | sort",
    'echo "$GH_TOKEN"',
    "echo key=${OPENAI_API_KEY:-none}",
    "printf '%s\\n' \"$DB_PASSWORD\"",
    "cat .env",
    "head -n 3 config/prod.env",
    "grep DATABASE_URL .env.production",
    "sed -n p .env",
    "cat < .env",
    'echo "$(<.env)"',
    'echo "$(grep "a b" .env)"',
    "cat ~/.ssh/id_ed25519",
    "base64 server.key",
    "cat ~/.config/cornerstone/op-token",
    "cat /proc/self/environ",
    "cat <(env)",
    "cat run/service-account.token",
    "diff <(sort a.txt) <(sort .env)",
    "diff .env .env.example",
    "op read op://vault/item/field",
    "op read op://vault/item/field 2>/dev/null",
    "op read op://vault/item/field | head -c 8",
    "echo $(op read op://vault/item/field)",
    "op item get abc --reveal",
    "op item get abc --format json",
    "op inject -i app.tpl",
    "op run --no-masking -- ./show.sh",
    "gh auth token",
    "gh auth status --show-token",
    "kubectl get secret db -o yaml",
    "aws secretsmanager get-secret-value --secret-id x",
    "gcloud auth print-access-token",
    "vault kv get secret/db",
    "bash -c 'cat .env'",
    "ssh box cat /srv/app/.env",
    "docker exec web printenv",
    "with-env printenv",
    "cut -d= -f2 .env",
    "env | cut -d= -f1,2",
    "awk '{print}' .env",
]
NO_LEAK = [
    'test -n "$GH_TOKEN" && echo set',
    'echo "${GH_TOKEN:+set} ${#GH_TOKEN}"',
    "echo '$GH_TOKEN'",
    'echo "$PATH $HOME $SSH_AUTH_SOCK $SORT_KEY"',
    'echo "$TOKEN" | docker login -u me --password-stdin',
    'curl -H "Authorization: Bearer $GH_TOKEN" https://api.github.com/user',
    'export TOKEN="$(op read op://vault/item/field)"',
    "TOKEN=$(gh auth token) ./run.sh",
    "curl -u me:$(op read op://v/i/f) https://example.com",
    "op read op://vault/item/field | wc -c",
    "gh auth token | wc -c",
    "printenv | wc -l",
    "env -i HOME=/tmp bash -c true",
    "env FOO=1 make test",
    "set -euo pipefail",
    "export FOO=bar",
    "source .env && make test",
    "set -a; . ./.env; set +a",
    "cat .env.example",
    "source <(printenv)",
    "diff <(sort a.txt) <(sort b.txt)",
    "cat .gitignore | grep .env",
    "grep -c '^DATABASE_URL=' .env",
    "grep -q TOKEN .env && echo present",
    "cut -d= -f1 .env",
    "env | cut -d= -f1 | sort",
    "env | sed 's/=.*//'",
    "awk -F= '{print $1}' .env",
    "rg api_key -g '!.env' src",
    "rg -c '^VAR=' .env",
    "wc -c .env",
    "ls -la .env ~/.ssh",
    "cat ~/.ssh/id_ed25519.pub",
    "while read -r line; do :; done < .env",
    "echo '.env' >> .gitignore",
    "gh auth status",
    "kubectl get secrets",
    "op item list",
    "op --version",
    "with-env claude --version",
    'git commit -m "stop printenv and cat .env from printing"',
]

# ------------------------------------------------------------------ 3: secret files stay unwritten

WRITE = [
    "echo X=1 > .env",
    "echo X=1 >> .env.local",
    "echo x 1> .env",
    "echo x 2> .env",
    "echo x &> .env",
    "echo x >| .env",
    "cat <<EOF > .env\nA=1\nEOF",
    "echo x | tee -a .env",
    "cp .env.example .env",
    "mv /tmp/new.env config/app.env",
    "cp -t ~/.ssh id_rsa",
    "cp /tmp/x/.env .",
    "sed -i s/a/b/ .env",
    "truncate -s 0 terraform.tfstate",
    "dd if=/dev/zero of=server.pem",
    "curl -so /dev/null https://x -o server.key",
    "op read op://v/i/f -o key.pem",
    "op inject -i app.tpl -o .env",
    "bash -c 'echo x > .env'",
    "env -S 'cp a .env'",
    "echo \"$(cp a .env)\"",
    "echo $HOME > ${HOME}/.netrc",
]
NO_WRITE = [
    "echo X=1 > .env.example",
    "echo x > env.py",
    "cp .env /tmp/backup-dir-that-is-not-there",
    "echo x > /dev/null 2>&1",
    "tee notes.txt < /dev/null",
    "sed -i s/a/b/ src/app.py",
    "sed -n 1p README.md",
    "git config user.name x",
    "rm -rf /tmp/build",
    'grep "a>.env" README.md',
    "echo 'write it > .env'",
]


def shell(command, cwd="/nonexistent", **extra):
    return gate.judge({"tool_name": "Bash", "tool_input": {"command": command}, "cwd": cwd, **extra})


class Decisions(unittest.TestCase):
    def check(self, commands, verdict):
        for command in commands:
            with self.subTest(command=command):
                got, why = shell(command)
                self.assertEqual(got, verdict, why)

    def test_production_asks(self):
        self.check(ASK, "ask")

    def test_other_work_passes(self):
        self.check(PASS, None)

    def test_printing_a_secret_is_refused(self):
        self.check(LEAK, "deny")

    def test_using_a_secret_passes(self):
        self.check(NO_LEAK, None)

    def test_writing_a_secret_file_is_refused(self):
        self.check(WRITE, "deny")

    def test_other_writes_pass(self):
        self.check(NO_WRITE, None)

    def test_a_link_to_a_secret_file_is_that_file(self):
        with tempfile.TemporaryDirectory() as box:
            os.symlink(os.path.join(box, ".env"), os.path.join(box, "settings"))
            self.assertEqual(shell("cat settings", box)[0], "deny")
            self.assertEqual(shell("echo x > settings", box)[0], "deny")

    def test_file_tools_of_all_hosts(self):
        patch = "*** Begin Patch\n*** Update File: %s\n@@\n-a\n+b\n*** End Patch\n"
        for tool, args, verdict in [
            ("Write", {"file_path": "/r/.env"}, "deny"),
            ("Edit", {"file_path": "/r/keys/server.pem"}, "deny"),
            ("MultiEdit", {"file_path": "/r/prod.tfvars"}, "deny"),
            ("NotebookEdit", {"notebook_path": "/r/.env"}, "deny"),
            ("Read", {"file_path": "/r/.env"}, "deny"),
            ("Grep", {"path": "/r/.env", "output_mode": "content", "pattern": "x"}, "deny"),
            ("apply_patch", {"command": patch % ".env"}, "deny"),
            ("write_file", {"Path": "/r/.env"}, "deny"),
            ("edit_file", {"Path": "/r/id_rsa"}, "deny"),
            ("read_file", {"Path": "/r/.env"}, "deny"),
            ("write_to_file", {"TargetFile": "/r/.env"}, "deny"),
            ("Write", {"file_path": "/r/src/app.py"}, None),
            ("Write", {"file_path": "/r/.env.example"}, None),
            ("Read", {"file_path": "/r/.env.sample"}, None),
            ("Grep", {"path": "/r/.env", "pattern": "x"}, None),
            ("apply_patch", {"command": patch % "src/app.py"}, None),
            ("write_file", {"Path": "/r/README.md"}, None),
            ("Agent", {"prompt": "printenv"}, None),
        ]:
            with self.subTest(tool=tool, args=args):
                self.assertEqual(gate.judge({"tool_name": tool, "tool_input": args, "cwd": "/r"})[0], verdict)

    def test_long_hostile_text_is_judged_quickly(self):
        for text in ["a=( " * 8000, "$(" * 4000, "gh -x " * 4000 + "y", "docker " + "down " * 8000, "curl -d " * 4000,
                     "scp " + "prod:" * 8000, "\"" * 30001, "env -;" * 5000, "cat <<E\n" * 3000]:
            start = time.monotonic()
            try:
                shell(text)
            except ValueError:
                pass  # the hook turns this into a refusal
            self.assertLess(time.monotonic() - start, 5, text[:40])


class Hook(unittest.TestCase):
    """The script as a host runs it: JSON in, this host's answer out."""

    def run_hook(self, host, payload):
        data = payload if isinstance(payload, str) else json.dumps(payload)
        done = subprocess.run([sys.executable, "-I", str(HERE / "gate.py"), "--host", host], input=data,
                              capture_output=True, text=True, timeout=20, check=True)
        return json.loads(done.stdout) if done.stdout.strip() else None

    def claude(self, command, host="claude", **extra):
        out = self.run_hook(host, {"tool_name": "Bash", "tool_input": {"command": command}, "cwd": "/r", **extra})
        return out and out["hookSpecificOutput"]["permissionDecision"]

    def agy(self, command):
        payload = {"toolCall": {"name": "run_command", "args": {"CommandLine": command}}, "cwd": "/r"}
        return self.run_hook("agy", payload)["decision"]

    def test_each_host_gets_its_own_answer(self):
        for command, claude, codex, agy in [("git status", None, None, "allow"),
                                            ("terraform apply", "ask", "deny", "force_ask"),
                                            ("printenv", "deny", "deny", "deny"),
                                            ("echo x > .env", "deny", "deny", "deny")]:
            with self.subTest(command=command):
                self.assertEqual(self.claude(command), claude)
                self.assertEqual(self.claude(command, "codex"), codex)
                self.assertEqual(self.agy(command), agy)

    def test_a_subagent_is_not_asked(self):
        self.assertEqual(self.claude("terraform apply", agent_id="a1"), "deny")
        self.assertIsNone(self.claude("git status", agent_id="a1"))

    def test_what_cannot_be_judged_is_refused(self):
        for data in ["", "not json", "[1]", '{"tool_name": "Bash", "tool_input": "x"}']:
            with self.subTest(data=data):
                self.assertEqual(self.run_hook("claude", data)["hookSpecificOutput"]["permissionDecision"], "deny")
                self.assertEqual(self.run_hook("agy", data)["decision"], "deny")
        self.assertEqual(self.claude("terraform apply", host="someone-else"), "deny")


class Packaging(unittest.TestCase):
    """Each host's manifest must lead to the script, and to its own way of answering."""

    def read(self, path):
        return json.loads((HERE / path).read_text(encoding="utf-8"))

    def test_manifests_and_hooks(self):
        claude = self.read(self.read(".claude-plugin/plugin.json")["hooks"])
        codex = self.read(self.read(".codex-plugin/plugin.json")["hooks"])
        agy = self.read("hooks.json")["cornerstone-gate"]
        for host, hooks in (("claude", claude["hooks"]), ("codex", codex["hooks"]), ("agy", agy)):
            with self.subTest(host=host):
                (group,) = hooks["PreToolUse"]
                (hook,) = group["hooks"]
                self.assertRegex(hook["command"], rf'gate\.py"? --host {host}\b')
        self.assertEqual(claude["hooks"]["PreToolUse"][0]["hooks"][0]["onFailure"], "block")
        self.assertEqual(self.read("plugin.json")["name"], "gate")
        market = self.read("../.claude-plugin/marketplace.json")
        self.assertEqual([(p["name"], p["source"]) for p in market["plugins"]], [("gate", "./gate")])

    def test_the_hook_commands_refuse_when_the_script_cannot_run(self):
        # Claude Code has onFailure for this. Codex and Antigravity let a failed hook pass, so their
        # command says no by itself.
        codex = self.read("hooks/codex.json")["hooks"]["PreToolUse"][0]["hooks"][0]["command"]
        agy = self.read("hooks.json")["cornerstone-gate"]["PreToolUse"][0]["hooks"][0]["command"]
        call = json.dumps({"tool_name": "Bash", "tool_input": {"command": "git status"}})
        with tempfile.TemporaryDirectory() as box:
            stub = pathlib.Path(box, "python3")
            stub.write_text("#!/bin/sh\nexit 1\n")
            stub.chmod(0o755)

            def sh(command, path):
                env = {"PATH": path, "PLUGIN_ROOT": str(HERE)}
                return subprocess.run(["sh", "-c", command], env=env, cwd=HERE, input=call,
                                      capture_output=True, text=True, timeout=20)

            broken = box + os.pathsep + "/usr/bin:/bin"
            done = sh(codex, broken)
            self.assertEqual((done.returncode, "refused" in done.stderr), (2, True))
            self.assertEqual(json.loads(sh(agy, broken).stdout)["decision"], "deny")
            works = os.path.dirname(sys.executable) + os.pathsep + "/usr/bin:/bin"
            done = sh(codex, works)
            self.assertEqual((done.returncode, done.stdout), (0, ""))
            self.assertEqual(json.loads(sh(agy, works).stdout)["decision"], "allow")


if __name__ == "__main__":
    unittest.main()
