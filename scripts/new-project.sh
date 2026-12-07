#!/usr/bin/env bash
# new-project.sh — 生成工程骨架（L1 精简 / L2 完整）
# 用法：
#   new-project.sh <项目名> [--l1|--l2] [--dir <父目录>]
# 默认 L2；父目录默认当前目录。
set -euo pipefail

NAME=""
LEVEL="l2"
PARENT="$(pwd)"

while [ $# -gt 0 ]; do
  case "$1" in
    --l1) LEVEL="l1"; shift ;;
    --l2) LEVEL="l2"; shift ;;
    --dir) PARENT="$2"; shift 2 ;;
    -h|--help)
      sed -n '2,6p' "$0"; exit 0 ;;
    *) NAME="$1"; shift ;;
  esac
done

if [ -z "$NAME" ]; then
  echo "用法: new-project.sh <项目名> [--l1|--l2] [--dir <父目录>]" >&2
  exit 1
fi

ROOT="$PARENT/$NAME"
if [ -e "$ROOT" ]; then
  echo "错误: $ROOT 已存在" >&2
  exit 1
fi

mkdir -p "$ROOT"
cd "$ROOT"

mkdir -p scripts tests docs
if [ "$LEVEL" = "l2" ]; then
  mkdir -p data/raw data/fixtures data/processed
fi

cat > AGENTS.md <<EOF
# 项目约定 · $NAME

## 数据口径
- （在此写清字段定义、统计口径、去重规则）

## 命名与结构
- 原始数据只增不改，放 data/raw/
- 加工数据可重生成，放 data/processed/
- 每个脚本单一职责，入口在 scripts/

## 禁止
- 禁止跳过 scripts/verify.sh 声称完成
- 禁止把密钥、原始隐私数据写进仓库

## 验收
- 提交前必须运行：bash scripts/verify.sh
EOF

cat > README.md <<EOF
# $NAME

## 跑起来
\`\`\`bash
bash scripts/verify.sh
\`\`\`

## 复现步骤
1. （满足依赖）
2. （执行入口脚本）
3. （运行 verify）

## 数据来源与合规
- 来源：
- 授权/条款说明：
EOF

cat > docs/spec.md <<EOF
# 规格 · $NAME

## 目标

## 可量化验收标准
- [ ] 标准 1：
- [ ] 标准 2：

## 不计入范围

## 风险与合规
EOF

cat > tests/smoke.sh <<'EOF'
#!/usr/bin/env bash
# 最小冒烟测试占位：替换成真实断言
set -euo pipefail
echo "smoke: ok"
EOF
chmod +x tests/smoke.sh

cat > scripts/verify.sh <<'EOF'
#!/usr/bin/env bash
# 一键验证：所有检查都在这里，失败即非零退出
set -euo pipefail
cd "$(dirname "$0")/.."

fail=0
run() {
  echo "▶ $*"
  if ! "$@"; then
    echo "✗ 失败: $*"
    fail=1
  else
    echo "✓ 通过: $*"
  fi
}

# 1) 冒烟
run bash tests/smoke.sh

# 2) 语法检查（按需取消注释）
# run python -m pytest -q
# run npx tsc --noEmit
# run npm run lint

# 3) 数据/契约检查（按需）
# run python scripts/check_schema.py

if [ "$fail" -ne 0 ]; then
  echo "验证未通过"
  exit 1
fi
echo "全部通过"
EOF
chmod +x scripts/verify.sh

echo "已创建 $LEVEL 项目: $ROOT"
echo "下一步: cd \"$ROOT\" && bash scripts/verify.sh"
