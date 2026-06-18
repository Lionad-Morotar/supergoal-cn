#!/usr/bin/env bash
# validate-phase.sh —— 验证阶段规范具有所需的结构
#
# 用法：validate-phase.sh <path-to-phase-spec.md>
#
# 如果文件具有必需的标记和章节，则退出 0。
# 否则退出 1 并输出具体错误。

set -uo pipefail

if [[ $# -lt 1 ]]; then
  echo "usage: validate-phase.sh <path-to-phase-spec.md>" >&2
  exit 2
fi

f="$1"
if [[ ! -f "$f" ]]; then
  echo "validate-phase.sh: file not found: $f" >&2
  exit 2
fi

errors=0

check_marker() {
  local marker="$1"
  local label="$2"
  if ! grep -q "$marker" "$f"; then
    echo "❌ $f: missing $label ($marker)" >&2
    errors=$((errors + 1))
  fi
}

check_section() {
  local heading="$1"
  if ! grep -qi "^## $heading\|^\*\*$heading" "$f"; then
    echo "❌ $f: missing section: $heading" >&2
    errors=$((errors + 1))
  fi
}

# 必需标记
check_marker "SUPERGOAL_PHASE_START" "phase-start marker"

# 必需章节
check_section "Work"
check_section "Acceptance criteria"
check_section "Mandatory commands"
check_section "Evidence required"

# 合理性检查：至少有一条标准行
crits=$(grep -cE '^[[:space:]]*-' "$f" || true)
if [[ "$crits" -lt 3 ]]; then
  echo "⚠️  $f: only $crits bullet lines — acceptance criteria look thin" >&2
fi

if (( errors > 0 )); then
  echo "✗ $f: $errors structural error(s)" >&2
  exit 1
fi

lines=$(wc -l < "$f" | tr -d ' ')
echo "✓ $f: structure ok ($lines lines, $crits bullets)"
exit 0
