#!/usr/bin/env bash
# Antigravity × 本机 DSH 一键桥接安装脚本（幂等；默认保留用户已有配置）
#
# 三件事：
#   1) 反重力全局 MCP：~/.gemini/config/mcp_config.json 合并 mcpServers.dsh_local 端点
#   2) 反重力原生 Always-On 插件：~/.gemini/config/plugins/dsh-bridge/（含 rules/AGENTS.md）
#   3) DSH 侧：安装/启用 @ipumpkin/dsh-mcp-server（bundle 登记 + cordis.patch.yml）
#
# 用法：./antigravity-bridge/install-bridge.sh [选项]
#   --dry-run                     只预览每一步将执行的操作，绝不创建或修改任何文件
#   --port <端口>                 DSH MCP 监听端口，默认 8090，只绑 127.0.0.1
#   --provider <名称>             执行器 provider，默认 opencode-go
#   --model <名称>                执行器 model，默认 deepseek-v4.1-flash
#   --skip-dsh-install            跳过第 3 步（DSH 侧安装与启用）
#   -h, --help                    显示本帮助
#
# 所有改动前都会备份为 *.bak-bridge-<时间戳>；绝不修改 cordis.patch.yml 的
# persona-preset BEGIN/END 区间。
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BRIDGE_DIR="${REPO_DIR}/antigravity-bridge"
GEMINI_CONFIG_DIR="${HOME}/.gemini/config"
MCP_CONFIG="${GEMINI_CONFIG_DIR}/mcp_config.json"
ANTIGRAVITY_PLUGIN_DIR="${GEMINI_CONFIG_DIR}/plugins/dsh-bridge"
ANTIGRAVITY_RULES_DIR="${ANTIGRAVITY_PLUGIN_DIR}/rules"

DSH_HOME="${HOME}/.dsh"
PROFILE="desktop"
PROFILE_DIR="${DSH_HOME}/profiles/${PROFILE}"
CORDIS_PATCH="${PROFILE_DIR}/cordis.patch.yml"
MCP_PACKAGE="@ipumpkin/dsh-mcp-server"
MCP_PACKAGE_SPEC="github:ipumpkin/dsh-mcp-server"
DESKTOP_PNPM="/Applications/DeepSeek Harness.app/Contents/Resources/runtime/primary-runtime/dependencies/pnpm/bin/pnpm.mjs"

PORT="8090"
PROVIDER="opencode-go"
MODEL="deepseek-v4.1-flash"
SKIP_DSH_INSTALL=0
DRY_RUN=0
TS="$(date +%Y%m%d-%H%M%S)"

usage() {
  cat <<'EOF'
Antigravity × 本机 DSH 桥接安装脚本（幂等）

用法:
  ./antigravity-bridge/install-bridge.sh [选项]

选项:
  --dry-run                     只预览每一步将执行的操作，绝不创建或修改任何文件
  --port <端口>                 DSH MCP 监听端口，默认 8090，只绑 127.0.0.1
  --provider <名称>             执行器 provider，默认 opencode-go
  --model <名称>                执行器 model，默认 deepseek-v4.1-flash
  --skip-dsh-install            跳过第 3 步（DSH 侧安装与启用）
  -h, --help                    显示本帮助

步骤:
  1) 合并 ~/.gemini/config/mcp_config.json 的 mcpServers.dsh_local 端点（保留其他服务器）
  2) 部署 ~/.gemini/config/plugins/dsh-bridge/ 原生插件（rules/AGENTS.md 每个新会话 Always-On）
  3) 安装 @ipumpkin/dsh-mcp-server，登记 profile bundle，并在 cordis.patch.yml 追加 harness-mcp-server

约定:
  - 任何写入前先备份为 *.bak-bridge-<时间戳>
  - 只绑 127.0.0.1，不暴露公网
  - 不动 cordis.patch.yml 的 persona-preset BEGIN/END 区间
  - --dry-run 全程零写入
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    --port)
      [ $# -ge 2 ] || { echo "错误: --port 需要参数（例如 --port 8090）" >&2; exit 2; }
      PORT="$2"
      shift 2
      ;;
    --provider)
      [ $# -ge 2 ] || { echo "错误: --provider 需要参数（例如 --provider opencode-go）" >&2; exit 2; }
      PROVIDER="$2"
      shift 2
      ;;
    --model)
      [ $# -ge 2 ] || { echo "错误: --model 需要参数（例如 --model deepseek-v4.1-flash）" >&2; exit 2; }
      MODEL="$2"
      shift 2
      ;;
    --skip-dsh-install)
      SKIP_DSH_INSTALL=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "错误: 未知参数 $1（使用 --help 查看用法）" >&2
      exit 2
      ;;
  esac
done

case "$PORT" in
  ''|*[!0-9]*)
    echo "错误: --port 必须是 1-65535 的整数，收到: ${PORT}" >&2
    exit 2
    ;;
esac
if [ "$PORT" -lt 1 ] || [ "$PORT" -gt 65535 ]; then
  echo "错误: --port 超出范围（1-65535），收到: ${PORT}" >&2
  exit 2
fi

validate_name() {
  local flag="$1"
  local value="$2"
  case "$value" in
    '')
      echo "错误: ${flag} 不能为空" >&2
      exit 2
      ;;
    *[!A-Za-z0-9._@/-]*)
      echo "错误: ${flag} 含不允许的字符（仅允许字母、数字与 . _ @ / -），收到: ${value}" >&2
      exit 2
      ;;
  esac
}
validate_name "--provider" "$PROVIDER"
validate_name "--model" "$MODEL"

if [ ! -f "${BRIDGE_DIR}/plugin.json" ] || [ ! -f "${BRIDGE_DIR}/dsh-delegation.md" ]; then
  echo "✗ 缺少 antigravity-bridge 源文件（plugin.json / dsh-delegation.md），无法继续" >&2
  exit 1
fi

if [ "$DRY_RUN" -eq 0 ] && ! command -v python3 >/dev/null 2>&1; then
  echo "✗ 需要 python3（用于安全合并 JSON / YAML），请先安装 Python 3" >&2
  exit 1
fi

MCP_URL="http://127.0.0.1:${PORT}/mcp"

section() {
  printf '\n▶ %s\n' "$1"
}

backup_if_exists() {
  local target="$1"
  if [ -f "$target" ]; then
    local bak="${target}.bak-bridge-${TS}"
    cp -p "$target" "$bak"
    echo "  ✓ 已备份: ${target} → ${bak}"
  fi
}

# ---------------------------------------------------------------------------
# 步骤 1：反重力全局 MCP（合并而非覆盖）
# ---------------------------------------------------------------------------
step1_antigravity_mcp_config() {
  section "步骤 1/3 反重力全局 MCP 配置（${MCP_CONFIG}）"

  if [ "$DRY_RUN" -eq 1 ]; then
    echo "[dry-run] mkdir -p ${GEMINI_CONFIG_DIR}"
    if [ -s "$MCP_CONFIG" ]; then
      echo "[dry-run] 备份已存在且非空的配置: ${MCP_CONFIG} → ${MCP_CONFIG}.bak-bridge-${TS}"
    elif [ -f "$MCP_CONFIG" ]; then
      echo "[dry-run] 现有配置是空文件：不备份，直接写入 dsh_local"
    else
      echo "[dry-run] 未检测到现有配置：将新建 ${MCP_CONFIG}"
    fi
    echo "[dry-run] 用 python3 合并 mcpServers.dsh_local = {\"url\": \"${MCP_URL}\"}（保留其他已有 MCP 服务器）"
    echo "[dry-run] chmod 600 ${MCP_CONFIG}，写入后复验 JSON 合法"
    return 0
  fi

  mkdir -p "$GEMINI_CONFIG_DIR"
  if [ -s "$MCP_CONFIG" ]; then
    backup_if_exists "$MCP_CONFIG"
  fi

  python3 - "$MCP_CONFIG" "$PORT" <<'PY'
import json
import os
import sys
import tempfile

target, port = sys.argv[1], sys.argv[2]
url = "http://127.0.0.1:%s/mcp" % port

data = {}
if os.path.exists(target) and os.path.getsize(target) > 0:
    try:
        with open(target, encoding="utf-8") as fh:
            data = json.load(fh)
    except ValueError as exc:
        raise SystemExit(
            "✗ 现有 %s 不是合法 JSON（%s）；原文件未被覆盖，请先修复或移走后重跑" % (target, exc)
        )
if not isinstance(data, dict):
    raise SystemExit("✗ %s 顶层不是 JSON 对象，拒绝覆盖" % target)

servers = data.get("mcpServers")
if servers is None:
    servers = {}
if not isinstance(servers, dict):
    raise SystemExit("✗ %s 的 mcpServers 不是对象，拒绝覆盖" % target)

servers["dsh_local"] = {"url": url}
data["mcpServers"] = servers

out = json.dumps(data, indent=2, ensure_ascii=False) + "\n"
directory = os.path.dirname(os.path.abspath(target))
fd, tmp = tempfile.mkstemp(dir=directory, prefix=".mcp_config.", suffix=".tmp")
try:
    with os.fdopen(fd, "w", encoding="utf-8") as fh:
        fh.write(out)
    with open(tmp, encoding="utf-8") as fh:
        merged = json.load(fh)
    if merged["mcpServers"]["dsh_local"]["url"] != url:
        raise SystemExit("✗ 写入后复验失败：dsh_local.url 与期望不一致")
    os.chmod(tmp, 0o600)
    os.replace(tmp, target)
finally:
    if os.path.exists(tmp):
        os.unlink(tmp)

print("  ✓ 已合并 mcpServers.dsh_local → %s（保留其他 %d 个 MCP 服务器）" % (url, len(servers) - 1))
PY

  chmod 600 "$MCP_CONFIG"
  python3 - "$MCP_CONFIG" "$MCP_URL" <<'PY'
import json
import sys

path, expected = sys.argv[1], sys.argv[2]
with open(path, encoding="utf-8") as fh:
    data = json.load(fh)
actual = data["mcpServers"]["dsh_local"]["url"]
if actual != expected:
    raise SystemExit("✗ JSON 复验失败：%s != %s" % (actual, expected))
print("  ✓ JSON 合法（JSON_OK），权限已设为 600，dsh_local →", actual)
PY
}

# ---------------------------------------------------------------------------
# 步骤 2：反重力原生 Always-On 插件
# ---------------------------------------------------------------------------
step2_antigravity_plugin() {
  section "步骤 2/3 反重力原生 Always-On 插件（${ANTIGRAVITY_PLUGIN_DIR}/）"

  local src_json="${BRIDGE_DIR}/plugin.json"
  local src_rules="${BRIDGE_DIR}/dsh-delegation.md"
  local dst_json="${ANTIGRAVITY_PLUGIN_DIR}/plugin.json"
  local dst_rules="${ANTIGRAVITY_RULES_DIR}/AGENTS.md"

  if [ "$DRY_RUN" -eq 1 ]; then
    echo "[dry-run] mkdir -p ${ANTIGRAVITY_RULES_DIR}"
    if [ -f "$dst_json" ]; then
      echo "[dry-run] 备份已存在: ${dst_json} → ${dst_json}.bak-bridge-${TS}"
    fi
    if [ -f "$dst_rules" ]; then
      echo "[dry-run] 备份已存在: ${dst_rules} → ${dst_rules}.bak-bridge-${TS}"
    fi
    echo "[dry-run] cp ${src_json} ${dst_json}"
    echo "[dry-run] cp ${src_rules} ${dst_rules}"
    return 0
  fi

  mkdir -p "$ANTIGRAVITY_RULES_DIR"
  backup_if_exists "$dst_json"
  backup_if_exists "$dst_rules"

  cp -p "$src_json" "$dst_json"
  cp -p "$src_rules" "$dst_rules"

  python3 -c 'import json, sys; json.load(open(sys.argv[1], encoding="utf-8"))' "$dst_json"
  if [ ! -s "$dst_rules" ]; then
    echo "✗ ${dst_rules} 写入后为空" >&2
    return 1
  fi
  if ! grep -qF '[DSH-DELEGATION v1]' "$dst_rules"; then
    echo "✗ ${dst_rules} 缺少 [DSH-DELEGATION v1] 协议头，复制可能不完整" >&2
    return 1
  fi
  echo "  ✓ 已部署 plugin.json 与 rules/AGENTS.md（Always-On 协议头校验通过）"
}

# ---------------------------------------------------------------------------
# 步骤 3：DSH 侧安装与启用
# ---------------------------------------------------------------------------
desktop_pnpm_available() {
  command -v node >/dev/null 2>&1 && [ -f "$DESKTOP_PNPM" ]
}

dsh_pkg_present() {
  if [ -d "${PROFILE_DIR}/node_modules/${MCP_PACKAGE}" ]; then
    return 0
  fi
  if [ ! -f "${PROFILE_DIR}/package.json" ]; then
    return 1
  fi
  grep -Eq "\"${MCP_PACKAGE}\"[[:space:]]*:" "${PROFILE_DIR}/package.json"
}

print_manual_install_commands() {
  cat <<EOF

  请在终端手动完成以下步骤后重跑本脚本：

    方式 A（使用 DSH Desktop 内置 pnpm）:
      cd "${PROFILE_DIR}"
      node "${DESKTOP_PNPM}" add ${MCP_PACKAGE_SPEC}

    方式 B（已安装 dsh CLI 的非 desktop profile）:
      dsh plugin add ${MCP_PACKAGE}

    安装完成后确认 ${PROFILE_DIR}/package.json 的 dsh.profile.bundles 含 "${MCP_PACKAGE}"，
    再执行：bash antigravity-bridge/install-bridge.sh
EOF
}

ensure_dsh_bundle() {
  local pkg_json="${PROFILE_DIR}/package.json"
  if [ ! -f "$pkg_json" ]; then
    echo "  ⚠ 未找到 ${pkg_json}，跳过 bundle 登记" >&2
    return 0
  fi
  printf '  确保 bundle 登记（dsh.profile.bundles 含 %s）\n' "$MCP_PACKAGE"
  backup_if_exists "$pkg_json"
  python3 - "$pkg_json" "$MCP_PACKAGE" <<'PY'
import json
import os
import sys
import tempfile

path, pkg = sys.argv[1], sys.argv[2]
with open(path, encoding="utf-8") as fh:
    data = json.load(fh)
if not isinstance(data, dict):
    raise SystemExit("✗ %s 顶层不是 JSON 对象，拒绝写入" % path)

dsh = data.setdefault("dsh", {})
if not isinstance(dsh, dict):
    raise SystemExit("✗ %s 的 dsh 字段不是对象，拒绝写入" % path)
profile = dsh.setdefault("profile", {})
if not isinstance(profile, dict):
    raise SystemExit("✗ %s 的 dsh.profile 不是对象，拒绝写入" % path)
bundles = profile.setdefault("bundles", [])
if not isinstance(bundles, list):
    raise SystemExit("✗ %s 的 dsh.profile.bundles 不是数组，拒绝写入" % path)

if pkg in bundles:
    print("  ✓ dsh.profile.bundles 已包含 %s（无需改动）" % pkg)
    raise SystemExit(0)

bundles.append(pkg)
out = json.dumps(data, indent=2, ensure_ascii=False) + "\n"
directory = os.path.dirname(os.path.abspath(path))
fd, tmp = tempfile.mkstemp(dir=directory, prefix=".package.", suffix=".tmp")
try:
    with os.fdopen(fd, "w", encoding="utf-8") as fh:
        fh.write(out)
    with open(tmp, encoding="utf-8") as fh:
        check = json.load(fh)
    if pkg not in check["dsh"]["profile"]["bundles"]:
        raise SystemExit("✗ 写入后复验失败：bundle 未登记")
    os.replace(tmp, path)
finally:
    if os.path.exists(tmp):
        os.unlink(tmp)

print("  ✓ 已登记 bundle: %s（现共 %d 项）" % (pkg, len(bundles)))
PY
}

install_cordis_patch() {
  local marker="harness-mcp-server"
  local patch="$CORDIS_PATCH"

  if [ -f "$patch" ] && grep -Eq "^[[:space:]]*-[[:space:]]+id:[[:space:]]*${marker}[[:space:]]*$" "$patch"; then
    echo "  ✓ ${patch} 已包含 id: ${marker}，跳过（不改动现有内容）"
    return 0
  fi

  if [ -f "$patch" ]; then
    backup_if_exists "$patch"
  else
    mkdir -p "$PROFILE_DIR"
    echo "  · 未检测到 ${patch}，将新建仅含 harness-mcp-server 的 patch 文件"
  fi

  python3 - "$patch" "$PORT" "$PROVIDER" "$MODEL" <<'PY'
import os
import re
import sys
import tempfile

path, port, provider, model = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
MARK_BEGIN = "persona-preset BEGIN"
MARK_END = "persona-preset END"

old = ""
if os.path.exists(path):
    with open(path, encoding="utf-8") as fh:
        old = fh.read()

if re.search(r"(?m)^\s*-\s+id:\s*harness-mcp-server\s*$", old):
    print("  ✓ cordis.patch.yml 已包含 harness-mcp-server，跳过（不改动现有内容）")
    raise SystemExit(0)

begin_count = old.count(MARK_BEGIN)
end_count = old.count(MARK_END)
if begin_count != end_count:
    raise SystemExit(
        "✗ persona-preset BEGIN/END 标记不成对（BEGIN=%d, END=%d），拒绝追加"
        "以免写进受保护区间；请先人工修复该文件" % (begin_count, end_count)
    )

region_old = ""
if old:
    begin_pos = old.find(MARK_BEGIN)
    if begin_pos != -1:
        end_pos = old.find(MARK_END, begin_pos)
        if end_pos == -1:
            raise SystemExit("✗ 未找到 persona-preset END，拒绝追加")
        region_old = old[begin_pos:end_pos]

block = (
    "\n"
    "# ---------------------------------------------------------------------------\n"
    "# Antigravity × DSH 桥接：本机 MCP 服务端（由 antigravity-bridge/install-bridge.sh 追加）\n"
    "# 只绑 127.0.0.1，不暴露公网；前提：@ipumpkin/dsh-mcp-server 已安装。\n"
    "# ---------------------------------------------------------------------------\n"
    "- id: harness-mcp-server\n"
    "  name: '@ipumpkin/dsh-mcp-server'\n"
    "  config:\n"
    "    http: true\n"
    "    host: 127.0.0.1\n"
    "    port: %s\n"
    "    provider: '%s'\n"
    "    model: '%s'\n"
    "    preset: standard\n"
    "    maxAgents: 6\n"
    "    taskTimeoutMs: 3600000\n"
) % (port, provider, model)

new = old
if new and not new.endswith("\n"):
    new += "\n"
new += block

try:
    import yaml
except ImportError:
    yaml = None

if yaml is not None:
    try:
        before = yaml.safe_load(old) if old.strip() else []
        after = yaml.safe_load(new)
    except yaml.YAMLError as exc:
        raise SystemExit("✗ 追加后的 YAML 解析失败，已中止写入：%s" % exc)
    if before is None:
        before = []
    if not isinstance(before, list):
        raise SystemExit("✗ 现有 cordis.patch.yml 不是 YAML 列表，拒绝写入")
    if not isinstance(after, list):
        raise SystemExit("✗ 追加后不是 YAML 列表，拒绝写入")

    harness = [row for row in after if isinstance(row, dict) and row.get("id") == "harness-mcp-server"]
    if len(harness) != 1:
        raise SystemExit("✗ 追加后 harness-mcp-server 条目数为 %d（期望 1），拒绝写入" % len(harness))
    cfg = harness[0].get("config") or {}
    expected = {
        "http": True,
        "host": "127.0.0.1",
        "port": int(port),
        "provider": provider,
        "model": model,
        "preset": "standard",
        "maxAgents": 6,
        "taskTimeoutMs": 3600000,
    }
    for key, want in expected.items():
        if cfg.get(key) != want:
            raise SystemExit("✗ 字段校验失败：%s=%r（期望 %r）" % (key, cfg.get(key), want))
    rest = [row for row in after if not (isinstance(row, dict) and row.get("id") == "harness-mcp-server")]
    if rest != before:
        raise SystemExit("✗ 追加后其余配置语义发生变化，拒绝写入")
    print("  ✓ PyYAML 校验通过：总条目 %d，harness-mcp-server 唯一，其余配置未变" % len(after))
else:
    print("  ⚠ 本机无 PyYAML，跳过语义校验（仅做文本结构校验）")
    if "  host: 127.0.0.1\n" not in new or "- id: harness-mcp-server\n" not in new:
        raise SystemExit("✗ 文本结构校验失败，拒绝写入")

directory = os.path.dirname(os.path.abspath(path))
fd, tmp = tempfile.mkstemp(dir=directory, prefix=".cordis.patch.", suffix=".tmp")
try:
    with os.fdopen(fd, "w", encoding="utf-8") as fh:
        fh.write(new)
    with open(tmp, encoding="utf-8") as fh:
        written = fh.read()
    if region_old:
        begin_pos = written.find(MARK_BEGIN)
        end_pos = written.find(MARK_END, begin_pos) if begin_pos != -1 else -1
        if begin_pos == -1 or end_pos == -1 or written[begin_pos:end_pos] != region_old:
            raise SystemExit("✗ 复核失败：persona-preset 区间内容被改动，已中止（目标文件未替换）")
    os.replace(tmp, path)
finally:
    if os.path.exists(tmp):
        os.unlink(tmp)

print("  ✓ 已追加 harness-mcp-server（port %s / provider %s / model %s）" % (port, provider, model))
PY
}

step3_dsh_side() {
  section "步骤 3/3 DSH 侧安装与启用（${PROFILE_DIR}）"

  if [ "$SKIP_DSH_INSTALL" -eq 1 ]; then
    echo "  已指定 --skip-dsh-install：跳过 ${MCP_PACKAGE} 安装、bundle 登记与 cordis.patch.yml 写入。"
    return 0
  fi

  local pkg_present=0
  local dsh_ready=1
  if dsh_pkg_present; then
    pkg_present=1
  fi

  if [ "$pkg_present" -eq 1 ]; then
    echo "  ✓ 已检测到 ${MCP_PACKAGE}，跳过安装"
  elif [ "$DRY_RUN" -eq 1 ]; then
    if desktop_pnpm_available; then
      echo "[dry-run] (cd ${PROFILE_DIR} && node ${DESKTOP_PNPM} add ${MCP_PACKAGE_SPEC})"
    else
      dsh_ready=0
      echo "[dry-run] 未定位到 node 或 DSH Desktop 内置 pnpm（${DESKTOP_PNPM}）：实际执行时会打印手动安装命令并跳过 DSH 侧写入（不退出）"
    fi
  elif desktop_pnpm_available; then
    echo "  安装 ${MCP_PACKAGE_SPEC}（DSH Desktop 内置 pnpm）..."
    if ( cd "$PROFILE_DIR" && node "$DESKTOP_PNPM" add "$MCP_PACKAGE_SPEC" ); then
      echo "  ✓ ${MCP_PACKAGE} 安装完成"
      if dsh_pkg_present; then
        pkg_present=1
      fi
    else
      echo "  ⚠ 自动安装失败；未改动 DSH 配置。请手动安装后重跑本脚本：" >&2
      print_manual_install_commands
      return 0
    fi
  else
    echo "  ⚠ 未找到 node 或 DSH Desktop 内置 pnpm：${DESKTOP_PNPM}"
    echo "    跳过 DSH 侧安装与配置（脚本继续，不退出）。请手动安装后重跑本脚本："
    print_manual_install_commands
    return 0
  fi

  if [ "$DRY_RUN" -eq 1 ]; then
    if [ "$dsh_ready" -eq 0 ]; then
      echo "[dry-run] （包未就绪且无内置 pnpm：实际执行时 bundle 登记与 cordis.patch.yml 写入会被跳过，先手动安装再重跑）"
    else
      echo "[dry-run] 备份 ${PROFILE_DIR}/package.json（若存在）→ *.bak-bridge-${TS}"
      echo "[dry-run] 用 python3 确保 package.json 的 dsh.profile.bundles 含 \"${MCP_PACKAGE}\"（保留其他 bundle）"
    fi
  elif [ "$pkg_present" -eq 1 ]; then
    ensure_dsh_bundle
  else
    echo "  ⚠ 包未就绪：跳过 bundle 登记（缺包时登记会让 DSH 启动加载失败）；安装完成后重跑本脚本即可自动登记"
  fi

  if [ "$DRY_RUN" -eq 1 ]; then
    if [ "$dsh_ready" -eq 0 ]; then
      echo "[dry-run] （同上：cordis.patch.yml 追加会被跳过）"
    else
      if [ -f "$CORDIS_PATCH" ]; then
        echo "[dry-run] 备份 ${CORDIS_PATCH} → ${CORDIS_PATCH}.bak-bridge-${TS}"
      else
        echo "[dry-run] 未检测到 ${CORDIS_PATCH}：将新建仅含 harness-mcp-server 的 patch"
      fi
      echo "[dry-run] 若尚无 id: harness-mcp-server，在文件末尾追加 http: true / host 127.0.0.1 / port ${PORT} / provider ${PROVIDER} / model ${MODEL} / preset standard / maxAgents 6 / taskTimeoutMs 3600000"
      echo "[dry-run] 写入前用 PyYAML 校验；写入后复核 persona-preset BEGIN/END 区间字节不变"
    fi
  elif [ "$pkg_present" -eq 1 ]; then
    install_cordis_patch
  else
    echo "  ⚠ 包未就绪：跳过 cordis.patch.yml 写入（缺包时启用会报错）；安装完成后重跑本脚本即可写入"
  fi
}

print_next_steps() {
  echo ""
  echo "=========================================="
  echo " 桥接安装完成"
  echo "   反重力 MCP:  ${MCP_CONFIG}（dsh_local → ${MCP_URL}）"
  echo "   反重力插件:  ${ANTIGRAVITY_PLUGIN_DIR}/（rules/AGENTS.md 每个新会话 Always-On）"
  if [ "$SKIP_DSH_INSTALL" -eq 1 ]; then
    echo "   DSH 侧:     已跳过（--skip-dsh-install）"
  else
    echo "   DSH 侧:     ${PROFILE_DIR}（bundle 登记 + cordis.patch.yml harness-mcp-server）"
  fi
  echo " 下一步:"
  echo "   1) 完全重启 DeepSeek Harness Desktop"
  echo "   2) lsof -nP -iTCP:${PORT} -sTCP:LISTEN   # 期望看到 127.0.0.1:${PORT}"
  echo "   3) 在反重力里执行 /mcp，确认 dsh_local 已连接，再按 antigravity-bridge/README.md 做四步验收"
  echo "=========================================="
}

echo "=========================================="
if [ "$DRY_RUN" -eq 1 ]; then
  echo " Antigravity × DSH 桥接安装（dry-run 预览，端口 ${PORT}）"
else
  echo " Antigravity × DSH 桥接安装（端口 ${PORT}，profile ${PROFILE}）"
fi
echo "=========================================="

step1_antigravity_mcp_config
step2_antigravity_plugin
step3_dsh_side

if [ "$DRY_RUN" -eq 1 ]; then
  echo ""
  echo "[dry-run] 预览完成，未修改任何文件"
  exit 0
fi

print_next_steps
