
export PATH="$HOME/bin:$PATH"

# Lock screen: if lock-screen.sh opened this window, run the lock instead of a shell.
if [ -f /tmp/rift-lock-launch-requested ]; then
  __lock_claim="/tmp/rift-lock-claim.$$"
  if mv /tmp/rift-lock-launch-requested "$__lock_claim" 2>/dev/null; then
    __lock_token="$(cat "$__lock_claim" 2>/dev/null)"
    rm -f "$__lock_claim"
    printf '\033]2;rift-lock-%s\007' "$__lock_token"
    echo "$__lock_token" > /tmp/rift-lock-ready
    unset __lock_claim __lock_token
    exec "$HOME/.config/rift/scripts/lock-entry.sh"
  fi
  unset __lock_claim
fi

# @quakenotch-zsh-integration-begin
[[ "$TERM_PROGRAM" == "QuakeNotch" && -f ~/.quakenotch_zsh_init ]] && source ~/.quakenotch_zsh_init
# @quakenotch-zsh-integration-end

# 1. instant prompt (TOP ONLY)
if [[ -r "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh" ]]; then
  source "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh"
fi

# 2. theme
source /opt/homebrew/share/powerlevel10k/powerlevel10k.zsh-theme
export XDG_CONFIG_HOME="$HOME/.config/ghostty"

# 3. plugins
source ~/.p10k.zsh
source ~/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
eval "$(zoxide init zsh)"

# 4. exports
export PATH="/opt/homebrew/bin:$PATH"
export PATH="$(brew --prefix curl)/bin:$PATH"

alias cd="z"
alias back="cd .."

alias c="clear"

#Git Aliases
alias pull="git pull"
alias fetch="git fetch"
alias push="git push"
alias commit="git commit -m"
alias branch="git branch"
alias switch="git switch"
alias add="git add"
alias clone="git clone"

#Python Aliases
# alias python="python3"
# alias pip="pip3"

# Tarts aliases
alias fire="tarts fire"
alias cube="tarts cube"

# tui-saver aliases
alias lorenz="lorenz-cli"
alias stars="tui-saver --no-hud --scene starfield"
alias waves="tui-saver --no-hud --scene waves"
alias tesseract="tui-saver --no-hud --scene tesseract"
alias matrix="cmatrix"
alias metropolis="metropolis"

# drift aliases
alias constellation="drift --scene constellation"
alias rain="drift --scene rain"
alias particles="drift --scene particles"
alias waveform="drift --scene waveform"
alias donut="tui-saver --no-hud --scene torus"
alias orrery="drift --scene orrery"
alias clock="drift --scene clock"
alias starfield="drift --scene starfield"
alias plasma="drift --scene plasma"
alias life="script -q /dev/null termflix life --clean -c ansi256 | perl ~/.config/termflix/tint.pl"

# cava (audio visualizer)
alias cava="cava -p ~/.config/ghostty/cava/config"

alias screensavers='grep -oE "^alias [a-zA-Z0-9_-]+=\"(tui-saver|tarts|cmatrix|pipes\.sh|metropolis|cbonsai|drift|termflix|terminal-toys|lorenz-cli|cava|script -q /dev/null termflix|script -q /dev/null lorenz-cli)[^\"]*\"" ~/.zshrc | sed -E "s/^alias ([a-zA-Z0-9_-]+)=.*/\1/"'

alias fciles="nnn"

alias gb="gloomberb"
alias bb="gb"

alias displaysleep="pmset displaysleepnow"

alias patch-spot='osascript -e '\''quit app "Spotify"'\'' && bash <(curl -sSL https://raw.githubusercontent.com/SpotX-Official/SpotX-Bash/main/spotx.sh)'

alias fastfetch='tput cuu1 && tput el && fastfetch'

alias ff='fastfetch'

alias clock="drift -s clock"

typeset -g POWERLEVEL9K_INSTANT_PROMPT=quiet
if [[ $COLUMNS -ge 105 && $LINES -ge 20 ]]; then
    fastfetch --pipe false
fi

export PATH="/opt/homebrew/opt/ruby/bin:$PATH"
export PATH="/opt/homebrew/opt/ruby/bin:$PATH"
eval "$(rbenv init - zsh)"
export PATH="/opt/homebrew/opt/openjdk/bin:$PATH"

export EDITOR=nvim
export VISUAL=nvim

export TERM=xterm-256color
export PATH="$HOME/.bun/bin:$PATH"

alias perlin="script -q /dev/null termflix flow --clean -c ansi256 | perl ~/.config/termflix/tint.pl"
alias serpinski="termflix sierpinski --clean"
alias algosort="termflix sort -r braille --clean"
alias galton="termflix galton --clean"
alias sine-cube="terminal-toys cube -x 0.25 -y 0.125 -z 0.0625 -s 0.25"
alias rings="terminal-toys rings"
alias maze="termflix maze --clean"

autoload -Uz compinit && compinit -C

export PATH="$HOME/.local/bin:$PATH"
