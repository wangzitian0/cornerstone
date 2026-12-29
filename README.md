# cornerstone

The base every agent of mine builds its development environment on, whatever the project. Only the plain part: how to work, and how a machine is set up.

Two parts.

| Part | What it gives you | Install |
|---|---|---|
| `process/` | Working principles, shared delivery rules, five-step engineering flow skills, and stateless PR/delivery gates for Claude Code, Codex and Antigravity | `bash process/install.sh` |
| `setup/` | Shell, git and base tools, Node and Python at listed versions, the Claude Code, Codex and Antigravity (`agy`) command line clients, their desktop apps where there is a desktop, and tool servers for browser control and documentation lookup, for macOS and Linux | `bash init.sh` installs both parts |

## A new machine

```bash
sudo apt-get install -y git     # macOS: xcode-select --install
git clone https://github.com/wangzitian0/cornerstone && cd cornerstone
CORNERSTONE_PROFILE=owner bash init.sh
```

## Profiles

`init.sh` installs by what the place says it is: `CORNERSTONE_PROFILE`, or else what an earlier run saved in `~/.config/cornerstone/profile`.

| Profile | For | Gets |
|---|---|---|
| none, or `cloud` | a hosted agent session, or any place that does not say | rules and skills; downloads nothing and touches no config |
| `owner` | your own machine | everything |
| `employee` | a digital employee's machine | everything |

A name that is not in the table is an error. `owner` and `employee` are saved, so later runs need not say it again.

**One script for every place.** [`init.sh`](init.sh) alone is enough: without the rest beside it, it fetches this repository to `~/cornerstone` and runs from there. A cloud environment of Claude Code takes it as its setup script: in the environment's settings, under Setup script, choose that file. Choosing a file replaces what the box held, so keep any lines of your own that were there. With no profile, a failure does not stop the session; its instructions say so. With a profile, it fails.

A cloud setup script runs before the dialog's variables are set, so a profile there is a line near the top of the script: `export CORNERSTONE_PROFILE=employee`. Where a platform has set git up (it signs in to a proxy), its shell, git and ssh config are left alone. The result is cached, so a new rule reaches new sessions when the cache expires or the script changes.

## A whole machine

`init.sh` asks for one thing that you may skip, a 1Password service account token, installs both parts, and ends with what only a person can do: signing in to the clients. It starts a pinned Ansible, and [`setup/playbook.yml`](setup/playbook.yml) does the rest, so running it again changes only what differs.

| | |
|---|---|
| `bash init.sh --check` | changes nothing, and lists the packages, versions, clients and tool servers that differ. It does not look at config files or rules, and says so |
| `bash init.sh --skip-packages` | config files, rules and skills only; installs nothing |
| `bash init.sh --packages-only` | packages, tools and clients, for a setup that keeps its own dotfiles |

**Desktop or server.** On macOS, and on Linux where a graphical desktop is installed, `init.sh` also installs the Claude, ChatGPT (which holds Codex) and Antigravity apps, from their vendors' apt sources or Homebrew. A server gets the command line clients only. A system that a vendor does not support is named in a `NOT INSTALLED` line: ChatGPT needs Ubuntu 24.04 or Debian 13, the macOS apps need macOS 13, and other Debian derivatives get no app. In local sessions the apps read the same rules, skills and tool servers as the command line clients, by their vendors' documentation. They differ in this:

- What `with-env` adds does not reach them: for an app, sign in with `gh auth login` and put your name and email in `~/.gitconfig.local`.
- A `CLAUDE_CONFIG_DIR` or `CODEX_HOME` that a directory sets does not reach them.
- Each app carries its own engine, whose version can differ from the command line client's.
- Claude's app has its own sign-in.
- After the first run, log out of the desktop and in again, so that the apps read the new shell.

**Versions** are listed once, in [`setup/versions.conf`](setup/versions.conf). [`mise`](https://mise.jdx.dev) installs Node and Python. A project pins its own tools in its own repository (`.tool-versions`, `.nvmrc`, `.python-version`); `mise` reads those, and nothing here knows about any project.

**1Password, if you use it.** The token is kept in `~/.config/cornerstone/op-token`, readable by you alone, and every `zsh` exports it. So `op` works for you and for the agents you start, which read what they need from the vaults that the token opens. Everything else that runs in your shell can use it too: give the account only what it may read. Without 1Password, press Enter, and export your values yourself or put them in the env file [below](#variables-and-secrets).

On Linux `init.sh` also makes `zsh` your login shell.

## What lands where

Skills and tools are linked into your home directory. The shell start files, the git and ssh config and Claude Code's `CLAUDE.md` are small files of your own that read the shared ones, so that what a tool writes into them stays on your machine. Codex and Antigravity get a copy of the principles and rules: run `process/install.sh` again after a pull. The installer also turns off two Codex features: `omit_skill_descriptions`, without which Codex sends no skill descriptions, and `shell_snapshot`, which writes every exported variable, tokens too, into a file while a session runs.

A file that is already there is moved into a new folder under `~/.dotfiles-backup/`, keeping its path, never over an earlier backup; `~/.zprofile` is the exception: a file keeps its lines and gets ours after them, and a link becomes `~/.zprofile.yours`, which the new file reads first. That includes your git and ssh config: copy your name and email into `~/.gitconfig.local` and your own hosts into `~/.ssh/config.local`; a tool that adds hosts writes its own file in `~/.ssh/config.d/`. On a machine set up by an earlier version, running the installers again turns its links into files.

A client is installed by its vendor's installer, only when it is missing. Those installers edit shell start files, so the start files are put back as they were afterwards. What they held in the meantime is kept under `~/.dotfiles-backup/`.

## Variables and secrets

`with-env <command>` runs one command with the variables of `~/.config/cornerstone/env`. `init.sh` writes that file from [`.env.example`](.env.example), outside the repository.

```bash
with-env claude
```

A value is written as it is, or as a 1Password reference (`op://<vault id>/<item id>/<field>`) that is read when the command starts and saved nowhere. The command gets the 1Password token too, where there is one. The file is read by the 1Password CLI, which `init.sh` installs; values written as they are need no 1Password account. Put a value that holds a `$` or a `#` in single quotes, or it is cut short without a message.

The token is `OP_SERVICE_ACCOUNT_TOKEN`, or the file `~/.config/cornerstone/op-token` (`chmod 600`); where the 1Password app's command line integration is on, you need neither. Any program that runs as you can use it: what limits an employee is what its accounts may do.

## A new employee's identity

Run `CORNERSTONE_PROFILE=employee bash init.sh`, open a new `zsh`, and then give the employee its own accounts:

1. Git name and email, in `~/.gitconfig.local`, or as `GIT_AUTHOR_*` and `GIT_COMMITTER_*` in the env file. The latter win over every repository's own settings.
2. Sign in to each client: `claude auth login`, `codex login`, `agy login`. On a machine without a browser: `codex login --device-auth`, `agy login --no-browser`. Claude Code also takes `CLAUDE_CODE_OAUTH_TOKEN` (from `claude setup-token`); a first interactive start on a machine may still ask you to sign in.
3. GitHub: `GH_TOKEN` in the env file, or `gh auth login`.
4. A 1Password service account token, if the env file holds references.

An employee has the same environment as its owner, so give each account only the permissions the work needs.

## Secrets in this repository

It is public. CI scans its whole history with [`gitleaks`](.gitleaks.toml), after a push: a secret found there has to be revoked. Before a push, GitHub's push protection, on by default for your account, stops the kinds it knows.

## How you know it works

| Command | What it shows | What it cannot show |
|---|---|---|
| `bash verify.sh` | The repository alone installs into an empty `HOME`; what tools write stays out of it; `with-env` reads an env file; `zsh` exports a kept 1Password token; each installed client receives the rules and skills, and an empty `HOME` does not (`delivery.py`) | Package installation; reading from a real 1Password account |
| `uv run prove.py` | Z3: the model of the step that puts a file in place loses nothing, and the clock arithmetic is right for any offset. Runs: the real `link`, `include_file`, `copy_file`, `p8`, `p9` and `tt` behave that way on the states and inputs it tries | States it does not try; every other line of the scripts |
| `python3 delivery.py` | The same for your own setup, as a session started in the current folder sees it | Whether the agent obeys what it receives |
| `bash clean-machine.sh` | `init.sh` on an empty Ubuntu image, as a user with sudo: the listed versions answer in a new `zsh`, each tool server answers, a project's `.nvmrc` wins, a second run changes nothing, `--check` reports a difference without changing it | macOS; signing in; a real 1Password account |

A client that is not installed is reported as `SKIPPED`, never as a pass. `delivery.py` stands in for the model on your machine, so it needs no account and no token.

Rules that belong to one machine go in `~/.config/cornerstone/rules.local.md`. The installer adds them after the shared ones, and they never enter this repository.

A directory that sets `CLAUDE_CONFIG_DIR` or `CODEX_HOME` (with direnv, say) has its own config folder, and what was installed under `HOME` is only partly read there. `verify.sh` clears both, and says so with a `NOTE` when your shell has them.

Z3 proves properties of a model, not of a shell script. That is why every proof is paired with a run of the real code, and why each one must also catch a known-bad version.

## What this is not

No rendering engine, no background job, no probe that checks the tool itself, no switching between identities, no memory search.
Add something only after it was missed.

## License

Apache-2.0.
