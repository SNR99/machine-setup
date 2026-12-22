#!/bin/bash
# Set up how the terminal behaves: prompt, key bindings, suggestions,
# highlighting, fuzzy finder, plus the tool aliases and the `reload` and `reap`
# commands. Nothing else.
#
#   ./install.sh
#
# The files are copied into ~/.config/zsh, so this folder can be deleted
# afterwards.
#
# Safe to run again at any time: every step is skipped if already done.
set -euo pipefail

REPO="$(cd "$(dirname "$0")" && pwd)"
CONF="$HOME/.config/zsh"
ZSHRC="${ZDOTDIR:-$HOME}/.zshrc"
STATE_FILE="$CONF/.machine-setup-packages"
case "$ZSHRC" in
  "$HOME"/*) ZSHRC_LABEL="~/${ZSHRC#"$HOME"/}" ;;
  *) ZSHRC_LABEL="$ZSHRC" ;;
esac

# Oh My Zsh loads its own prompt, plugins and aliases and would conflict.
if [[ -d "$HOME/.oh-my-zsh" ]] ||
   { [[ -f "$ZSHRC" ]] && grep -Ev '^[[:space:]]*#' "$ZSHRC" | grep -Eq 'oh-my-zsh|ohmyzsh'; }; then
  echo "Oh My Zsh is configured. Remove ~/.oh-my-zsh and its lines from $ZSHRC_LABEL first, then run this again." >&2
  exit 1
fi

# ── 1. The tools the two files use ───────────────────────────────────────────
case "$(uname -s)" in
  Darwin) OS=macos ;;
  Linux)
    if command -v apt-get >/dev/null 2>&1; then OS=debian
    else
      echo "This script supports macOS and Debian-based Linux (needs apt-get)." >&2
      exit 1
    fi ;;
  *)
    echo "Unsupported system: $(uname -s). This script supports macOS and Debian-based Linux." >&2
    exit 1 ;;
esac

case "$OS" in
  macos)
    # shellcheck source=scripts/packages-macos.sh
    source "$REPO/scripts/packages-macos.sh"
    install_packages "$REPO/Brewfile" "$STATE_FILE" ;;
  debian)
    # shellcheck source=scripts/packages-debian.sh
    source "$REPO/scripts/packages-debian.sh"
    install_packages "$STATE_FILE" ;;
esac

# ── 2. Check the tools and plugin files are actually present ─────────────────
MISSING_CMDS=
for cmd in zsh fzf rg base64 tr; do
  command -v "$cmd" >/dev/null 2>&1 || MISSING_CMDS="$MISSING_CMDS $cmd"
done
if ! command -v fd >/dev/null 2>&1 && ! command -v fdfind >/dev/null 2>&1; then
  MISSING_CMDS="$MISSING_CMDS fd"
fi
if ! command -v bat >/dev/null 2>&1 && ! command -v batcat >/dev/null 2>&1; then
  MISSING_CMDS="$MISSING_CMDS bat"
fi
if [[ $OS == macos ]]; then
  for cmd in lsof launchctl; do
    command -v "$cmd" >/dev/null 2>&1 || MISSING_CMDS="$MISSING_CMDS $cmd"
  done
elif ! command -v ss >/dev/null 2>&1 && ! command -v lsof >/dev/null 2>&1; then
  echo "note: neither ss nor lsof found; reap cannot list ports." >&2
fi
if [[ -n "$MISSING_CMDS" ]]; then
  echo "Missing commands:$MISSING_CMDS" >&2
  exit 1
fi

plugin_found() {
  local rel="$1"
  if [[ -n ${HOMEBREW_PREFIX:-} && -r "$HOMEBREW_PREFIX/share/$rel" ]]; then
    return 0
  fi
  [[ -r "/opt/homebrew/share/$rel" || -r "/usr/local/share/$rel" || -r "/usr/share/$rel" ]]
}
for rel in zsh-autosuggestions/zsh-autosuggestions.zsh zsh-syntax-highlighting/zsh-syntax-highlighting.zsh; do
  if ! plugin_found "$rel"; then
    echo "Missing zsh plugin file: $rel" >&2
    exit 1
  fi
done
if ! command -v eza >/dev/null 2>&1 && ! command -v exa >/dev/null 2>&1; then
  echo "note: neither eza nor exa found; ls/ll/lt aliases stay plain." >&2
fi

# ── 3. Put each file in ~/.config/zsh, and make ~/.zshrc load it ─────────────
# ~/.zshrc gets one line at the end per file, only if no active line there
# sources the file yet; nothing else in ~/.zshrc is touched. Before the first
# line is added, ~/.zshrc is copied to ~/.zshrc.machine-setup-<time>.bak.
mkdir -p "$CONF"
STAMP="$(date +%Y%m%d-%H%M%S)"
ZSHRC_BACKED_UP=

# Copy ~/.zshrc aside once per run, just before it is first changed
# (there is nothing to copy if this run is creating it)
backup_zshrc() {
  [[ -n "$ZSHRC_BACKED_UP" ]] && return 0
  ZSHRC_BACKED_UP=1
  [[ -f "$ZSHRC" ]] || return 0
  cp -p "$ZSHRC" "$ZSHRC.machine-setup-$STAMP.bak"
  echo "backed up $ZSHRC_LABEL to $ZSHRC_LABEL.machine-setup-$STAMP.bak"
}

# Does ~/.zshrc already source this file? Ignore commented-out lines.
loads_file() {
  local name="$1" escaped
  [[ -f "$ZSHRC" ]] || return 1
  escaped="$(printf '%s' "$name" | sed 's/[.[\*^$]/\\&/g')"
  grep -Ev '^[[:space:]]*#' "$ZSHRC" |
    grep -Eq "(^|[[:space:];])(source|\.)[[:space:]]+[\"']?[^[:space:]]*\.config/zsh/$escaped[\"']?([[:space:];]|$)"
}

install_file() {
  local name="$1" comment="$2"
  local src="$REPO/$name" dest="$CONF/$name"

  if [[ -f "$dest" && ! -L "$dest" ]] && cmp -s "$dest" "$src"; then
    echo "ok        ~/.config/zsh/$name (up to date)"
  else
    # A different file you may have edited is kept; an old link is just replaced.
    if [[ -f "$dest" && ! -L "$dest" ]]; then
      mv "$dest" "$dest.backup-$STAMP"
      echo "backed up existing file to $dest.backup-$STAMP"
    fi
    rm -f "$dest"
    cp "$src" "$dest"
    echo "copied    ~/.config/zsh/$name"
  fi

  if loads_file "$name"; then
    echo "ok        $ZSHRC_LABEL already loads $name"
  else
    backup_zshrc
    printf '\n# %s\n[ -f ~/.config/zsh/%s ] && source ~/.config/zsh/%s\n' "$comment" "$name" "$name" >> "$ZSHRC"
    echo "added     one line to $ZSHRC_LABEL for $name"
  fi
}

install_file interactive.zsh "Prompt, shell options, fzf, autosuggestions, syntax highlighting"
install_file extras.zsh      "Tool aliases, reload and reap"

ZSH_BIN="$(command -v zsh || true)"
USER_NAME="${USER:-$(id -un 2>/dev/null || true)}"
LOGIN_SHELL="${SHELL:-}"
if [[ $OS == macos ]]; then
  DS_SHELL="$(dscl . -read "/Users/$USER_NAME" UserShell 2>/dev/null | awk '{print $2}')" || true
  [[ -n "$DS_SHELL" ]] && LOGIN_SHELL="$DS_SHELL"
else
  PASSWD_SHELL="$(getent passwd "$USER_NAME" 2>/dev/null | cut -d: -f7)" || true
  [[ -n "$PASSWD_SHELL" ]] && LOGIN_SHELL="$PASSWD_SHELL"
fi
if [[ -n "$ZSH_BIN" && "${LOGIN_SHELL##*/}" != zsh ]]; then
  echo
  echo "Note: your login shell is ${LOGIN_SHELL:-unknown}, not zsh."
  echo "To use this setup in new terminals, run: chsh -s $ZSH_BIN"
fi

echo
echo "Done. Open a new terminal to see it. This folder is no longer needed and can be deleted."
