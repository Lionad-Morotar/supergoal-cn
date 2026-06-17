# AGENTS.md

权威项目文档。任何打开此仓库的智能体（Claude、Codex 或其他）都应能通过阅读此文件单独理解项目、在何处进行更改以及遵循哪些约定。

## 此仓库是什么

**Supergoal** 是一个 Claude Code / Codex 的 skill，它将模糊的构建请求转化为深度规划的、自主执行的 `/goal` 运行，内置重试、修复规范恢复、每阶段记忆回写，以及最终审计环节，对照原始计划重新验证工作成果。

- 斜杠命令（Slash command）：`/supergoal <task>`
- 核心机制：生成一个可立即粘贴的 `/goal` 命令。用户粘贴一次；其余部分自主执行。
- 适用平台：Claude Code（通过插件市场）和 Codex CLI（通过手动复制 skill）。
- 公开安装：见 `README.md`。

## 仓库布局

```
supergoal/
├── .claude-plugin/
│   ├── marketplace.json        添加为市场时 Claude Code 读取的目录
│   └── plugin.json             插件清单（名称、版本、描述、skill 路径）
├── .gitattributes              强制 `*.sh` 使用 LF（CRLF shebang 在全新 Windows 检出时会失败）。
├── .gitignore                  编辑器/系统垃圾 + .supergoal/ 产物目录
├── AGENTS.md                   本文件。权威项目文档。
├── CLAUDE.md                   Claude Code 专用提示。指向本文件。
├── CHANGELOG.md                按版本发布的说明。Keep-a-Changelog 格式，SemVer。
├── LICENSE                     MIT。
├── README.md                   公开面向：它是什么、安装、使用、Mermaid 流程图。
├── skills/supergoal/
│   ├── SKILL.md                skill 本身。约 565 行（随 v0.7 的 Stage 0 命名空间声明部分增长；阶段循环部分重复了 PROTOCOL.md，是下一个版本中精简的候选）。
│   ├── references/             智能体按需阅读的渐进式披露文档。
│   │   ├── planning-depth.md          什么使计划配得上“超级”。
│   │   ├── phase-design.md            如何切分阶段（自适应数量，无上限）。
│   │   ├── goal-format.md             两个主机上的 `/goal` 机制；必需的转录标记块。
│   │   └── repo-state-comparison.md   单一比较策略（完整工作树 vs 基线）。
│   ├── scripts/                规划器/执行器在各阶段运行的 Bash 脚本。
│   │   ├── detect-env.sh       绿地环境侦察。
│   │   ├── detect-stack.sh     棕地栈/框架检测。
│   │   ├── summarize-repo.sh   压缩仓库地图。
│   │   ├── claim-run.sh        原子性地声明 `.supergoal/` 下唯一的每次运行目录（并发运行隔离）。由 tests/claim-run.test.sh 测试。
│   │   ├── repo-state.sh       完整工作树与基线比较（审计 + 清洁度）。在 Stage 7 复制到运行的 `.supergoal/<run-id>/` 目录。
│   │   └── validate-phase.sh   健全性检查阶段规范是否具有必需的标记。
│   └── templates/              规划器复制到运行的 `.supergoal/<run-id>/` 目录的文件。
│       ├── ROADMAP.md          带依赖的阶段计划。
│       ├── STATE.md            实时进度文件。
│       ├── phase-goal.txt      阶段规范骨架（工作、标准、证据、命令）。
│       └── PROTOCOL.md         执行循环 + 故障恢复 + 最终审计协议。
└── tests/                      仅仓库（不作为插件负载的一部分发布）。
    ├── claim-run.test.sh       claim-run.sh 的夹具测试（包括并发声明竞争）。
    └── repo-state.test.sh      在临时 git 仓库上测试 repo-state.sh 的夹具测试。
```

## 什么会发布 vs 什么不会

- **发布给消费者**（通过市场安装或手动克隆）：`skills/supergoal/` 下的所有内容 — 包括 `scripts/repo-state.sh` 和 `scripts/claim-run.sh`（每次运行命名空间声明器）— `/goal` 会话在审计时需要 `repo-state.sh`（在 Stage 7 复制到运行的 `.supergoal/<run-id>/` 目录）。`.claude-plugin/plugin.json` 中的插件清单声明 `skills: "./skills/"`。
- **仅仓库**（不作为插件负载的一部分）：`README.md`、`CHANGELOG.md`、`LICENSE`、`AGENTS.md`、`CLAUDE.md`、`.gitignore`、`.gitattributes`、`tests/`。文档 / 卫生 / 夹具。
- **市场入口** 在 `.claude-plugin/marketplace.json`，当用户对此仓库运行 `/plugin marketplace add ...` 时由 Claude Code 读取。指向 `./` 的插件。

## skill 如何工作（一段话）

调用时，skill 运行 Stages 0–6.5（预加载记忆、检测工具、摄入澄清问题、侦察、深度思考、分解为 N 个阶段、将每阶段规范写入运行的命名空间 `.supergoal/<run-id>/` 目录，**自我批评 + 计划审查与修订菜单**，**针对去重后的强制命令进行飞行前烟雾检查**）。在 Stage 7 捕获 `Baseline ref:` 到 `STATE.md` 并打印一个可立即粘贴的 `/goal` 命令。用户粘贴它。在 `/goal` 会话内部，智能体循环遍历每个阶段（读取规范 → 执行工作 → SUPERGOAL_PHASE_VERIFY 包括清洁度计数 → 记忆回写 → SUPERGOAL_PHASE_DONE），通过 3 次重试/修复规范/移交协议自愈故障。最后一个阶段后，**最终审计**重新读取原始 `ROADMAP.md`，重新运行去重后的强制命令，抽查每个验收标准，**对照 `Baseline ref` 差异检查每个声明的可交付成果**，并为任何差距写入 `audit-fix-<round>.md`（最多 3 轮审计）。只有在 `AUDIT_COMPLETE` 之后，它才会打印 `SUPERGOAL_RUN_COMPLETE` — 当信任优先验证超过总检查的 30% 时，前面会加上审计覆盖率警告横幅。

## 进行更改

### 编辑 skill 内容

编辑 `skills/supergoal/SKILL.md` 或 `references/`、`scripts/`、`templates/` 下的文件。用户可见的行为由 `SKILL.md` 中的内容以及规划器从 `references/` 读取和从 `templates/` 写入的内容驱动。

编辑后：

1. **验证你触摸的任何清单** — `claude plugin validate .claude-plugin/plugin.json` 和 `claude plugin validate .claude-plugin/marketplace.json`。
2. **验证任何阶段规范模板** — `bash skills/supergoal/scripts/validate-phase.sh skills/supergoal/templates/phase-goal.txt`。**如果你触摸了 `repo-state.sh` 或比较逻辑，运行** `bash tests/repo-state.test.sh`（预期 `47 passed, 0 failed`）；**如果你触摸了 `claim-run.sh` 或命名空间逻辑，运行** `bash tests/claim-run.test.sh`（预期 `23 passed, 0 failed`）。
3. **提升版本** 在 `.claude-plugin/plugin.json` 中（`0.6.x → 0.6.x+1` 用于向后兼容的补丁，`0.x → 0.x+1` 用于新功能，`x.0` 用于破坏性更改）。市场缓存仅在此字段更改时刷新。
4. **添加 CHANGELOG 条目** 在 `CHANGELOG.md` 顶部，Keep-a-Changelog 格式。
5. **提交、推送、打标签** 使用新版本：`git tag -a v0.7.x -m "..."`，`git push origin v0.7.x`。
6. **重新同步到 Codex**：`rm -rf ~/.codex/skills/supergoal && cp -R skills/supergoal ~/.codex/skills/supergoal`，然后用 `diff -r skills/supergoal ~/.codex/skills/supergoal` 验证字节相同。
7. **更新本文件的“工作状态”行** 到新版本 + 关于发布了什么的简要说明。

### 仅编辑 README / 文档

无需版本提升。只需提交 + 推送。文档不影响安装消费者获得的内容。

### 约定

- **斜杠命令和 skill 名称**：始终为 `supergoal`（小写）。插件名称、市场名称、skill 前置元数据 `name:`、斜杠命令、产物目录（`.supergoal/`）和转录标记（`SUPERGOAL_*`）全部匹配。
- **版本控制**：SemVer。插件清单 `version` 字段是权威来源。README 和 CHANGELOG 必须匹配。
- **CHANGELOG**：每个版本都有一个条目。提及更改了什么、新增了什么、移除了什么。如果破坏性更改，提供迁移步骤。
- **Co-Authored-By 尾注**：不要在提交消息中添加 Claude 或任何 AI 署名。所有提交仅由仓库所有者撰写。
- **No `.DS_Store`**：已加入 gitignore。如果意外进入，请移除。

## 安装流程（已验证可用）

### 对于新用户（Claude Code）

```text
/plugin marketplace add https://github.com/robzilla1738/supergoal.git
/plugin install supergoal@supergoal
/reload-plugins
```

`owner/repo` 简写（`/plugin marketplace add robzilla1738/supergoal`）也有效，但仅当用户配置了 GitHub SSH 密钥时 — CLI 对该简写默认使用 SSH 克隆。

### 对于新用户（Codex CLI）

```bash
mkdir -p ~/.codex/skills
git clone https://github.com/robzilla1738/supergoal /tmp/supergoal-clone
cp -R /tmp/supergoal-clone/skills/supergoal ~/.codex/skills/
rm -rf /tmp/supergoal-clone
```

Codex 没有插件市场；这是手动路径。

### 对于此仓库的本地开发

权威来源是仓库（`/Users/robert/Code/supergoal/`）。要测试更改：

```bash
# 提交 + 推送 + 提升版本后：
claude plugin marketplace update supergoal
claude plugin update supergoal@supergoal
# 然后在 Claude Code 会话中 /reload-plugins
```

对于 Codex，提交后：

```bash
rm -rf ~/.codex/skills/supergoal
cp -R /Users/robert/Code/supergoal/skills/supergoal ~/.codex/skills/supergoal
```

## 转录标记（负载承载）

### 在 `/goal` 会话内部

执行智能体必须打印到转录中的命名块。主机的 `/goal` 评估器 + 用户都会读取它们。

- `SUPERGOAL_PHASE_START` — 每个阶段一次，在开始。仅元数据。
- `SUPERGOAL_PHASE_VERIFY` — 每个阶段一次，在 DONE 之前。每个标准的通过/失败及证据；工程检查；**v0.6：`Cleanliness:` 部分** 带与 `Baseline ref` 对比的 grep 计数（调试打印、会话 TODO/FIXME、死导入）。**v0.6.1：这些计数通过 `bash <run-root>/repo-state.sh added-lines <Baseline ref>` 针对完整工作树运行，因此未提交 + 未跟踪的工作被包含 — 不仅仅是提交。** 非零清洁度计数触发 3 次重击，除非阶段规范声明 `Cleanliness override:`。
- `MEMORY_SAVED` — 每个阶段一次，在 VERIFY 和 DONE 之间。`<name>` 或 `none`。
- `SUPERGOAL_PHASE_DONE` — 每个阶段一次，最终块。
- `FAILURE_PROBE` / `FAILURE_ESCALATE` / `FAILURE_HANDOFF` — 3 次重击阶段标准恢复。
- `AUDIT_START` / `AUDIT_VERIFY`（**v0.6：包含与 `Baseline ref` 对比的 `Deliverables:` 块；v0.6.1：该检查通过 `bash <run-root>/repo-state.sh deliverable` 比较完整工作树，而非 `..HEAD` 提交范围，并检测未跟踪的可交付成果**）/ `AUDIT_GAPS` / `AUDIT_COMPLETE`（**v0.6：包含 `Audit coverage:` 行**）/ `AUDIT_HANDOFF` — 最终审计环节。
- `SUPERGOAL_RUN_COMPLETE` — 仅在 `AUDIT_COMPLETE` 之后。运行完成。**v0.6：当信任优先验证超过总检查的 30% 时，前面加上 `⚠ Audit coverage: …` 警告横幅。**

`/goal` 结束状态要求 `SUPERGOAL_RUN_COMPLETE` 前面有 `AUDIT_COMPLETE` 和每个阶段一个 `SUPERGOAL_PHASE_DONE`，且没有 `FAILURE_HANDOFF` 或 `AUDIT_HANDOFF`。

### 在规划器会话内部（v0.6）

在用户粘贴 `/goal` 之前，规划器在 Stage 6/6.5 发出两个额外的命名块，用户可见：

- `Self-critique:` — 打印在 Stage 6 计划审查摘要内部（Stage 6a）。1–3 个发现（标准的可证伪性、阶段原子性、最弱依赖）或 `clean`。可证伪性问题在摘要打印前在阶段规范中就地重写 — 因此用户看到的是批评后版本。
- `PREFLIGHT_GREEN` / `PREFLIGHT_RED` — Stage 6.5 输出，在针对去重后的强制命令运行一次后。`PREFLIGHT_RED` 以“跳过飞行前，无论如何分派”选项重新进入 Stage 6，用于基线损坏正是阶段 1 将修复的情况。

这些不是 `/goal` 结束状态的一部分 — 此时 `/goal` 会话尚未开始 — 但它们对计划质量是负载承载的。

### 其他 v0.6 状态

- **`Baseline ref:`** 在 `<run-root>/STATE.md` 中是在 Stage 7 分派时从 `git rev-parse HEAD 2>/dev/null || echo "no-git"` 捕获的。审计的可交付成果检查和清洁度 grep 都通过 `scripts/repo-state.sh` 将**完整工作树**（已提交 + 已暂存 + 未暂存 + 已删除 + 未跟踪）与之比较 — **不是** `<Baseline ref>..HEAD` 提交范围，后者会遗漏每个未提交的更改。单一记录的策略存在于 `references/repo-state-comparison.md`。

完整格式规范：`skills/supergoal/references/goal-format.md`。

## 陷阱

- **斜杠命令仅从用户输入触发。** 包含 `/goal "..."` 的智能体文本*不会*被解析为命令。Stage 7 是一次粘贴移交 — 规划器打印该行，用户粘贴它。永远不要将其表述为“自动分派”。
- **插件缓存仅在版本字段更改时刷新。** 如果你推送代码更改但没有提升 `plugin.json` 版本，`claude plugin update` 报告“已是最新”且缓存保持陈旧。始终在发布更改时提升。
- **`.gitignore` 扩展名过滤器**：该文件没有扩展名，因此 `find -name "*.md"` 等会跳过它。进行批量重命名时，请单独包含 gitignore。
- **Codex 安装是单向复制**。没有自动更新路径。要更新 Codex 用户：再次执行 `rm -rf ~/.codex/skills/supergoal && cp -R …`。在任何破坏性更改的 CHANGELOG 条目中记录这一点。
- **记忆回写是每阶段、可选的**。智能体发出 `MEMORY_SAVED: <name>` 或 `MEMORY_SAVED: none`。未来运行会预加载这些供用户使用 — 对“开局更聪明”的宣传是负载承载的。
- **一次运行 = 一个命名空间；一个工作树 ≠ 适合两次执行。** v0.7 命名空间（通过 `claim-run.sh` 的 `.supergoal/<run-id>/`）隔离*规划*产物，因此并发 `/supergoal` 规划不会互相覆盖。它**不**使同一工作树中的两次 `/goal`*执行*安全 — 它们仍然编辑相同的源文件。对于真正的并行，每个任务需要自己的 `git worktree`。不要通过暗示在一个树中并行执行是安全的来“修复”共存警告。
- **Mermaid 在 GitHub README 中原生渲染**，但并非总是在每个外部 markdown 查看器中。坚持使用标准 Mermaid 语法（flowchart TD / LR、子图、classDef 样式）。

## 工作状态（截至 v0.7.0 — 2026-06-06）

- 所有规划 + 执行表面（Stages 0–6.5 + 阶段循环 + 最终审计）已实现并上线，包括 v0.6 新增内容、v0.6.1 工作树审计修复，以及 **v0.7.0 并发运行隔离**：每次运行通过 `scripts/claim-run.sh`（`mktemp -d`，原子性创建或失败）声明自己的 `.supergoal/<run-id>/` 命名空间，因此同一工作树中启动的两次运行不会互相覆盖对方的 `STATE.md` / `ROADMAP.md` / `phases/`。`PROTOCOL.md` + 阶段规范在 Stage 7 使用 `{{RUN_ROOT}}` 占位符替换；分派的 `/goal` 行和参考文档引用 `<run-root>/…`。Stage 0 打印共存警告（对并行*执行*使用单独的 `git worktree`）。
- README 标题、CHANGELOG 顶部条目和 `plugin.json` `version` 全部对齐在 v0.7.0。
- 夹具测试通过：`tests/repo-state.test.sh`（47 个断言）和 `tests/claim-run.test.sh`（23 个断言，包括 24 路并发声明竞争）。两个 `claude plugin validate` 调用和 `validate-phase.sh` 都通过。
- **发布 PR 的待办事项：** 提交/推送、打标签（`git tag -a v0.7.0`）、Codex 重新同步（`rm -rf ~/.codex/skills/supergoal && cp -R skills/supergoal ~/.codex/skills/supergoal`）和市场验证（`claude plugin marketplace update supergoal` → `claude plugin update supergoal@supergoal` → 确认 `/plugin` 列出 `supergoal 0.7.0`）。

## 开放工作（无阻塞）

- v0.6 是累加的：每个现有转录标记、STATE.md 字段和协议步骤仍然有效。无需迁移。
- 积压（从 v0.6 头脑风暴中推迟，不在此版本中）：≥8 阶段的运行需要计划健康度检查点、`PHASE_SPEC_READ` 校准块、skill 绑定写入阶段规范、由范围驱动的 Polish & Harden 菜单、从 `BLOCKED` 恢复的途径。加上仍推迟的移除候选（`Type:` 标签、`MEMORY_SAVED: none` 行、`STATE.md` 工程检查重复，可能将 3 层故障恢复压缩到 2 层）。一旦我们获得关于新检查实际捕获到问题的信号，就重新审视每一项。
- 观察 Stage 6a 自我批评在真实计划上产生发现 vs. “clean”的频率 — 如果几乎总是“clean”，根据 SKILL.md 中的诚实测试，在下一个版本中移除它。

## 相关

- 仓库：https://github.com/robzilla1738/supergoal
- 许可证：MIT
- 作者：Robert Courson
