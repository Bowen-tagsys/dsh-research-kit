#!/usr/bin/env bash
# 开源推送前隐私与密钥自检脚本（发现任一命中即非零退出）
#
# 设计原则：仓库里只保留通用高危正则；真实个人隐私词（用户名 / 学校 / 跳板机 /
# 私有目录 / 私有模型 / 个人项目名）一律不写进仓库，改由仓外的黑名单文件提供：
#   - 默认路径：~/.dsh/privacy-denylist.txt
#   - 或环境变量 DSH_PRIVACY_DENYLIST 指定任意仓外路径（优先级高于默认路径）
#   格式：每行一个 ERE 正则，空行与以 # 开头的注释行忽略。
# 本脚本自身同样接受扫描，不做自豁免。
set -euo pipefail
cd "$(dirname "$0")/.."

# 通用高危模式：绝对用户路径（<YOUR_USER> 占位除外）、常见平台/云厂商密钥、
# 私钥头、SSH 私钥文件名
GENERIC_PATTERN='/Users/[A-Za-z0-9._-]+/|sk-[A-Za-z0-9]{16,}|sk-proj-[A-Za-z0-9_-]{16,}|AKIA[0-9A-Z]{16}|ghp_[A-Za-z0-9]{20,}|gho_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|xox[baprs]-[A-Za-z0-9-]{10,}|BEGIN [A-Z ]*PRIVATE KEY|id_(rsa|ed[0-9]{5})'

# 扫描排除项：VCS 元数据与依赖目录。
# 注意 worktree 场景下 .git 是文件而非目录，--exclude-dir 无效，故同时用 --exclude。
SCAN_EXCLUDES=(--exclude-dir=.git --exclude-dir=node_modules --exclude=.git --exclude-dir=.venv)

fail=0

# 在整仓上扫描一个 ERE，输出命中的 "文件:行号:内容" 行（无命中则输出为空）。
# <YOUR_USER> 占位先替换成哨兵再复筛，避免误报模板路径。
scan_repo() {
  local pattern="$1"
  grep -rnIE "${SCAN_EXCLUDES[@]}" -e "$pattern" . 2>/dev/null \
    | sed 's#/Users/<YOUR_USER>#@@PLACEHOLDER_USER@@#g' \
    | grep -E -e "$pattern" || true
}

echo "▶ 1) 检查是否残留备份文件或敏感文件"
BAD_FILES=$(find . -maxdepth 5 \( -name '*.bak-*' -o -name '.credentials.yaml*' -o -name '*.key' -o -name '*.db' -o -name '*.zstd' -o -name '*.local.md' \) -not -path './.git/*' -not -path './node_modules/*')
if [ -n "$BAD_FILES" ]; then
  echo "✗ 发现禁止入库的文件："
  echo "$BAD_FILES"
  fail=1
else
  echo "✓ 无禁止入库的文件"
fi

echo "▶ 2) 全仓通用隐私与密钥正则扫描"
MATCHES=$(scan_repo "$GENERIC_PATTERN")
if [ -n "$MATCHES" ]; then
  echo "✗ 发现通用隐私/密钥命中："
  echo "$MATCHES"
  fail=1
else
  echo "✓ 全仓零通用隐私/密钥命中"
fi

echo "▶ 3) 仓库外个人黑名单扫描（可选）"
DENYLIST_FILE="${DSH_PRIVACY_DENYLIST:-}"
if [ -z "$DENYLIST_FILE" ] && [ -f "${HOME}/.dsh/privacy-denylist.txt" ]; then
  DENYLIST_FILE="${HOME}/.dsh/privacy-denylist.txt"
fi
if [ -z "$DENYLIST_FILE" ]; then
  echo "✓ 未配置个人黑名单，跳过（如需：新建 ~/.dsh/privacy-denylist.txt，每行一个正则）"
elif [ ! -f "$DENYLIST_FILE" ]; then
  echo "✗ 指定的黑名单文件不存在：${DENYLIST_FILE}" >&2
  fail=1
else
  case "$DENYLIST_FILE" in
    "$(pwd)"/*)
      echo "✗ 黑名单文件位于仓库内（${DENYLIST_FILE}），会泄露个人隐私，请移到仓外" >&2
      fail=1
      ;;
  esac
  if [ -f "$DENYLIST_FILE" ]; then
    DENY_PATTERNS=()
    LINENO_IDX=0
    while IFS= read -r raw || [ -n "$raw" ]; do
      LINENO_IDX=$((LINENO_IDX + 1))
      line="${raw#"${raw%%[![:space:]]*}"}"
      line="${line%"${line##*[![:space:]]}"}"
      case "$line" in
        ''|'#'*) continue ;;
      esac
      grep_rc=0
      printf '' | grep -Eq -e "$line" >/dev/null 2>&1 || grep_rc=$?
      if [ "$grep_rc" -ge 2 ]; then
        echo "✗ 黑名单第 ${LINENO_IDX} 行不是合法 ERE：${line}" >&2
        fail=1
        continue
      fi
      DENY_PATTERNS+=("$line")
    done < "$DENYLIST_FILE"

    if [ "${#DENY_PATTERNS[@]}" -gt 0 ]; then
      DENY_PATTERN=$(printf '%s\n' "${DENY_PATTERNS[@]}" | paste -sd '|' -)
      DENY_HITS=$(scan_repo "$DENY_PATTERN")
      if [ -n "$DENY_HITS" ]; then
        echo "✗ 个人黑名单命中（来源：${DENYLIST_FILE}）："
        echo "$DENY_HITS"
        fail=1
      else
        echo "✓ 个人黑名单零命中（${#DENY_PATTERNS[@]} 条规则，来源：${DENYLIST_FILE}）"
      fi
    else
      echo "✓ 个人黑名单为空，跳过（${DENYLIST_FILE}）"
    fi
  fi
fi

if [ "$fail" -ne 0 ]; then
  echo "自检未通过，请清理后再 git commit / push"
  exit 1
fi

echo "✓ 隐私与安全自检全部通过"
