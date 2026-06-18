#!/usr/bin/env bash
# claim-run.test.sh —— scripts/claim-run.sh 的夹具测试
#
# 验证修复并发覆盖 bug 的每次运行命名空间原语：
# 同一工作树中的两个 `/supergoal` 运行绝不能收到相同的产物目录。
#  headline assertion 是 RACE 测试 —— N 个具有相同标识的并发声明必须产生 N 个不同目录。
#
# 仅限仓库内使用（不包含在插件载荷中）。可在任意位置运行：
#   bash tests/claim-run.test.sh
# 如果每个断言都通过则退出 0，否则退出 1。

set -u

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CR="$REPO_ROOT/skills/supergoal/scripts/claim-run.sh"

if [ ! -f "$CR" ]; then
  echo "FATAL: claim-run.sh not found at $CR" >&2
  exit 1
fi

pass=0
fail=0
ok() { pass=$((pass + 1)); printf '  \033[32m✓\033[0m %s\n' "$1"; }
no() { fail=$((fail + 1)); printf '  \033[31m✗\033[0m %s\n      %s\n' "$1" "$2"; }

# run <cmd...> -> 设置 OUT（仅 stdout）和 RC（退出码）
run() { OUT="$("$@" 2>/dev/null)"; RC=$?; }

assert_rc()       { if [ "$2" = "$RC" ]; then ok "$1"; else no "$1" "expected exit $2 got $RC (out: $OUT)"; fi; }
assert_contains() { case "$3" in *"$2"*) ok "$1";; *) no "$1" "[$3] missing substring [$2]";; esac; }
assert_missing()  { case "$3" in *"$2"*) no "$1" "[$3] unexpectedly contains [$2]";; *) ok "$1";; esac; }
assert_true()     { if [ "$2" -eq 1 ] 2>/dev/null || [ "$2" = "true" ]; then ok "$1"; else no "$1" "$3"; fi; }

# 每个测试在自己的一次性工作目录中运行，因此不会触碰本仓库。
new_workdir() { mktemp -d; }

echo "claim-run.test.sh — fixtures for $CR"
echo

# ---------------------------------------------------------------------------
echo "[1] Basic claim — creates a dir under .supergoal/ and prints exactly its path"
w="$(new_workdir)"; cd "$w" || exit 1
run bash "$CR" "Add dark mode toggle"
assert_rc "claim succeeds (exit 0)" 0
assert_contains "path is under .supergoal/" ".supergoal/" "$OUT"
assert_contains "slug derived from task" "add-dark-mode-toggle" "$OUT"
[ -d "$OUT" ] && ok "claimed path is a real directory" || no "claimed path is a real directory" "[$OUT] is not a dir"
lines="$(printf '%s\n' "$OUT" | grep -c .)"
assert_contains "prints a single line (no stray output)" "1" "$lines"
cd "$REPO_ROOT"; rm -rf "$w"

# ---------------------------------------------------------------------------
echo "[2] Two sequential claims of the SAME task -> two distinct dirs"
w="$(new_workdir)"; cd "$w" || exit 1
a="$(bash "$CR" "same task" 2>/dev/null)"
b="$(bash "$CR" "same task" 2>/dev/null)"
if [ -n "$a" ] && [ -n "$b" ] && [ "$a" != "$b" ]; then
  ok "identical-slug claims produce different dirs ($a != $b)"
else
  no "identical-slug claims produce different dirs" "a=[$a] b=[$b]"
fi
[ -d "$a" ] && [ -d "$b" ] && ok "both dirs exist" || no "both dirs exist" "a=[$a] b=[$b]"
cd "$REPO_ROOT"; rm -rf "$w"

# ---------------------------------------------------------------------------
echo "[3] RACE — N parallel claims of the SAME slug -> N distinct dirs (the bug)"
w="$(new_workdir)"; cd "$w" || exit 1
N=24
outdir="$(mktemp -d)"
i=1
while [ "$i" -le "$N" ]; do
  ( bash "$CR" "concurrent build" > "$outdir/$i" 2>/dev/null ) &
  i=$((i + 1))
done
wait
# 收集每个声明的路径；统计不同的非空路径数。
distinct="$(cat "$outdir"/* 2>/dev/null | grep -c . )"   # 发出的总行数
unique="$(cat "$outdir"/* 2>/dev/null | sort -u | grep -c . )"
if [ "$distinct" = "$N" ] && [ "$unique" = "$N" ]; then
  ok "$N concurrent claims produced $N unique dirs (no collision)"
else
  no "$N concurrent claims produced $N unique dirs" "emitted=$distinct unique=$unique (want $N/$N)"
fi
# 每个声明的路径必须是真实目录。
missing=0
while IFS= read -r p; do
  [ -n "$p" ] || continue
  [ -d "$p" ] || missing=$((missing + 1))
done < <(cat "$outdir"/* 2>/dev/null | sort -u)
if [ "$missing" -eq 0 ]; then ok "all claimed paths are real directories"; else no "all claimed paths are real directories" "$missing missing"; fi
rm -rf "$outdir"
cd "$REPO_ROOT"; rm -rf "$w"

# ---------------------------------------------------------------------------
echo "[4] Empty / whitespace task -> safe fallback slug, still unique"
w="$(new_workdir)"; cd "$w" || exit 1
run bash "$CR" ""
assert_rc "empty task still claims a dir" 0
assert_contains "empty task falls back to 'run-' prefix" ".supergoal/run-" "$OUT"
[ -d "$OUT" ] && ok "fallback dir exists" || no "fallback dir exists" "[$OUT]"
cd "$REPO_ROOT"; rm -rf "$w"

# ---------------------------------------------------------------------------
echo "[5] Garbage / symbol-only task -> sanitized, no path separators leak in"
w="$(new_workdir)"; cd "$w" || exit 1
run bash "$CR" '../../etc/passwd && rm -rf /  !!!'
assert_rc "garbage task still claims a dir" 0
assert_contains "result stays under .supergoal/" ".supergoal/" "$OUT"
# 标识部分（basename）不能包含路径分隔符或空格。
b="$(basename "$OUT")"
assert_missing "no slash escapes into the dir name" "/" "$b"
case "$b" in *" "*) no "no space in dir name" "[$b]";; *) ok "no space in dir name";; esac
[ -d "$OUT" ] && ok "garbage task dir exists exactly where claimed" || no "garbage task dir exists" "[$OUT]"
cd "$REPO_ROOT"; rm -rf "$w"

# ---------------------------------------------------------------------------
echo "[6] Creates .supergoal/ when it does not exist yet"
w="$(new_workdir)"; cd "$w" || exit 1
[ -e .supergoal ] && no "base absent at start" "found .supergoal already" || ok "base absent at start"
run bash "$CR" "first run"
assert_rc "claim succeeds with no pre-existing base" 0
[ -d .supergoal ] && ok ".supergoal/ created on demand" || no ".supergoal/ created on demand" "still absent"
cd "$REPO_ROOT"; rm -rf "$w"

# ---------------------------------------------------------------------------
echo "[7] Honours \$SUPERGOAL_BASE override"
w="$(new_workdir)"; cd "$w" || exit 1
OUT="$(SUPERGOAL_BASE="custom-runs" bash "$CR" "task" 2>/dev/null)"; RC=$?
assert_rc "override claim succeeds" 0
assert_contains "claims under the overridden base" "custom-runs/" "$OUT"
[ -d "$OUT" ] && ok "overridden base dir exists" || no "overridden base dir exists" "[$OUT]"
cd "$REPO_ROOT"; rm -rf "$w"

# ---------------------------------------------------------------------------
echo
echo "----------------------------------------"
printf 'Results: %d passed, %d failed\n' "$pass" "$fail"
if [ "$fail" -gt 0 ]; then
  exit 1
fi
echo "All fixture scenarios passed."
exit 0
