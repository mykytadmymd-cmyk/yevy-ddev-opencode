#ddev-generated
# OpenCode 2 container for DDEV (yevy-opencode add-on).
#
# Minimal on purpose: Node 22 (which already satisfies every plugin this
# add-on documents), git and an SSH client. OpenCode itself is installed from
# npm into the user's prefix, so the entrypoint can update it at start without
# root. Everything stateful lives on the host (see the compose file).

FROM node:22-bookworm-slim

ARG USERNAME=opencode
ARG USER_UID=1000
ARG USER_GID=1000

ENV DEBIAN_FRONTEND=noninteractive
ENV LANG=C.UTF-8
ENV USERNAME=${USERNAME}
ENV USER_HOME=/home/${USERNAME}

RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates \
      curl \
      git \
      jq \
      less \
      openssh-client \
      ripgrep \
    && rm -rf /var/lib/apt/lists/*

# Create the container user with the host UID/GID so the bind mounts are
# writable. The node image ships a `node` user at 1000; it is replaced.
RUN set -e; \
    existing_user=$(getent passwd "${USER_UID}" | cut -d: -f1); \
    existing_group=$(getent group "${USER_GID}" | cut -d: -f1); \
    if [ -n "$existing_user" ] && [ "$existing_user" != "${USERNAME}" ]; then \
      userdel -r "$existing_user" 2>/dev/null || true; \
    fi; \
    if [ -n "$existing_group" ] && [ "$existing_group" != "${USERNAME}" ]; then \
      groupdel "$existing_group" 2>/dev/null || true; \
    fi; \
    getent group "${USER_GID}" >/dev/null || groupadd --gid "${USER_GID}" "${USERNAME}"; \
    getent passwd "${USER_UID}" >/dev/null \
      || useradd --uid "${USER_UID}" --gid "${USER_GID}" -m -s /bin/bash "${USERNAME}"

# Directories OpenCode uses. The bind mounts replace the first three at
# runtime; they exist here so the image also works without them.
# /tmp/opencode is the scratch directory the policy leaves open to the agent.
RUN mkdir -p "${USER_HOME}/.config/opencode" \
             "${USER_HOME}/.local/share/opencode" \
             "${USER_HOME}/.cache/opencode" \
             "${USER_HOME}/.ssh" \
             "${USER_HOME}/.npm-global" \
             /tmp/opencode \
             /var/www/html \
    && chmod 700 "${USER_HOME}/.ssh" \
    && chown -R "${USER_UID}:${USER_GID}" "${USER_HOME}" /tmp/opencode /var/www/html

# Machine-wide rules. Root-owned and outside every mount, so neither the agent
# nor a project's own config can change them.
COPY policy.jsonc /etc/opencode/opencode.jsonc

# The SSH client template, which the entrypoint renders once it knows the web
# container's user.
COPY ssh-config ${USER_HOME}/.ssh/config.template
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chown root:root /etc/opencode /etc/opencode/opencode.jsonc \
    && chmod 755 /etc/opencode \
    && chmod 644 /etc/opencode/opencode.jsonc \
    && chown "${USER_UID}:${USER_GID}" "${USER_HOME}/.ssh/config.template" \
    && chmod 600 "${USER_HOME}/.ssh/config.template" \
    && chmod 755 /usr/local/bin/entrypoint.sh

USER ${USERNAME}
ENV HOME=${USER_HOME}
ENV NPM_CONFIG_PREFIX=${USER_HOME}/.npm-global
# ~/.config/opencode/bin is inside the mounted config dir, so tools installed
# there (graphify, uv, ...) stay on PATH and survive container recreation.
ENV PATH="${USER_HOME}/.config/opencode/bin:${USER_HOME}/.npm-global/bin:${PATH}"

# @opencode/cli is OpenCode 2; the old `opencode-ai` package only ships V1.
RUN npm install -g @opencode/cli@latest

WORKDIR /var/www/html

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
