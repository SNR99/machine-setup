#!/bin/bash
# Remove machine-setup's zsh files and its ~/.zshrc lines.
#
#   ./uninstall.sh            remove files and loader lines, keep packages
#   ./uninstall.sh --purge    also remove packages that install.sh recorded
#                             as newly installed (never zsh)
set -euo pipefail

REPO="$(cd "$(dirname "$0")" && pwd)"
CONF="$HOME/.config/zsh"
ZSHRC="${ZDOTDIR:-$HOME}/.zshrc"
STATE_FILE="$CONF/.machine-setup-packages"
case "$ZSHRC" in
  "$HOME"/*) ZSHRC_LABEL="~/${ZSHRC#"$HOME"/}" ;;
  *) ZSHRC_LABEL="$ZSHRC" ;;
esac

PURGE=0
case "${1:-}" in
  "") ;;
  --purge) PURGE=1 ;;
  -h|--help)
    echo "Usage: $0 [--purge]"
    exit 0 ;;
  *)
    echo "Unknown option: $1" >&2
    exit 2 ;;
esac

STAMP="$(date +%Y%m%d-%H%M%S)"

if [[ -f "$ZSHRC" ]] && grep -Fqx \
  -e "# Prompt, shell options, fzf, autosuggestions, syntax highlighting" \
  -e "[ -f ~/.config/zsh/interactive.zsh ] && source ~/.config/zsh/interactive.zsh" \
  -e "# Tool aliases, reload and reap" \
  -e "[ -f ~/.config/zsh/extras.zsh ] && source ~/.config/zsh/extras.zsh" \
  "$ZSHRC"; then
  tmp="$(mktemp "${TMPDIR:-/tmp}/machine-setup.XXXXXX")"
  trap 'rm -f "$tmp"' EXIT
  awk '
    $0 == "# Prompt, shell options, fzf, autosuggestions, syntax highlighting" { next }
    $0 == "[ -f ~/.config/zsh/interactive.zsh ] && source ~/.config/zsh/interactive.zsh" { next }
    $0 == "# Tool aliases, reload and reap" { next }
    $0 == "[ -f ~/.config/zsh/extras.zsh ] && source ~/.config/zsh/extras.zsh" { next }
    { lines[++n] = $0 }
    END {
      while (n > 0 && lines[n] == "") n--
      for (i = 1; i <= n; i++) print lines[i]
    }
  ' "$ZSHRC" > "$tmp"
  cp -p "$ZSHRC" "$ZSHRC.machine-setup-uninstall-$STAMP.bak"
  cat "$tmp" > "$ZSHRC"
  echo "removed   machine-setup lines from $ZSHRC_LABEL"
  echo "backed up $ZSHRC_LABEL to $ZSHRC_LABEL.machine-setup-uninstall-$STAMP.bak"
  rm -f "$tmp"
  trap - EXIT
elif [[ -f "$ZSHRC" ]]; then
  echo "ok        $ZSHRC_LABEL has no machine-setup lines"
else
  echo "ok        $ZSHRC_LABEL not found"
fi

for name in interactive.zsh extras.zsh; do
  if [[ -f "$CONF/$name" && ! -L "$CONF/$name" && -f "$REPO/$name" ]] &&
     cmp -s "$CONF/$name" "$REPO/$name"; then
    rm -f "$CONF/$name"
    echo "removed   ~/.config/zsh/$name"
  elif [[ -f "$CONF/$name" || -L "$CONF/$name" ]]; then
    mv "$CONF/$name" "$CONF/$name.uninstalled-$STAMP"
    echo "backed up ~/.config/zsh/$name to ~/.config/zsh/$name.uninstalled-$STAMP"
  else
    echo "ok        ~/.config/zsh/$name not installed"
  fi
done

if [[ $PURGE -eq 0 ]]; then
  if [[ -f "$STATE_FILE" ]]; then
    echo "note      package record kept; run $0 --purge to remove recorded packages."
  fi
  exit 0
fi

if [[ ! -f "$STATE_FILE" ]]; then
  echo "No recorded packages to purge ($STATE_FILE missing)." >&2
  exit 0
fi

PKGS=()
PKG_COUNT=0
while IFS= read -r pkg; do
  [[ -n "$pkg" ]] || continue
  [[ $pkg == zsh ]] && continue
  PKGS+=("$pkg")
  PKG_COUNT=$((PKG_COUNT + 1))
done < "$STATE_FILE"

if [[ $PKG_COUNT -eq 0 ]]; then
  rm -f "$STATE_FILE"
  echo "No recorded packages to purge."
  exit 0
fi

case "$(uname -s)" in
  Darwin)
    BREW="$(command -v brew || true)"
    [[ -z "$BREW" && -x /opt/homebrew/bin/brew ]] && BREW=/opt/homebrew/bin/brew
    [[ -z "$BREW" && -x /usr/local/bin/brew ]] && BREW=/usr/local/bin/brew
    if [[ -z "$BREW" ]]; then
      echo "Homebrew is not installed; cannot purge recorded packages." >&2
      exit 1
    fi
    if ! INSTALLED_FORMULAE="$("$BREW" list --formula 2>/dev/null)"; then
      echo "Could not list Homebrew formulae; cannot purge." >&2
      exit 1
    fi
    FORMULAE=()
    FORMULA_COUNT=0
    for pkg in "${PKGS[@]}"; do
      if printf '%s\n' "$INSTALLED_FORMULAE" | grep -qxF "$pkg"; then
        FORMULAE+=("$pkg")
        FORMULA_COUNT=$((FORMULA_COUNT + 1))
      fi
    done
    if [[ $FORMULA_COUNT -eq 0 ]]; then
      rm -f "$STATE_FILE"
      echo "No recorded Homebrew formulae are installed."
      exit 0
    fi
    failed=0
    for pkg in "${FORMULAE[@]}"; do
      "$BREW" uninstall "$pkg" || failed=1
    done
    if [[ $failed -eq 0 ]]; then
      rm -f "$STATE_FILE"
      echo "purged    recorded Homebrew formulae"
    else
      echo "Some recorded Homebrew formulae could not be removed." >&2
      exit 1
    fi ;;
  Linux)
    if ! command -v apt-get >/dev/null 2>&1; then
      echo "apt-get not found; cannot purge recorded packages." >&2
      exit 1
    fi
    INSTALLED_PKGS=()
    INSTALLED_COUNT=0
    for pkg in "${PKGS[@]}"; do
      if dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null | grep -q 'ok installed'; then
        INSTALLED_PKGS+=("$pkg")
        INSTALLED_COUNT=$((INSTALLED_COUNT + 1))
      fi
    done
    if [[ $INSTALLED_COUNT -eq 0 ]]; then
      rm -f "$STATE_FILE"
      echo "No recorded packages are installed."
      exit 0
    fi
    if [[ $EUID -eq 0 ]]; then
      APT_GET=(apt-get)
    elif command -v sudo >/dev/null 2>&1; then
      sudo -v
      APT_GET=(sudo apt-get)
    else
      echo "Purging packages needs root or sudo." >&2
      exit 1
    fi
    "${APT_GET[@]}" purge -y "${INSTALLED_PKGS[@]}"
    rm -f "$STATE_FILE"
    echo "purged    recorded apt packages" ;;
  *)
    echo "Unsupported system: $(uname -s)." >&2
    exit 1 ;;
esac
