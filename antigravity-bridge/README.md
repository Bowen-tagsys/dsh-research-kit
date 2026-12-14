# Antigravity × Local DSH Bridge

English | [中文](./README.zh-CN.md)

Put a **strong-model IDE (Antigravity) in the driver's seat** and let **local DeepSeek Harness do the heavy lifting**. The brain decomposes work, adjudicates irreversible actions, and signs off; long reads, test runs, bulk edits, and evidence gathering go to a cheap 1M-context multi-agent executor on the same machine.

The two sides speak MCP (Model Context Protocol), and every byte stays on the loopback interface `127.0.0.1`.

```text
┌────────────────────────────┐       MCP over HTTP        ┌──────────────────────────────┐
│ Antigravity (brain)        │ ─────────────────────────▶ │ Local DSH (hands)            │
│  B1 decompose / adjudicate │  127.0.0.1:8090/mcp        │  ├─ agent fan-out (≤6)       │
│  B2 sign off irreversible  │ ◀───────────────────────── │  ├─ segmented deep reading   │
│  B3 final review           │  evidence cards + verifier │  ├─ code edits / test runs   │
└────────────────────────────┘                            │  └─ zero-token session index │
                                                          └──────────────────────────────┘
```

Why split it this way: the brain's tokens are the most expensive and its context window the shortest, so making it read a 3,000-line repository or an 80-page PDF is pure waste. Reading, running, and editing at volume is exactly what a cheap large-context multi-agent executor is good at. Split the roles and the same budget buys a different order of magnitude of work.

---

## What's in this directory

| File | Purpose |
| --- | --- |
| `plugin.json` | Antigravity 2.0 native plugin manifest (drop it into `~/.gemini/config/plugins/dsh-bridge/` to make the global rules Always-On) |
| `mcp_config.example.json` | Antigravity-side global MCP config template (`dsh_local` → `http://127.0.0.1:8090/mcp`) |
| `dsh-delegation.md` | Brain-and-hands delegation rules for Antigravity: the three brain jobs, segmented reading, anti-silent-simplification, Git isolation, read-only session history |
| `install-bridge.sh` | One-command deployer for both sides (see below) |
| `README.md` | This file — setup and acceptance |

---

## One-click deploy (recommended)

```bash
# 1. Preview: prints every planned action, writes nothing
bash antigravity-bridge/install-bridge.sh --dry-run

# 2. Real run
bash antigravity-bridge/install-bridge.sh
```

| Flag | Default | Effect |
| --- | --- | --- |
| `--dry-run` | off | Prints every planned step and exits without touching a file. Always run this first. |
| `--port <n>` | `8090` | MCP listen port, applied consistently to both the DSH block and the Antigravity `url` |
| `--provider <id>` | `opencode-go` | Provider the DSH executor uses |
| `--model <id>` | `deepseek-v4.1-flash` | Model the DSH executor uses |
| `--skip-dsh-install` | off | Skips installing `@ipumpkin/dsh-mcp-server` on the DSH side (use when that side is already provisioned by hand) |

The one-click path covers four things that have to stay in sync, which is why doing them by hand drifts:

1. the `@ipumpkin/dsh-mcp-server` dependency on the DSH side;
2. the `harness-mcp-server` block in `cordis.patch.yml` (`host: 127.0.0.1`, port, provider, model, `preset: standard`, `maxAgents: 6`);
3. the Antigravity-side MCP config (`dsh_local` → `http://127.0.0.1:<port>/mcp`);
4. the Antigravity native plugin at `~/.gemini/config/plugins/dsh-bridge/`.

Restart DSH Desktop afterwards, then continue with [end-to-end acceptance](#end-to-end-acceptance-four-steps-all-reproducible).

> The script prints each step it performs. If that output ever disagrees with this guide, the script is authoritative for your checkout — the manual sections below remain the reference for what "correct" looks like.

---

## Manual setup

### 1. DSH side: install and enable `@ipumpkin/dsh-mcp-server`

#### 1.1 Install

```bash
# Install inside the DSH profile directory (adjust to your actual profile)
cd ~/.dsh/profiles/desktop
pnpm add github:ipumpkin/dsh-mcp-server
# If it is published on npm, the registry form also works: pnpm add @ipumpkin/dsh-mcp-server
```

Non-desktop profiles can use the DSH CLI instead:

```bash
dsh plugin add @ipumpkin/dsh-mcp-server
```

> On the `desktop` profile, prefer the in-app plugin marketplace or the bundled pnpm shown above; mixing the CLI in can desync the app manifest from the installed tree.

#### 1.2 Enable (optional capability, off by default)

Copy the `harness-mcp-server` block from the end of [`templates/cordis.patch.example.yml`](../templates/cordis.patch.example.yml), uncomment it, and merge it into `~/.dsh/profiles/desktop/cordis.patch.yml`:

```yaml
- id: harness-mcp-server
  name: '@ipumpkin/dsh-mcp-server'
  config:
    host: 127.0.0.1
    port: 8090
    provider: opencode-go
    model: deepseek-v4.1-flash
    preset: standard
    maxAgents: 6
```

Key points:

- `host` **must** be `127.0.0.1`. `0.0.0.0` would expose the MCP port to your LAN.
- `preset: standard` makes the executor inherit this kit's rule core (evidence first / stop after two failures / gates). Do not swap in a bare preset.
- `maxAgents: 6` is the concurrency cap; check memory and API quota before raising it.

#### 1.3 Restart and confirm the port

After restarting DSH Desktop:

```bash
lsof -nP -iTCP:8090 -sTCP:LISTEN
```

You want `LISTEN` on `127.0.0.1:8090`. A `*:8090` binding means `host` is wrong — go back and fix it.

---

### 2. Antigravity side: MCP config and rules

#### 2.1 Add the MCP config

Merge `mcp_config.example.json` into Antigravity's config:

- Global: `~/.gemini/config/mcp_config.json` (applies to every project — **recommended**)
- Workspace: `<workspace>/.agents/mcp_config.json` (that workspace only)

```json
{
  "mcpServers": {
    "dsh_local": {
      "url": "http://127.0.0.1:8090/mcp"
    }
  }
}
```

> Antigravity 2.0's standard field is `url` (the legacy `serverUrl` key is still accepted). It must point at the Streamable HTTP endpoint `/mcp`; the old `/sse` transport is not supported.

#### 2.2 Deploy the global Always-On rules as a native plugin (the critical step)

In Antigravity 2.0, loose files in `~/.gemini/config/rules/*.md` without frontmatter are **not** injected into every new session. The supported way is a native local plugin, enabled by default and toggleable from the top-right "Plugins" menu:

```bash
mkdir -p ~/.gemini/config/plugins/dsh-bridge/rules
cp antigravity-bridge/plugin.json ~/.gemini/config/plugins/dsh-bridge/plugin.json
cp antigravity-bridge/dsh-delegation.md ~/.gemini/config/plugins/dsh-bridge/rules/AGENTS.md
```

`rules/AGENTS.md` inside a plugin is plain Markdown that needs no frontmatter: as long as the plugin is enabled, it is injected with 100% Always-On coverage in **every new session**.

After deploying, open any new session and ask "which routing rules are you working under?" — the model should recognise `dsh_local` and restate the rule that work is delegated to DSH first.

---

## End-to-end acceptance (four steps, all reproducible)

### Step 1: the MCP endpoint is alive

```bash
curl -sS -X POST http://127.0.0.1:8090/mcp \
  -H 'Content-Type: application/json' \
  -H 'Accept: application/json, text/event-stream' \
  -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"probe","version":"0.0.1"}}}'
```

Expect a JSON-RPC result containing `serverInfo` and `capabilities`. If it will not connect, go back to section 1 for the port and `host`.

### Step 2: the tool list is visible

```bash
curl -sS -X POST http://127.0.0.1:8090/mcp \
  -H 'Content-Type: application/json' \
  -H 'Accept: application/json, text/event-stream' \
  -d '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}'
```

Expect a `tools` array with DSH's delegation and execution tools.

### Step 3: Antigravity is connected

Run `/mcp` in Antigravity (or open the MCP panel) and confirm `dsh_local` shows as connected, with a tool count matching step 2.

### Step 4: run one minimal real delegation

Paste this into Antigravity:

```text
Follow dsh-delegation.md:
1) Write a 3-6 line task-split table first (what the brain does / what DSH does / deliverable / acceptance);
2) Have DSH count the Markdown files in this repository and list the three with the most lines, requiring file:line for every claim;
3) Summarise only from the returned evidence cards; put the conclusion in its own paragraph marked "falsifiable".
```

Pass criteria (all four required):

- a task-split table appears and the actual calls match it;
- factual claims carry `file:line` and can be re-checked independently with `wc -l`;
- conclusions and evidence stay in separate blocks, with nothing concluded before the evidence;
- no whole file is ever shoved into the brain's context (judge by call count and payload size).

---

## Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| Antigravity shows MCP as "not connected" | Port not listening, or the endpoint does not point at `/mcp` | `lsof -nP -iTCP:8090` to confirm the listener, then verify the `url` field |
| New sessions never call `dsh_local` | Rules were left in the loose directory and never injected Always-On | Deploy them as `~/.gemini/config/plugins/dsh-bridge/rules/AGENTS.md` |
| Connected but the tool list is empty | Plugin installed but not enabled (`cordis.patch.yml` block still commented out) | Uncomment, then restart DSH |
| The executor ignores the evidence rules | `preset` is not `standard`, or the rules never reached Antigravity | Set `preset: standard`; redeploy the `dsh-bridge` plugin |
| Port already taken by another process | 8090 conflict | Change the port and update both the Antigravity `url` and the DSH `port` |
| Port `8090` not listening after upgrading to DSH `0.3.0+` | DSH `0.3.0` enforces strict plugin compatibility; `@ipumpkin/dsh-mcp-server@0.2.0` still declares `^0.2.0-rc.1` peerDependencies and is skipped | Grant an exact-version exemption in `~/.dsh/profiles/desktop/compatibility.json` (e.g. `{"@ipumpkin/dsh-mcp-server@0.2.0": ["0.3.0-rc.1"]}`) and restart DSH |
| `preset_list` reports `standard` as `broken` after upgrading to DSH `0.3.0+` | Older custom `standard` preset still references the removed `@deepseek-ai/dsh-tool-office` | Run `~/.dsh/scripts/persona.sh build` to rebuild from the new `app.asar` (replaces it with `@deepseek-ai/dsh-tool-document` + `@deepseek-ai/dsh-tool-cordis`) and restart DSH |

---

## Security boundary

- The MCP server binds **`127.0.0.1` only** — never public, never port-forwarded.
- The Antigravity side holds a loopback URL and nothing else; no credentials are downloaded into or stored by these templates.
- `dsh-delegation.md` is fully sanitised: no personal paths, institutions, servers, or accounts, so it can ship in a public repository.
- Irreversible actions from the executor (delete, overwrite, migrate) still follow the rule core: state the blast radius and wait for confirmation.
