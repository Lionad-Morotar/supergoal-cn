# CLAUDE.md

本项目为在 Claude Code 中打开此仓库时的项目级指令。请先阅读 `AGENTS.md` 获取权威项目文档；本文件在此基础上补充 Claude-Code 专属提示。

## 快速定位

本仓库是 `supergoal` skill 的唯一数据源（source of truth）—— 一个 Claude Code 插件，将模糊的构建请求转化为深度规划、自主执行的 `/goal` 运行，并附带最终审计。

完整项目文档：参见 [AGENTS.md](AGENTS.md)。

## 在 Claude Code 中工作

### 你实际编辑的文件地图

- `skills/supergoal/SKILL.md` — skill 内容。如需修改行为，在此编辑。约 565 行（随 v0.7 的 Stage 0 命名空间声明（namespace-claim）章节增长；phase-loop 章节与 `PROTOCOL.md` 重复，是精简候选）。
- `skills/supergoal/references/*.md` — 渐进式披露（progressive-disclosure）文档，智能体按需读取（`planning-depth.md`、`phase-design.md`、`goal-format.md`、`repo-state-comparison.md`）。
- `skills/supergoal/scripts/claim-run.sh` — 原子化声明（atomically claims）唯一的每次运行目录（`.supergoal/<slug>-XXXXXX` 通过 `mktemp -d`），防止同一工作树中的并发运行互相覆盖。如需修改命名空间/标识逻辑，在此编辑；由 `tests/claim-run.test.sh` 测试。
- `skills/supergoal/scripts/repo-state.sh` — 完整工作树与基线对比（complete-working-tree-vs-baseline comparison）的辅助工具。如需修改审计/清洁度检查如何检测已提交/已暂存/未暂存/已删除/未跟踪的改动，在此编辑；在 Stage 7 复制到运行的 `.supergoal/<run-id>/` 目录；由 `tests/repo-state.test.sh` 测试。
- `skills/supergoal/templates/PROTOCOL.md` — 执行循环（execution loop）+ 故障恢复（failure recovery）+ 最终审计（final audit）。如需修改每次 `/goal` 会话的协议，在此编辑。路径使用 `{{RUN_ROOT}}` 占位符，Stage 7 通过 `sed` 替换为具体运行目录。
- `skills/supergoal/templates/STATE.md` — 实时进度模板，规划器每次运行复制到 `<run-root>/STATE.md`。包含 `Run root:`（本次运行的命名空间目录）和 `Baseline ref:`（Stage 7 调度时捕获的 HEAD sha；审计 + 清洁度检查通过 `repo-state.sh` 将完整工作树与其对比）。
- `skills/supergoal/templates/ROADMAP.md` — 阶段计划（phase plan），含 `Deliverables:` 项目符号；审计的可交付物检查直接解析这些项目符号。
- `tests/claim-run.test.sh` — `claim-run.sh` 的夹具测试（fixture tests），包括并发声明竞争（concurrent-claim race）（仅限仓库内；运行方式：`bash tests/claim-run.test.sh`）。
- `tests/repo-state.test.sh` — `repo-state.sh` 的夹具测试（仅限仓库内；运行方式：`bash tests/repo-state.test.sh`）。
- `.claude-plugin/plugin.json` — 每次发布变更时提升 `version`，使市场缓存刷新。
- `CHANGELOG.md` — 每次发布在顶部添加条目。
- `README.md` — 仅面向公众。编辑文档 / Mermaid 图表调整。无需版本提升。

### 发布变更前

```bash
claude plugin validate .claude-plugin/plugin.json
claude plugin validate .claude-plugin/marketplace.json
bash skills/supergoal/scripts/validate-phase.sh skills/supergoal/templates/phase-goal.txt
bash tests/repo-state.test.sh   # 期望：47 通过，0 失败
bash tests/claim-run.test.sh    # 期望：23 通过，0 失败
```

前三个应返回 `✔ 验证通过`；两个测试运行应以 `所有夹具场景通过。` 结束。

### 本地安装测试

提交 + 推送 + 提升版本后：

```bash
claude plugin marketplace update supergoal
claude plugin update supergoal@supergoal
# 然后在 Claude Code 会话中：
/reload-plugins
/supergoal <某个测试任务>
```

如果 `claude plugin update` 报告"已是最新"，但你确定已推送变更，说明你忘了在 `plugin.json` 中提升 `version`。

### Codex 同步

Claude Code 通过市场自动更新。Codex 没有市场 —— 需要手动复制文件。每次发布变更后：

```bash
rm -rf ~/.codex/skills/supergoal
cp -R /Users/robert/Code/supergoal/skills/supergoal ~/.codex/skills/supergoal
```

## 此处重要的约定

### 提交归属

**不要在任何提交信息中添加 `Co-Authored-By` 尾注。** 所有提交仅由仓库所有者（`robzilla1738 <robertcourson1738@gmail.com>`）撰写。此规则在清理先前的共同作者归属时具有关键作用；请继续保持。

### 命名

所有内容使用小写 `supergoal`。插件名称、市场名称、skill 前置元数据 `name:`、斜杠命令（`/supergoal`）、产物目录（`.supergoal/`）和转录标记（`SUPERGOAL_*`）全部一致。如果在 CHANGELOG 之外发现 stray `superplan`，那是 bug —— CHANGELOG 保留历史名称是故意的。

### 版本提升

唯一数据源是 `.claude-plugin/plugin.json` 的 `version`。必须与 README 的"Current: v..."行、最新的 `CHANGELOG.md` 条目，以及 `AGENTS.md` 中的"Working state (as of vX.Y.Z — …)"行匹配。标签使用相同数字：`git tag -a v0.6.x -m "..." && git push origin v0.6.x`。

### 斜杠命令机制

`/goal` 在 Claude Code 和 Codex 上都是**用户发起**的命令。智能体文本中包含 `/goal "..."` **不会**触发该命令。Stage 7 的设计是诚实的单次粘贴交接 —— 规划器打印一个带 `/goal` 行的围栏代码块，指示用户粘贴它，然后停止。永远不要将其重新定义为自动调度。

`/goal` 本身在 Claude Code 上是内置的（无插件依赖），依据官方文档。

### 转录标记

**在 `/goal` 会话内**（自主运行）。智能体必须打印这些命名块；它们是主机评估器 + 用户判断进度的方式：

- `SUPERGOAL_PHASE_START` / `SUPERGOAL_PHASE_VERIFY`（v0.6 添加了 `Cleanliness:` 章节）/ `SUPERGOAL_PHASE_DONE`
- `MEMORY_SAVED`
- `AUDIT_START` / `AUDIT_VERIFY`（v0.6 添加了基于 diff 检查的 `Deliverables:` 块）/ `AUDIT_GAPS` / `AUDIT_COMPLETE`（v0.6 添加了 `Audit coverage:`）/ `AUDIT_HANDOFF`
- `SUPERGOAL_RUN_COMPLETE`（v0.6 在 trust-prior > 30% 时前置 `⚠ Audit coverage: …` 诚实横幅）
- `FAILURE_PROBE` / `FAILURE_ESCALATE` / `FAILURE_HANDOFF`

**在规划器会话内**（Supergoal 阶段，在 `/goal` 调度之前）。用户能看到这些，但 `/goal` 评估器看不到（它尚未激活）：

- `Self-critique:` — 在 Stage 6 计划审查总结内（Stage 6a — 1–3 个发现或 `clean`）
- `PREFLIGHT_GREEN` / `PREFLIGHT_RED` — Stage 6.5 在运行去重后的强制命令一次后的输出

这些是 `/goal` 评估器判断运行是否完成的依据。不要在没有考虑协议 + 结束状态条件字符串的情况下重命名 `/goal` 会话标记。

`/goal` 结束状态要求 `SUPERGOAL_RUN_COMPLETE` 前面有 `AUDIT_COMPLETE` 和每个阶段的 `SUPERGOAL_PHASE_DONE`，且没有 `FAILURE_HANDOFF` 或 `AUDIT_HANDOFF`。

## 常见陷阱（经实战检验）

- **内容变更后忘记提升 `version`** → 市场缓存保持陈旧。症状：`claude plugin update` 显示"已是最新"。修复：提升并重新推送。
- **批量查找/替换遗漏 `.gitignore`** → 它没有扩展名，所以大多数查找过滤器会跳过它。全局重命名后务必单独检查它。
- **历史重写后 GitHub Contributors 侧边栏显示陈旧数据** → 这是统计端点缓存延迟，会自行清除（几分钟到几小时）。实际的 `/contributors` API 才是可信的。
- **`/plugin marketplace add owner/repo` 简写默认使用 SSH** → 对于没有 GitHub SSH 密钥的用户会失败。README 因此优先使用 HTTPS URL 形式。
- **Codex 安装是单向复制** → 用户更新时需要重新克隆。在任何破坏性变更的 CHANGELOG 中提及。
- **skill 描述是触发器** → 谨慎调整。以 `/supergoal` 和用户实际输入的自然语言短语开头。保持主动推进的语气。
- **更新 SKILL.md/PROTOCOL.md？Codex 仅通过手动 `rm -rf … && cp -R …` 保持同步。** 每次发布变更后，重新运行复制并用 `diff -r skills/supergoal ~/.codex/skills/supergoal` 验证 → 期望 `(no output)`。AGENTS.md 的"Working state"章节记录最新验证的同步状态。
- **v0.6.1 清洁度 + 可交付物检查通过 `repo-state.sh` 比较完整工作树与 `Baseline ref`** —— 不是 `<Baseline ref>..HEAD` 提交范围（那会遗漏每个未提交的变更，是 v0.6.1 修复的 bug）。跟踪的变更来自单修订版 `git diff <Baseline ref>`（已提交 + 已暂存 + 未暂存 + 已删除）；未跟踪文件单独检测。`Baseline ref:` 仍在 Stage 7 从 `git rev-parse HEAD 2>/dev/null || echo "no-git"` 捕获。如果用户在没有 git 历史（或任何无效/不可解析的基线）的目录中运行 `/supergoal`，`repo-state.sh` 降级为文件系统存在检查，`added-lines` 不产生任何内容 —— 清洁度计数变为 0，因此该模式下的阶段应将清洁度视为 `trust-prior-verify` 形状。唯一记录的策略在 `references/repo-state-comparison.md` 中；逻辑在 `repo-state.sh` 中实现一次，并由 `tests/repo-state.test.sh` 测试。
- **Honesty test for v0.6 Stage 6a self-critique**：如果它在几乎每个真实计划上都产生 `clean`，那就是作秀，会被丢弃。AGENTS.md 的"Open work"跟踪该启发式 —— 不要为该功能本身辩护。
- **v0.7 将每次运行命名空间化在 `.supergoal/<run-id>/` 下**（由 `scripts/claim-run.sh` 通过 `mktemp -d` 原子化声明）。这阻止了同一工作树中的两个并发 `/supergoal` 运行互相覆盖对方的 `STATE.md`/`ROADMAP.md`/`phases/`。两个后果：(a) `PROTOCOL.md` + `phase-goal.txt` 使用 `{{RUN_ROOT}}` 占位符 —— Stage 7 的 `sed` 将具体目录替换到复制的 `PROTOCOL.md` 中，规划器将其填入每个阶段规范；如果你向模板添加新的 `.supergoal/` 相对路径，使用 `{{RUN_ROOT}}/…`，而非 `.supergoal/…`。(b) 命名空间仅保护**规划**产物 —— 同一树中的两个 `/goal` **执行**仍编辑相同的源文件，因此 Stage 0 的共存警告将并行执行引导到单独的 `git worktree`。不要将该警告软化成"并行运行是安全的"。

## 有疑问时

阅读 `AGENTS.md`。它是权威的项目文档。本文件是在其之上的 Claude-Code 风格速览。
