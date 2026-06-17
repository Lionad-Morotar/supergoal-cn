# Supergoal

深度规划，然后自主构建直至完成。

`/supergoal <你想要什么>` 会重新扫描你的代码库，应用从记忆中保存的偏好设置，将工作分解为适合该任务的若干阶段，向你确认一次，然后打印出一个**可直接粘贴的 `/goal` 命令**。粘贴一次，其余全部自主完成：每个阶段按顺序运行，内置重试、修复规格（fix-spec）恢复和每阶段记忆回写，直到 `SUPERGOAL_RUN_COMPLETE`。

适用于 **Claude Code** 和 **Codex**（Codex CLI）。

## 工作原理（概览）

```mermaid
flowchart TD
    Start(["/supergoal &lt;你的任务&gt;"]) --> S0["阶段 0<br/>加载记忆 + 检测工具"]
    S0 --> S1{绿地项目<br/>或棕地项目？}
    S1 -->|绿地项目| Q1["阶段 1<br/>遍历完整类别检查清单<br/>(平台、技术栈、设计、<br/>集成、范围、受众...)"]
    S1 -->|棕地项目| Q2["阶段 1<br/>0–2 个问题<br/>(侦察已回答大部分)"]
    Q1 --> S2["阶段 2<br/>侦察（并行）"]
    Q2 --> S2
    S2 --> S3["阶段 3<br/>风险 + 最佳实践"]
    S3 --> S4["阶段 4<br/>分解为 N 个阶段<br/>(自适应 — 无固定数量)"]
    S4 --> S5["阶段 5<br/>将路线图、状态、<br/>阶段-N.md 规格写入磁盘"]
    S5 --> S6{"阶段 6<br/>自我批评 +<br/>计划审查 +<br/>修订菜单"}
    S6 -->|修订| S4
    S6 -->|立即开始| S65{"阶段 6.5<br/>起飞前<br/>冒烟检查"}
    S65 -->|绿灯| S7["阶段 7<br/>打印可直接粘贴的 /goal"]
    S65 -->|红灯| S6
    S7 --> PASTE(["你粘贴 /goal — 一次"])
    PASTE --> LOOP["每阶段自主循环：<br/>读取规格 → 执行工作 →<br/>SUPERGOAL_PHASE_VERIFY<br/>(包含整洁性检查) →<br/>写入记忆 → SUPERGOAL_PHASE_DONE"]
    LOOP --> CHECK{失败？}
    CHECK -->|无| NEXT{更多阶段？}
    NEXT -->|是| LOOP
    NEXT -->|否| AUDIT["最终审计<br/>对照路线图重新验证<br/>重新运行强制命令<br/>抽查验收标准<br/>+ 对照基线检查交付物<br/>(完整工作树)"]
    CHECK -->|第1次| R1["自动重试<br/>注入探针"]
    R1 --> LOOP
    CHECK -->|第2次| R2["写入修复规格，<br/>内联执行"]
    R2 --> LOOP
    CHECK -->|第3次| HANDOFF(["停止 — 移交<br/>附带完整探针历史"])
    AUDIT --> AGAPS{存在差距？}
    AGAPS -->|无| DONE(["AUDIT_COMPLETE ✓<br/>+ 覆盖率 %<br/>SUPERGOAL_RUN_COMPLETE ✓"])
    AGAPS -->|第1轮或第2轮| AFIX["写入 audit-fix-N.md，<br/>内联执行"]
    AFIX --> AUDIT
    AGAPS -->|第3轮| AHO(["停止 — AUDIT_HANDOFF<br/>持续存在的差距"])

    classDef human fill:#fef3c7,stroke:#d97706,color:#000
    classDef done fill:#d1fae5,stroke:#059669,color:#000
    classDef stop fill:#fee2e2,stroke:#dc2626,color:#000
    classDef audit fill:#dbeafe,stroke:#2563eb,color:#000
    class Start,PASTE human
    class DONE done
    class HANDOFF,AHO stop
    class AUDIT,AFIX audit
```

黄色 = 你只需执行的步骤。蓝色 = 对照原始计划进行最终审计。绿色 = 成功终点（审计通过）。红色 = 阻塞移交。其余全部自主完成。

## 有何不同

```mermaid
flowchart LR
    subgraph Traditional["传统规划"]
        direction TB
        A1["请求一个计划"] --> A2["返回计划"]
        A2 --> A3["你执行步骤 1"]
        A3 --> A4["重新提示"]
        A4 --> A5["执行步骤 2"]
        A5 --> A6["重新提示"]
        A6 --> A7["... 每一步 ..."]
        A7 --> A8["完成 — 多轮交互"]
    end

    subgraph Supergoal["使用 Supergoal"]
        direction TB
        B1["/supergoal &lt;任务&gt;"] --> B2["计划 + 每阶段规格<br/>+ 风险 + 记忆命中"]
        B2 --> B3["批准一次"]
        B3 --> B4["粘贴 /goal 一次"]
        B4 --> B5["自主运行<br/>自我修复失败<br/>写入记忆"]
        B5 --> B6["完成"]
    end

    classDef toil fill:#fee2e2,stroke:#dc2626,color:#000
    classDef ease fill:#d1fae5,stroke:#059669,color:#000
    class A3,A4,A5,A6,A7 toil
    class B5 ease
```

总共两次人工触碰：一次批准，一次粘贴。计划**比一次性计划更深**（侦察、风险清单、记忆信息驱动的阶段塑造、已验证的规格），执行是**自主的**而非逐步看护。

## 为何使用单个 `/goal`（而非链式调用）

Claude Code 和 Codex 上的 `/goal` 接受一个简短的**终点状态条件**，评估器在每次轮次后对照转录文本检查该条件 —— 而非冗长的任务主体。Supergoal 直接利用这一点：一个 `/goal` 覆盖整个运行；阶段工作保存在智能体从磁盘读取的文件中。无字符预算限制，无跨会话链式调用，无脆弱性。

斜杠命令仅从用户输入触发，因此阶段 7 是一个诚实的单次粘贴移交：规划器准备好 `/goal` 行，你粘贴它，自主运行开始。从那里开始，它自行驱动至完成。

## 安装 — Claude Code

在 Claude Code 会话中执行三个命令：

```text
/plugin marketplace add https://github.com/robzilla1738/supergoal.git
/plugin install supergoal@supergoal
/reload-plugins
```

就这些。`/supergoal` 立即可用。插件安装已针对实时仓库完成端到端验证（以 `supergoal@supergoal` 安装，~307 个始终在线 token + ~10k 调用时 token）。

> **提示：** `owner/repo` 简写形式（`/plugin marketplace add robzilla1738/supergoal`）**仅在你配置了 GitHub SSH 密钥时有效**，因为它默认使用 `git@github.com:` 克隆。如果你遇到 "SSH authentication failed" 或 "Permission denied (publickey)"，请改用上面的 HTTPS URL 形式。

如果 `/plugin install` 报错 "not found"，请运行 `/plugin marketplace update supergoal` 然后重试。

**手动安装**（如果你想完全跳过市场流程）：

```bash
mkdir -p ~/.claude/skills
git clone https://github.com/robzilla1738/supergoal /tmp/supergoal-clone
cp -R /tmp/supergoal-clone/skills/supergoal ~/.claude/skills/
rm -rf /tmp/supergoal-clone
```

然后运行 `/reload-plugins`（或重启 Claude Code），`/supergoal` 即可使用。

## 安装 — Codex CLI

Codex 没有插件市场，因此安装是手动克隆并复制：

```bash
mkdir -p ~/.codex/skills
git clone https://github.com/robzilla1738/supergoal /tmp/supergoal-clone
cp -R /tmp/supergoal-clone/skills/supergoal ~/.codex/skills/
rm -rf /tmp/supergoal-clone
```

重启 Codex，`/supergoal` 即可使用。后续更新时，重新运行克隆并复制即可。

## 使用

```text
/supergoal 为我构建一个将照片转换为 ASCII 艺术的 Expo 应用
```

执行过程：

1. **阶段 0 — 可用上下文。** 检测你的记忆目录，预加载相关的反馈/用户/项目记忆，感知本次会话可用的工具/MCP。
2. **阶段 1 —  intake。** 绿地项目（无代码库可扫描）：遍历完整类别检查清单（平台、技术栈、设计方向、集成、范围、受众、性能、数据模型），每批最多 4 个，直到所有实质性缺口被填补。棕地项目（现有仓库）：仅针对真正缺口提出 0–2 个问题 —— 侦察已回答大部分。
3. **阶段 2 — 侦察。** 并行的代码库/环境扫描。
4. **阶段 3 — 深度思考。** 识别前 3 大风险 + 依赖项。如果可用，使用 Context7/WebSearch（可选，非必需）。
5. **阶段 4 — 分解。** 阶段数量从任务中推导 —— 无固定上限。小变更 = 2 个阶段；全栈绿地项目 = 8–12+。
6. **阶段 5 — 写入规格。** `ROADMAP.md` + `STATE.md` + 每个阶段一个 `phase-N.md` 工作规格，全部位于运行的命名空间 `.supergoal/<run-id>/` 目录下。
7. **阶段 6 — 自我批评 + 计划审查。** 在展示摘要之前，规划器运行**一次**自我批评，标记模糊的标准、错误切分的阶段和薄弱的依赖关系 —— 就地重写可证伪性问题，以便用户看到批评后的版本。然后展示计划，包含假设、风险、应用的记忆，以及一个具体的修订菜单：**立即开始 / 调整假设 / 调整某个阶段 / 重组阶段。**
8. **阶段 6.5 — 起飞前冒烟检查。** 在打印 `/goal` 行之前，规划器运行一次去重后的强制命令。`PREFLIGHT_GREEN` → 进入阶段 7。`PREFLIGHT_RED` → 重新展示阶段 6，并附带一个"跳过起飞前检查，仍然调度"的选项（适用于基线已损坏而阶段 1 将修复它的情况）。在发生之前捕获"我们会针对损坏的基线进行 3 次打击循环"。
9. **阶段 7 — 移交。** 将 `Baseline ref:`（当前 `HEAD` sha）捕获到 `STATE.md` 中，以便最终审计可以对照工作树检查交付物。打印一个可直接粘贴的 `/goal` 行。你粘贴一次；链式运行按顺序执行阶段，附带 3 次打击自动重试 → 修复规格 → 移交，在每个阶段边界写入记忆，以便未来的运行更智能地开始。每个 `SUPERGOAL_PHASE_VERIFY` 还包含一个**整洁性检查** —— 基于 grep 的计数，用于调试打印、会话 TODO 和死导入，覆盖该阶段**完整工作树变更**（已提交 + 暂存 + 未暂存 + 未跟踪，通过 `repo-state.sh`），因此未提交的调试输出也会被捕获（非零计数触发 3 次打击，除非规格设置了 `Cleanliness override:`）。
10. **最终审计（在最后一个阶段之后，`SUPERGOAL_RUN_COMPLETE` 之前）。** 重新读取原始 ROADMAP，在末尾重新运行一次去重后的强制命令（构建 / 类型检查 / 检查 / 测试），以捕获每阶段 VERIFY 可能遗漏的跨阶段回归，抽查每个验收标准，并**对照 `Baseline ref` 检查完整工作树中的每个声明交付物**（已提交、已暂存、未暂存、已删除和未跟踪 —— 不仅仅是提交），因此即使运行从未提交，"智能体说完成但未交付"的情况也会成为差距。发现差距时，写入 `audit-fix-<round>.md` 并内联自我修复；最多 3 轮审计后停止。只有在 `AUDIT_COMPLETE` 之后，才会打印 `SUPERGOAL_RUN_COMPLETE` —— 附带一个诚实的**审计覆盖率**行。如果超过 30% 的检查是 `trust-prior-verify`（审计无法重新运行的主观 UI/UX 标准），`SUPERGOAL_RUN_COMPLETE` 会前置一个警告横幅，要求你在合并前肉眼检查。

## 自我修复的失败恢复

内置于每次运行：

- 任何验收标准的**首次失败** → 打印 `FAILURE_PROBE`，注入探针作为反馈，**自动重试一次**。
- **第二次失败** → `FAILURE_ESCALATE`，在 `phase-N.fix.md` 写入聚焦的修复规格，内联执行。
- **第三次失败** → `FAILURE_HANDOFF`，标记状态为 `BLOCKED`，停止。你接管。

不稳定的环境、拼写错误和遗漏的依赖项会自行解决。只有真正的阻塞项才会升级。

## 记忆回写

每个阶段结束时进行"非显而易见的经验教训"检查。如果学到了任何未来类似任务会受益的东西（API 怪癖、已确认的用户偏好、项目级事实、失败与修复模式），它会使用标准的 `name`/`description`/`metadata.type` 前置元数据保存到你的记忆目录。最终阶段总是写入一个 `project_<slug>.md` 记忆，指向新/变更的项目。

记忆目录通过级联自动检测：`$HOME/.claude/projects/-Users-$(whoami)/memory`、`$HOME/.claude/memory`、`$PWD/.claude/memory`、`<run-root>/memory`。该 skill 在有或没有记忆目录的情况下都能工作；有记忆目录时它只是更智能地开始。

## 运行产生的产物

每次运行获得**自己的**命名空间子目录，位于 `.supergoal/` 下（例如 `.supergoal/add-dark-mode-Ab3Kx9/`），在开始时原子化声明，因此同一工作树中的两次运行永远不会互相覆盖：

```
.supergoal/
└── <任务标识>-<id>/         每次运行一个隔离目录
    ├── ROADMAP.md            完整计划
    ├── STATE.md              实时进度（包含运行根目录 + 基线引用），每阶段更新
    ├── THINKING.md           风险、依赖、应用的记忆、最佳实践
    ├── PROTOCOL.md           执行循环 + 失败恢复（调度时复制）
    ├── repo-state.sh         完整工作树与基线对比辅助工具（调度时复制）
    ├── context.md            侦察输出
    ├── repo-map.md           仅棕地项目
    ├── applied-memories.md   影响计划的记忆命中
    ├── tools.md              检测到的 MCP / skill / 主机
    └── phases/
        ├── phase-1.md
        ├── phase-2.md
        ├── ...
        └── phase-N.md
```

两个 `/supergoal` **规划**会话可以安全地共享一个工作树 —— 它们的产物是隔离的。在同一树中运行两个 `/goal` **执行**仍然不安全（它们编辑相同的源文件），因此对于真正的并行构建，请为每个任务使用单独的 `git worktree`。

## Skill 内部结构

```
skills/supergoal/
├── SKILL.md
├── references/
│   ├── planning-depth.md          什么使计划足够深以配得上"Super"
│   ├── phase-design.md            如何切分阶段（自适应数量，无上限）
│   ├── goal-format.md             CC + Codex 上的 /goal 机制，必需的转录块
│   └── repo-state-comparison.md   单一比较策略（工作树 vs 基线）
├── scripts/
│   ├── claim-run.sh           原子化声明唯一每运行目录（并发运行隔离）
│   ├── detect-env.sh          绿地环境侦察
│   ├── detect-stack.sh        棕地技术栈侦察
│   ├── summarize-repo.sh      仓库地图
│   ├── repo-state.sh          完整工作树与基线对比（审计 + 整洁性）
│   └── validate-phase.sh      检查阶段规格结构
└── templates/
    ├── ROADMAP.md
    ├── STATE.md
    ├── phase-goal.txt         阶段规格骨架
    └── PROTOCOL.md            执行循环 + 失败恢复
```

## 要求

- **Claude Code**：`/goal` 是内置命令（无需额外插件）。在当前 Claude Code 版本中可用。参见 [code.claude.com/docs/en/goal](https://code.claude.com/docs/en/goal)。
- **Codex CLI**：`/goal` 是内置斜杠命令。参见 [developers.openai.com/codex/cli/slash-commands](https://developers.openai.com/codex/cli/slash-commands)。

## 版本

当前：**v0.7.0**。参见 [CHANGELOG.md](CHANGELOG.md) 了解发布说明。

市场消费者可以通过 `/plugin` UI 固定特定版本。第三方市场的自动更新默认关闭 —— 如果你需要，请通过 `/plugin` → **市场** 按市场启用。

## 许可证

MIT。参见 [LICENSE](LICENSE)。
