# machine-setup

Terminal setup for macOS zsh: prompt, keybindings, history, fzf, suggestions,
highlighting, a few aliases and helpers. No oh-my-zsh or powerlevel10k, and not
a full machine setup.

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
  `grep` via rg; `find` via fd; `c` copies to the clipboard (``pwd | c``).
- **`reload`:** restarts the shell.
- **Mouse reset:** clears leftover mouse tracking before each prompt, so clicks
  after a dropped SSH session don't print junk.
- **`reap`:** picker of your listening TCP ports and portless orphan processes
  (type to filter, Tab to mark, Enter to stop, Esc to cancel); prints the list
  when piped.

## Install

1. Install [Homebrew](https://brew.sh).
2. Clone this repo and run `./install.sh`.
3. Open a new terminal; delete the clone if you like.

`./install.sh` is safe to rerun and skips anything already done:

1. Installs the seven `Brewfile` tools; never upgrades existing ones.
2. Copies `interactive.zsh` and `extras.zsh` to `~/.config/zsh/`; a differing
   existing file is kept as `<name>.backup-<time>`.
3. Appends one `source` line per file to `~/.zshrc` without touching anything
   else; before the first addition, `~/.zshrc` is copied to
   `~/.zshrc.machine-setup-<time>.bak`.

| Tool | Why |
|---|---|
| `fzf` | Ctrl-R and Ctrl-T |
| `zsh-autosuggestions` | Suggestions as you type |
| `zsh-syntax-highlighting` | Command colouring |
| `fd` | Lists files for Ctrl-T; the `find` alias |
| `bat` | Previews a file in Ctrl-T; the `cat` alias |
| `ripgrep` | The `grep` alias |
| `eza` | Previews a folder in Ctrl-T; the `ls`, `ll` and `lt` aliases |

## Good to know

- **macOS only.** `reap` relies on `launchctl`, `lsof` and macOS `ps`, and `c`
  uses `pbcopy`.
- **Aliases are interactive-only.** `grep`, `find`, `ls`, `cat` and the rest
  aren't exported, so scripts still get the real commands.
- **Homebrew is required.** `interactive.zsh` loads the plugins from
  `$HOMEBREW_PREFIX` (default `/opt/homebrew`).

## Changing things

Installed files are plain copies: editing them changes only that Mac. To change
the setup itself, edit the repo and rerun `./install.sh`.

## Optional: remote helpers

`optional/remote.zsh` is ignored by `install.sh`. It adds:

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
