#!/usr/bin/env bash
# summarize-repo.sh —— 用于规划上下文的压缩仓库地图
# 向 stdout 写入 markdown。

set -uo pipefail

echo "# Repo map"
echo
echo "_Generated $(date '+%Y-%m-%d %H:%M:%S')_"
echo

# --- 顶层结构 ---
echo "## Top-level layout"
ls -A1 2>/dev/null | grep -v "^\." | head -40 | sed 's/^/- /'
echo

# --- 源码目录 ---
echo "## Source directories (depth 2)"
# 显示常见源码根下的目录
for root in src app lib pages components server api packages apps; do
  if [[ -d "$root" ]]; then
    echo "### \`$root/\`"
    find "$root" -maxdepth 2 -mindepth 1 -type d 2>/dev/null | head -30 | sed 's/^/- /'
    echo
  fi
done

# --- 按扩展名统计文件数（仅前若干） ---
echo "## File counts (top extensions)"
if [[ -d .git ]]; then
  git ls-files 2>/dev/null | awk -F. 'NF>1 {ext=$NF; if(length(ext)<=6) c[ext]++} END {for(e in c) print c[e], e}' | sort -rn | head -10 | awk '{print "- `."$2"`: "$1" files"}'
else
  find . -type f \( -not -path './node_modules/*' -not -path './.git/*' -not -path './dist/*' -not -path './build/*' \) 2>/dev/null | awk -F. 'NF>1 {ext=$NF; if(length(ext)<=6) c[ext]++} END {for(e in c) print c[e], e}' | sort -rn | head -10 | awk '{print "- `."$2"`: "$1" files"}'
fi
echo

# --- 最大的源文件（复杂度热点信号） ---
echo "## Largest source files (top 15 by line count)"
if [[ -d .git ]]; then
  git ls-files 2>/dev/null | grep -Ev '\.(json|lock|yaml|yml|md|svg|png|jpg|jpeg|gif|webp|woff2?|ttf|otf|map|min\.js|min\.css)$' | while read -r f; do
    [[ -f "$f" ]] && wc -l "$f" 2>/dev/null
  done | sort -rn | head -15 | awk '{print "- `"$2"` ("$1" lines)"}'
fi
echo

# --- 测试存在性 ---
echo "## Test surface"
test_count=0
for pat in 'test' 'tests' '__tests__' 'spec' 'specs'; do
  count=$(find . -type d -name "$pat" -not -path './node_modules/*' -not -path './.git/*' 2>/dev/null | wc -l | tr -d ' ')
  if [[ "$count" -gt 0 ]]; then
    echo "- Directories named \`$pat\`: $count"
    test_count=$((test_count + count))
  fi
done
test_files=$(find . -type f \( -name '*.test.*' -o -name '*.spec.*' -o -name 'test_*.py' -o -name '*_test.go' \) -not -path './node_modules/*' -not -path './.git/*' 2>/dev/null | wc -l | tr -d ' ')
echo "- Test files (by name pattern): $test_files"
echo

# --- 配置与基础设施文件 ---
echo "## Notable config / infra"
for f in tsconfig.json next.config.* vite.config.* webpack.config.* tailwind.config.* postcss.config.* eslint.config.* .eslintrc.* prettier.config.* .prettierrc* jest.config.* vitest.config.* playwright.config.* cypress.config.* drizzle.config.* prisma/schema.prisma schema.prisma turbo.json nx.json lerna.json pnpm-workspace.yaml docker-compose.* Dockerfile* .github/workflows .gitlab-ci.yml fly.toml vercel.json netlify.toml wrangler.toml; do
  for match in $f; do
    [[ -e "$match" ]] && echo "- \`$match\`"
  done
done | sort -u
echo

# --- 近期活动（变化热点的信号） ---
echo "## Recent activity (last 10 commits)"
if [[ -d .git ]]; then
  git log --no-merges --pretty=format:"- \`%h\` %ad %s" --date=short -10 2>/dev/null
  echo
  echo
  echo "## Files churned in last 20 commits (top 10)"
  git log --no-merges --name-only --pretty=format: -20 2>/dev/null | grep -v '^$' | sort | uniq -c | sort -rn | head -10 | awk '{print "- `"$2"` ("$1"×)"}'
fi
echo

echo "_End repo map._"
