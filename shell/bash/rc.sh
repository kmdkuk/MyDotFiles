
# ~/.bashrc: executed by bash(1) for non-login shells.

# If not running interactively, don't do anything
if [ -z "$FORCE_LOAD" ]; then
    case $- in
        *i*) ;;
        *) return ;;
    esac
fi

# Check window size
shopt -s checkwinsize

# make less more friendly for non-text input files, see lesspipe(1)
[ -x /usr/bin/lesspipe ] && eval "$(SHELL=/bin/sh lesspipe)"

# set variable identifying the chroot you work in (used in the prompt below)
if [ -z "${debian_chroot:-}" ] && [ -r /etc/debian_chroot ]; then
    debian_chroot=$(cat /etc/debian_chroot)
fi

# Load common configs
export DOTFILES_ROOT="${HOME}/MyDotFiles"
source "${DOTFILES_ROOT}/shell/exports.sh"
source "${DOTFILES_ROOT}/shell/utils.sh"
source "${DOTFILES_ROOT}/shell/aliases.sh"

# Load functions
for f in "${DOTFILES_ROOT}"/shell/functions/*.sh; do
    # shellcheck source=/dev/null
    source "$f"
done

# Bash specific history settings
export PROMPT_COMMAND="history -a; history -c; history -r; $PROMPT_COMMAND"
shopt -u histappend

# Bash specific aliases (if any, separate from common aliases)
if [ -f ~/.bash_aliases ]; then
    # shellcheck source=/dev/null
    . ~/.bash_aliases
fi

# Completion
if ! shopt -oq posix; then
    if [ -f /usr/share/bash-completion/bash_completion ]; then
        # shellcheck source=/dev/null
        . /usr/share/bash-completion/bash_completion
    elif [ -f /etc/bash_completion ]; then
        # shellcheck source=/dev/null
        . /etc/bash_completion
    fi
fi

if [ "$(uname)" == 'Darwin' ]; then
    # Homebrew prefix: Apple Silicon, then Intel
    load_completion /opt/homebrew/etc/profile.d/bash_completion.sh
    load_completion /usr/local/etc/profile.d/bash_completion.sh
    # Shipped with the git of the Command Line Tools
    load_completion /Library/Developer/CommandLineTools/usr/share/git-core/git-prompt.sh
    load_completion /Library/Developer/CommandLineTools/usr/share/git-core/git-completion.bash
else
    load_completion /usr/share/bash-completion/completions/git
fi
load_completion aqua "aqua completion bash"
load_completion kubectl "kubectl completion bash"
load_completion kubebuilder "kubebuilder completion bash"
load_completion gh "gh completion -s bash"
load_completion rustup "rustup completions bash cargo"
load_completion "${DOTFILES_ROOT}/shell/completions/gh-activity.bash"

alias g='git'
if type __git_complete &>/dev/null; then
  __git_complete g __git_main
fi

# Bindings
bind -x '"\C-r": peco_search_history'

# Check for updates
check_dirty_and_update

# Starship
eval "$(starship init bash)"
