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
ZSHRC="$HOME/.zshrc"

# Oh My Zsh loads its own prompt, plugins and aliases and would conflict.
if [[ -d "$HOME/.oh-my-zsh" ]] ||
   { [[ -f "$ZSHRC" ]] && grep -Ev '^[[:space:]]*#' "$ZSHRC" | grep -Eq 'oh-my-zsh|ohmyzsh'; }; then
  echo "Oh My Zsh is configured. Remove ~/.oh-my-zsh and its lines from ~/.zshrc first, then run this again." >&2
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

if [[ $OS == macos ]]; then
  BREW="$(command -v brew || true)"
  [[ -z "$BREW" && -x /opt/homebrew/bin/brew ]] && BREW=/opt/homebrew/bin/brew
  [[ -z "$BREW" && -x /usr/local/bin/brew ]] && BREW=/usr/local/bin/brew
  if [[ -z "$BREW" ]]; then
    echo "Homebrew is not installed. Install it from https://brew.sh, then run this again."
    exit 1
  fi
  # --no-upgrade: install what is missing, never upgrade what is already there.
  "$BREW" bundle --no-upgrade --file "$REPO/Brewfile"
else
  pkg_installed() {
    dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q 'ok installed'
  }
  apt_has_candidate() {
    [[ -n "$(apt-cache policy "$1" 2>/dev/null | awk '/Candidate:/ { print $2; exit }' | grep -v '^(none)$')" ]]
  }
  apt_lists_present() {
    compgen -G '/var/lib/apt/lists/*Packages*' >/dev/null 2>&1
  }

  MISSING=()
  MISSING_COUNT=0
  for pkg in zsh fzf zsh-autosuggestions zsh-syntax-highlighting fd-find bat ripgrep; do
    if ! pkg_installed "$pkg"; then
      MISSING+=("$pkg")
      MISSING_COUNT=$((MISSING_COUNT + 1))
    fi
  done
  NEED_EZA=0
  if ! pkg_installed eza && ! pkg_installed exa; then NEED_EZA=1; fi

  if [[ $MISSING_COUNT -gt 0 || $NEED_EZA -eq 1 ]]; then
    # Skip the refresh when only eza/exa is missing and the current lists
    # already show neither package (avoids apt-get update on every rerun).
    REFRESH=0
    if [[ $MISSING_COUNT -gt 0 ]] || ! apt_lists_present ||
       apt_has_candidate eza || apt_has_candidate exa; then
      REFRESH=1
    fi
    if [[ $REFRESH -eq 1 ]]; then
      if [[ $EUID -eq 0 ]]; then
        APT_GET=(apt-get)
      elif command -v sudo >/dev/null 2>&1; then
        # Prompt for the password once, not once per apt-get call.
        sudo -v
        APT_GET=(sudo apt-get)
      else
        echo "Installing packages needs root or sudo." >&2
        exit 1
      fi
      "${APT_GET[@]}" update
    fi
    if [[ $NEED_EZA -eq 1 ]]; then
      if apt_has_candidate eza; then
        MISSING+=(eza); MISSING_COUNT=$((MISSING_COUNT + 1))
      elif apt_has_candidate exa; then
        MISSING+=(exa); MISSING_COUNT=$((MISSING_COUNT + 1))
      fi
    fi
    if [[ $MISSING_COUNT -gt 0 ]]; then
      "${APT_GET[@]}" install -y "${MISSING[@]}"
    fi
  else
    echo "ok        apt packages already installed"
  fi
fi

# ── 2. Check the tools and plugin files are actually present ─────────────────
MISSING_CMDS=
for cmd in zsh fzf rg; do
  command -v "$cmd" >/dev/null 2>&1 || MISSING_CMDS="$MISSING_CMDS $cmd"
done
if ! command -v fd >/dev/null 2>&1 && ! command -v fdfind >/dev/null 2>&1; then
  MISSING_CMDS="$MISSING_CMDS fd"
fi
if ! command -v bat >/dev/null 2>&1 && ! command -v batcat >/dev/null 2>&1; then
  MISSING_CMDS="$MISSING_CMDS bat"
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
  echo "backed up ~/.zshrc to ~/.zshrc.machine-setup-$STAMP.bak"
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
    echo "ok        ~/.zshrc already loads $name"
  else
    backup_zshrc
    printf '\n# %s\n[ -f ~/.config/zsh/%s ] && source ~/.config/zsh/%s\n' "$comment" "$name" "$name" >> "$ZSHRC"
    echo "added     one line to ~/.zshrc for $name"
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
