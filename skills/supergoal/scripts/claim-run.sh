#!/usr/bin/env bash
# claim-run.sh —— 在 .supergoal/ 下原子化声明唯一的每次运行产物目录。
#
# 为什么存在这个脚本
# ---------------
# 同一工作树中启动的两个 `/supergoal` 运行都默认使用扁平的
# `.supergoal/` 目录，并互相覆盖对方的 STATE.md / ROADMAP.md / phases/。
# 修复方案：每次运行都声明自己的命名空间子目录。`mktemp -d` 以单个原子步骤
# 创建目录并声明名称，如果目录已存在则失败，因此两个同时调用者永远不会
# 收到相同路径。这消除了导致覆盖的“先检查后写入”竞争——即使两次运行
# 的标识化前缀相同，随机后缀也能保持它们不同。
#
# 这种命名空间保护的是**规划**产物。它并不能让同一工作树中的两个 `/goal`
# 执行变得安全——它们仍然编辑相同的源文件。要实现真正的并行执行，
# 请为每个任务使用单独的 `git worktree`。
#
# 用法：
#   claim-run.sh "<任务描述>"   -> 在 stdout 上打印声明的运行根路径，
#                                  例如  .supergoal/add-dark-mode-Ab3Kx9
#
# 除了路径外不会打印任何内容，因此调用者可以直接捕获：
#   SUPERGOAL_ROOT="$(bash claim-run.sh "$ARGUMENTS")"
#
# 遵循 $SUPERGOAL_BASE（默认为 ".supergoal"）作为父目录。

set -u

base="${SUPERGOAL_BASE:-.supergoal}"

# 将任务标识化为人类可读前缀：小写，每个非 [a-z0-9] 的连续字符变为单个 '-'，
# 去掉首尾 '-'，限制在 40 个字符内（然后再次去掉末尾可能残留的 '-'）。
#  purely cosmetic —— 唯一性来自 mktemp 的后缀，而不是标识。
slug="$(printf '%s' "${1:-}" \
  | tr '[:upper:]' '[:lower:]' \
  | tr -c 'a-z0-9' '-' \
  | sed -E 's/-+/-/g; s/^-//; s/-$//' \
  | cut -c1-40 \
  | sed -E 's/-$//')"
[ -n "$slug" ] || slug="run"

mkdir -p "$base" || { echo "claim-run.sh: cannot create base dir '$base'" >&2; exit 1; }

# mktemp -d 是承重原语：在 $base 下执行原子化的“创建或失败”。
runroot="$(mktemp -d "$base/${slug}-XXXXXX" 2>/dev/null)" || {
  echo "claim-run.sh: mktemp failed to claim a run dir under '$base'" >&2; exit 1; }

printf '%s\n' "$runroot"
