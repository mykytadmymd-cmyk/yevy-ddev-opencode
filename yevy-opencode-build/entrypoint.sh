#!/bin/bash
#ddev-generated
# yevy-opencode container entrypoint.
#
# The container is disposable; everything that matters lives in the host
# directory mounted at ~/.config/opencode. This script only checks that the
# directory is usable, refreshes the CLI, and sets up SSH to the web container.

set -e

CONFIG_DIR="${HOME}/.config/opencode"
KEY_DIR="/var/www/html/.ddev/.agent-ssh-keys"

# 1. The host config directory is bind-mounted read-write. If it was missing
#    when the container started, Docker created it as root and nothing the
#    user writes can ever persist. Fail with the fix instead of half-working.
if [ ! -w "${CONFIG_DIR}" ]; then
  echo "ERROR: ${CONFIG_DIR} is not writable by uid $(id -u)." >&2
  echo "Fix it on the host, then restart:" >&2
  echo "  sudo chown -R \$(id -u):\$(id -g) ~/.ddev/yevy-opencode" >&2
  exit 1
fi

# 2. Refresh the CLI when a newer version is published. The npm prefix is in
#    the user's home, so this needs no root. Never fatal and never slow: a
#    failed update or an unreachable registry must not hold up the container.
if [ "${YEVY_OPENCODE_AUTO_UPDATE:-false}" = "true" ]; then
  installed="$(opencode --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1 || true)"
  latest="$(timeout 20 npm view @opencode/cli version 2>/dev/null || true)"
  if [ -n "${latest}" ] && [ "${latest}" != "${installed}" ]; then
    if npm install -g "@opencode/cli@${latest}" >/dev/null 2>&1; then
      echo "OpenCode: updated ${installed:-unknown} -> ${latest}"
    else
      echo "OpenCode: update to ${latest} failed, staying on ${installed:-the installed version}" >&2
    fi
  fi
fi

# 3. Outgoing SSH to the web container. A project that has an SSH key for
#    agents in .ddev/.agent-ssh-keys gets a working `ssh web`; without one
#    this block does nothing.
if [ -f "${KEY_DIR}/id_ed25519" ]; then
  install -m 600 "${KEY_DIR}/id_ed25519" "${HOME}/.ssh/ddev_agent_key"
  # The web container's username is written there a moment after it starts.
  for _ in $(seq 1 15); do
    [ -f "${KEY_DIR}/web-user" ] && break
    sleep 1
  done
  web_user="$(cat "${KEY_DIR}/web-user" 2>/dev/null || true)"
  [ -n "${web_user}" ] || web_user="ddev"
  sed "s/__WEB_USER__/${web_user}/" "${HOME}/.ssh/config.template" > "${HOME}/.ssh/config"
  chmod 600 "${HOME}/.ssh/config"
fi

exec "$@"
