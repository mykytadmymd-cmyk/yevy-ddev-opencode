# ddev-opencode

Minimal [OpenCode](https://opencode.ai) 2 add-on for DDEV: one container, your project
mounted, and everything worth keeping stored on the host so it survives restarts,
rebuilds and `ddev delete`.

No plugins are baked into the image. Plugins, skills and rules live in a directory on
your machine that you own and can edit — see [Adding plugins](#adding-plugins).

## Install

```bash
ddev add-on get ddev add-on get https://github.com/mykytadmymd-cmyk/yevy-ddev-opencode/archive/refs/heads/main.tar.gz
ddev restart
```

This add-on replaces `trebormc/ddev-opencode` under the same name. If that one is installed, remove it first so its files and services go away:

```bash
ddev add-on remove ddev-opencode
```

Then sign in to a provider once:

```bash
ddev opencode auth login
```

Credentials are stored in the shared data directory, so every project on this machine
reuses them.

## Commands

| Command | What it does |
|---|---|
| `ddev opencode` | Open the TUI |
| `ddev opencode <subcommand> [args]` | Run any OpenCode subcommand, e.g. `plugin list`, `auth list`, `models` |
| `ddev opencode shell` | Bash inside the container (project at `/var/www/html`) |
| `ddev opencode --continue` | Options are passed straight through |

## Where things live

Everything persistent is under `~/.ddev/opencode/` on your machine, shared by all DDEV
projects:

| Host path | Container path | Contents |
|---|---|---|
| `~/.ddev/opencode/config` | `~/.config/opencode` | `opencode.json`, `plugins/`, `skills/`, `AGENTS.md` |
| `~/.ddev/opencode/data` | `~/.local/share/opencode` | sessions, credentials (SQLite), logs |
| `~/.ddev/opencode/cache` | `~/.cache/opencode` | plugin packages |

The config file `~/.ddev/opencode/config/opencode.json` is written **once**, from the
seed in the image. After that it is yours: edit it directly, and `opencode plugin add`
appends to it.

The container itself is disposable. Rebuilding the image or `ddev delete` never touches
these directories.

## Adding plugins

There are three kinds, and you can mix them.

### 1. A packaged plugin (npm or git)

```bash
ddev opencode plugin add @mohak34/opencode-notifier@latest
ddev opencode plugin add github:some-user/some-opencode-plugin
ddev opencode plugin list
ddev opencode plugin update        # later
ddev opencode plugin remove <name>
```

`plugin add` installs the package **and** records it in
`~/.ddev/opencode/config/opencode.json`, so it is active in every project and survives
restarts. Check that it did:

```bash
ddev restart && ddev opencode plugin list
```

### 2. A skill (instructions, no code)

Create `~/.ddev/opencode/config/skills/<name>/SKILL.md` on the host with YAML front
matter:

```markdown
---
name: my-skill
description: What it does and when the agent should use it.
---

Instructions the agent follows when it loads this skill.
```

Restart OpenCode (or start a new session) and it appears in the skill list. A skill that
ships its own installer (graphify, below) writes itself into the same directory.

### 3. Global rules

`~/.ddev/opencode/config/AGENTS.md` is loaded into every session in every project. A
project can add its own `AGENTS.md` at the project root, which is merged on top.

---

## Recipe: caveman

Caveman is a Node plugin with no runtime of its own; the image already satisfies its
Node requirement (>= 22.13).

```bash
ddev opencode shell
curl -fsSL https://raw.githubusercontent.com/JuliusBrussee/caveman/v5.1.0/install.sh | bash -s -- --only opencode
exit
```

The installer writes into `~/.config/opencode` — which is the mounted host directory —
so it persists: the plugin in `config/plugins/caveman/`, entries in `config/opencode.json`,
its skill/agent/command files, and a block in `config/AGENTS.md`.

Re-run the same command to upgrade. `--dry-run` prints every command it would run
without touching anything.

> If you prefer npm: `npx -y github:JuliusBrussee/caveman -- --only opencode`. On npm 12
> and newer, add `--allow-git=root` (npm 12 disables git fetches by default).

## Recipe: graphify

Graphify turns a folder into a queryable knowledge graph. It needs Python and
[uv](https://docs.astral.sh/uv/), which is why it is not baked into the image: only the
people who use it pay for it. The exports below keep **everything** in the mounted
config directory, so the install survives container recreation.

```bash
ddev opencode shell

export UV_INSTALL_DIR="$HOME/.config/opencode/bin"
curl -LsSf https://astral.sh/uv/install.sh | sh
export PATH="$HOME/.config/opencode/bin:$PATH"
export UV_TOOL_DIR="$HOME/.config/opencode/uv/tools" \
       UV_TOOL_BIN_DIR="$HOME/.config/opencode/bin" \
       UV_PYTHON_INSTALL_DIR="$HOME/.config/opencode/uv/python"
uv tool install graphifyy
graphify install --platform opencode

exit
```

`~/.config/opencode/bin` is already on `PATH` inside the container, so `graphify` works
in later sessions without re-exporting anything. The installer adds
`config/skills/graphify/SKILL.md` and `config/plugins/graphify.js`.

Inside OpenCode, ask for `/graphify .` to build a graph for the project.

## Permissions

The seed config allows the usual tools (read, edit, shell, web search) and denies four
destructive shell commands: `git push`, `git reset --hard`, `rm -rf /` and `rm -rf /*`.
OpenCode asks before anything not covered by a rule.

Change it in `~/.ddev/opencode/config/opencode.json`. Rules are evaluated in order and
the **last match wins**; an unmatched operation asks. To let the agent push:

```json
{ "action": "shell", "resource": "git push *", "effect": "allow" }
```

## Updating

- **Plugins**: `ddev opencode plugin update`
- **OpenCode itself**: refreshed at container start when a newer release exists
  (`OPENCODE_AUTO_UPDATE=true` in `.ddev/.env.opencode`). Set it to `false` to pin the
  version from the image.
- **The add-on**: `ddev add-on get <this-add-on>` and `ddev restart`. Project files are
  replaced; your host directories are not. If you changed `Dockerfile.opencode` or
  `.ddev/.env.opencode`, `ddev restart --no-cache` rebuilds the image.

## Troubleshooting

**`ERROR: .../.config/opencode is not writable`** — Docker created the bind source as
root. Fix it on the host and restart:

```bash
sudo chown -R "$(id -u):$(id -g)" ~/.ddev/opencode
ddev restart
```

**`database is locked`** — the data directory is shared, so run one TUI at a time. For a
per-project database, change the `data` volume in
`.ddev/docker-compose.opencode.yaml` to a named volume and `ddev restart`.

**Start over** — move the directories aside, then restart:

```bash
mv ~/.ddev/opencode/config ~/.ddev/opencode/config.bak
ddev restart          # seeds a fresh opencode.json
```

**Logs** — `ddev logs -s opencode`, or `~/.ddev/opencode/data/log/`.

## Optional companion add-ons

This add-on installs nothing else. The two that change what the agent can do:

| Add-on | Why |
|---|---|
| `trebormc/ddev-ai-ssh` | Gives the container `ssh web`, so the agent can run `drush`, `composer`, `phpunit` and `phpstan` in the web container. Without it the container can only edit files. |
| `trebormc/ddev-playwright-mcp` | Browser automation over MCP. Add an `mcp` block to `opencode.json` to use it. |

```bash
ddev add-on get trebormc/ddev-ai-ssh
ddev restart
ddev opencode shell -c 'ssh web drush status'
```

## Removing

```bash
ddev add-on remove ddev-opencode
```

Your config, sessions and plugins stay in `~/.ddev/opencode/`; delete that directory
yourself if you want them gone.
