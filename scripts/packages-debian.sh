#!/bin/bash
# Debian/apt package installation, sourced by install.sh (and runnable standalone).

_ms_debian_pkg_installed() {
  dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q 'ok installed'
}

_ms_debian_apt_has_candidate() {
  [[ -n "$(apt-cache policy "$1" 2>/dev/null | awk '/Candidate:/ { print $2; exit }' | grep -v '^(none)$')" ]]
}

_ms_debian_apt_lists_present() {
  compgen -G '/var/lib/apt/lists/*Packages*' >/dev/null 2>&1
}

install_packages() {
  local state_file="${1:-}" pkg missing missing_count need_eza refresh
  local -a APT_GET

  missing=
  missing_count=0
  for pkg in trash-cli zsh fzf zsh-autosuggestions zsh-syntax-highlighting fd-find bat ripgrep; do
    if ! _ms_debian_pkg_installed "$pkg"; then
      missing="${missing:+$missing }$pkg"
      missing_count=$((missing_count + 1))
    fi
  done
  need_eza=0
  if ! _ms_debian_pkg_installed eza && ! _ms_debian_pkg_installed exa; then need_eza=1; fi

  if [[ $missing_count -gt 0 || $need_eza -eq 1 ]]; then
    # Skip the refresh when only eza/exa is missing and the current lists
    # already show neither package (avoids apt-get update on every rerun).
    refresh=0
    if [[ $missing_count -gt 0 ]] || ! _ms_debian_apt_lists_present ||
       _ms_debian_apt_has_candidate eza || _ms_debian_apt_has_candidate exa; then
      refresh=1
    fi
    if [[ $refresh -eq 1 ]]; then
      if [[ $EUID -eq 0 ]]; then
        APT_GET=(apt-get)
      elif command -v sudo >/dev/null 2>&1; then
        # Prompt for the password once, not once per apt-get call.
        sudo -v
        APT_GET=(sudo apt-get)
      else
        echo "Installing packages needs root or sudo." >&2
        return 1
      fi
      "${APT_GET[@]}" update
    fi
    if [[ $need_eza -eq 1 ]]; then
      if _ms_debian_apt_has_candidate eza; then
        missing="${missing:+$missing }eza"
        missing_count=$((missing_count + 1))
      elif _ms_debian_apt_has_candidate exa; then
        missing="${missing:+$missing }exa"
        missing_count=$((missing_count + 1))
      fi
    fi
    if [[ $missing_count -gt 0 ]]; then
      # Package names are fixed words without spaces.
      # shellcheck disable=SC2086
      "${APT_GET[@]}" install -y $missing
      if [[ -n "$state_file" ]]; then
        mkdir -p "$(dirname "$state_file")"
        for pkg in $missing; do
          [[ $pkg == zsh ]] && continue  # never offer the login shell for purge
          printf '%s\n' "$pkg" >> "$state_file"
        done
        if [[ -s "$state_file" ]]; then
          sort -u "$state_file" > "$state_file.tmp" && mv "$state_file.tmp" "$state_file"
        fi
      fi
    fi
  else
    echo "ok        apt packages already installed"
  fi
}

# Allow running this file directly for testing.
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  set -euo pipefail
  install_packages "$@"
fi
