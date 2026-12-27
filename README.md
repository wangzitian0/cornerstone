# cornerstone

The base every agent of mine builds its development environment on, whatever the project. Only the plain part: how to work, and how a machine is set up.

Three parts. Each installs without the others.

| Part | What it gives you | Install |
|---|---|---|
| `process/` | Working principles, five-step engineering flow skills, and stateless PR/delivery gates for Claude Code, Codex and Antigravity | `bash process/install.sh` |
| `setup/` | Shell, git and base tools, and the Claude Code, Codex and Antigravity (`agy`) command line clients, for macOS and Linux (`--skip-packages` or `--packages-only`) | `bash setup/install.sh` |
| `gate/` | Optional: a hook that asks before a production change, and refuses to print or overwrite a secret | a plugin, [below](#the-gate-optional) |

Skills and tools are linked into your home directory. The shell start files, the git and ssh config and Claude Code's `CLAUDE.md` are small files of your own that read the shared ones, so that what a tool writes into them stays on your machine. Codex and Antigravity get a copy of the principles: run `process/install.sh` again after a pull.

A file that is already there is moved into a new folder under `~/.dotfiles-backup/`, keeping its path, never over an earlier backup. That includes your git and ssh config: copy your name and email into `~/.gitconfig.local` and your own hosts into `~/.ssh/config.local`. On a machine set up by an earlier version, running the installers again turns its links into files.

`setup/install.sh --skip-packages` only puts the config files in place. `--packages-only` does everything else, for a setup that keeps its own dotfiles.

A client is installed by its vendor's installer, only when it is missing. Those installers edit shell start files, so the start files are put back as they were afterwards. What they held in the meantime is kept under `~/.dotfiles-backup/`.

## Variables and secrets

`with-env <command>` runs one command with the variables of `~/.config/cornerstone/env`. The installer writes that file from [`.env.example`](.env.example), outside the repository.

```bash
with-env claude
```

A value is written as it is, or as a 1Password reference (`op://<vault id>/<item id>/<field>`) that is read when the command starts and saved nowhere. The command does not get the 1Password token. The file is read by the 1Password CLI, which the installer installs; values written as they are need no 1Password account. Put a value that holds a `$` or a `#` in single quotes, or it is cut short without a message.

The token is `OP_SERVICE_ACCOUNT_TOKEN`, or the file `~/.config/cornerstone/op-token` (`chmod 600`); where the 1Password app's command line integration is on, you need neither. Keeping the token out of a command's environment does not put it out of reach of a program that runs as you: what limits an employee is what its accounts may do.

## A new employee's identity

Run both installers, open a new `zsh`, and then give the employee its own accounts:

1. Git name and email, in `~/.gitconfig.local`, or as `GIT_AUTHOR_*` and `GIT_COMMITTER_*` in the env file. The latter win over every repository's own settings.
2. Sign in to each client: `claude auth login`, `codex login`, `agy login`. On a machine without a browser: `codex login --device-auth`, `agy login --no-browser`. Claude Code also takes `CLAUDE_CODE_OAUTH_TOKEN` (from `claude setup-token`); a first interactive start on a machine may still ask you to sign in.
3. GitHub: `GH_TOKEN` in the env file, or `gh auth login`.
4. A 1Password service account token, if the env file holds references.

An employee has the same environment as its owner, so give each account only the permissions the work needs.

## The gate (optional)

`gate/` is a plugin with one hook, which reads a tool call before it runs. It is for a machine whose accounts can reach production. Leave it out where account permissions are the limit, as on an employee's.

| The call | Claude Code | Codex | Antigravity |
|---|---|---|---|
| Can change production: deploy, apply, publish, write a production secret or data, destroy volumes or data, change DNS or hosts | asks you | refuses: it cannot ask | asks you |
| Would put a secret value into the transcript | refuses | refuses | refuses |
| Writes a secret file (`.env`, private keys, `tfstate`, `tfvars`) | refuses | refuses | refuses |
| Anything else | no verdict | no verdict | passes it on |

The Antigravity column follows its documentation and has not been tried in a signed-in session. Claude Code and Codex were.

Install it from the GitHub repository (`<owner>/cornerstone`):

```bash
claude plugin marketplace add <owner>/cornerstone && claude plugin install gate@cornerstone
codex plugin marketplace add <owner>/cornerstone && codex plugin add gate@cornerstone
agy plugin install <your clone>/gate
```

Then, in Codex, open `/hooks` and trust the gate's hook: **until you do, Codex skips it without a word**. A Claude Code marketplace added from a local path is read straight from that folder, so another branch there means another gate. `claude plugin uninstall gate@cornerstone` takes it out again.

What it does not do. It reads the text of a call, so it stops mistakes, not an agent that means to get around it, and an agent that may edit the client's settings can turn it off. It does not look inside a script (`python -c`, or a deploy script when neither its name nor its arguments say what and where), at MCP or browser tools, or at a file you `@`-mention. After a context switch to production, a `kubectl apply` that names no environment passes. It knows production by the word `prod` or `production` in a command: a host, context or database named otherwise is not seen as production. It needs `python3`, and Claude Code 2.1.295 or later to refuse when the hook itself fails.

## Secrets in this repository

It is public. CI scans its whole history with [`gitleaks`](.gitleaks.toml), after a push: a secret found there has to be revoked. Before a push, GitHub's push protection, on by default for your account, stops the kinds it knows.

## How you know it works

| Command | What it shows | What it cannot show |
|---|---|---|
| `bash verify.sh` | The repository alone installs into an empty `HOME`; what tools write stays out of it; `with-env` reads an env file; Claude Code and Codex list the skills and load the principles; the gate blocks and passes what its tests say, and each installed client takes the plugin | Package installation; reading from a real 1Password account |
| `uv run prove.py` | Z3: the model of the step that puts a file in place loses nothing, and the clock arithmetic is right for any offset. Runs: the real `link`, `include_file`, `copy_file`, `p8`, `p9` and `tt` behave that way on the states and inputs it tries | States it does not try; every other line of the scripts |
| `bash clean-machine.sh` | Everything, starting from an empty Ubuntu image: each listed tool answers in a new `zsh`, the clone stays clean, a second run installs nothing | macOS; signing in |

A client that is not installed is reported as `SKIPPED`, never as a pass. For Antigravity only the plugin install is checked, not what the client does with it.

A directory that sets `CLAUDE_CONFIG_DIR` or `CODEX_HOME` (with direnv, say) has its own config folder, and what was installed under `HOME` is only partly read there. `verify.sh` clears both, and says so with a `NOTE` when your shell has them.

Z3 proves properties of a model, not of a shell script. That is why every proof is paired with a run of the real code, and why each one must also catch a known-bad version.

## What this is not

No rendering engine, no background job, no probe that checks the tool itself, no switching between identities, no memory search.
Add something only after it was missed.

## License

Apache-2.0.
