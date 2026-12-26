#
# Aliases
#

# Enable aliases to be sudo’ed
#   http://askubuntu.com/questions/22037/aliases-not-available-when-using-sudo
alias sudo='sudo '

# Always passes ssh keys to the agent
alias ssh='ssh -A'

_exists() {
  command -v $1 > /dev/null 2>&1
}

# Avoid stupidity with trash-cli:
# https://github.com/sindresorhus/trash-cli
# or use default rm -i
if _exists trash; then
  alias rm='trash'
fi

# Just bcoz clr shorter than clear
alias clr='clear'

# Go to the /home/$USER (~) directory and clears window of your terminal
alias q="cd ~ && clear"

# Folders Shortcuts
[ -d ~/Downloads ]            && alias dl='cd ~/Downloads'
[ -d ~/Desktop ]              && alias dt='cd ~/Desktop'
[ -d ~/Code ]                 && alias dev='cd ~/Code'

# Commands Shortcuts
alias e="$EDITOR"
alias -- +x='chmod +x'
alias x+='chmod +x'

# Open aliases
alias o='open'
alias oo='open .'
alias term='open -a iterm.app'

# Quick reload of zsh environment
alias reload="source $HOME/.zshrc"

# My IP
if ! _exists ifconfig; then
  alias myip='hostname -I'
else
  alias myip='ifconfig | sed -En "s/127.0.0.1//;s/.*inet (addr:)?(([0-9]*\.){3}[0-9]*).*/\2/p"'
fi

# Show $PATH in readable view
alias path='echo -e ${PATH//:/\\n}'

# Download web page with all assets
alias getpage='wget --no-clobber --page-requisites --html-extension --convert-links --no-host-directories'

# Download file with original filename
alias get="curl -O -L"

# Use tldr as help util
if _exists tldr; then
  alias help="tldr"
fi

alias git-root='cd $(git rev-parse --show-toplevel)'

if _exists lsd; then
  unalias ls 2>/dev/null
  alias ls='lsd'
  alias lt='lsd --tree'
fi

# bat: cat with syntax highlighting. Not aliased to cat, so output copies cleanly
# https://github.com/sharkdp/bat
if _exists bat; then
  # Run to list all themes:
  #   bat --list-themes
  export BAT_THEME='base16'
fi

# Output from (c|b)at for clipboard
if _exists bat; then
  # Run to list all themes:
  #   bat --list-themes
  alias copy='bat -Pp'
fi

# Laravel development and deployment
alias sail='[ -f sail ] && sh sail || sh vendor/bin/sail'
alias dep='vendor/bin/dep'

# Deploying
alias yolo='sail artisan version:patch && git add . && git commit && git fetch && git rebase && git push && dep deploy'
alias yolo-='git add . && git commit && git fetch && git rebase && git push && dep deploy'
alias gitpush='git add . && git commit && git fetch && git rebase && git push'
alias gitcleandev='git branch -d $(git branch --merged=dev | grep -v dev) && git fetch --prune'