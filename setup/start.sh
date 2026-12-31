#!/usr/bin/env bash
SCRIPT_NAME=$1

if [ -z "$(command -v curl)" ] || [ -z "$(command -v nano)" ] || [ -z "$(command -v dialog)" ]; then
  sudo apt update && sudo apt install curl nano dialog -y
fi

## bash-fx
if [ -f "/usr/local/turbolab.it/bash-fx/bash-fx.sh" ]; then
  source "/usr/local/turbolab.it/bash-fx/bash-fx.sh" 
else
  source <(curl -s https://raw.githubusercontent.com/TurboLabIt/bash-fx/main/bash-fx.sh)
fi
## bash-fx is ready

fxHeader "💽 ${SCRIPT_NAME} setup script"

fxTitle "Suppress needrestart..."
if [ -d "/etc/needrestart/conf.d/" ]; then

  ## -f: this file is Perl code to needrestart. An HTTP error page in it would stop needrestart from starting
  sudo curl -fLo /etc/needrestart/conf.d/zzupdate-needrestart-suppress.conf \
    https://raw.githubusercontent.com/TurboLabIt/zzupdate/master/needrestart-suppress.conf
else

  fxInfo "Not installed"
fi

if [ -z "$(command -v git)" ]; then
  fxAptUpdate && sudo apt install git -y
fi

## /etc/ config directory
mkdir -p "/etc/turbolab.it/"

## Install/update
echo ""
## prefix that runs git as the clone's owner, set when updating. A fresh clone belongs to root
GIT_AS_OWNER=()

if [ ! -d "$INSTALL_DIR" ]; then

  fxTitle "💽 Installing..."
  mkdir -p "$INSTALL_DIR_PARENT"
  cd "$INSTALL_DIR_PARENT"
  git clone --depth 1 https://github.com/TurboLabIt/${SCRIPT_NAME}.git

  cd "$INSTALL_DIR"

else

  fxTitle "⏬ Updating..."
  cd "$INSTALL_DIR"

  ## run git as whoever owns the clone: the developer on a dev box, root on a server.
  ## Run as root in a developer's clone, git leaves root-owned files behind (reflogs, packs, checked-out files),
  ## and the developer's own git then fails on them (commit: "unable to append to '.git/logs/HEAD'")
  CLONE_OWNER=$(stat -c %U "$INSTALL_DIR")
  GIT_AS_USER=$(id -un)

  if [ "$(id -u)" = 0 ] && [ "$CLONE_OWNER" != "root" ] && [ "$CLONE_OWNER" != "UNKNOWN" ]; then

    GIT_AS_OWNER=(sudo -u "$CLONE_OWNER" -H)
    GIT_AS_USER=$CLONE_OWNER

    ## files left behind by earlier updates run as root: the owner's git couldn't write them
    if [ -n "$(find "$INSTALL_DIR" -not -user "$CLONE_OWNER" -print -quit)" ]; then

      fxInfo "Giving back to ${CLONE_OWNER} the files that earlier updates left owned by root..."
      ## explicit group: uutils chown (Ubuntu 26.04) ignores "user:" as "user and their login group"
      find "$INSTALL_DIR" -not -user "$CLONE_OWNER" -exec chown -h "${CLONE_OWNER}:$(id -gn "$CLONE_OWNER")" {} +
    fi
  fi

  ## trust the repo for the git commands below only: root may not own it (dev boxes), and
  ## "config --global --add" would append a duplicate line to root's .gitconfig on every run
  export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=safe.directory GIT_CONFIG_VALUE_0="${INSTALL_DIR%/}"

  REMOTE_URL=$("${GIT_AS_OWNER[@]}" git remote get-url origin 2>/dev/null)

  ## no terminal (cron): /dev/tty doesn't open there, and a bare "< /dev/tty" would fail every unattended update.
  ## Nobody could answer a prompt anyway. Inline on purpose: this runs against the host's bash-fx, however old
  FETCH_STDIN=/dev/null
  if { : < /dev/tty; } 2>/dev/null; then FETCH_STDIN=/dev/tty; fi

  # Force SSH to prompt on the real terminal, not a hidden GUI dialog: under sudo-rs
  # DISPLAY is inherited (=:0), which can divert the host-key prompt to a graphical
  # askpass and leave the terminal frozen at "Updating...". Bound the connect too.
  # Passed through env: sudo would drop them
  "${GIT_AS_OWNER[@]}" env \
    SSH_ASKPASS_REQUIRE=never \
    GIT_SSH_COMMAND="ssh -o ConnectTimeout=15" \
    git fetch --depth 1 < "${FETCH_STDIN}" || {

    # blame what actually broke: only an SSH remote can fail on a missing key,
    # an HTTPS one fails on connectivity/DNS (and git already printed the real reason)
    if [[ "$REMOTE_URL" =~ ^(ssh://|[^/]+@[^/]+:) ]]; then
      fxCatastrophicError "Can't fetch ${SCRIPT_NAME} from ${REMOTE_URL} — it's an SSH remote and ${GIT_AS_USER} has no GitHub key/known_hosts that works without an SSH agent (sudo doesn't pass the agent on). Use an HTTPS 'origin' or give ${GIT_AS_USER} a key."
    else
      fxCatastrophicError "Can't fetch ${SCRIPT_NAME} from ${REMOTE_URL} — check connectivity/DNS, see git's error above."
    fi
  }

  "${GIT_AS_OWNER[@]}" git reset --hard @{upstream}

  fxTitle "🗜️ Pruning..."
  "${GIT_AS_OWNER[@]}" git gc --prune=all
fi

## exec-bit changes on disk must never count as local modifications
"${GIT_AS_OWNER[@]}" git config core.fileMode false
