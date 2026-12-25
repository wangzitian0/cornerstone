# cornerstone

The base every agent of mine builds its development environment on, whatever the project. Only the plain part: how to work, and how a machine is set up.

Two parts. Install either one without the other.

| Part | What it gives you | Install |
|---|---|---|
| `process/` | Working principles, five-step engineering flow skills, and stateless PR/delivery gates for Claude Code, Codex and Antigravity | `bash process/install.sh` |
| `setup/` | Shell, git and base tools, and the Claude Code, Codex and Antigravity (`agy`) command line clients, for macOS and Linux (`--skip-packages` or `--packages-only`) | `bash setup/install.sh` |

Both installers link files into your home directory. A file that is already there is moved into a new folder under `~/.dotfiles-backup/`, keeping its path, never over an earlier backup. That includes your git and ssh config: copy your name and email into `~/.gitconfig.local` and your own hosts into `~/.ssh/config.local`.

`setup/install.sh --skip-packages` only links the config files. `--packages-only` does everything else, for a setup that keeps its own dotfiles.

A client is installed by its vendor's installer, only when it is missing. Those installers edit shell start files, so the start files are put back as they were afterwards. What they held in the meantime is kept under `~/.dotfiles-backup/`.

## A new employee's identity

Run both installers, open a new `zsh`, and then give the employee its own accounts:

1. Git name and email, in `~/.gitconfig.local`:
   ```
   [user]
   	name = <name>
   	email = <email>
   ```
2. Sign in to each client: `claude auth login`, `codex login`, `agy login`. On a machine without a browser: `codex login --device-auth`, `agy login --no-browser`.
3. Sign in to GitHub: `gh auth login`.
4. Give it a 1Password service account token in `OP_SERVICE_ACCOUNT_TOKEN`, from wherever the machine keeps its secrets. Never commit it:
   ```bash
   export OP_SERVICE_ACCOUNT_TOKEN='<service account token>'
   ```

An employee has the same environment as its owner. What limits it is what its accounts may do, so give each account only the permissions the work needs.

## How you know it works

| Command | What it shows | What it cannot show |
|---|---|---|
| `bash verify.sh` | The repository alone installs into an empty `HOME`, every expected link is there, start files survive a failing installer, and Claude Code and Codex list the skills | Package installation; that Claude Code reads the principles |
| `uv run prove.py` | Z3: the model of the link step loses nothing, and the clock arithmetic is right for any offset. Runs: the real `link`, `p8`, `p9` and `tt` behave that way on the states and inputs it tries | States it does not try; every other line of the scripts |
| `bash clean-machine.sh` | Everything, starting from an empty Ubuntu image: each listed tool answers in a new `zsh`, the clone stays clean, a second run installs nothing | macOS; signing in |

A client that is not installed is reported as `SKIPPED`, never as a pass. The Antigravity client has no check yet.

A directory that sets `CLAUDE_CONFIG_DIR` or `CODEX_HOME` (with direnv, say) has its own config folder, and what was installed under `HOME` is only partly read there. `verify.sh` clears both, and says so with a `NOTE` when your shell has them.

Z3 proves properties of a model, not of a shell script. That is why every proof is paired with a run of the real code, and why each one must also catch a known-bad version.

## What this is not

No rendering engine, no background job, no probe that checks the tool itself, no switching between identities, no memory search.
Add something only after it was missed.

## License

Apache-2.0.
