# DSH Research Kit

**把 [DeepSeek Harness (DSH)](https://github.com/deepseek-ai/deepseek-harness) 从「能用的编程助手」，打造成「证据优先、防升级漂移、可一键导出、隐私隔离」的科研与重度工程工作台。**

> **设计原则**：白名单构建（零密钥 / 零日志 / 零私有路径）、开箱一键部署（`bash install.sh`）、安全默认权限（`workspace-write`），并支持「公开通用规则 + 本地私有规则」双轨长期维护。

## 界面与交互预览

> 羊皮纸浅色护眼皮肤（`dsh-claude-style`）+ 宋体对话排版（`dsh-fonttune`）+ 1.35× 界面字号缩放（`dsh-ui-uplift`）+ 顶栏一键导出单文件 HTML（`dsh-export-page`）+ 暖色折叠证据卡与原位图解（`dsh-visualize`）：

![DSH Research Kit 界面与暖色证据卡展示](docs/assets/ui-showcase.svg)

## 为什么需要它？（解决的 5 个真实痛点）

![原生 DeepSeek Harness 与 DSH Research Kit 对比](docs/assets/before-after.svg)

1. **终结「先下结论、混杂推断」**：强约束输出顺序为 `范围说明 → 原位解释图 + 客观读图 → 暖色折叠证据卡（E1–En 原文出处）→ 【推荐结论】`，把可复查事实与主观推断彻底拆开。
2. **终结「DSH 升级后规则静默失效」**：官方 `standard` 预设自带空 `suffix` 会遮蔽部署级规则；内置 `persona.py` 直接读取 `app.asar` 出厂预设做 `build`（自动备份）、`check`（升级防漂移）与 `verify`（解压 `.zstd` 会话日志确认真进了系统提示）。
3. **终结「长对话压缩后规则失忆」**：在系统规则末尾内置上下文压缩（`compacted-summary`）强制重读与三问自检机制，并在多步骤任务中强制「起步报路线 → 每批工具报锚点 → 连续失败 2 次即停」。
4. **终结「开源配置与个人隐私难兼得」**：采用 `rules.md`（公开底座）+ `rules.local.md`（仅留本机，`.gitignore` 屏蔽）双轨拼接架构，配合 `scripts/audit_privacy.sh` 在推送前扫描密钥、绝对路径与备份文件（脚本需手动运行，或自行装为 `pre-push` hook）。
5. **补齐原生 UI 与工作流短板**：自带 2 个轻量自制插件（`dsh-ui-uplift` 解决 2K/4K 屏侧栏与工具卡字号偏小；`dsh-export-page` 一键导出含渲染卡片的独立 HTML）以及 3 个高复用 Skill（L1/L2 工程门禁 + `verify.sh` 骨架、S1–S3 分级多引擎检索协议、macOS 原生 Word/PPT AppleScript 增量编辑桥接）。

## Persona 规则闭环 & 双轨隐私架构

![Persona 规则闭环与双轨隐私隔离架构](docs/assets/persona-loop.svg)

## 目录结构

```text
dsh-research-kit/
├── install.sh                     # 一键安装脚本（--minimal / --full / --dry-run）
├── docs/assets/                   # README 界面预览与架构图（SVG 矢量）
├── rules/
│   ├── AGENTS.md                  # 工作区通用规则（证据优先 / 进度汇报 / 门禁）
│   ├── persona-rules.md           # Persona suffix 真源规则（支持叠加 rules.local.md）
│   └── visualize-style.md         # 暖色证据卡与确定性解释图样式规范
├── scripts/
│   ├── persona.py / persona.sh    # Persona 规则闭环（build / check / verify / show）
│   ├── new-project.sh             # L1/L2 工程骨架生成器（含 verify.sh）
│   ├── models_sync.py             # OpenAI 兼容端点实时模型列表同步脚本
│   └── audit_privacy.sh           # 推送前隐私/密钥自检脚本（可手动运行或装为 pre-push hook）
├── skills/
│   ├── engineering-workflow/      # L1/L2 工程化执行流程 Skill
│   ├── web-research/              # S1/S2/S3 分级网页检索协议 Skill
│   └── office-native/             # macOS 原生 Word/PPT AppleScript 桥接 Skill
├── plugins/
│   ├── dsh-export-page/           # 自制插件：一键导出对话 + 渲染卡片为单文件 HTML
│   └── dsh-ui-uplift/             # 自制插件：界面字号 1.35× 缩放与排版增强
├── antigravity-bridge/            # 反重力 × 本机 DSH 桥接（MCP 配置 / 分流规则 / 接入指南）
│   ├── mcp_config.example.json    # 反重力全局 MCP 配置模板（dsh_local → 127.0.0.1:8090/mcp）
│   ├── dsh-delegation.md          # 脱敏版「大脑 + 手脚」协作与分流规则
│   └── README.md                  # 安装、部署与端到端验收步骤
└── templates/
    ├── cordis.patch.example.yml   # 精简脱敏配置模板（默认 workspace-write）
    └── package.example.json       # 参考桌面端插件清单
```

## 快速开始（一键安装）

### 前置依赖

- 已安装并至少启动过一次 DeepSeek Harness Desktop（生成 `~/.dsh/profiles/desktop/`）
- Python 3 + `PyYAML`（运行 `pip3 install pyyaml`）
- `zstd`（可选，仅 `persona.sh verify` 校验日志时需要，macOS 可用 `brew install zstd`）

### 运行安装脚本

克隆或下载本仓库并进入目录后执行：

```bash
# 标准安装：规则 + 脚本 + 3 个 Skill + 2 个自制插件 + 2 个核心必装社区插件
bash install.sh

# 完整安装：额外安装 4 个视觉/排版/架构图推荐插件（推荐）
bash install.sh --full

# 仅预览执行步骤，不修改任何文件
bash install.sh --full --dry-run
```

`install.sh` 会自动备份原有 `~/.dsh/AGENTS.md`、`~/.dsh/persona/rules.md`、`~/.dsh/visualize/style.md`，不会触碰 `.credentials.yaml` 或 `rules.local.md`。

安装完成后，**重启 DeepSeek Harness Desktop**，开启新会话后运行 `~/.dsh/scripts/persona.sh verify` 确认规则已注入系统提示。如需添加个人私有规则，新建 `~/.dsh/persona/rules.local.md` 后重跑 `~/.dsh/scripts/persona.sh build` 即可。

## 插件分级清单

第三方社区插件版权归原作者，本仓库仅收录 2 个自制插件源码，其余由安装脚本或 `dsh plugin add` 从 npm 安装：

| 分级 | 插件包名 | 作用 | 安装方式 |
| --- | --- | --- | --- |
| **核心必装（2 个）** | `@nagi-ovo/dsh-visualize` | 渲染暖色折叠「证据卡」与原位交互解释图（规则强依赖） | `bash install.sh` 自动安装 |
| **核心必装（2 个）** | `dsh-free-search` | 多引擎交叉检索 `multi_search` / `research`（`web-research` 强依赖） | `bash install.sh` 自动安装 |
| **内置自制（2 个）** | `dsh-export-page` | 一键导出当前对话（正文 + 渲染卡片）为独立单文件 HTML | `bash install.sh` 自动安装 |
| **内置自制（2 个）** | `dsh-ui-uplift` | 按固定比例放大界面字号并优化排版可读性 | `bash install.sh` 自动安装 |
| **推荐体验（4 个）** | `@tt-a1i/archify-dsh` | 生成可交互单文件 HTML 架构图 / 流程图 / 时序图 | `bash install.sh --full` 自动安装 |
| **推荐体验（4 个）** | `dsh-claude-style` | 羊皮纸浅色主题与界面皮肤 | `bash install.sh --full` 自动安装 |
| **推荐体验（4 个）** | `dsh-fonttune` | 对话区宋体字号、行高与字重精细调节 | `bash install.sh --full` 自动安装 |
| **推荐体验（4 个）** | `dsh-visual-reply` | 需导出 PNG/数据时的 `visual_render` 图表渲染 | `bash install.sh --full` 自动安装 |
| **按需可选（8 个）** | `dshmarket`、`dsh-ppt-master-wrapper`、`dsh-quorfloat`、`dsh-guizang-design`、`dsh-better-sidebar`、`@michengai/dsh-archive-manager`、`@wxg-prc-cpg/browser-skill-dsh-plugin`、`@jt-wang/dsh-anywhere` | 插件市场、原生 PPT 生成、悬浮窗、归档与全局唤起等 | **desktop profile 请在 DSH Desktop 应用内的插件市场安装**（或用 `~/.dsh/profiles/desktop` 下的内置 pnpm 安装）；非 desktop profile 才用 `dsh plugin add <包名>` |

如需参考主题、字体与搜索引擎回退顺序，可按需合并 `templates/cordis.patch.example.yml` 到 `~/.dsh/profiles/desktop/cordis.patch.yml`。

## 反重力 × 本机 DSH 桥接（`antigravity-bridge/`）

把**强模型 IDE（反重力 / Antigravity）当大脑**、**本机 DSH 当手脚**：大脑只做拆解裁决、不可逆签字与终审定稿，读长文、跑测试、批量改代码、搜集证据这类重活交给本机更便宜的 1M 上下文多 Agent 执行器。两端用 MCP 对接，只走回环地址。

```text
反重力（大脑：B1 拆解裁决 / B2 不可逆签字 / B3 终审）
        │  MCP over HTTP  http://127.0.0.1:8090/mcp
        ▼
本机 DSH（手脚：agent 编排 ≤6 / 分段精读 / 代码修改 / 只读查历史会话索引）
```

- 安装：DSH 侧装 `@ipumpkin/dsh-mcp-server`，在 `cordis.patch.yml` 启用 `harness-mcp-server` 段（`host: 127.0.0.1`、`port: 8090`、`provider: opencode-go`、`model: deepseek-v4.1-flash`、`preset: standard`、`maxAgents: 6`）。
- 部署：把 `antigravity-bridge/mcp_config.example.json` 合并进 `~/.gemini/config/mcp_config.json`（字段是 `serverUrl`，不是 `url`），并把 `antigravity-bridge/dsh-delegation.md` 放进反重力的规则目录。
- 验收：`lsof -nP -iTCP:8090 -sTCP:LISTEN` → MCP `initialize` / `tools/list` 探活 → 反重力 `/mcp` 面板确认已连接 → 跑一个带分工表的最小委派任务。

完整的安装、部署与四步验收见 [`antigravity-bridge/README.md`](antigravity-bridge/README.md)。

### 新版工程规则：防静默简化 SPEC + 分级 Git worktree 隔离

本次规则同步新增两条硬约束，已写入 `rules/AGENTS.md` 与 `rules/persona-rules.md`（第 15、16 条）：

- **严禁静默简化 SPEC**：实现论文、算法或明确规格时，不得私自用简单平均、占位逻辑或近似实现替代核心算法，也不得修改既有验收测试来凑通过；遇困难必须如实停下回报，交差时附「SPEC 条款/公式 → 文件:行号」对照。
- **分级 Git 隔离流程**：单文件小改或一次性脚本可直接改（改前先查 `git status`）；中大型工程、新模块、论文核心实现或多 Agent 并发改代码，严禁直接改 `main` 或当前主工作区，必须先开独立分支 / `git worktree`，模块测试全绿后再经确认合并或提 PR；严禁擅自 `git push --force`、直接 merge 进主分支或删原有分支。

## 二次开发与隐私自检

手动运行（提交或推送前自行执行，命中即非零退出）：

```bash
bash scripts/audit_privacy.sh
```

可选：装成 `pre-push` hook，让 `git push` 前自动跑一遍（脚本本身不会自动安装 hook）：

```bash
cp scripts/audit_privacy.sh .git/hooks/pre-push && chmod +x .git/hooks/pre-push
# 或用软链（仓库内脚本改动即时生效）
ln -sf ../../scripts/audit_privacy.sh .git/hooks/pre-push
```

个人私有词（用户名 / 学校 / 跳板机 / 私有目录）不入仓，改由仓外黑名单文件提供：默认 `~/.dsh/privacy-denylist.txt`，或用环境变量 `DSH_PRIVACY_DENYLIST` 指定路径（每行一条 ERE）。

## 许可协议

MIT License
