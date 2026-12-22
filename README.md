# machine-setup

Terminal setup for zsh on macOS and Debian-based Linux (Debian, Ubuntu, ...):
prompt, keybindings, history, fzf, suggestions, highlighting, a few aliases
and helpers. No oh-my-zsh or powerlevel10k, and not a full machine setup.

## What you get

`interactive.zsh`:

- **Prompt:** current folder on one line, `❯` on the next, green or red by the
  last exit status; collapses to `❯` once a command is entered.
- **Editing:** empty Enter does nothing; Esc Esc toggles `sudo` on the current
  or previous command; Up/Down search history by the typed prefix.
- **History:** shared, duplicates dropped; Ctrl-R searches history via fzf.
- **Files:** Ctrl-T opens an fzf picker with bat file and eza folder previews.
- **Shell:** folder name auto-`cd`s, `...`/`....` go up two/three levels;
  case-insensitive, coloured, grouped completion.
- **Suggestions and highlighting:** grey history suggestions (→ accepts) and
  green/red command colouring.

`extras.zsh`:

- **Aliases:** `ls`, `ll`, `lt` via eza (`lt -L 4` deeper); `cat` via bat;
  `grep` via rg; `find` via fd. On Debian, `bat` and `fd` aliases are added
  for `batcat` and `fdfind` when those are the only binaries present.
- **`reload`:** restarts the shell.
- **Mouse reset:** clears leftover mouse tracking before each prompt, so clicks
  after a dropped SSH session don't print junk.
- **`reap`:** picker of your listening TCP ports and portless orphan processes
  (type to filter, Tab to mark, Enter to stop, Esc to cancel); prints the list
  when piped. Uses `lsof` and `launchctl` on macOS, `ss` and `ps` on Linux.

## Install

1. On macOS, install [Homebrew](https://brew.sh). On Debian-based Linux,
   `apt-get` is used (with `sudo` if not running as root).
2. Clone this repo and run `./install.sh`.
3. Open a new terminal; delete the clone if you like.

`./install.sh` refuses to run while oh-my-zsh is configured (`~/.oh-my-zsh`
or its lines in `~/.zshrc`). Otherwise it is safe to rerun and skips anything
already done:

1. Installs the tools the scripts need. On macOS, the seven `Brewfile` tools
   are installed with Homebrew and existing ones are never upgraded. On
   Debian-based Linux, missing packages (`zsh` if needed, `fzf`,
   `zsh-autosuggestions`, `zsh-syntax-highlighting`, `fd-find`, `bat`,
   `ripgrep`, and `eza` or `exa`) are installed with `apt-get`.
2. Verifies the required commands and zsh plugin files are present.
3. Copies `interactive.zsh` and `extras.zsh` to `~/.config/zsh/`; a differing
   existing file is kept as `<name>.backup-<time>`.
4. Appends one `source` line per file to `~/.zshrc` without touching anything
   else, skipping when an active line already sources the file (comments
   don't count); before the first addition, `~/.zshrc` is copied to
   `~/.zshrc.machine-setup-<time>.bak`.
5. If your login shell isn't zsh, prints the `chsh` command to switch.

| Tool | Debian package | Why |
|---|---|---|
| `fzf` | `fzf` | Ctrl-R and Ctrl-T |
| `zsh-autosuggestions` | `zsh-autosuggestions` | Suggestions as you type |
| `zsh-syntax-highlighting` | `zsh-syntax-highlighting` | Command colouring |
| `fd` | `fd-find` (`fdfind`) | Lists files for Ctrl-T; the `find` alias |
| `bat` | `bat` (`batcat`) | Previews a file in Ctrl-T; the `cat` alias |
| `ripgrep` | `ripgrep` | The `grep` alias |
| `eza` | `eza` (or `exa`) | Previews a folder in Ctrl-T; the `ls`, `ll` and `lt` aliases |

## Good to know

- **macOS and Debian-based Linux.** `reap` uses `launchctl` and `lsof` on
  macOS, and `ss` and `ps` on Linux (falling back to `lsof` if `ss` is
  missing).
- **Aliases are interactive-only.** `grep`, `find`, `ls`, `cat` and the rest
  aren't exported, so scripts still get the real commands.
- **Plugin locations.** On macOS, `interactive.zsh` looks in
  `$HOMEBREW_PREFIX`, `/opt/homebrew` and `/usr/local`; on Debian it uses
  `/usr/share`. Debian's `fd` and `bat` binaries are detected as `fdfind` and
  `batcat`, with `fd` and `bat` aliases added when only those exist. If
  neither `eza` nor `exa` is available, `ls`, `ll` and `lt` keep their normal
  shell behaviour.

## Changing things

Installed files are plain copies: editing them changes only that machine. To
change the setup itself, edit the repo and rerun `./install.sh`.

## Optional: remote helpers

`optional/remote.zsh` is ignored by `install.sh` and works on both macOS and
Linux. It adds:

- **`code-remote`:** opens a remote folder in VS Code profile `remote` (needs
  the `code` command and Remote - SSH).
- **`claude-remote`:** runs Claude in tmux on the remote (needs `tmux`, `zsh`,
  `claude` there); survives disconnects and reattaches on rerun.

Both ask for the machine (`Host` entries in `~/.ssh/config` and `Include`s),
username (prefilled from `ssh -G`), and folder (one-level browser from home:
Enter opens, → goes in, ← goes up, typing filters, Esc cancels; hidden folders
skipped). Menus use fzf when installed, else a numbered list.

```sh
cp optional/remote.zsh ~/.config/zsh/remote.zsh
echo '[ -f ~/.config/zsh/remote.zsh ] && source ~/.config/zsh/remote.zsh' >> ~/.zshrc
```

## Not in here

The rest of `~/.zshrc` (aliases, PATH, helpers), other dotfiles, git settings,
apps, and their settings.
