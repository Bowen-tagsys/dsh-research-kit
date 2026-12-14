# Antigravity × 本机 DSH 桥接

[English](./README.md) | 中文

把**强模型 IDE（反重力 / Antigravity）当大脑**，把**本机 DeepSeek Harness 当手脚**：
大脑只做拆解、裁决与终审，重活（读长文、跑测试、批量改代码、搜集证据）交给本机便宜的 1M 上下文多 Agent 执行器落地。

两端通过 MCP（Model Context Protocol）对接，全部流量只走回环地址 `127.0.0.1`，不出网。

```text
┌─────────────────────────────────┐                             ┌─────────────────────────────┐
│ 反重力（强模型 / 贵 / 短上下文）│   MCP over HTTP             │ 本机 DSH（廉价 / 1M 上下文）│
│  B1 拆解裁决与分工              │ ──────────────────▶         │  ├─ agent 编排（≤6）        │
│  B2 不可逆操作签字              │ http://127.0.0.1:8090/mcp   │  ├─ 分段精读 / 检索         │
│  B3 终审与对外表达              │ ◀──────────────────         │  ├─ 代码修改 / 跑测试       │
│  预算：同预算做更多活           │ 证据卡 + 真实 Verifier 输出 │  └─ 零 token 查历史会话索引 │
└─────────────────────────────────┘                             └─────────────────────────────┘
```

为什么要这样拆：大脑的 token 最贵、上下文最短，让它去读 3000 行仓库或 80 页 PDF 是纯浪费；
而「读得多、跑得多、改得多」恰好是本机廉价大上下文多 Agent 的强项。分工后，同一预算能做完的活量级不同。

---

## 目录内容

| 文件 | 作用 |
| --- | --- |
| `plugin.json` | Antigravity 2.0 原生插件清单（放入 `~/.gemini/config/plugins/dsh-bridge/` 让全局规则 Always-On 生效） |
| `mcp_config.example.json` | 反重力侧全局 MCP 配置模板（`dsh_local` → `http://127.0.0.1:8090/mcp`） |
| `dsh-delegation.md` | 反重力侧的协作与分流规则：3 类大脑活、分段精读、防静默降级、Git 隔离、只读查历史 |
| `install-bridge.sh` | 两侧一键部署脚本（见下节） |
| `README.md` | 英文版安装与验收指南 |
| `README.zh-CN.md` | 本文，接入与验收步骤 |

---

## 一键部署（推荐）

```bash
# 1. 先预览：打印每一步计划动作，不修改任何文件
bash antigravity-bridge/install-bridge.sh --dry-run

# 2. 确认无误后正式执行
bash antigravity-bridge/install-bridge.sh
```

| 参数 | 默认值 | 作用 |
| --- | --- | --- |
| `--dry-run` | 关闭 | 只打印计划步骤并退出，不落任何文件；建议永远先跑一遍 |
| `--port <端口>` | `8090` | MCP 监听端口，同时写入 DSH 配置段与反重力的 `url` |
| `--provider <提供方>` | `opencode-go` | DSH 执行器使用的提供方 |
| `--model <模型>` | `deepseek-v4.1-flash` | DSH 执行器使用的模型 |
| `--skip-dsh-install` | 关闭 | 跳过 DSH 侧 `@ipumpkin/dsh-mcp-server` 的安装（该侧已手动装好时使用） |

一键路径覆盖四处必须保持一致的地方，这也是手动做最容易漂移的原因：

1. DSH 侧的 `@ipumpkin/dsh-mcp-server` 依赖；
2. `cordis.patch.yml` 里的 `harness-mcp-server` 段（`host: 127.0.0.1`、端口、提供方、模型、`preset: standard`、`maxAgents: 6`）；
3. 反重力侧 MCP 配置（`dsh_local` → `http://127.0.0.1:<端口>/mcp`）；
4. 反重力原生插件目录 `~/.gemini/config/plugins/dsh-bridge/`。

执行完**重启 DeepSeek Harness Desktop**，再走下面的[端到端验收](#三端到端验收四步全部可复现)。

> 脚本会逐步打印它实际执行的动作。若打印结果与本文档不一致，以你本地 `--dry-run` 的输出为准；下面「手动部署」章节仍是判断「什么才算配对了」的参照。

---

## 手动部署

### 一、DSH 侧：安装并启用 `@ipumpkin/dsh-mcp-server`

#### 1. 安装

```bash
# 在 DSH 的 profile 目录里安装（路径以实际 profile 为准）
cd ~/.dsh/profiles/desktop
pnpm add github:ipumpkin/dsh-mcp-server
# 若已在 npm 发布，也可用：pnpm add @ipumpkin/dsh-mcp-server
```

非 desktop profile 也可以用 DSH CLI：

```bash
dsh plugin add @ipumpkin/dsh-mcp-server
```

> desktop profile 建议在 DSH Desktop 应用内插件市场安装，或用上面内置的 pnpm 方式，避免命令行与应用内清单不同步。

#### 2. 启用（可选能力，默认关闭）

参考 [`templates/cordis.patch.example.yml`](../templates/cordis.patch.example.yml) 末尾的 `harness-mcp-server` 段，把注释取消后合并进
`~/.dsh/profiles/desktop/cordis.patch.yml`：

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

要点：

- `host` **必须**是 `127.0.0.1`，不要写 `0.0.0.0`——否则 MCP 端口会暴露到局域网。
- `preset: standard` 让执行器继承本仓库的规则内核（证据优先 / 失败即停 / 门禁），不要换成裸预设。
- `maxAgents: 6` 是并发上限；调高前先确认机器内存与 API 配额。

#### 3. 重启并确认端口

重启 DSH Desktop 后：

```bash
lsof -nP -iTCP:8090 -sTCP:LISTEN
```

期望看到 `LISTEN` 且地址为 `127.0.0.1:8090`（出现 `*:8090` 说明绑错了，回去改 `host`）。

---

### 二、反重力侧：部署 MCP 配置与规则

#### 1. 放 MCP 配置

把 `mcp_config.example.json` 的内容合并进反重力的全局配置文件：

- 全局：`~/.gemini/config/mcp_config.json`（对所有项目生效，**推荐**）
- 工作区：`<workspace>/.agents/mcp_config.json`（只对该工作区生效）

```json
{
  "mcpServers": {
    "dsh_local": {
      "url": "http://127.0.0.1:8090/mcp"
    }
  }
}
```

> Antigravity 2.0 官方标准字段为 `url`（也兼容旧键 `serverUrl`），指向 Streamable HTTP 端点 `/mcp`（不支持旧式 `/sse`）。

#### 2. 以原生 Plugin 方式部署全局 Always-On 协作规则（关键）

在 Antigravity 2.0 中，松散放在 `~/.gemini/config/rules/*.md` 的无 frontmatter 文件**不会**自动注入每个新会话；最稳妥的官方方式是部署为原生本地插件（默认启用，且可在右上角「插件」菜单一键开关）：

```bash
mkdir -p ~/.gemini/config/plugins/dsh-bridge/rules
cp antigravity-bridge/plugin.json ~/.gemini/config/plugins/dsh-bridge/plugin.json
cp antigravity-bridge/dsh-delegation.md ~/.gemini/config/plugins/dsh-bridge/rules/AGENTS.md
```

插件内的 `rules/AGENTS.md` 为纯 Markdown、无需 frontmatter，只要插件处于启用状态就会在**每一个新会话**中 100% Always-On 生效。

部署完成后，新开一个任意会话问一句「你现在按哪套分工规则工作」，确认模型能识别 `dsh_local` 并复述出默认先拆给 DSH 的分工规则。

---

## 三、端到端验收（四步，全部可复现）

### 步骤 1：MCP 端点存活

```bash
curl -sS -X POST http://127.0.0.1:8090/mcp \
  -H 'Content-Type: application/json' \
  -H 'Accept: application/json, text/event-stream' \
  -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"probe","version":"0.0.1"}}}'
```

期望：返回 JSON-RPC 结果，含 `serverInfo` 与 `capabilities`。若连不上 → 回步骤一查端口与 `host`。

### 步骤 2：工具清单可见

```bash
curl -sS -X POST http://127.0.0.1:8090/mcp \
  -H 'Content-Type: application/json' \
  -H 'Accept: application/json, text/event-stream' \
  -d '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}'
```

期望：`tools` 数组里有 DSH 暴露的委派/执行类工具。

### 步骤 3：反重力侧已连上

在反重力里执行 `/mcp`（或打开 MCP 管理面板），确认 `dsh_local` 状态为已连接、工具数量与步骤 2 一致。

### 步骤 4：跑一个最小真实委派

给反重力的指令（复制即用）：

```text
按 dsh-delegation.md 执行：
1) 先写 3–6 行分工表（大脑做什么 / DSH 做什么 / 交付物 / 验收方式）；
2) 派 DSH 统计本仓库有多少个 Markdown 文件、各自行数最多的前 3 个，要求每条结论带 文件:行号；
3) 你只读返回的证据卡做汇总，结论单独成段并标注「可推翻」。
```

通过标准（缺一不算通过）：

- 出现了分工表，且实际调用与表一致；
- 事实结论带 `文件:行号`，可用 `wc -l` 独立复核；
- 结论与证据分区，没有先下结论后补证据；
- 全程没有把整篇文件塞进大脑上下文（看工具调用次数与内容规模即可判断）。

---

## 四、常见问题

| 现象 | 原因 | 处理 |
| --- | --- | --- |
| 反重力里 MCP 一直「未连接」 | 端口没起或端点未指向 `/mcp` | `lsof -nP -iTCP:8090` 确认监听并核对 `url` 字段 |
| 新会话不主动调用 `dsh_local` | 规则放到了松散目录未被 Always-On 注入 | 按上文装为 `~/.gemini/config/plugins/dsh-bridge/rules/AGENTS.md` |
| 连上了但工具列表为空 | 插件装了没启用（`cordis.patch.yml` 仍是注释状态） | 取消注释后重启 DSH |
| 执行器不遵守证据规则 | `preset` 不是 `standard`，或规则没落到反重力侧 | 改 `preset: standard`；重新部署 `dsh-bridge` 插件 |
| 端口被别的进程占用 | 8090 冲突 | 换端口，同时改 `mcp_config.json` 的 `url` 与 DSH 配置的 `port` |
| 升级 DSH `0.3.0+` 后 `8090` 未监听 | `0.3.0` 启用插件版本门禁，`@ipumpkin/dsh-mcp-server@0.2.0` 的 `peerDependencies` 仍写 `^0.2.0-rc.1` 被跳过 | 在 `~/.dsh/profiles/desktop/compatibility.json` 添加精确版本豁免（如 `{"@ipumpkin/dsh-mcp-server@0.2.0": ["0.3.0-rc.1"]}`）后重启 DSH |
| 升级 DSH `0.3.0+` 后 `preset_list` 提示 `standard` 为 `broken` | 旧版自定义 `standard` 预设仍引用已移除的 `@deepseek-ai/dsh-tool-office` | 运行 `~/.dsh/scripts/persona.sh build` 按新版 `app.asar` 重建（自动替换为 `@deepseek-ai/dsh-tool-document` + `@deepseek-ai/dsh-tool-cordis`）并重启 DSH |

---

## 安全边界

- MCP 服务**只绑 `127.0.0.1`**，不暴露公网，不做端口转发。
- 反重力侧只持有回环地址，不下载、不写入任何凭据到本配置模板。
- `dsh-delegation.md` 已 100% 脱敏：不含个人路径、机构、服务器与账号信息，可直接进公开仓库。
- 执行器的删除/覆盖/迁移等不可逆动作，仍按规则内核「先说明影响范围并等确认」执行。
