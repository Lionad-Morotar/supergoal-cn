#!/usr/bin/env bash
# repo-state.sh —— 评估完整工作树相对于基线提交的状态。
#
# 为什么存在这个脚本
# ---------------
# Supergoal 的最终审计和每阶段整洁度检查必须看到自主运行产生的
# 每一个变化——无论它已提交还是仍留在工作树中。普通的 `git diff <baseline>..HEAD`
# 只比较两个提交，因此从未提交的运行看起来完全是空的：可交付物显示为
# "missing"，整洁度 grep 显示 "0 个调试打印"，无论实际写了什么。本辅助脚本是
# 修正后比较的唯一数据源（参见 references/repo-state-comparison.md）。
#
# 策略（完整状态 vs 基线）
# -------------------------
#   跟踪的更改（已提交 + 已暂存 + 未暂存 + 已删除）
#       = git diff <baseline>            # 单个修订版，不是 <baseline>..HEAD
#         -> 将工作树与基线提交对比，因此已包含暂存、未暂存
#            以及基线之后的任何提交。
#   未跟踪的可交付物（从未 `git add` 过的新文件）
#       = git ls-files --others --exclude-standard
#         -> 未跟踪文件在 diff 中不可见，因此单独检测。
#   无效 / 不可用的基线（"no-git" 哨兵、错误的 sha 或非仓库）
#       -> 优雅降级为文件系统存在性测试。
#
# 本脚本从不修改仓库或索引。所有输出均用于审计对话记录。
# 路径中包含空格的情况已被处理（调用者必须引用 path 参数）。
#
# 用法：
#   repo-state.sh deliverable   <baseline> <path>
#       -> "present — <evidence>"（退出 0）| "missing"（退出 1）
#   repo-state.sh changed-files <baseline>
#       -> 自基线以来变更的路径（换行分隔，包括跟踪 + 未跟踪 + 删除）
#   repo-state.sh added-lines   <baseline>
#       -> 自基线以来每条新增/新行：跟踪 diff 的 '+' 行加上每个
#          未跟踪文件的完整内容（每行都是“新增”）。用于 grep 统计整洁度。

set -uo pipefail

in_git_repo() { git rev-parse --is-inside-work-tree >/dev/null 2>&1; }

# baseline_ok <ref> —— 仅当 <ref> 解析为当前仓库的真实提交时返回真。
baseline_ok() {
  local b="${1:-}"
  [ -n "$b" ] || return 1
  [ "$b" = "no-git" ] && return 1
  git rev-parse --verify --quiet "${b}^{commit}" >/dev/null 2>&1
}

cmd_deliverable() {
  local baseline="$1" path="$2"

  if in_git_repo && baseline_ok "$baseline"; then
    # 1) 相对于基线的跟踪更改：已提交、已暂存、未暂存或已删除。
    local stat
    stat="$(git diff --stat "$baseline" -- "$path" 2>/dev/null || true)"
    if [ -n "$stat" ]; then
      printf 'present — changed vs baseline (%s)\n' \
        "$(printf '%s' "$stat" | tail -1 | sed 's/^[[:space:]]*//')"
      return 0
    fi
    # 2) 全新的未跟踪可交付物（diff 不可见）。
    local untracked
    untracked="$(git ls-files --others --exclude-standard -- "$path" 2>/dev/null | head -1 || true)"
    if [ -n "$untracked" ]; then
      printf 'present — untracked new file (%s)\n' "$untracked"
      return 0
    fi
    # 3) 向后兼容的安全网：路径存在 / 已被跟踪，但本次运行未更改。
    if [ -e "$path" ] || [ -n "$(git ls-files -- "$path" 2>/dev/null | head -1 || true)" ]; then
      printf 'present — exists, unchanged since baseline\n'
      return 0
    fi
    printf 'missing\n'
    return 1
  fi

  # 回退：基线缺失/无效或不是 git 仓库 —— 仅检查存在性。
  if [ -e "$path" ]; then
    printf 'present — exists on disk (baseline unavailable)\n'
    return 0
  fi
  if in_git_repo && [ -n "$(git ls-files -- "$path" 2>/dev/null | head -1 || true)" ]; then
    printf 'present — tracked (baseline unavailable)\n'
    return 0
  fi
  printf 'missing\n'
  return 1
}

cmd_changed_files() {
  local baseline="$1"
  if in_git_repo && baseline_ok "$baseline"; then
    {
      git diff --name-only "$baseline" 2>/dev/null || true   # 已修改/已暂存/已删除
      git ls-files --others --exclude-standard 2>/dev/null || true   # 未跟踪
    } | LC_ALL=C sort -u | sed '/^$/d'
  fi
  return 0
}

cmd_added_lines() {
  local baseline="$1"
  if in_git_repo && baseline_ok "$baseline"; then
    # 来自跟踪更改的新增行（去掉前导 '+'，跳过 '+++' 文件头）。
    git diff "$baseline" 2>/dev/null | grep '^+' | grep -v '^+++' | sed 's/^+//' || true
    # 每个未跟踪文件的完整内容 —— 每行都计为新增。
    # 跳过二进制文件：added-lines 供文本 grep 使用，二进制内容只会产生噪音。
    git ls-files --others --exclude-standard -z 2>/dev/null | while IFS= read -r -d '' f; do
      [ -f "$f" ] && LC_ALL=C grep -Iq . "$f" 2>/dev/null && cat -- "$f"
    done
  fi
  return 0
}

sub="${1:-}"
shift 2>/dev/null || true
case "$sub" in
  deliverable)
    [ "$#" -ge 2 ] || { echo "usage: repo-state.sh deliverable <baseline> <path>" >&2; exit 2; }
    cmd_deliverable "$1" "$2"
    ;;
  changed-files)
    [ "$#" -ge 1 ] || { echo "usage: repo-state.sh changed-files <baseline>" >&2; exit 2; }
    cmd_changed_files "$1"
    ;;
  added-lines)
    [ "$#" -ge 1 ] || { echo "usage: repo-state.sh added-lines <baseline>" >&2; exit 2; }
    cmd_added_lines "$1"
    ;;
  ""|-h|--help|help)
    cat >&2 <<'EOF'
repo-state.sh — evaluate the complete working-tree state vs a baseline commit.

  repo-state.sh deliverable   <baseline> <path>   present|missing (+ evidence), exit 0|1
  repo-state.sh changed-files <baseline>          paths changed since baseline
  repo-state.sh added-lines   <baseline>          added/new lines since baseline

<baseline> is a commit sha (or "no-git" / any invalid ref to force the filesystem
fallback). Compares the working tree — not just HEAD — so uncommitted, staged, and
untracked work is included. See references/repo-state-comparison.md.
EOF
    exit 2
    ;;
  *)
    echo "repo-state.sh: unknown subcommand '$sub' (try deliverable|changed-files|added-lines)" >&2
    exit 2
    ;;
esac
