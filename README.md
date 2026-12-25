# cornerstone

The base every agent of mine builds its development environment on, whatever the project. Only the plain part: how to work, and how a machine is set up.

Two parts. Install either one without the other.

| Part | What it gives you | Install |
|---|---|---|
| `process/` | Working principles, five-step engineering flow skills, and stateless PR/delivery gates for Claude Code, Codex and Antigravity | `bash process/install.sh` |
| `setup/` | Shell, git and base tools for macOS and Linux (`--skip-packages` or `--packages-only`) | `bash setup/install.sh` |

Both installers link files into your home directory. A file that is already there is moved into a new folder under `~/.dotfiles-backup/`, keeping its path, never over an earlier backup. That includes your git and ssh config: copy your name and email into `~/.gitconfig.local` and your own hosts into `~/.ssh/config.local`.

## How you know it works

| Command | What it shows | What it cannot show |
|---|---|---|
| `bash verify.sh` | The repository alone installs into an empty `HOME`, every expected link is there, and Claude Code and Codex list the skills | Package installation; that Claude Code reads the principles |
| `uv run prove.py` | Z3: the model of the link step loses nothing, and the clock arithmetic is right for any offset. Runs: the real `link`, `p8`, `p9` and `tt` behave that way on the states and inputs it tries | States it does not try; every other line of the scripts |
| `bash clean-machine.sh` | Everything, starting from an empty Ubuntu image | macOS |

A client that is not installed is reported as `SKIPPED`, never as a pass. The Antigravity client has no check yet.

A directory that sets `CLAUDE_CONFIG_DIR` or `CODEX_HOME` (with direnv, say) has its own config folder, and what was installed under `HOME` is only partly read there. `verify.sh` clears both, and says so with a `NOTE` when your shell has them.

Z3 proves properties of a model, not of a shell script. That is why every proof is paired with a run of the real code, and why each one must also catch a known-bad version.

## What this is not

No rendering engine, no background job, no probe that checks the tool itself, no switching between identities, no memory search.
Add something only after it was missed.

## License

Apache-2.0.
