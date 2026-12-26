# Work environments configurations

This repository contains my work environments configurations and shared
scripts, managed as Ansible playbooks.

## Layout

```
.
├── ansible.cfg          # Ansible configuration
├── provision.sh         # Generates and applies the top-level playbook
├── requirements.yml     # Galaxy roles/collections
├── inventory/
│   ├── hosts.yml        # Managed hosts
│   ├── group_vars/
│   │   └── all.yml      # Variables for all hosts
│   └── host_vars/       # Per-host variables
└── roles/               # One role per tool / piece of configuration
```

There is no committed `site.yml`: `provision.sh` is the source of truth for the
top-level playbook. It lets you pick a container engine (Docker or Podman),
whether to install GUI applications (the Ghostty terminal — handy to skip on a
headless or remote box), and whether to install Claude Code and Codex, writes a
temporary playbook listing every selected role plus that engine, and applies it.
`group_vars`/`host_vars` live next to the inventory so they load regardless of
where that generated playbook sits.

Choose Docker or set `CONTAINER_ENGINE=docker` to install the Docker CLI,
Compose, Buildx, and the Colima backend on macOS. Linux uses Docker Engine.
See the [Docker role](roles/docker/README.md) for startup and verification.

The [Codex role](roles/codex/README.md) includes a CLI launcher for working in
multiple local Git checkouts in one session, a lightweight scout, and the
Elephant–Goldfish review plugin.

## Usage

`provision.sh` installs the required Galaxy collections (`requirements.yml`)
itself, so there's no separate setup step.

```sh
# Interactively pick a container engine, then dry-run against the local machine
./provision.sh --check --diff

# Apply
./provision.sh

# Skip the prompts by pinning the engine, GUI, Claude Code, and Codex choices
CONTAINER_ENGINE=podman INSTALL_GUI=no INSTALL_CLAUDE=no INSTALL_CODEX=no ./provision.sh

# Skip installing GUI applications (e.g. on a headless / remote box)
./provision.sh --skip-gui

# Skip installing Claude Code
./provision.sh --skip-claude

# Skip installing Codex
./provision.sh --skip-codex

# Change a remembered pick
./provision.sh --reconfigure

# Reuse already-installed collections (skip the Galaxy step)
./provision.sh --skip-galaxy
```

Ansible prompts for the sudo/become password when a selected role needs
privilege escalation; passing `-K` is not required. The project uses a local
`sudo_pam` become plugin so sudo/PAM prompts on newer Ubuntu releases are
handled the same way as Ansible's generated sudo prompt.

Your picks are remembered in `.provision.env` (git-ignored), so later runs skip
the prompts. Precedence for the engine is `CONTAINER_ENGINE` env var > saved
state > prompt; for GUI apps it is `--skip-gui` > `INSTALL_GUI` env var > saved
state > prompt; for Claude Code it is `--skip-claude` > `INSTALL_CLAUDE` env var
> saved state > prompt; for Codex it is `--skip-codex` > `INSTALL_CODEX` env var
> saved state > prompt. Any other arguments are forwarded to `ansible-playbook`.

## Touch ID for sudo on macOS

Provisioning enables Touch ID for `sudo` on macOS Sonoma 14 and later using
Apple's update-persistent `/etc/pam.d/sudo_local` configuration. A local
session with a Touch ID sensor and an enrolled fingerprint can use Touch ID
at the `sudo` prompt. Password authentication remains available.

To provision only this setting, run `./provision.sh --tags sudo_touch_id`.
To skip it during provisioning, pass `--skip-tags sudo_touch_id`. To verify
the prompt in a local terminal, run `sudo -k && sudo -v`.

## SSH MCP

Provisioning installs [SSH MCP](https://github.com/tufantunc/ssh-mcp) and
registers it in the user config of each selected CLI, Codex and Claude Code.
Existing `ssh-mcp` registrations are kept.

Add your SSH host profiles to `~/Library/Application Support/ssh-mcp/config.toml`
on macOS or `${XDG_CONFIG_HOME:-$HOME/.config}/ssh-mcp/config.toml` on Linux.
Use mode `0700` for the `ssh-mcp` directory and `0600` for `config.toml`, then
restart the client. The [upstream configuration guide](https://github.com/tufantunc/ssh-mcp#configuration)
describes the profile fields.
