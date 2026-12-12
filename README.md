# scripts

The small command-line tools I keep on every machine, installed into `~/.bin` and kept current with git.


## Install

```bash
curl -fsSL https://raw.githubusercontent.com/seanhelling/scripts/main/install.sh | bash
```

This:

1. Clones the repo to `~/.local/share/scripts`. Override with `SCRIPTS_HOME`.
2. Symlinks every script in `bin/` into `~/.bin`.
3. Adds `~/.bin` to `PATH` in `~/.profile` and `~/.bashrc` (and in `~/.bash_profile`, if you have one), if it isn't already there.
4. Checks for the tools some scripts rely on and lists any that are missing. Run `shellupdate` in a terminal to be offered an `apt-get` install; under `curl | bash` there's no terminal to ask in.

### Options

| Option | Effect |
|---|---|
| `--no-deps` | Skip the tool check. |
| `--install-deps` | Install missing tools with `apt-get` without asking (uses sudo). The terminal installer passes this. |
| `--no-path` | Don't touch `~/.profile` or `~/.bashrc`. |
| `--branch B` | Install from branch `B` instead of `main`. An existing checkout is switched to `B`, unless it has local changes. |

The installer never writes zsh startup files. If you use zsh with the companion [`terminal`](https://github.com/seanhelling/terminal) setup, its `~/.zshenv` already puts `~/.bin` on `PATH`. Otherwise add this to `~/.zshenv`:

```bash
export PATH="$PATH:$HOME/.bin"
```

## Update

```bash
shellupdate
```

`shellupdate` runs `git pull --ff-only` in the checkout, links any new scripts, and removes links to scripts that were deleted. It never replaces a file in `~/.bin` that it didn't create; use `--force` for that. If you move the checkout, run `shellupdate --force` once from the new location so the old links are replaced.

If the pull can't fast-forward, it stops before changing any links and says why. That happens when you've edited a script inside the checkout that the update also changes, or when the network is down. Local edits to other scripts are kept.

| Option | Effect |
|---|---|
| `--list` | Print the scripts in the package. |
| `--purge` | Remove the links this package created. |
| `--basedir DIR` | Link into `DIR` instead of `~/.bin`. |
| `-v`, `-d`, `-q` | Verbose, debug or quiet output. |
| `--no-pull` | Skip `git pull`. |
| `--no-deps` | Skip the tool check. |
| `--install-deps` | Install missing tools with `apt-get` without asking. |

## Adding or changing a script

1. Put the file in `bin/` and make it executable (`chmod +x`).
2. Commit and push.
3. Run `shellupdate` on each machine; new scripts are linked automatically.

Scripts can source each other by name (`source colorslib`), because `~/.bin` is on `PATH`.

## Development

```bash
bash tests/run                 # all tests
bash tests/run tests/test_install.sh
```

The tests run in a throwaway `HOME`, and never touch yours or use the network. CI runs them on Ubuntu, and on macOS under the stock `/bin/bash` 3.2, with `shellcheck`.
