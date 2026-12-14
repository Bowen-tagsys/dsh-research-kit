# DSH Research Kit

English | [中文](./README.zh-CN.md)

[![CI](https://github.com/Bowen-tagsys/dsh-research-kit/actions/workflows/ci.yml/badge.svg)](https://github.com/Bowen-tagsys/dsh-research-kit/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/Bowen-tagsys/dsh-research-kit)](https://github.com/Bowen-tagsys/dsh-research-kit/releases)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](./LICENSE)

**Turn [DeepSeek Harness (DSH)](https://github.com/deepseek-ai/deepseek-harness) from a capable coding assistant into an evidence-first research and heavy-engineering workbench: rule injection that survives upgrades, one-click export, and privacy isolated by design.**

One command installs the rule kernel, 3 skills, 2 in-house plugins, and 2 core community plugins:

```bash
bash install.sh
```

> Whitelisted by default (no keys, no logs, no private paths) · one-shot install with automatic backups (`bash install.sh --full` for the full stack) · safe `workspace-write` permissions · a public rule base plus a machine-local override lane, kept in sync.

## Quick Install

**Prerequisites:** DSH Desktop installed and launched at least once (creates `~/.dsh/profiles/desktop/`), Python 3 with `PyYAML` (`pip3 install pyyaml`), and optionally `zstd` for session-log verification (`brew install zstd`).

```bash
git clone https://github.com/Bowen-tagsys/dsh-research-kit.git
cd dsh-research-kit
bash install.sh            # standard: rules + scripts + 3 skills + 2 local + 2 core plugins
bash install.sh --full     # recommended: adds 4 visual / typography / diagram plugins
bash install.sh --dry-run  # preview every step without touching a file
```

`install.sh` backs up any existing `~/.dsh/AGENTS.md`, `~/.dsh/persona/rules.md`, and `~/.dsh/visualize/style.md`, and never touches `.credentials.yaml` or `rules.local.md`. Restart DSH Desktop, open a new session, then run `~/.dsh/scripts/persona.sh verify` to confirm the rules really landed in the system prompt.

> **Desktop profile note:** DSH 0.2.x rejects `dsh plugin --profile desktop add`. The installer therefore uses the built-in pnpm inside `~/.dsh/profiles/desktop` and registers local plugins via symlink; only non-desktop profiles fall back to `dsh plugin --profile <name> add <pkg>`. Manually, install desktop plugins from the in-app plugin market or with that same in-profile pnpm.
>
> **DSH `0.3.0+` upgrade note:** After upgrading to `0.3.0-rc.1+`, run `~/.dsh/scripts/persona.sh build` to rebuild `preset-standard` (`@deepseek-ai/dsh-tool-office` was replaced by `@deepseek-ai/dsh-tool-document` + `@deepseek-ai/dsh-tool-cordis`), upgrade community plugins to their `0.3.0`-compatible releases (see `templates/package.example.json`), and add exact-version exemptions in `~/.dsh/profiles/desktop/compatibility.json` for plugins whose upstream manifests still pin `^0.2.x` (such as `@ipumpkin/dsh-mcp-server@0.2.0`).

## Visual Showcase

> Parchment light skin (`dsh-claude-style`) + Songti dialogue typography (`dsh-fonttune`) + 1.35× interface font scaling (`dsh-ui-uplift`) + one-click single-file HTML export from the top bar (`dsh-export-page`) + warm folded evidence cards and inline diagrams (`dsh-visualize`).

![Warm evidence cards, inline diagrams and 1.35x typography](docs/assets/ui-showcase.svg)

## Why This Kit?

![Stock DeepSeek Harness versus DSH Research Kit](docs/assets/before-after.svg)

Stock DSH will happily answer first and cite later — and the moment you upgrade, a factory preset with an empty `suffix` silently shadows your deployment-level rules. This kit fixes the five failures that actually cost research time:

| # | Failure it removes | What the kit does |
| --- | --- | --- |
| 1 | **Conclusions before evidence** | Enforces the output order `scope → inline diagram + objective reading → folded evidence card (E1–En verbatim sources) → 【recommendation】`, keeping recheckable facts and inference in separate blocks. |
| 2 | **Rules silently lost after a DSH upgrade** | `persona.py` reads the factory preset straight out of `app.asar` and offers `build` (auto-backup), `check` (drift detection after upgrades) and `verify` (decompresses `.zstd` session logs to prove injection). |
| 3 | **Amnesia after context compaction** | Built-in `compacted-summary` re-read trigger plus a three-question self-check, and a mandatory "state the route → anchor each tool batch → stop after two consecutive failures" cadence. |
| 4 | **Open source versus personal privacy** | Two-lane rules: public `rules.md` plus `rules.local.md` (gitignored). `scripts/audit_privacy.sh` scans for keys, absolute user paths, and stray backups before you push. |
| 5 | **Weak native UI and workflow** | Two in-house plugins (`dsh-ui-uplift` for small type on 2K/4K displays, `dsh-export-page` for standalone HTML) plus three high-reuse skills: L1/L2 engineering gates, S1–S3 multi-engine research protocol, and a macOS native Word/PPT AppleScript bridge. |

### Antigravity × Local DSH MCP Bridge

Put a **strong-model IDE (Antigravity) in the driver's seat** and let **local DSH do the heavy lifting**: the expensive short-context brain decomposes, adjudicates irreversible actions, and signs off; long reads, test runs, bulk edits, and evidence gathering go to a cheap 1M-context multi-agent executor. The two talk over MCP on loopback only.

```text
Antigravity (brain: B1 decompose / B2 irreversible sign-off / B3 final review)
        │  MCP over HTTP  http://127.0.0.1:8090/mcp
        ▼
Local DSH (hands: agent fan-out ≤6 / segmented reading / code edits / read-only session index)
```

One command wires up both sides (`--dry-run` previews every step without touching a file):

```bash
bash antigravity-bridge/install-bridge.sh --dry-run
bash antigravity-bridge/install-bridge.sh
```

- **DSH side:** install `@ipumpkin/dsh-mcp-server`, then enable the `harness-mcp-server` block in `cordis.patch.yml` (`host: 127.0.0.1`, `port: 8090`, `provider: opencode-go`, `model: deepseek-v4.1-flash`, `preset: standard`, `maxAgents: 6`).
- **Antigravity side:** merge `antigravity-bridge/mcp_config.example.json` into `~/.gemini/config/mcp_config.json`. Antigravity 2.0 uses the `url` field (legacy `serverUrl` still accepted) pointing at the Streamable HTTP `/mcp` endpoint — the old `/sse` transport is not supported.
- **Always-On rules:** deploy `antigravity-bridge/plugin.json` and `dsh-delegation.md` as the native Antigravity plugin `plugins/dsh-bridge` (`~/.gemini/config/plugins/dsh-bridge/plugin.json` plus `~/.gemini/config/plugins/dsh-bridge/rules/AGENTS.md`). An enabled plugin injects its `rules/AGENTS.md` into every new session; loose files in `~/.gemini/config/rules/*.md` do not.
- **Acceptance:** `lsof -nP -iTCP:8090 -sTCP:LISTEN` → `initialize` / `tools/list` probe → confirm `dsh_local` is connected in the Antigravity `/mcp` panel → run one minimal delegation with a task-split table.

Full setup, the one-click installer flags, and the four-step acceptance path: [`antigravity-bridge/README.md`](antigravity-bridge/README.md) (中文: [`antigravity-bridge/README.zh-CN.md`](antigravity-bridge/README.zh-CN.md)).

## Repository Layout

```text
dsh-research-kit/
├── install.sh                     # One-shot installer (--minimal / --full / --dry-run / --profile)
├── docs/assets/                   # README previews and diagrams (vector SVG)
├── rules/
│   ├── AGENTS.md                  # Workspace rules: evidence-first / progress / gates
│   ├── persona-rules.md           # Persona suffix source of truth (rules.local.md layers on top)
│   └── visualize-style.md         # Warm evidence-card and deterministic diagram style spec
├── scripts/
│   ├── persona.py / persona.sh    # Persona loop: build / check / verify / show
│   ├── new-project.sh             # L1/L2 project scaffolder (ships a verify.sh)
│   ├── models_sync.py             # Live model-list sync for OpenAI-compatible endpoints
│   └── audit_privacy.sh           # Pre-push privacy and secret audit (manual or pre-push hook)
├── skills/
│   ├── engineering-workflow/      # L1/L2 engineering execution skill
│   ├── web-research/              # S1/S2/S3 tiered multi-engine research protocol
│   └── office-native/             # macOS native Word/PPT AppleScript bridge skill
├── plugins/
│   ├── dsh-export-page/           # In-house: export conversation + rendered cards to one HTML file
│   └── dsh-ui-uplift/             # In-house: 1.35× interface font scaling and typography fixes
├── antigravity-bridge/            # Antigravity × local DSH bridge (MCP config / delegation rules / guide)
│   ├── install-bridge.sh          # One-command deployer for both sides (--dry-run / --port / --provider / --model)
│   ├── plugin.json                # Antigravity 2.0 native plugin manifest (Always-On global rules)
│   ├── mcp_config.example.json    # Antigravity MCP template (dsh_local → 127.0.0.1:8090/mcp)
│   ├── dsh-delegation.md          # Sanitised brain-and-hands delegation and routing rules
│   ├── README.md                  # Install, deploy, and end-to-end acceptance
│   └── README.zh-CN.md            # Same guide in Chinese
└── templates/
    ├── cordis.patch.example.yml   # Sanitised config template (defaults to workspace-write)
    └── package.example.json       # Reference desktop plugin manifest
```

## Plugins

Third-party community plugins remain the property of their authors. This repository ships only the two in-house plugins below; everything else is installed from npm by the installer or `dsh plugin add`.

### `dsh-ui-uplift` — 1.35× UI Uplift

Scales DSH's interface font tokens by a single constant, `--dsh-ui-uplift: 1.35`, defined in `plugins/dsh-ui-uplift/client.js` and kept verbatim in `ui-uplift.css` for review. Only font sizes and line heights scale, never containers or spacing, so the default 1.35 is already on the aggressive side. Change the constant in both files and restart DSH to tune it (1.1 conservative, 1.5 aggressive).

### `dsh-export-page` — one-click export

Adds a top-bar action that exports the current conversation, including rendered cards, as a standalone single-file HTML page that opens without DSH.

| Tier | Package | What it does | Install |
| --- | --- | --- | --- |
| **Core (2)** | `@nagi-ovo/dsh-visualize` | Renders warm folded evidence cards and inline interactive diagrams (hard rule dependency) | `bash install.sh` |
| **Core (2)** | `dsh-free-search` | Cross-engine `multi_search` / `research` (hard `web-research` dependency) | `bash install.sh` |
| **In-house (2)** | `dsh-export-page` | One-click export of text + rendered cards to standalone HTML | `bash install.sh` |
| **In-house (2)** | `dsh-ui-uplift` | Fixed-ratio 1.35× interface font scaling and readability tuning | `bash install.sh` |
| **Recommended (4)** | `@tt-a1i/archify-dsh` | Interactive single-file HTML architecture, flow, and sequence diagrams | `bash install.sh --full` |
| **Recommended (4)** | `dsh-claude-style` | Parchment light theme and interface skin | `bash install.sh --full` |
| **Recommended (4)** | `dsh-fonttune` | Fine-grained Songti size, line-height, and weight for the dialogue area | `bash install.sh --full` |
| **Recommended (4)** | `dsh-visual-reply` | `visual_render` charts when PNG or data export is required | `bash install.sh --full` |
| **Optional (8)** | `dshmarket`, `dsh-ppt-master-wrapper`, `dsh-quorfloat`, `dsh-guizang-design`, `dsh-better-sidebar`, `@michengai/dsh-archive-manager`, `@wxg-prc-cpg/browser-skill-dsh-plugin`, `@jt-wang/dsh-anywhere` | Plugin market, native PPT generation, floating windows, archiving, global summon | Install from the DSH Desktop plugin market on desktop profiles (or the in-profile pnpm); use `dsh plugin add <pkg>` only on non-desktop profiles |

Merge `templates/cordis.patch.example.yml` into `~/.dsh/profiles/desktop/cordis.patch.yml` as needed for themes, fonts, and search-engine fallback order.

## Persona Loop

![Persona rule loop and two-lane privacy architecture](docs/assets/persona-loop.svg)

The factory `standard` preset carries an empty `suffix` that shadows deployment-level rules, which is why hand-editing the prompt in the app never sticks. This kit writes the persona override into `cordis.patch.yml` instead and closes the loop:

- `~/.dsh/persona/rules.md` is the only file you edit by hand.
- `~/.dsh/scripts/persona.sh check` detects drift between the override and the factory preset after a DSH upgrade.
- `~/.dsh/scripts/persona.sh build` rebuilds the override from `rules.md` plus the current factory preset, backing up first.
- `~/.dsh/scripts/persona.sh verify` confirms from the newest session log that the suffix really reached the system prompt.

Flow: edit rules → `build` → restart DSH → `verify`. After any DSH upgrade, run `check` first; rebuild and restart only if it reports drift. Personal rules go in `~/.dsh/persona/rules.local.md`, which is gitignored and layered on top of the public base.

## Engineering & Privacy Gates

Two hard constraints added to `rules/AGENTS.md` and `rules/persona-rules.md` (items 15 and 16), aimed at research-grade work:

- **No silent spec simplification.** When implementing a paper, an algorithm, or an explicit spec, you may not substitute a naive average, placeholder logic, or an approximation for the core algorithm, and you may not weaken existing acceptance tests to force a pass. If something is genuinely blocked, stop and report it, and deliver a `spec clause → file:line` mapping.
- **Tiered Git isolation.** Single-file edits and throwaway scripts may be made in place after checking `git status`. Multi-file projects, new modules, paper core implementations, and concurrent multi-agent edits must go through a dedicated branch or `git worktree`, with all module tests green, before any merge or PR — and `git push --force`, direct merges into the main branch, and branch deletion are out of scope.

Privacy is enforced twice: generic high-risk patterns (absolute `/Users/<name>/` paths, cloud and platform tokens, private-key headers) live in the repository, while real personal terms (usernames, institutions, jump hosts, private directories) are supplied by an out-of-repo denylist so they never enter the repo at all.

```bash
bash scripts/audit_privacy.sh
```

The denylist defaults to `~/.dsh/privacy-denylist.txt`, one ERE per line, and can be relocated with `DSH_PRIVACY_DENYLIST`. Any hit exits non-zero. The script never installs itself; to run it on every push:

```bash
cp scripts/audit_privacy.sh .git/hooks/pre-push && chmod +x .git/hooks/pre-push
# or symlink it so repository edits take effect immediately
ln -sf ../../scripts/audit_privacy.sh .git/hooks/pre-push
```

## License

MIT License. See [`LICENSE`](./LICENSE).
