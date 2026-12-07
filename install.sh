#!/usr/bin/env bash
# DSH Research Kit 一键安装脚本
# 用法：
#   ./install.sh                # 默认（--minimal）：规则 + 脚本 + Skill + 2 个自制插件 + 2 个核心必装社区插件
#   ./install.sh --full         # 完整版：额外安装 4 个视觉/排版/架构图推荐插件
#   ./install.sh --skip-plugins # 只装规则、脚本和 Skill，不改动 DSH 插件
#   ./install.sh --dry-run      # 仅预览将要执行的动作，不修改任何文件
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
DSH_DIR="${HOME}/.dsh"
PROFILE="desktop"
MODE="minimal"
SKIP_PLUGINS=0
DRY_RUN=0
TS="$(date +%Y%m%d-%H%M%S)"

while [ $# -gt 0 ]; do
  case "$1" in
    --minimal) MODE="minimal"; shift ;;
    --full) MODE="full"; shift ;;
    --skip-plugins) SKIP_PLUGINS=1; shift ;;
    --profile)
      [ $# -ge 2 ] || { echo "错误: --profile 需要参数" >&2; exit 1; }
      PROFILE="$2"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help)
      sed -n '2,8p' "$0"
      exit 0
      ;;
    *)
      echo "未知参数: $1（使用 --help 查看用法）" >&2
      exit 1
      ;;
  esac
done

CORE_PLUGINS=(
  "@nagi-ovo/dsh-visualize"
  "dsh-free-search"
)

RECOMMENDED_PLUGINS=(
  "@tt-a1i/archify-dsh"
  "dsh-claude-style"
  "dsh-fonttune"
  "dsh-visual-reply"
)

LOCAL_PLUGINS=(
  "dsh-export-page"
  "dsh-ui-uplift"
)

run() {
  if [ "$DRY_RUN" -eq 1 ]; then
    echo "[dry-run] $*"
  else
    "$@"
  fi
}

backup_if_exists() {
  local target="$1"
  if [ -f "$target" ]; then
    local bak="${target}.bak-kit-${TS}"
    echo "  备份原文件: $target → $bak"
    run cp -p "$target" "$bak"
  fi
}

echo "=========================================="
echo " DSH Research Kit 安装（模式: ${MODE} / profile: ${PROFILE}）"
echo "=========================================="

# 1. 前置依赖检查
echo "▶ 1/5 检查前置依赖"
if ! command -v python3 >/dev/null 2>&1; then
  echo "✗ 未找到 python3，请先安装 Python 3。" >&2
  exit 1
fi

HAS_YAML=1
if ! python3 -c "import yaml" >/dev/null 2>&1; then
  HAS_YAML=0
  echo "⚠ 缺少 Python 依赖 PyYAML（persona.py 与 models_sync.py 需要）。"
  echo "  请运行: pip3 install pyyaml"
else
  echo "✓ Python 3 + PyYAML 就绪"
fi

if ! command -v zstd >/dev/null 2>&1; then
  echo "⚠ 未检测到 zstd（仅 persona.sh verify 验证日志时需要，macOS 可运行: brew install zstd）"
else
  echo "✓ zstd 就绪"
fi

# 2. 部署规则、脚本与技能
echo "▶ 2/5 部署规则、脚本与 Skill 到 ${DSH_DIR}"
run mkdir -p "${DSH_DIR}/persona" "${DSH_DIR}/scripts" "${DSH_DIR}/skills" "${DSH_DIR}/visualize" "${DSH_DIR}/local-plugins"

backup_if_exists "${DSH_DIR}/AGENTS.md"
backup_if_exists "${DSH_DIR}/persona/rules.md"
backup_if_exists "${DSH_DIR}/visualize/style.md"

run cp "${REPO_DIR}/rules/AGENTS.md" "${DSH_DIR}/AGENTS.md"
run cp "${REPO_DIR}/rules/persona-rules.md" "${DSH_DIR}/persona/rules.md"
run cp "${REPO_DIR}/rules/visualize-style.md" "${DSH_DIR}/visualize/style.md"

run cp "${REPO_DIR}/scripts/persona.py" "${DSH_DIR}/scripts/persona.py"
run cp "${REPO_DIR}/scripts/persona.sh" "${DSH_DIR}/scripts/persona.sh"
run cp "${REPO_DIR}/scripts/new-project.sh" "${DSH_DIR}/scripts/new-project.sh"
run cp "${REPO_DIR}/scripts/models_sync.py" "${DSH_DIR}/scripts/models_sync.py"
run chmod +x "${DSH_DIR}/scripts/persona.sh" "${DSH_DIR}/scripts/new-project.sh"

for skill in engineering-workflow web-research office-native; do
  run mkdir -p "${DSH_DIR}/skills/${skill}"
  run cp -R "${REPO_DIR}/skills/${skill}/." "${DSH_DIR}/skills/${skill}/"
done
run chmod +x "${DSH_DIR}/skills/office-native/bridge.py"
echo "✓ 规则、脚本与 3 个 Skill 已部署"

# 3. 拷贝两个本地插件到 ~/.dsh/local-plugins（与仓库目录解耦）
echo "▶ 3/5 准备自制插件（dsh-export-page / dsh-ui-uplift）"
for p in "${LOCAL_PLUGINS[@]}"; do
  run rm -rf "${DSH_DIR}/local-plugins/${p}"
  run cp -R "${REPO_DIR}/plugins/${p}" "${DSH_DIR}/local-plugins/${p}"
done
echo "✓ 自制插件已复制到 ${DSH_DIR}/local-plugins/"

# 4. 安装社区插件与本地插件
echo "▶ 4/5 安装 DSH 插件"
register_local_plugins_fallback() {
  python3 - "$DSH_DIR" "$PROFILE" "${LOCAL_PLUGINS[@]}" <<'PY'
import json, os, shutil, sys
dsh_dir, profile, *plugins = sys.argv[1:]
prof_dir = os.path.join(dsh_dir, "profiles", profile)
pkg_path = os.path.join(prof_dir, "package.json")
nm_dir = os.path.join(prof_dir, "node_modules")
os.makedirs(nm_dir, exist_ok=True)
if os.path.exists(pkg_path):
    data = json.load(open(pkg_path, encoding="utf-8"))
else:
    data = {"name": f"dsh-profile-{profile}", "private": True, "dependencies": {}, "dsh": {"profile": {"bundles": ["@deepseek-ai/dsh-base", "@deepseek-ai/dsh-web-app"]}}}
deps = data.setdefault("dependencies", {})
bundles = data.setdefault("dsh", {}).setdefault("profile", {}).setdefault("bundles", [])
for p in plugins:
    target = os.path.join(dsh_dir, "local-plugins", p)
    deps[p] = f"link:{target}"
    if p not in bundles:
        bundles.append(p)
    link_path = os.path.join(nm_dir, p)
    if os.path.islink(link_path) or os.path.isfile(link_path):
        os.unlink(link_path)
    elif os.path.isdir(link_path):
        print("  · 替换已存在的真实目录:", link_path)
        shutil.rmtree(link_path)
    os.symlink(target, link_path)
with open(pkg_path, "w", encoding="utf-8") as f:
    json.dump(data, f, indent=2, ensure_ascii=False)
    f.write("\n")
print("  ✓ 已通过 package.json + 软链接注册本地插件:", ", ".join(plugins))
PY
}

DESKTOP_PNPM="/Applications/DeepSeek Harness.app/Contents/Resources/runtime/primary-runtime/dependencies/pnpm/bin/pnpm.mjs"
PROFILE_DIR="${DSH_DIR}/profiles/${PROFILE}"

# profile=desktop 时严禁走 `dsh plugin --profile desktop add`（DSH 0.2.x 会报错拒绝），
# 改为在 profile 目录下用 DSH Desktop 内置 pnpm 安装；本地插件走软链接兜底注册。
install_pkg_desktop() {
  local pkg="$1"
  if [ "$DRY_RUN" -eq 1 ]; then
    echo "[dry-run] (cd ${PROFILE_DIR} && node ${DESKTOP_PNPM} add ${pkg})"
    return 0
  fi
  if ! command -v node >/dev/null 2>&1 || [ ! -f "$DESKTOP_PNPM" ]; then
    echo "  ⚠ 未找到 node 或 DSH Desktop 内置 pnpm：${DESKTOP_PNPM}"
    echo "    请在 DSH Desktop 的插件市场手动安装：${pkg}"
    return 1
  fi
  echo "  安装插件（DSH Desktop 内置 pnpm）: ${pkg}"
  mkdir -p "$PROFILE_DIR"
  ( cd "$PROFILE_DIR" && node "$DESKTOP_PNPM" add "$pkg" )
}

if [ "$SKIP_PLUGINS" -eq 1 ]; then
  echo "  已指定 --skip-plugins，跳过社区插件安装；仍注册 2 个内置本地插件。"
  run register_local_plugins_fallback
else
  TO_INSTALL=("${CORE_PLUGINS[@]}")
  if [ "$MODE" = "full" ]; then
    TO_INSTALL+=("${RECOMMENDED_PLUGINS[@]}")
  fi

  if [ "$PROFILE" = "desktop" ]; then
    echo "  profile=desktop：不使用 dsh plugin CLI（DSH 0.2.x 拒绝 --profile desktop）"
    for pkg in "${TO_INSTALL[@]}"; do
      install_pkg_desktop "$pkg" || echo "  ⚠ ${pkg} 未能自动安装，请在 DSH Desktop 的插件市场手动安装"
    done
    echo "  本地插件走 package.json + 软链接注册（不经 dsh plugin CLI）"
    run register_local_plugins_fallback
  else
    DSH_CMD=()
    if command -v dsh >/dev/null 2>&1; then
      DSH_CMD=(dsh)
    elif [ -x "${HOME}/.local/bin/dsh" ]; then
      DSH_CMD=("${HOME}/.local/bin/dsh")
    elif command -v npx >/dev/null 2>&1; then
      DSH_CMD=(npx --yes @deepseek-ai/dsh)
    fi

    if [ ${#DSH_CMD[@]} -eq 0 ]; then
      echo "⚠ 未检测到 dsh 或 npx 命令，跳过社区插件自动安装。请在终端手动执行："
      for pkg in "${TO_INSTALL[@]}"; do
        echo "  dsh plugin --profile ${PROFILE} add ${pkg}"
      done
      run register_local_plugins_fallback
    else
      for pkg in "${TO_INSTALL[@]}"; do
        echo "  安装社区插件: ${pkg}"
        run "${DSH_CMD[@]}" plugin --profile "${PROFILE}" add "${pkg}" || echo "  ⚠ ${pkg} 安装失败，请稍后手动重试"
      done
      LOCAL_OK=1
      for p in "${LOCAL_PLUGINS[@]}"; do
        echo "  安装本地插件: ${p}"
        if ! run "${DSH_CMD[@]}" plugin --profile "${PROFILE}" add "${DSH_DIR}/local-plugins/${p}"; then
          LOCAL_OK=0
        fi
      done
      if [ "$LOCAL_OK" -eq 0 ]; then
        echo "  使用 package.json + 软链接兜底注册本地插件..."
        run register_local_plugins_fallback
      fi
    fi
  fi
fi

# 5. 重建 Persona preset override
echo "▶ 5/5 注入 Persona 规则到 cordis.patch.yml"
PATCH_FILE="${DSH_DIR}/profiles/${PROFILE}/cordis.patch.yml"
if [ ! -f "$PATCH_FILE" ]; then
  echo "  未检测到现有 ${PATCH_FILE}，使用模板初始化..."
  run mkdir -p "$(dirname "$PATCH_FILE")"
  run cp "${REPO_DIR}/templates/cordis.patch.example.yml" "$PATCH_FILE"
fi
if [ "$DRY_RUN" -eq 1 ]; then
  echo "[dry-run] 计划执行：DSH_PROFILE_PATCH=\"${PATCH_FILE}\" ${DSH_DIR}/scripts/persona.sh build"
  echo "[dry-run] 已预览，未实际写入"
elif [ "$HAS_YAML" -eq 1 ] && [ -f "$PATCH_FILE" ]; then
  if DSH_PROFILE_PATCH="$PATCH_FILE" "${DSH_DIR}/scripts/persona.sh" build; then
    echo "✓ Persona override 构建完成"
  else
    echo "⚠ persona.sh build 未能自动完成（可能非 macOS 默认 app.asar 路径），请检查 DSH_APP_ASAR 后手动执行："
    echo "  DSH_PROFILE_PATCH=\"${PATCH_FILE}\" ~/.dsh/scripts/persona.sh build"
  fi
else
  echo "⚠ 跳过 persona.sh build（缺少 PyYAML）。请运行 pip3 install pyyaml 后再执行：~/.dsh/scripts/persona.sh build"
fi

echo ""
echo "=========================================="
echo " 安装完成！接下来："
echo " 1. 完全重启 DeepSeek Harness Desktop 使插件与规则生效"
echo " 2. （可选）按需参考 templates/cordis.patch.example.yml 调整主题与搜索回退顺序"
echo " 3. （可选）如需添加私有规则，新建 ~/.dsh/persona/rules.local.md 后重跑 ~/.dsh/scripts/persona.sh build"
echo " 4. 开启新会话后运行 ~/.dsh/scripts/persona.sh verify 确认规则已注入系统提示"
echo "=========================================="
