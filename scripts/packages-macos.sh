#!/bin/bash
# macOS package installation, sourced by install.sh (and runnable standalone).

install_packages() {
  local brew brewfile state_file before after formula before_ok
  brew="$(command -v brew || true)"
  [[ -z "$brew" && -x /opt/homebrew/bin/brew ]] && brew=/opt/homebrew/bin/brew
  [[ -z "$brew" && -x /usr/local/bin/brew ]] && brew=/usr/local/bin/brew
  if [[ -z "$brew" ]]; then
    echo "Homebrew is not installed. Install it from https://brew.sh, then run this again." >&2
    return 1
  fi
  brewfile="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/Brewfile}"
  state_file="${2:-}"

  # Make Homebrew's tools visible to the rest of the installer.
  PATH="$(dirname "$brew"):$PATH"
  export PATH

  before_ok=0
  if [[ -n "$state_file" ]]; then
    if before="$("$brew" list --formula 2>/dev/null)"; then
      before_ok=1
    else
      echo "note: could not snapshot Homebrew formulae; skipping package tracking." >&2
    fi
  fi
  # --no-upgrade: install what is missing, never upgrade what is already there.
  "$brew" bundle --no-upgrade --file "$brewfile" || return 1

  if [[ -n "$state_file" && $before_ok -eq 1 ]]; then
    if ! after="$("$brew" list --formula 2>/dev/null)"; then
      echo "note: could not snapshot Homebrew formulae after install; skipping recording." >&2
      return 0
    fi
    mkdir -p "$(dirname "$state_file")"
    while IFS= read -r formula; do
      [[ -n "$formula" ]] || continue
      if ! printf '%s\n' "$before" | grep -qxF "$formula"; then
        printf '%s\n' "$formula" >> "$state_file"
      fi
    done <<< "$after"
    if [[ -s "$state_file" ]]; then
      sort -u "$state_file" > "$state_file.tmp" && mv "$state_file.tmp" "$state_file"
    fi
  fi
}

# Allow running this file directly for testing.
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  set -euo pipefail
  install_packages "$@"
fi
