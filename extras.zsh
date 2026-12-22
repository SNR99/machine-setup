# Small commands: aliases to modern tools, `reload` and `reap`.
# Sourced from ~/.zshrc by install.sh, after everything else, so the grep and
# find aliases below can't break scripts that are sourced earlier.

# File listings through eza (or exa where eza isn't packaged). lt shows 2
# levels; `lt -L 4` goes deeper.
if (( $+commands[eza] )); then
  alias ls='eza --group-directories-first'
  alias ll='eza -la --group-directories-first'
  alias lt='eza --tree --level=2'
elif (( $+commands[exa] )); then
  alias ls='exa'
  alias ll='exa -la'
  alias lt='exa --tree --level=2'
fi

# Modern replacements. Debian ships bat as `batcat` and fd as `fdfind`.
if (( $+commands[bat] )); then
  alias cat='bat --paging=never'
elif (( $+commands[batcat] )); then
  alias cat='batcat --paging=never'
  alias bat='batcat'
fi
if (( $+commands[rg] )); then
  alias grep='rg'
fi
if (( $+commands[fd] )); then
  alias find='fd'
elif (( $+commands[fdfind] )); then
  alias find='fdfind'
  alias fd='fdfind'
fi

# Copy to the local terminal clipboard with OSC 52: `pwd | c` or `c text`.
# Works over headless SSH; no display or extra package needed. In tmux,
# enable `set-clipboard on`. The terminal must allow OSC 52 clipboard writes.
c() {
  local data b64
  if (( $# )); then
    data="$*"
  elif [[ ! -t 0 ]]; then
    data=$(cat)
  else
    print -u2 'usage: ... | c   or   c text'
    return 1
  fi
  b64=$(printf '%s' "$data" | base64 | tr -d '\n')
  printf '\033]52;c;%s\007' "$b64"
}

# Before each prompt, turn off mouse tracking that a dropped SSH session or a
# crashed terminal app may have left on (otherwise clicks print junk).
_reset_mouse_mode() { printf '\e[?1000l\e[?1002l\e[?1003l\e[?1006l' > /dev/tty }
autoload -Uz add-zsh-hook
add-zsh-hook precmd _reset_mouse_mode

# Restart the shell. exec zsh, not `source ~/.zshrc`: re-sourcing runs init
# scripts twice (compinit doesn't like it) and with any aliases already active,
# whereas a fresh exec parses everything in the same order as a new terminal.
alias reload="exec zsh"

# reap: pick processes to stop from an interactive list (needs fzf).
# The list has every TCP port your own processes are listening on, then your
# orphaned processes that hold no port. Type to filter, Tab to mark several,
# Enter to stop the marked ones (SIGTERM, then SIGKILL for survivors), Esc to
# leave. When the output is piped, it prints the list instead.

# Prints one "PORT PID COMMAND PARENT" row per entry, no header.
_reap_rows() {
  # PARENT: who started each process. A process whose parent died is adopted by
  # PID 1. On macOS that is launchd, which also starts apps and system agents
  # itself, so `launchctl list` separates real orphans from managed jobs. On
  # Linux the user's systemd manager also has PID 1; it is shown as systemd,
  # not as an orphan.
  local -A managed shown seen
  local p port pid ppid parent comm sockets
  if [[ $OSTYPE == darwin* ]]; then
    for p in ${(f)"$(launchctl list 2>/dev/null | awk 'NR>1 && $1 ~ /^[0-9]+$/ {print $1}')"}; do
      managed[$p]=1
    done
  fi

  # Listening sockets owned by the current user, as "port pid" rows.
  # macOS uses lsof; Debian's lsof is optional, so use ss there when present.
  if [[ $OSTYPE == darwin* ]] || ! (( $+commands[ss] )); then
    # -a: AND the selectors (lsof ORs them by default, which would list every process).
    # -P -n: raw port numbers and IPs, no DNS/service-name lookups (fast).
    sockets=$(lsof -nP -a -u "$USER" -iTCP -sTCP:LISTEN 2>/dev/null | awk 'NR>1 {
      split($9, a, ":"); port=a[length(a)]
      print port, $2
    }' | sort -n)
  else
    # ss -Hltnp: no header, TCP listeners, numeric ports, process info for our processes.
    sockets=$(ss -Hltnp 2>/dev/null | awk '{
      addr=$4; sub(/.*:/, "", addr)
      rest=$0
      while (match(rest, /pid=[0-9]+/)) {
        print addr, substr(rest, RSTART+4, RLENGTH-4)
        rest=substr(rest, RSTART+RLENGTH)
      }
    }' | sort -n)
  fi

  while read -r port pid; do
    [[ -n $pid ]] || continue
    (( $+seen[$pid:$port] )) && continue
    seen[$pid:$port]=1
    comm=${${$(ps -o comm= -p $pid 2>/dev/null):t}// /_}
    ppid=${$(ps -o ppid= -p $pid 2>/dev/null)// /}
    if [[ -z $ppid ]]; then
      parent="?"
    elif [[ $ppid != 1 ]]; then
      parent="${$(ps -o comm= -p $ppid 2>/dev/null):t} ($ppid)"
    elif (( $+managed[$pid] )); then
      parent="launchd"
    elif [[ $OSTYPE == linux* && $comm == systemd ]]; then
      parent="systemd"
    else
      parent="ORPHANED"
    fi
    shown[$pid]=1
    printf "%-6s %-8s %-16.16s %s\n" $port $pid ${comm:-?} $parent
  done <<< "$sockets"

  # Orphans that are not listening on any port: same test, over all your
  # processes. Skipped as noise: macOS helper services (.xpc / .appex), which
  # launchd runs on demand without listing them, browser crash reporters,
  # which detach from their parent on purpose, and the Linux systemd user
  # manager (whose parent is PID 1 by design).
  while read -r pid ppid comm; do
    [[ $ppid == 1 ]] || continue
    (( $+managed[$pid] || $+shown[$pid] )) && continue
    if [[ $OSTYPE == darwin* ]]; then
      [[ $comm == *.xpc/* || $comm == *.appex/* || $comm == *crashpad_handler ]] && continue
    else
      case ${comm:t} in
        systemd|'(sd-pam)'|*crashpad_handler) continue ;;
      esac
    fi
    printf "%-6s %-8s %-16.16s %s\n" - $pid ${${comm:t}// /_} "ORPHANED (no port)"
  done < <(ps -U "$USER" -o pid=,ppid=,comm=)
}

reap() {
  if (( $# )); then
    print -u2 "reap takes no arguments: run it and pick from the list."
    return 2
  fi

  local rows header
  rows=$(_reap_rows)
  if [[ -z $rows ]]; then
    print "Nothing is listening on a port, and there are no orphaned processes."
    return 0
  fi
  header=$(printf "%-6s %-8s %-16s %s" PORT PID COMMAND PARENT)

  # Piped or redirected: just print the list.
  if [[ ! -t 1 ]]; then
    print -r -- $header
    print -r -- $rows
    return 0
  fi

  # {2} is the PID column; the preview shows how long it has run and its full command.
  # --exact: typed text must appear literally in a row. Fuzzy matching is too
  # loose for a list where Enter stops whatever is highlighted.
  local picked
  picked=$(print -r -- $header$'\n'$rows | fzf --multi --header-lines=1 \
    --height=60% --layout=reverse --border --no-sort --exact \
    --prompt='stop> ' \
    --header='Type to filter · Tab marks several · Enter stops · Esc leaves' \
    --preview='ps -p {2} -o etime=,args=' \
    --preview-window='down,3,wrap' --preview-label=' running for · command ') || return 0

  # (f) splits on newlines, ${=line} on spaces; -U keeps each PID once (a
  # process listening on two ports has two rows).
  local -aU pids
  local line
  for line in ${(f)picked}; do pids+=(${${=line}[2]}); done
  (( $#pids )) || return 0

  kill $pids 2>/dev/null
  sleep 0.5
  # Escalate only for survivors.
  local -a alive
  for pid in $pids; do kill -0 $pid 2>/dev/null && alive+=($pid); done
  if (( $#alive )); then
    kill -9 $alive 2>/dev/null
    sleep 0.2
  fi

  local pid still=() stopped=()
  for pid in $pids; do
    if kill -0 $pid 2>/dev/null; then still+=($pid); else stopped+=($pid); fi
  done
  (( $#stopped )) && print "Stopped $#stopped process(es): ${(j:, :)stopped}"
  (( $#still )) && { print -u2 "Could not stop: ${(j:, :)still}"; return 1 }
  return 0
}
