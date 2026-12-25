# Interactive shell setup: prompt, options, history search, fzf, typing aids.
# Sourced from ~/.zshrc. Needs Homebrew's bin folder on PATH, and should come
# before any aliases that redefine grep or find (so the scripts sourced below
# are parsed with the real commands).

# Prompt: user in magenta (red for root), dimmed @, host in cyan, path (up to 3
# components, last one bold) in default colour, then ❯ on its own line,
# green/red by last exit status
_prompt_head=$'%(!.%F{red}.%F{magenta})%B%n%b%F{8}@%f%F{cyan}%m%f%F{8}:%f '
_prompt_tail=$'\n%(?.%F{green}.%F{red})❯%f '
_prompt_short='%(?.%F{green}.%F{red})❯%f '

# Path: match %3~ (at most 3 components), dim the parent, bold the last component.
_prompt_path() {
  local dir=${(%):-%3~} parent base
  if [[ $dir == */* && $dir != / ]]; then
    parent=${dir%/*} base=${dir##*/}
    REPLY="%F{8}${parent//\%/%%}/%f%B${base//\%/%%}%b"
  else
    REPLY="%B${dir//\%/%%}%b"
  fi
}

# Git branch: appended as ` ·  main` inside a repository (short hash if detached).
_prompt_git() {
  REPLY=
  local branch
  branch=$(git symbolic-ref --short -q HEAD 2>/dev/null) ||
    branch=$(git rev-parse --short HEAD 2>/dev/null) || return 0
  REPLY="%F{8} · %f%F{cyan}${branch//\%/%%}%f"
}

_prompt_restore() {
  _prompt_path
  local dirpath=$REPLY
  _prompt_git
  PROMPT="$_prompt_head${dirpath}$REPLY$_prompt_tail"
}
_prompt_restore

# Transient prompt: when a command is entered, its prompt collapses to a bare ❯,
# so only the current prompt shows user@host and path. precmd puts the full one back.
# Only on the first line ($CONTEXT == start): redrawing a continuation line
# would re-expand its `for>` / `quote>` label with stale parser state.
_prompt_collapse() { [[ $CONTEXT == start ]] || return 0; PROMPT=$_prompt_short; zle reset-prompt }
autoload -Uz add-zle-hook-widget add-zsh-hook
add-zle-hook-widget line-finish _prompt_collapse
add-zsh-hook precmd _prompt_restore

# Blank line above each prompt, so a command's output and the next prompt don't
# run together. Not before the very first prompt of a new terminal.
_gap_before_prompt() { [[ -n $_gap_started ]] && print; _gap_started=1 }
add-zsh-hook precmd _gap_before_prompt

# Shell behaviour
setopt auto_cd auto_pushd pushd_ignore_dups interactive_comments
# History: shared between open terminals, each command kept once, with a timestamp.
# Kept in $ZDOTDIR (or ~) while the rest of the shell setup lives in ~/.config/zsh.
HISTFILE="${ZDOTDIR:-$HOME}/.zsh_history"
HISTSIZE=10000
SAVEHIST=10000
setopt share_history hist_ignore_all_dups hist_save_no_dups extended_history

# Tab completion: start it unless ~/.zshrc already has (it must only start once)
(( $+functions[compdef] )) || { autoload -Uz compinit && compinit }
zstyle ':completion:*' menu select                       # arrow-key menu
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}' # case-insensitive both ways

# Completion menu: file-type colours (folders blue, executables green, links cyan)
# and results grouped under a heading per kind (files, commands, options, ...)
zstyle ':completion:*' list-colors ${(s.:.)${LS_COLORS:-di=1;34:ln=36:so=35:pi=33:ex=1;32}}
zstyle ':completion:*' group-name ''
zstyle ':completion:*:descriptions' format '%F{yellow}── %d ──%f'

# Up two / three folders (plain `..` already works through auto_cd)
alias ...='cd ../..'
alias ....='cd ../../..'

# Esc Esc: toggle `sudo` in front of the current line, or the previous command if the line is empty
_sudo_toggle() {
  [[ -z $BUFFER ]] && BUFFER=$(fc -ln -1)
  if [[ $BUFFER == sudo\ * ]]; then BUFFER=${BUFFER#sudo }; else BUFFER="sudo $BUFFER"; fi
  CURSOR=$#BUFFER
}
zle -N _sudo_toggle
bindkey '\e\e' _sudo_toggle

# Up/Down search history by the prefix already typed
autoload -Uz up-line-or-beginning-search down-line-or-beginning-search
zle -N up-line-or-beginning-search; zle -N down-line-or-beginning-search
bindkey '^[[A' up-line-or-beginning-search
bindkey '^[[B' down-line-or-beginning-search
bindkey '^[OA' up-line-or-beginning-search
bindkey '^[OB' down-line-or-beginning-search

# Enter on an empty prompt does nothing (no new prompt is drawn).
# $CONTEXT check: inside a multi-line command (for/if/quote), blank lines still go through.
_accept_line_unless_empty() {
  [[ -n ${BUFFER//[[:space:]]/} || $CONTEXT != start ]] && zle .accept-line
}
zle -N accept-line _accept_line_unless_empty

# Fuzzy finder: Ctrl-R history search, Ctrl-T file picker
# Ctrl-T lists through fd/fdfind (includes dotfiles, skips .git and gitignored
# files) and previews the highlighted entry: bat/batcat for files, an eza/exa
# tree for folders.
if (( $+commands[fd] )); then
  export FZF_DEFAULT_COMMAND='fd --type f --hidden --follow --exclude .git'
  export FZF_CTRL_T_COMMAND='fd --hidden --follow --exclude .git'
elif (( $+commands[fdfind] )); then
  export FZF_DEFAULT_COMMAND='fdfind --type f --hidden --follow --exclude .git'
  export FZF_CTRL_T_COMMAND='fdfind --hidden --follow --exclude .git'
else
  export FZF_DEFAULT_COMMAND='find . -type f -not -path "*/.git/*"'
  export FZF_CTRL_T_COMMAND='find . -not -path "*/.git/*"'
fi

_preview_bat=bat
(( $+commands[bat] )) || _preview_bat=batcat
(( $+commands[$_preview_bat] )) || _preview_bat=
_preview_eza=eza
(( $+commands[eza] )) || _preview_eza=exa
(( $+commands[$_preview_eza] )) || _preview_eza=
if [[ -n $_preview_bat ]]; then
  _preview_file="$_preview_bat --color=always --style=numbers --line-range=:200 {}"
else
  _preview_file='cat {}'
fi
if [[ -n $_preview_eza ]]; then
  _preview_dir="$_preview_eza --tree --level=2 --color=always {}"
else
  _preview_dir='ls -la {}'
fi
export FZF_CTRL_T_OPTS="--preview '[[ -d {} ]] && $_preview_dir || $_preview_file'"
unset _preview_bat _preview_eza _preview_file _preview_dir

if (( $+commands[fzf] )); then
  if fzf --zsh >/dev/null 2>&1; then
    source <(fzf --zsh)
  else
    # fzf before 0.48 has no --zsh; use the shell files shipped with it.
    _fzf_source() {
      local f
      for f in "$@"; do
        [[ -r $f ]] && { source "$f"; return 0; }
      done
      return 1
    }
    _fzf_source \
      "${HOMEBREW_PREFIX:+$HOMEBREW_PREFIX/opt/fzf/shell/key-bindings.zsh}" \
      /opt/homebrew/opt/fzf/shell/key-bindings.zsh \
      /usr/local/opt/fzf/shell/key-bindings.zsh \
      /usr/share/doc/fzf/examples/key-bindings.zsh \
      /usr/share/fzf/key-bindings.zsh \
      /usr/share/fzf/shell/key-bindings.zsh
    _fzf_source \
      "${HOMEBREW_PREFIX:+$HOMEBREW_PREFIX/opt/fzf/shell/completion.zsh}" \
      /opt/homebrew/opt/fzf/shell/completion.zsh \
      /usr/local/opt/fzf/shell/completion.zsh \
      /usr/share/doc/fzf/examples/completion.zsh \
      /usr/share/fzf/completion.zsh \
      /usr/share/fzf/shell/completion.zsh
    unfunction _fzf_source
  fi
fi

# Typing aids — syntax highlighting must be sourced last of these.
# macOS gets them from Homebrew; Debian packages them under /usr/share.
_source_zsh_plugin() {
  local name=$1 dir
  local -a dirs
  [[ -n ${HOMEBREW_PREFIX:-} ]] && dirs+=("$HOMEBREW_PREFIX/share/$name")
  dirs+=(/opt/homebrew/share/$name /usr/local/share/$name /usr/share/$name)
  for dir in $dirs; do
    if [[ -r $dir/$name.zsh ]]; then
      source "$dir/$name.zsh"
      return 0
    fi
  done
  print -u2 "machine-setup: $name not found (run install.sh or set HOMEBREW_PREFIX)"
  return 1
}
_source_zsh_plugin zsh-autosuggestions
_source_zsh_plugin zsh-syntax-highlighting
unfunction _source_zsh_plugin
