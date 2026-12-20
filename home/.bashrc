
# shellcheck source=../shell/bash/rc.sh
source "${HOME}/MyDotFiles/shell/bash/rc.sh"
# shellcheck source=/dev/null
if [ -f "$HOME/.cargo/env" ]; then . "$HOME/.cargo/env"; fi
