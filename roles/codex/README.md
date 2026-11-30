# codex role

Installs or upgrades [codex](https://github.com/openai/codex) (the OpenAI Codex
CLI) on each provisioning run.

| Platform | Method |
| --- | --- |
| macOS (Intel / Apple Silicon) | Latest Homebrew cask, with Homebrew metadata refreshed |
| Debian / Ubuntu / RHEL family (x86_64 / ARM64) | Official standalone installer |

On Linux, the role downloads and runs OpenAI's
[standalone installer](https://learn.chatgpt.com/docs/codex/cli) without prompts
on every provisioning run. The installer resolves the latest release, detects
the architecture, verifies downloads, and reuses complete installed packages.
It downloads from OpenAI's release service with a GitHub Releases fallback.
Node.js and npm are not required.

The role ensures `ca-certificates`, `curl`, and `tar` are installed using sudo.
The installer runs as the target user, stores packages under
`~/.codex/packages/standalone`, and exposes commands in `~/.local/bin` by default.
Version changes and migration from a regular binary to the standalone symlink
are reported as changes. Installer downloads are temporary and cleaned up even
when installation fails. Check mode skips downloading and running the installer.

On macOS, Homebrew itself is ensured by the `homebrew` role dependency.

Set `codex_version` to a specific version (for example, `"0.164.0"`) to pin Linux
installations. Its default is `"latest"`. macOS always uses the latest available
Homebrew cask.

The repository's `zsh_config` role puts `~/.local/bin` first on PATH. When running
this role alone, ensure `codex_install_dir` precedes any older Codex installation
on PATH. Existing binaries from the previous `/usr/local/bin` installation are
left in place; use the new per-user command. If you previously overrode
`codex_install_dir` with a system directory, update that override to a directory
writable by the target user.

## RTK command output filtering

Provisioning installs the open-source [RTK CLI](https://github.com/rtk-ai/rtk)
in `codex_install_dir` on macOS and Linux (x86_64 and ARM64). It verifies the
release archive against the published checksums and runs RTK's global Codex
setup in `codex_user_home`. Set `codex_rtk_version` to select the release.

Restart Codex after provisioning. Review and trust the RTK hook in `/hooks`
when prompted. With `rtk` on PATH, Codex then routes supported shell commands
through RTK. Use `RTK_DISABLED=1 git status` for the original output on demand.

## Work across local checkouts

From your primary checkout, name the other Git checkouts the task needs:

```sh
codex-repos ../web -- 'Add pagination to the Go API and use it in the React list.'
```

List several checkout paths before `--` when needed. Paths can point at the
root or a subdirectory of a checkout, including linked Git worktrees. Quote
paths containing spaces. The launcher keeps the primary working directory and
grants workspace write access to each named checkout with `--add-dir`. It tells
Codex to read the other repos' applicable `AGENTS.md` or `AGENTS.override.md`
files and report verification for each one. Each checkout keeps its own Git
status, history, and build commands. Start `codex` directly for single-repo work.

## Automatic CLI model selection

Provisioning puts a `codex` shim on PATH in new managed zsh shells. The shim
classifies the initial command-line prompt locally and launches the installed
Codex CLI once, using its normal sign-in, project guidance, and sandbox settings.

| Initial prompt | Model | Reasoning effort |
| --- | --- | --- |
| Short, bounded requests such as `Format app.go` or `List the modified files` | GPT-6.2 Sol | Low |
| Ordinary work, limited investigation, ambiguous requests, or no initial prompt | GPT-6.2 Sol | Medium |
| Cross-repo or cross-service work, high-impact changes, or combined complexity signals | GPT-6.2 Astra | Medium |

The estimate combines scope, engineering risk, investigation, and distinct
requested actions. A strong signal such as fixing a race condition selects
Astra on its own. Smaller signals can accumulate, as in `Diagnose the
intermittent failure and add regression tests`. Low reasoning requires both
a bounded routine request and no complexity signals. The trace reports the
score and matched signals without printing the prompt.

Routing applies to new interactive sessions and supported inline `codex exec`
prompts. Stdin-driven runs, resumes, forks, admin commands, explicit model or
configuration options, and unrecognized CLI syntax go directly to Codex.
Follow-up prompts stay on the selected model unless you switch with `/model`.
Codex Work and IDE launches have their own model controls.

```sh
CODEX_AUTO_ROUTE_TRACE=1 codex 'Fix a typo in README.md'
CODEX_AUTO_ROUTE=0 codex 'Use my normal configuration for this session'
codex -m gpt-6.2-sol -c 'model_reasoning_effort="high"' 'Inspect this state machine'
```

Set `codex_auto_route_enabled: false` when provisioning to remove the shell
fragment. Open a new shell after provisioning. A standalone role installation
uses the shim when the managed zsh fragments are available.

The goal is to reduce reasoning tokens on bounded tasks and avoid repeat work
on complex tasks. To compare with your normal configuration, run representative
prompts from matching checkout states. Check task success and record retries
alongside `input_tokens`, `cached_input_tokens`, `output_tokens`, and
`reasoning_output_tokens` from `turn.completed`. Cached input and reasoning
output are breakdowns of the respective totals. Each run below uses your
normal Codex usage allowance.

```sh
CODEX_AUTO_ROUTE=0 codex exec --ephemeral --json 'Show the current branch' </dev/null |
  jq -c 'select(.type == "turn.completed") | .usage'
CODEX_AUTO_ROUTE_TRACE=1 codex exec --ephemeral --json 'Show the current branch' </dev/null |
  jq -c 'select(.type == "turn.completed") | .usage'
```

Codex CLI model and reasoning flags support launch-time selection. Codex
model-request hooks are diagnostic. A fixed default would apply the same
effort to every task, while a model-based classifier would require a second
request. See [Codex model selection](https://learn.chatgpt.com/docs/models),
[CLI commands and JSON output](https://learn.chatgpt.com/docs/developer-commands?surface=cli#cli-codex-exec),
and [Codex hooks](https://learn.chatgpt.com/docs/hooks#premodelrequest-and-postmodelrequest).

## Code discovery and scout routing

Use a narrow search for known files or symbols. For dependency discovery, use
`codebase-memory-mcp` with the selected checkout's absolute path when indexing
and its project ID when querying. Keep result counts small and confirm findings
against the source or language server, especially for C/C++ macros or templates
and dynamic React code. The graph role registers the server with Codex when
Codex is selected in `provision.sh`. The server launcher resolves the current
Git root even when Codex starts in a subdirectory. A missing index builds in
the background, and the graph server manages its normal checkout watcher.

For a directory containing many separate checkouts, build one local project
index per checkout, then link supported service calls:

```sh
codex-index-workspace /path/to/workspace
codex-index-workspace /path/to/workspace --link
codex-index-workspace /path/to/workspace --list
```

The indexer runs locally and stores graphs in the same cache as the Codex MCP
server. Run the first two commands again to refresh the workspace. Cross-repo
links cover recognized service calls and messaging. For Git dependencies such
as Go modules, CMake targets, or TypeScript packages, confirm dependency paths
in the manifests and query the corresponding projects separately.

Set `codex_graph_workspaces` to a list of absolute workspace paths when
provisioning to add scoped guidance to the active personal `AGENTS.md` or
`AGENTS.override.md`. A `codex` launch inside any listed workspace still picks
up its own repository instructions. Use `codex-repos` when a task also needs
write access to named sibling checkouts.

Global guidance applies in regular CLI sessions too. It routes independent
read-only lookups to `workenv-scout` when they would take several tool calls.
The scout uses GPT-6 Luna.
The primary model handles changes and verification. With a ChatGPT sign-in the
workflow uses your Codex subscription, including any subagent work. Use `/model`
to select a different primary model for harder work and `/status` to inspect
session token use.

## Elephant–Goldfish review

The role installs Google's `egm@egm` plugin from its upstream marketplace.
Start a fresh CLI session and select `egm-review` for a design document or
`egm-lite` for a small refactor or bug fix. Give the skill the draft or change
and the files reviewers should read. Fresh reviewers consume subscription quota.

## Global coding skills

The role copies its skills into `~/.agents/skills`, where Codex can discover
them across repositories. Each skill can be invoked by name with `$`, and
Codex can select it automatically when the task matches its description.

| Workflow | Skills |
| --- | --- |
| API contracts and interfaces | `google-rest-api-design`, `ui-design` |
| Defensive design and review | `security-design`, `security-review` |
| Language reviews | `go-review`, `c-cpp-review`, `typescript-react-review` |
| Development tools | `golangci-lint`, `conventional-commits` |

The role also installs the official [Qt agent skills](https://doc.qt.io/agentictools/skills/)
into the same directory, including their bundled references and scripts.
They cover QML, Qt C++, CMake, UI design, profiling, tests, and Figma workflows.
Start a new Codex session to pick them up. Individual skills document their
requirements for Qt tools and external integrations.

## GitLab

The `glab` role installs GitLab's bundled skill. Set `codex_gitlab_mcp_url`
to your instance's HTTPS `/api/v4/mcp` endpoint to register the server through
GitLab's documented `mcp-remote` bridge. On the first connection, the bridge
opens a browser for OAuth consent. Codex uses the configured MCP for GitLab
lookups and the glab skill for command-line workflows and fallback.

## Variables

| Variable | Default | Description |
| --- | --- | --- |
| `codex_version` | `latest` | Latest stable release or an explicit Linux version. |
| `codex_install_url` | `https://chatgpt.com/codex/install.sh` | Official Linux installer. |
| `codex_brew_cask` | `codex` | Homebrew cask to upgrade on macOS. |
| `codex_install_dir` | `~/.local/bin` | Per-user launcher directory and Linux command directory. |
| `codex_auto_route_enabled` | `true` | Route supported new CLI sessions in the provisioned zsh shell. |
| `codex_user_home` | `$CODEX_HOME` or `~/.codex` | Directory for user agent files and plugin installation. |
| `codex_egm_enabled` | `true` | Install Elephant–Goldfish if missing. Set to `false` to skip plugin setup. |
| `codex_qt_skills_enabled` | `true` | Install the official Qt agent skills. |
| `codex_qt_skills_revision` | Pinned Git commit | Upstream Qt agent skills revision. |
| `codex_graph_workspaces` | `[]` | Absolute workspace paths to include in personal graph guidance. |
| `codex_gitlab_mcp_url` | `""` | GitLab MCP endpoint to register in the user config. |
| `codex_gitlab_mcp_remote_version` | `0.17.2` | Version of the GitLab MCP bridge to run through npx. |
