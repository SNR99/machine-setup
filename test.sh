#!/bin/bash
# Smoke tests for install.sh and uninstall.sh using stubbed package managers.
set -euo pipefail

REPO="$(cd "$(dirname "$0")" && pwd)"
T="$(mktemp -d "${TMPDIR:-/tmp}/machine-setup-test.XXXXXX")"
trap 'rm -rf "$T"' EXIT

FAILURES=0
pass() { echo "ok   $1"; }
fail() { echo "FAIL $1" >&2; FAILURES=$((FAILURES + 1)); }
assert() {
  local desc="$1"; shift
  if "$@" >/dev/null 2>&1; then pass "$desc"; else fail "$desc"; fi
}
not() { ! "$@"; }
line_count() {
  local file="$1" pattern="$2"
  grep -c "$pattern" "$file" 2>/dev/null || true
}

BIN="$T/bin"
mkdir -p "$BIN" "$T/prefix/share/zsh-autosuggestions" "$T/prefix/share/zsh-syntax-highlighting"
: > "$T/prefix/share/zsh-autosuggestions/zsh-autosuggestions.zsh"
: > "$T/prefix/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"
for cmd in zsh fzf rg fdfind batcat eza base64 tr ss lsof launchctl; do
  printf '#!/bin/sh\nexit 0\n' > "$BIN/$cmd"
done
cat > "$BIN/uname" <<'EOF'
#!/bin/sh
echo "${MS_UNAME:-Linux}"
EOF
cat > "$BIN/getent" <<'EOF'
#!/bin/sh
echo "${MS_USER:-user}:x:1000:1000::/home/user:${MS_LOGIN_SHELL:-/usr/bin/zsh}"
EOF
cat > "$BIN/dscl" <<'EOF'
#!/bin/sh
echo "UserShell: ${MS_LOGIN_SHELL:-/usr/bin/zsh}"
EOF
cat > "$BIN/dpkg-query" <<'EOF'
#!/bin/bash
pkg="${@: -1}"
if grep -qx "$pkg" "$MS_INSTALLED"; then echo 'install ok installed'; exit 0; fi
exit 1
EOF
cat > "$BIN/apt-cache" <<'EOF'
#!/bin/bash
[ "$1" = policy ] || exit 1
if grep -q "^$2 " "$MS_CANDIDATES"; then
  echo "$2:"
  echo "  Candidate: $(awk -v p="$2" '$1 == p { print $2; exit }' "$MS_CANDIDATES")"
else
  echo "  Candidate: (none)"
fi
EOF
cat > "$BIN/apt-get" <<'EOF'
#!/bin/bash
echo "apt-get $*" >> "$MS_LOG"
if [ "$1" = install ]; then
  for a in "$@"; do
    case "$a" in install|-*) ;; *) echo "$a" >> "$MS_INSTALLED";; esac
  done
fi
if [ "$1" = purge ]; then
  for a in "$@"; do
    case "$a" in purge|-y) ;; *)
      grep -vx "$a" "$MS_INSTALLED" > "$MS_INSTALLED.tmp" || true
      mv "$MS_INSTALLED.tmp" "$MS_INSTALLED" ;;
    esac
  done
fi
EOF
cat > "$BIN/sudo" <<'EOF'
#!/bin/bash
if [ "$1" = -v ]; then echo "sudo -v" >> "$MS_LOG"; exit 0; fi
exec "$@"
EOF
cat > "$BIN/brew" <<'EOF'
#!/bin/bash
echo "brew $*" >> "$MS_LOG"
case "$1" in
  list)
    if [ -n "${MS_BREW_FAIL_LIST:-}" ]; then exit 1; fi
    cat "$MS_BREW_LIST" 2>/dev/null || true ;;
  bundle)
    if [ -n "${MS_BREW_ADD:-}" ]; then printf '%s\n' "$MS_BREW_ADD" >> "$MS_BREW_LIST"; fi ;;
esac
exit 0
EOF
chmod +x "$BIN"/*

T_INSTALLED="$T/installed"
T_CANDIDATES="$T/candidates"
T_LOG="$T/log"
export MS_INSTALLED="$T_INSTALLED" MS_CANDIDATES="$T_CANDIDATES" MS_LOG="$T_LOG"

ALL_PKGS='trash-cli
zsh
bat
fzf
zsh-autosuggestions
zsh-syntax-highlighting
fd-find
ripgrep
eza'

write_all_installed() { printf '%s\n' "$ALL_PKGS" > "$T_INSTALLED"; }
write_base_zshrc() {
  printf "%s\n" "alias reload='source ~/.zshrc'" "# user line" > "$1"
}
run_install() {
  local home="$1"; shift
  env HOME="$home" PATH="$BIN:$PATH" HOMEBREW_PREFIX="$T/prefix" "$@" "$REPO/install.sh"
}
run_uninstall() {
  local home="$1"; shift
  env HOME="$home" PATH="$BIN:$PATH" HOMEBREW_PREFIX="$T/prefix" "$@" "$REPO/uninstall.sh"
}

echo '== Debian fresh install =='
H="$T/h-debian"
mkdir -p "$H/.config/zsh"
write_base_zshrc "$H/.zshrc"
printf '%s\n' '# tmux' > "$H/.config/zsh/tmux.zsh"
printf '%s\n' '# source ~/.config/zsh/interactive.zsh' '# mentions extras.zsh' >> "$H/.zshrc"
printf 'zsh\nbat\n' > "$T_INSTALLED"
printf 'eza 0.21.0-1\n' > "$T_CANDIDATES"
: > "$T_LOG"
run_install "$H" > "$T/out" 2>&1
assert 'fresh: files copied' test -f "$H/.config/zsh/interactive.zsh"
assert 'fresh: extras copied' test -f "$H/.config/zsh/extras.zsh"
assert 'fresh: tmux preserved' test -f "$H/.config/zsh/tmux.zsh"
assert 'fresh: apt update called' grep -qx 'apt-get update' "$T_LOG"
assert 'fresh: single sudo -v' test "$(line_count "$T_LOG" '^sudo -v$')" -eq 1
assert 'fresh: apt install includes eza' grep -Eq '^apt-get install -y .* eza$' "$T_LOG"
assert 'fresh: apt installs trash-cli first' grep -Eq '^apt-get install -y trash-cli ' "$T_LOG"
assert 'fresh: state records trash-cli' grep -qx trash-cli "$H/.config/zsh/.machine-setup-packages"
assert 'fresh: state records eza' grep -qx eza "$H/.config/zsh/.machine-setup-packages"
assert 'fresh: state excludes zsh' not grep -qx zsh "$H/.config/zsh/.machine-setup-packages"
assert 'fresh: loader line added' grep -Fqx '[ -f ~/.config/zsh/interactive.zsh ] && source ~/.config/zsh/interactive.zsh' "$H/.zshrc"
assert 'fresh: comment kept' grep -Fqx '# source ~/.config/zsh/interactive.zsh' "$H/.zshrc"
assert 'fresh: zshrc backup made' not test -z "$(ls "$H"/.zshrc.machine-setup-*.bak 2>/dev/null)"
assert 'fresh: no chsh hint for zsh login' not grep -q 'Note: your login shell' "$T/out"

echo '== Debian rerun is idempotent =='
: > "$T_LOG"
run_install "$H" > "$T/out" 2>&1
assert 'rerun: no apt or sudo calls' test ! -s "$T_LOG"
assert 'rerun: one interactive loader line' test "$(line_count "$H/.zshrc" '^\[ -f ~/.config/zsh/interactive\.zsh \] && source')" -eq 1
assert 'rerun: one extras loader line' test "$(line_count "$H/.zshrc" '^\[ -f ~/.config/zsh/extras\.zsh \] && source')" -eq 1

echo '== Active source line recognized =='
H2="$T/h-active"
mkdir -p "$H2"
write_base_zshrc "$H2/.zshrc"
printf '%s\n' 'source ~/.config/zsh/interactive.zsh' > "$H2/.zshrc"
write_all_installed
printf 'eza 0.21.0-1\n' > "$T_CANDIDATES"
run_install "$H2" > "$T/out" 2>&1
assert 'active: interactive detected' grep -q 'already loads interactive.zsh' "$T/out"
assert 'active: extras added' grep -q 'added.*extras.zsh' "$T/out"
assert 'active: no duplicate interactive source' test "$(line_count "$H2/.zshrc" 'source ~/.config/zsh/interactive\.zsh')" -eq 1

echo '== Oh My Zsh guard =='
H3="$T/h-omz-dir"
mkdir -p "$H3/.oh-my-zsh"
write_all_installed
if run_install "$H3" > "$T/out" 2> "$T/err"; then fail 'omz dir: should fail'; else pass 'omz dir: refused'; fi
H4="$T/h-omz-rc"
mkdir -p "$H4"
printf '%s\n' 'source $ZSH/oh-my-zsh.sh' > "$H4/.zshrc"
if run_install "$H4" > "$T/out" 2> "$T/err"; then fail 'omz zshrc: should fail'; else pass 'omz zshrc: refused'; fi
H5="$T/h-omz-comment"
mkdir -p "$H5"
printf '%s\n' '# source $ZSH/oh-my-zsh.sh' > "$H5/.zshrc"
if run_install "$H5" > "$T/out" 2> "$T/err"; then pass 'omz comment: allowed'; else fail 'omz comment: should pass'; fi

echo '== Login shell hint =='
H6="$T/h-bash-login"
mkdir -p "$H6"
write_base_zshrc "$H6/.zshrc"
write_all_installed
run_install "$H6" MS_LOGIN_SHELL=/bin/bash > "$T/out" 2>&1
assert 'chsh hint for bash' grep -q 'chsh -s' "$T/out"

echo '== ZDOTDIR respected =='
H7="$T/h-zdot"
mkdir -p "$H7/zdot"
write_base_zshrc "$H7/zdot/.zshrc"
write_all_installed
run_install "$H7" ZDOTDIR="$H7/zdot" > "$T/out" 2>&1
assert 'zdotdir: loader added to ZDOTDIR/.zshrc' grep -Fqx '[ -f ~/.config/zsh/interactive.zsh ] && source ~/.config/zsh/interactive.zsh' "$H7/zdot/.zshrc"
assert 'zdotdir: HOME/.zshrc untouched' test ! -e "$H7/.zshrc"

echo '== Debian eza unavailable: no apt/sudo =='
H8="$T/h-noeza"
mkdir -p "$H8"
write_base_zshrc "$H8/.zshrc"
printf 'zsh\nbat\nfzf\nzsh-autosuggestions\nzsh-syntax-highlighting\nfd-find\nripgrep\ntrash-cli\n' > "$T_INSTALLED"
: > "$T_CANDIDATES"
: > "$T_LOG"
run_install "$H8" > "$T/out" 2>&1
assert 'noeza: no apt or sudo calls' test ! -s "$T_LOG"

echo '== Uninstall leaves non-setup zshrc untouched =='
HC="$T/h-clean"
mkdir -p "$HC"
printf 'line one\n\n\n' > "$HC/.zshrc"
cp "$HC/.zshrc" "$T/zshrc-orig"
run_uninstall "$HC" > "$T/out" 2>&1
assert 'noop: trailing blanks preserved' cmp -s "$HC/.zshrc" "$T/zshrc-orig"
assert 'noop: no backup made' test -z "$(ls "$HC"/.zshrc.machine-setup-uninstall-*.bak 2>/dev/null)"
assert 'noop: reports nothing to remove' grep -q 'has no machine-setup lines' "$T/out"
HC2="$T/h-clean-nofinal"
mkdir -p "$HC2"
printf 'no newline' > "$HC2/.zshrc"
cp "$HC2/.zshrc" "$T/zshrc-nofinal-orig"
run_uninstall "$HC2" > "$T/out" 2>&1
assert 'noop: no-final-newline zshrc preserved' cmp -s "$HC2/.zshrc" "$T/zshrc-nofinal-orig"

echo '== Uninstall =='
printf '\n# local edit\n' >> "$H/.config/zsh/extras.zsh"
run_uninstall "$H" > "$T/out" 2>&1
assert 'uninstall: interactive removed' test ! -e "$H/.config/zsh/interactive.zsh"
assert 'uninstall: edited extras removed from name' test ! -e "$H/.config/zsh/extras.zsh"
assert 'uninstall: edited extras backed up' not test -z "$(ls "$H"/.config/zsh/extras.zsh.uninstalled-* 2>/dev/null)"
assert 'uninstall: edited extras backup has edit' grep -q '# local edit' "$H"/.config/zsh/extras.zsh.uninstalled-*
assert 'uninstall: tmux preserved' test -f "$H/.config/zsh/tmux.zsh"
assert 'uninstall: loader lines removed' not grep -q '^\[ -f ~/.config/zsh/' "$H/.zshrc"
assert 'uninstall: user comment kept' grep -Fqx '# source ~/.config/zsh/interactive.zsh' "$H/.zshrc"
assert 'uninstall: zshrc backup made' not test -z "$(ls "$H"/.zshrc.machine-setup-uninstall-*.bak 2>/dev/null)"
assert 'uninstall: package record kept' test -f "$H/.config/zsh/.machine-setup-packages"
: > "$T_LOG"
env HOME="$H" PATH="$BIN:$PATH" HOMEBREW_PREFIX="$T/prefix" "$REPO/uninstall.sh" --purge > "$T/out" 2>&1
assert 'purge: apt purge called' grep -q '^apt-get purge -y ' "$T_LOG"
assert 'purge: zsh not purged' not grep -Eq 'apt-get purge.* zsh( |$)' "$T_LOG"
assert 'purge: package record removed' test ! -e "$H/.config/zsh/.machine-setup-packages"
run_uninstall "$H7" ZDOTDIR="$H7/zdot" > "$T/out" 2>&1
assert 'uninstall: ZDOTDIR loader lines removed' not grep -q '^\[ -f ~/.config/zsh/' "$H7/zdot/.zshrc"
assert 'uninstall: ZDOTDIR files removed' test ! -e "$H7/.config/zsh/interactive.zsh"

echo '== macOS install and state recording =='
HM="$T/h-mac"
mkdir -p "$HM"
write_base_zshrc "$HM/.zshrc"
printf '%s\n' pre-existing fzf zsh-autosuggestions zsh-syntax-highlighting fd bat ripgrep > "$T/brew_list"
: > "$T_LOG"
run_install "$HM" MS_UNAME=Darwin MS_BREW_LIST="$T/brew_list" MS_BREW_ADD=eza MS_LOGIN_SHELL=/bin/zsh > "$T/out" 2>&1
assert 'mac: brew bundle called' grep -Eq '^brew bundle --no-upgrade --file .*Brewfile$' "$T_LOG"
assert 'mac: files copied' test -f "$HM/.config/zsh/interactive.zsh"
assert 'mac: extras copied' test -f "$HM/.config/zsh/extras.zsh"
assert 'mac: loader added' grep -Fqx '[ -f ~/.config/zsh/interactive.zsh ] && source ~/.config/zsh/interactive.zsh' "$HM/.zshrc"
assert 'mac: new formula recorded' grep -qx eza "$HM/.config/zsh/.machine-setup-packages"
assert 'mac: pre-existing formula not recorded' not grep -qx pre-existing "$HM/.config/zsh/.machine-setup-packages"

echo '== macOS purge filters missing formulae =='
printf '%s\n' gone >> "$HM/.config/zsh/.machine-setup-packages"
: > "$T_LOG"
env HOME="$HM" PATH="$BIN:$PATH" HOMEBREW_PREFIX="$T/prefix" MS_UNAME=Darwin MS_BREW_LIST="$T/brew_list" \
  "$REPO/uninstall.sh" --purge > "$T/out" 2>&1
assert 'mac purge: removes recorded installed formula' grep -qx 'brew uninstall eza' "$T_LOG"
assert 'mac purge: skips missing formula' not grep -q 'brew uninstall gone' "$T_LOG"
assert 'mac purge: leaves pre-existing formula' not grep -q 'brew uninstall pre-existing' "$T_LOG"
assert 'mac purge: state file removed' test ! -e "$HM/.config/zsh/.machine-setup-packages"

echo '== macOS skips tracking when brew list fails =='
HF="$T/h-mac-fail"
mkdir -p "$HF"
write_base_zshrc "$HF/.zshrc"
printf '%s\n' pre-existing > "$T/brew_list_fail"
: > "$T_LOG"
run_install "$HF" MS_UNAME=Darwin MS_BREW_LIST="$T/brew_list_fail" MS_BREW_FAIL_LIST=1 MS_BREW_ADD=eza MS_LOGIN_SHELL=/bin/zsh > "$T/out" 2>&1
assert 'mac fail: no formula recorded' test ! -e "$HF/.config/zsh/.machine-setup-packages"
assert 'mac fail: files still copied' test -f "$HF/.config/zsh/interactive.zsh"

if [[ $FAILURES -gt 0 ]]; then
  echo "$FAILURES test(s) failed" >&2
  exit 1
fi
echo 'All tests passed.'
