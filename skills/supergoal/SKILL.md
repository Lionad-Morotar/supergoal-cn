---
name: supergoal
description: 端到端规划和自主构建软件任务。由 `/supergoal`、`plan and ship X`、`supercharged plan`、`autonomous build`、`plan it out and don't stop until it's done`、`I don't want to babysit this` 触发，或任何用户希望驱动到完成的非平凡功能/重构/重新设计。当用户表达 "every aspect"、"fully"、"perfectly"、"until done" 或需要深度 + 自主跟进时，强烈优先于普通计划。侦察代码库，应用预加载记忆，用可用工具研究最佳实践，分解为适当数量的阶段，获得一次确认，然后准备一个可粘贴的 `/goal` 命令 — 一次粘贴即完成 — 驱动整个链完成，内置重试、修复规范恢复和每阶段记忆回写。适用于 Claude Code 和 Codex。
argument-hint: <描述你想要构建、修复或交付的内容>
---

# Supergoal

你正在运行 Supergoal 工作流。用户的任务是：

$ARGUMENTS

你的职责：**深度规划，然后在单个 `/goal` 下自动执行**，直到任务在每个阶段都可验证地完成。

## 这里 "every aspect is perfect" 的含义

用户的标准很高。将其转化为可衡量的标准，而非感觉：

- **Functional（功能）** — 功能适用于黄金路径和明显的边界情况
- **Engineering（工程）** — 构建、类型检查、代码检查、测试全部通过；无新警告
- **Polish（打磨）** — 处理 UX/文案、错误状态、空状态、加载状态
- **Hardening（加固）** — 安全审查、输入验证、无明显回归
- **Verification（验证）** — 每个阶段都产生评估器可以看到的转录证据

如果一个阶段无法衡量，它就不是一个阶段。重写它直到可以衡量。

## 这个 skill 如何工作（一次性总结）

0. **可用上下文** — 预加载记忆；检测可用工具（Context7、WebSearch、MCP、skill）；恢复任何进行中的 Supergoal 状态
1. **Intake（接收）** — 重述、分类、提出足够的问题以覆盖每个实质性缺口。Greenfield 走完整类别检查清单（平台、技术栈、设计方向、集成、范围、受众、性能、数据模型），每批最多 4 个，直到所有实质性信息收集完毕；brownfield 问 0–2 个，因为侦察已回答大多数结构性问题。
2. **Recon（侦察）** — 并行代码库 + 环境扫描
3. **Deep think（深度思考）** — 用可用工具研究最佳实践（可选，非必需）；列出前 3 个风险 + 依赖项
4. **Decompose（分解）** — 从任务本身推导阶段数量；无固定上限
5. **Write phase specs（编写阶段规范）** — 在 `$SUPERGOAL_ROOT/phases/phase-N.md` 下每个阶段一个工作规范文件（任意长度，无字符预算）
6. **Plan review（计划审查）** — 显示摘要 + 具体修订菜单；等待明确的 go/no-go
7. **Hand off one ready-to-paste `/goal`**（移交一个可粘贴的 `/goal`） — 简短的结束状态条件；用户粘贴一次，新鲜 `/goal` 会话中的智能体按顺序执行阶段，带重试 + 修复规范恢复 + 每阶段记忆回写，然后运行**最终审计**，重新验证工作是否符合原始 ROADMAP，并自我修复任何缺口，然后完成

仅两个人工关卡：**真正缺口的澄清问题（阶段 1）**和**计划审查（阶段 6）**。其余部分自主运行。

### 为什么是一个 `/goal`，而不是一个链

Claude Code 和 Codex 中的 `/goal` 接受一个**简短的结束状态条件**，而非长任务正文。快速评估器在每次轮次后检查该条件，并自动继续直到满足。Supergoal v3 直接利用这一点：一个 `/goal` 覆盖整个运行；阶段工作存在于智能体从磁盘读取的文件中；条件是 "所有阶段完成，`SUPERGOAL_RUN_COMPLETE` 已打印。" 无字符预算，无会话间链调度，无脆弱性。

## 定位 skill 目录

```bash
SUPERGOAL_DIR=$(dirname "$(ls -1 \
  "$HOME/.claude/skills/supergoal/SKILL.md" \
  "$PWD/.claude/skills/supergoal/SKILL.md" \
  2>/dev/null | head -n1)")
export SUPERGOAL_DIR
# $SUPERGOAL_BASE 保存所有运行。每次运行在其下获得自己的命名空间子目录
#（在阶段 0 声明），因此同一工作树中的两次运行永远不会相互覆盖。
# 每次运行的目录 — $SUPERGOAL_ROOT — 在阶段 0 设置，而非此处。
export SUPERGOAL_BASE="${SUPERGOAL_BASE:-.supergoal}"
mkdir -p "$SUPERGOAL_BASE"
echo "SUPERGOAL_DIR=$SUPERGOAL_DIR"
echo "SUPERGOAL_BASE=$SUPERGOAL_BASE"
```

一次运行的所有产物都存在于 `$SUPERGOAL_ROOT` 下 — `$SUPERGOAL_BASE` 的每次运行子目录，在阶段 0 声明。Skill 资产（脚本、参考、模板）存在于 `$SUPERGOAL_DIR` 下。

---

## 阶段 0 — 可用上下文（记忆 + 工具）

在做任何其他事情之前，感知本次会话中可用的内容。这使运行无摩擦 — 如果记忆已知道用户的偏好，就不要问；如果工具不可用，就不要尝试调用。

### 声明运行命名空间（恢复或新建）

**首先执行此操作** — 在记忆预加载、侦察或任何写入文件的操作之前。每次运行都在 `$SUPERGOAL_BASE` 下获得其**自己的**子目录，因此同一工作树中启动的两次运行永远无法相互覆盖彼此的 STATE/ROADMAP/阶段（v0.7 对并发运行覆盖的修复）。

```bash
# 查找进行中的运行以恢复。扫描每次运行目录和遗留平面布局
#（来自 0.7 之前运行的 .supergoal/STATE.md）。如果其 STATE.md 状态
# 为 COMPLETE，则运行是 "active" 的。（未填充模板的 "PLANNING → IN_PROGRESS → COMPLETE" 箭头行
# 不是终端 COMPLETE，因此它正确读取为 active。）
ACTIVE_RUNS=""
for s in "$SUPERGOAL_BASE"/*/STATE.md "$SUPERGOAL_BASE"/STATE.md; do
  [ -f "$s" ] || continue
  grep -Eqi 'status:\**[[:space:]]*complete[[:space:]]*$' "$s" && continue
  ACTIVE_RUNS="${ACTIVE_RUNS}$(dirname "$s")"$'\n'
done
printf 'Active runs in this tree:\n%s\n' "${ACTIVE_RUNS:-  (none)}"
```

然后决定：

- **新运行（新任务的默认）** — 声明一个唯一的命名空间：
  ```bash
  SUPERGOAL_ROOT="$(bash "$SUPERGOAL_DIR/scripts/claim-run.sh" "$ARGUMENTS")"
  export SUPERGOAL_ROOT
  echo "SUPERGOAL_ROOT=$SUPERGOAL_ROOT"   # 例如 .supergoal/add-dark-mode-Ab3Kx9
  ```
  `claim-run.sh` 使用 `mktemp -d` 原子地创建并声明目录，因此两次同时启动总是获得不同的目录 — 导致覆盖的竞态条件已消失。

- **恢复** — 如果 active 运行明显匹配此任务（其 STATE.md 标题 ≈ `$ARGUMENTS`，或用户说 "resume"/"continue"），将 `SUPERGOAL_ROOT` 设置为该运行目录并遵循恢复路径（不要重新规划）。如果存在多个 active 运行且意图不明确，用**一个** `AskUserQuestion` 询问要恢复哪个 — 或重新开始。

**共存通知（负载承担 — 打印它）。** 如果 `ACTIVE_RUNS` 非空且你正在开始新运行，在继续之前显示此内容：

> ⚠ 此工作树中另一个 Supergoal 运行处于 active 状态（`<list>`）。你的规划产物被隔离在 `<SUPERGOAL_ROOT>` 下，因此它们不会冲突 — **但同一工作树中的两个 `/goal` 执行仍将编辑相同的源文件并相互覆盖代码。** 命名空间保护计划，而非构建。对于真正的并行执行，在每个 `git worktree` 中运行每个任务；或恢复现有运行而不是启动第二个。

该边界是诚实的：命名空间消除了规划期间发生的产物覆盖；它不会使同一树中的两个自主构建安全。

### 记忆预加载

```bash
# 检测记忆目录。常见位置：
MEM_DIR=""
for cand in \
  "$HOME/.claude/projects/-Users-$(whoami)/memory" \
  "$HOME/.claude/memory" \
  "$PWD/.claude/memory" \
  "$SUPERGOAL_ROOT/memory"; do
  [[ -d "$cand" ]] && MEM_DIR="$cand" && break
done
echo "MEM_DIR=$MEM_DIR"

if [[ -n "$MEM_DIR" && -f "$MEM_DIR/MEMORY.md" ]]; then
  echo "--- MEMORY INDEX ---"
  cat "$MEM_DIR/MEMORY.md"
fi
```

阅读索引。然后**有选择地**阅读看起来与任务相关的单个记忆文件（关于技术栈/领域的反馈记忆、用户角色记忆、相关项目记忆）。不要将它们全部转储到上下文中 — 提取重要的内容。

在 `$SUPERGOAL_ROOT/applied-memories.md` 中捕获适用的记忆命中（每行一个记忆：名称、适用原因、更改内容）。在阶段 1 中将其显示为 "Applied from memory: …"，以便用户可以看到正在继承的内容并纠正任何过时的内容。

### 工具发现

会话和主机之间的工具不同（Claude Code 与 Codex，不同的 MCP 服务器集）。检测，不要假设：

- **Context7** — 如果工具列表中有 `mcp__claude_ai_Context7__resolve-library-id` 或类似内容，则可用。如果缺失，跳过它；如果 WebSearch 存在，则依赖训练截止知识 + WebSearch。
- **WebSearch / WebFetch** — 如果已列出，则可用。如果两者都不可用，跳过网络研究。
- **项目 skill** — 检查可用 skill 列表中是否有领域相关的 skill（例如 `mobile-ios-design`、`clerk-auth`、`expo-dev-client`），并在 `$SUPERGOAL_ROOT/applied-skills.md` 中记录它们，以便在相关时从阶段目标内部调用。
- **先前的 Supergoal 状态** — 上面在 "声明运行命名空间" 中处理：active 运行按命名空间检测，并恢复（重用其 `$SUPERGOAL_ROOT`）或明确共存。

将检测到的工具写入 `$SUPERGOAL_ROOT/tools.md`。阶段 3 和阶段目标在决定调用什么时引用此文件。

### 恢复检测

如果你在 "声明运行命名空间" 中决定恢复运行，请阅读其 `$SUPERGOAL_ROOT/STATE.md`。如果 `Status` 为 `IN_PROGRESS` / `READY_TO_DISPATCH` / `BLOCKED` 且阶段待处理，**不要重新规划**。打印一行 "Resuming Supergoal from phase N (`$SUPERGOAL_ROOT`)" 并直接跳至阶段 6（计划审查）及现有产物，或如果用户确认恢复，则直接跳至阶段 7（调度）。

---

## 阶段 1 — 接收与澄清问题

用**一句话**回显任务。然后对其进行分类（标签可以组合）：

| 标签 | 触发条件 |
|---|---|
| `greenfield` | 请求暗示新项目；cwd 没有 `.git/` 或空树 |
| `brownfield` | 现有仓库中的变更 |
| `bugfix` | 提及 "bug"、"broken"、"fails"、"regression" |
| `refactor` | 提及 "refactor"、"clean up"、"restructure" |
| `ui` | 提及 "design"、"polish"、"UI"、"UX"、"responsive"、"redesign" |

**根据上下文校准问题数量。** Greenfield 没有可扫描的代码库，因此需要足够的口头上下文来规划好 — 当材料信息缺失时，永远不要人为限制问题。Brownfield 侦察精简，因此问题很少。

### Greenfield — 收集足够的上下文以规划好

一个新项目没有超出用户提示 + 记忆的信号。规划者在阶段 1 中的职责是**枚举每个有意义地塑造计划的类别，消除记忆或提示已回答的类别，并询问每个剩余的类别**。直到每个实质性缺口都被填补，不要停止。

**类别检查清单 — 为每次 greenfield 运行处理此清单：**

| 类别 | 它如何塑造计划 |
|---|---|
| **目标平台 / 界面** | iOS、Android、Web、桌面、CLI、多平台 — 最大的分叉。不同的技术栈，不同的阶段。 |
| **技术栈 / 框架偏好** | Next.js 与 SvelteKit、Expo 与裸 RN、FastAPI 与 Django、Swift 与 SwiftUI 与 UIKit 等。影响每个阶段。 |
| **设计方向 / 美学** | 极简单色调、粗野主义、玻璃拟态、Apple 原生、仪表板式企业风、复古等。决定令牌、组件形状、打磨阶段内容。 |
| **集成锚点** | 认证提供商、数据库、支付、托管、分析、文件存储、电子邮件 — 任何预先锁定供应商的内容。 |
| **范围分割线** | 本周 MVP 与完整功能；明确超出范围与推迟到 v2。 |
| **主要用例 / 受众** | 单人开发工具、团队 SaaS、公共消费者应用、内部管理 — 驱动认证流程、引导形状、错误容忍度。 |
| **性能 / 规模约束** | "实时亚 100ms" 与 "后台批处理可接受"；预期流量；离线优先或仅在线。仅当非平凡时询问。 |
| **数据模型锚点** | 如果提示暗示数据，询问形状（"用户 + 帖子？用户 + 项目 + 任务？"）。仅当不明显时。 |

**流程：**

1. 对于每个类别，询问：*用户的提示是否提及它？记忆是否有相关偏好？*
2. 如果是 → 使用它，显示为 "Applied from memory: …" 或 "From your prompt: …"
3. 如果否 → 该类别成为一个问题。
4. 以每批最多 4 个（`AskUserQuestion` 工具上限）询问所有剩余问题，直到每个实质性缺口都被填补。Greenfield 的两批是可以的；三批很少见，但如果复杂任务真正需要，则允许。
5. 在每批中，以最高杠杆选择（最改变阶段形状的）为首。

**反模式：**

- **不要问一批，然后围绕其余部分进行静默假设来规划。** 如果你即将假设设计方向、认证提供商和范围分割线，那是 3 个假设，一批跟进比做错更便宜。
- **当记忆/提示已覆盖它们时，不要填充问题。** 阅读 "我想要一个 SwiftUI iOS 应用 with Liquid Glass" → 不要问 "什么平台？"、"什么技术栈？" 或 "什么美学？"。只询问集成、范围和用例。
- **不要询问属于计划审查的微观细节：** 命名、文件路径、文案措辞、调色板细节、库次要版本、如果技术栈有一个则默认测试框架。这些作为假设进入 ROADMAP.md，并在阶段 6 的修订菜单中显示。

### Brownfield — 0–2 个问题，一批

代码库加上侦察脚本已经回答了大多数结构性问题（技术栈、包管理器、构建/测试/代码检查、约定、存在什么）。只询问记忆 + 提示 + 侦察留下的**真正缺口**：

- 范围分割线（"只是这个界面，还是也触及相关的？"）
- 兼容性界面（"与旧 API 路径向后兼容，还是打破它？"）
- 当不明确时的主要分叉（"你想让我扩展这两个现有模式中的哪一个？"）

大多数描述良好的 brownfield 任务问**零个问题**。

### 在两种模式下

1. 以 "Applied from memory: …" 和 "From your prompt: …" 为首，以便用户在回答之前看到正在继承或读取的内容。
2. 每个 `AskUserQuestion` 批次上限为 4（工具限制）。Greenfield 可以使用多个顺序批次；brownfield 最多一批。
3. 如果你真正需要零个问题，说 "无澄清问题 — 从提示 + 记忆 + 侦察继续。" 并直接进入阶段 2。
4. 永远不要询问你可以负责任地假设的任何内容 — 那些进入阶段 6 计划审查以进行一键更正。

---

## 阶段 2 — 侦察（并行）

并行运行侦察脚本。它们在 `$SUPERGOAL_ROOT/` 下填充上下文文件。

### Brownfield 路径

```bash
bash "$SUPERGOAL_DIR/scripts/detect-stack.sh"   > "$SUPERGOAL_ROOT/context.md"
bash "$SUPERGOAL_DIR/scripts/summarize-repo.sh" > "$SUPERGOAL_ROOT/repo-map.md"
```

### Greenfield 路径

```bash
bash "$SUPERGOAL_DIR/scripts/detect-env.sh" > "$SUPERGOAL_ROOT/context.md"
```

阅读输出。然后向用户打印一个**5 行摘要**：技术栈、包管理器、构建/测试/代码检查命令、值得注意的模块（如果有）、风险区域。这告诉他们你在规划之前已经实际理解了他们的代码库。

---

## 阶段 3 — 深度思考

这是通用计划与 Supergoal 之间的区别。在这里花费真正的周期 — 但只使用可用的内容。

**无论工具是否可用，都需要：**
- 识别**前 3 个风险**：什么最可能出错，什么最难撤销，什么在交付之前容易遗漏。
- 识别**非显而易见的依赖项**：必须以特定顺序发生或阻塞其他工作的事情。
- 应用来自 `$SUPERGOAL_ROOT/applied-memories.md` 的记忆命中 — 将它们烘焙到目标、约束或风险缓解中。

**可选，如果可用则使用**（检查 `$SUPERGOAL_ROOT/tools.md`）：
- **Context7** — 如果可用，查询任何触及的第三方 SDK 的当前文档。不要针对过时的 API 进行规划。如果不可用，依靠训练截止知识并称之为假设（"根据我对 Expo SDK 的训练截止理解进行规划 — 在阶段 1 中验证"）。
- **WebSearch** — 如果可用，查找你不确定的模式上的当前共识（认证流程、支付幂等性、可访问性标准）。如果不可用，跳过。
- **项目 skill** — 如果 `$SUPERGOAL_ROOT/applied-skills.md` 中列出了相关 skill（例如 `clerk-auth`、`mobile-ios-design`），在 THINKING.md 中记录它们为 "在阶段 N 期间咨询 `<skill>` skill"，以便执行器在正确的时刻调用它们。

**编写 `$SUPERGOAL_ROOT/THINKING.md`**，包含以下部分：目标、约束、风险、依赖项、开放问题（已假设）、记忆命中应用、工具/skill 依赖、应用的最佳实践。保持简洁 — 1–2 页。这是路线图从中推导的基底。

有关此处要达到的标准，请参阅 `references/planning-depth.md`。

---

## 阶段 4 — 分解为阶段

将工作分解为**任务实际需要的尽可能多的阶段** — 无固定计数，无上限或下限。正确的数量从工作本身中得出：在空仓库（或当前状态）和 "完美完成" 之间存在多少个独立可验证的单元。一个平凡的变更可能需要 2 个阶段；一个典型功能 4–6 个；一个全栈 greenfield 应用 8–12 个；一个主要迁移 15+。阅读 `references/phase-design.md` 以了解如何良好切片 — 简短版本：

- 每个阶段交付**自身可验证的**内容（它构建、它通过自身测试，你可以将其作为部分增量交付）
- 阶段有**明确的依赖项**（阶段 3 依赖于 1 和 2）
- **最后一个阶段始终是 "Polish & Harden" 阶段**，涵盖边界情况、错误状态、安全、可访问性、文案、性能 — 这就是 "every aspect is perfect" 的执行方式
- 对于 UI 工作，包含一个带有截图/视觉证据要求的专用**视觉打磨**阶段
- 对于 brownfield，如果测试覆盖薄，包含一个早期的**安全网**阶段（在改变行为之前添加特征化测试）

每个阶段包含：
- **名称**（最多 5 个词，动作优先："Build auth foundation"）
- **Why**（1 句话）
- **Deliverables**（完成时将存在的具体文件/功能）
- **Acceptance criteria**（5–10 个可衡量项）
- **Mandatory commands**（必须通过构建、类型检查、代码检查、测试）
- **Evidence required**（智能体必须打印到转录中以证明完成的内容）
- **Dependencies**（必须完成的先前阶段）

---

## 阶段 5 — 编写路线图和阶段规范

三个文件，全部在 `$SUPERGOAL_ROOT/` 下：

1. **`ROADMAP.md`** — 计划（模板位于 `$SUPERGOAL_DIR/templates/ROADMAP.md`）。
2. **`STATE.md`** — 执行器每阶段更新的实时进度文件（模板位于 `$SUPERGOAL_DIR/templates/STATE.md`）。
3. **`phases/phase-N.md`** — 每个阶段一个工作规范文件（模板位于 `$SUPERGOAL_DIR/templates/phase-goal.txt`，概念上重命名为 "phase spec"）。**任意长度** — 这些由执行器从磁盘读取，而非传递给 `/goal`，因此无字符预算。

每个阶段规范必须包含这些标记，以便智能体和评估器都有稳定的锚点：

```
SUPERGOAL_PHASE_START
Phase: <N> of <total> — <name>
Task: <one-line>
Mandatory commands: <list>
Acceptance criteria: <count>
Evidence required: <list>
Depends on phases: <list or "none">

[... 完整的工作描述、验收标准、证据要求 ...]

[智能体将在执行期间在此处打印 SUPERGOAL_PHASE_VERIFY 和 SUPERGOAL_PHASE_DONE]
```

使用 `bash $SUPERGOAL_DIR/scripts/validate-phase.sh "$SUPERGOAL_ROOT/phases/phase-N.md"` 验证每个规范 — 它确认所需的标记存在。无字符预算。

---

## 阶段 6 — 计划审查与确认（硬关卡）

在调度任何 `/goal` 之前，向用户显示完整计划并**请求明确确认**。链一旦开始就不受监督地运行，因此这是纠正路线的最后一个廉价时刻。跳过此步骤是一个 bug。

### 阶段 6a — 自我批评通过（廉价，运行一次）

计划时间是捕捉最昂贵 bug（模糊标准、错误切片阶段、弱依赖项）的最便宜时刻。在打印摘要之前，运行**一次**自我批评轮次，准确回答三个问题：

1. **可证伪性：** 每个阶段的所有验收标准都是是/否测试，而非感觉吗？标记任何说 "works"、"good"、"ready"、"correct" 而没有可衡量谓词的内容。
2. **阶段原子性：** 是否有阶段秘密地将两个连贯单元打包成一个（不共享验证门的可交付成果、包含 "and" 的名称、可分割的依赖线）？
3. **最弱依赖项：** 部分失败在哪里会级联最严重？（例如，阶段 2 解锁 3、4 和 5 — 如果 2 交付不稳定，三个阶段都会继承该 bug。）

**输出：**

- 如果干净：记录 `Self-critique: clean.` 并继续。
- 如果发现问题：列出 1–3 个具体发现（无填充）。对于可证伪性问题，**就地重写**受影响的 `phase-N.md` 文件和 `ROADMAP.md` 中的违规标准，然后再打印摘要。对任何触及的规范重新运行 `validate-phase.sh`。在阶段 6 摘要中显示重写，以便用户看到批评后版本，而非批评前版本。

诚实检查：此通过必须每次运行产生发现*或* "clean" 裁决。如果它在真实计划上静默地总是说 "clean"，那是戏剧，我们在下一个版本中删除它。

### 阶段 6b — 摘要打印

以这种精确形状打印可扫描的摘要：

```
✓ Plan ready for review. <N> phases.

Applied from memory:
  - <memory hit 1>
  - <memory hit 2>
  (或: "none — clean run")

Phases:
  1. <name> — <one-line deliverable>
  2. <name> — <one-line deliverable>
  ...
  N. Polish & Harden — every aspect verified

Stack: <stack> · pkg: <pm> · build/test/lint: <commands>

Key assumptions (correct any that are wrong):
  - <assumption 1>
  - <assumption 2>
  - <assumption 3>

Top risks & mitigations:
  1. <risk> → <mitigation>
  2. <risk> → <mitigation>
  3. <risk> → <mitigation>

Self-critique:
  - <finding 1, or "clean">
  - <finding 2 (optional)>
  - <finding 3 (optional)>
  (criteria rewrites applied in-place if any were flagged)

Artifacts:
  Roadmap: <run-root>/ROADMAP.md
  Progress: <run-root>/STATE.md (auto-updates)
  Phase specs: <run-root>/phases/phase-1..N.md

Once you confirm, I'll print a ready-to-paste `/goal` line. Paste it
once and the chain runs through to completion, with auto-retry and
fix-spec recovery.
```

然后使用一个问题的 `AskUserQuestion` 调用，标题为 "Start chain?"，提供**具体的修订模式**（而非模糊的 "revise plan"）：

- **Start now** — 运行飞行前烟雾检查（阶段 6.5），然后打印可粘贴的 `/goal` 行；我粘贴它，链不受监督地运行
- **Adjust an assumption** — 选择一个进行更改（将重新显示计划）
- **Tweak a phase** — 更改特定阶段的标准、范围或命令
- **Restructure phases** — 合并、拆分、添加或删除阶段

保持选项最多 4 个。如果用户选择任何修订选项，请使用第二个 `AskUserQuestion` 跟进以精确定位确切内容（例如，"Which assumption?" 并列出假设）。应用更改，更新 ROADMAP/THINKING/STATE 和受影响的阶段规范，对每个触及的规范重新运行 `validate-phase.sh`，然后重新显示阶段 6 摘要并再次询问。循环直到 "Start now" 或用户中止。

**等待答案。** 在用户选择 "Start now" 之前，不要调度 `/goal`。永远不要假设确认；永远不要以沉默开始链。

---

## 阶段 6.5 — 飞行前烟雾检查

在阶段 6 返回 "Start now" 之后和打印 `/goal` 块**之前**，对去重后的强制命令运行一次飞行前通过。这捕捉了基线已经损坏的情况（例如，在阶段 1 运行之前 `pnpm build` 是红色的） — 没有此检查，3 次打击循环会疯狂地尝试 "修复" 从未是原因的阶段 1 工作。

**程序：**

1. 阅读每个 `phase-N.md` 规范并将其 `Mandatory commands:` 行联合成一个去重集。
2. 每个运行一次。捕获退出代码和最后 ~5 行。
3. **如果全部绿色：**
   - 将 `Notable events` 行附加到 `$SUPERGOAL_ROOT/STATE.md`：`<DATE> — Pre-flight green: <N> commands clean.`
   - 打印 `PREFLIGHT_GREEN` 及每个命令的摘要。
   - 继续到阶段 7。
4. **如果任何红色：**
   - 将 `<DATE> — Pre-flight red: <cmd> exited <code>.` 附加到 `STATE.md`。
   - 打印 `PREFLIGHT_RED` 及失败的命令、退出代码、最后 ~5 行。
   - 重新显示阶段 6 摘要，并将失败显示出来，并提供一个修订菜单（仍为 4 个选项，以保持在 `AskUserQuestion` 上限之下）：**"Skip pre-flight, dispatch anyway"**（替换 "Start now" — 用户可能知道基线是有意损坏的，例如，阶段 1 的全部工作就是修复它） / **"Adjust an assumption"** / **"Tweak a phase"** / **"Restructure phases"**。如果 "Skip pre-flight, dispatch anyway" → 记录 `<DATE> — Pre-flight bypassed by user.` 并继续到阶段 7。任何其他选择循环回到正常的阶段 6 修订流程；用户完成修订后，阶段 6.5 重新运行。

**诚实测试：** 真正的命令运行，真正的退出代码。"skip anyway" 选项让用户保持控制 — 如果基线是红色的，则不会强制重新规划。

---

## 阶段 7 — 移交 `/goal` 调度（一次粘贴）

Claude Code 和 Codex 上的斜杠命令**仅从用户输入**触发 — 智能体消息文本永远不会被解析为命令。因此阶段 7 不是自动调度；它是一个诚实的单次粘贴移交。在阶段 6 中明确 "Start now" 之后：

1. 更新 `STATE.md`：`Status: READY_TO_DISPATCH`，`Current phase: 1`，并**捕获基线引用** — 将 `Baseline ref:` 设置为 `git rev-parse HEAD 2>/dev/null || echo "no-git"` 的输出。审计读取此内容以将可交付成果与工作树进行差异比较。
2. 将操作手册和比较助手复制到此运行的命名空间，将运行根烘焙到手册中：
   ```bash
   sed "s#{{RUN_ROOT}}#$SUPERGOAL_ROOT#g" "$SUPERGOAL_DIR/templates/PROTOCOL.md" > "$SUPERGOAL_ROOT/PROTOCOL.md"
   cp "$SUPERGOAL_DIR/scripts/repo-state.sh" "$SUPERGOAL_ROOT/repo-state.sh"
   ```
   `PROTOCOL.md` 是执行智能体在 `/goal` 会话开始时阅读的手册；`sed` 将具体的运行根替换到每个 `{{RUN_ROOT}}` 占位符，因此智能体读取 `$SUPERGOAL_ROOT/STATE.md`（等），而非占位符。`repo-state.sh` 是清洁度 + 可交付成果检查调用的完整工作树比较助手（策略在 `references/repo-state-comparison.md` 中）；它接受路径作为参数，因此不需要替换。
3. 验证每个 `$SUPERGOAL_ROOT/phases/phase-N.md` 是否存在；在每个上运行 `bash $SUPERGOAL_DIR/scripts/validate-phase.sh "$SUPERGOAL_ROOT/phases/phase-<N>.md"`。
4. 打印一个围栏代码块，包含**可粘贴的 `/goal` 命令**。**将 `$SUPERGOAL_ROOT` 的字面量替换为每个 `<run-root>` 下面**（例如 `.supergoal/add-dark-mode-Ab3Kx9`） — 粘贴的行必须包含真实目录，而非变量或 `<run-root>` 占位符。条件是简短的、可指导的但可衡量的，并且远低于 4000 字符的 `/goal` 参数限制：

````
```
/goal "Execute all phases of <run-root>/ROADMAP.md sequentially. Read <run-root>/phases/phase-N.md for each phase; do the work; run mandatory commands; print SUPERGOAL_PHASE_VERIFY then SUPERGOAL_PHASE_DONE for each phase; follow the failure-recovery protocol in <run-root>/PROTOCOL.md if any criterion fails. After the last phase, run the FINAL AUDIT in <run-root>/PROTOCOL.md (re-verify against <run-root>/ROADMAP.md; re-run aggregated mandatory commands; spot-check criteria; on gaps, write <run-root>/phases/audit-fix-<round>.md and execute inline). Only after AUDIT_COMPLETE, print SUPERGOAL_RUN_COMPLETE. Done when SUPERGOAL_RUN_COMPLETE appears in the transcript with one SUPERGOAL_PHASE_DONE per phase, AUDIT_COMPLETE printed before SUPERGOAL_RUN_COMPLETE, and no FAILURE_HANDOFF or AUDIT_HANDOFF this run."
```
````

5. 在围栏块之后跟随**仅此一行指令**：

> **将上面的 `/goal` 行粘贴到你的输入中以调度链。** 从那里它自主运行 — 自动重试、修复规范恢复、每阶段记忆回写 — 直到 `SUPERGOAL_RUN_COMPLETE` 出现。

6. **停止。** 不要生成任何进一步的输出。Supergoal 调用在这里结束。用户的粘贴开始在新鲜 `/goal` 会话下的自主运行，它从磁盘读取 `PROTOCOL.md`、`ROADMAP.md`、`STATE.md` 和阶段规范，并运行下一节中记录的循环。

`/goal` 激活后（你将在 Claude Code 上看到 `◎ /goal active` 指示器），每轮评估器保持智能体工作直到结束状态条件满足。在 Codex 上，自动继续循环执行相同操作。`/goal` 会话内的智能体没有来自 Supergoal 调用的特殊上下文；它所需的一切都在磁盘上的文件中 — 按设计。

---

## 阶段执行循环（在单个 `/goal` 会话内）

智能体的循环，重复直到 `SUPERGOAL_RUN_COMPLETE`：

1. 阅读 `STATE.md` → 找到当前阶段 N。
2. 阅读 `<run-root>/phases/phase-N.md` → 完整工作规范。
3. 打印 `SUPERGOAL_PHASE_START` 块及规范中的值。
4. 执行工作；运行强制命令；将证据显示到转录中。
5. 打印 `SUPERGOAL_PHASE_VERIFY` 块（每个标准 `pass|fail` + 工程检查 + **清洁度检查** — 为特定于技术栈的调试打印 grep `bash <run-root>/repo-state.sh added-lines <Baseline ref>`（自基线以来的完整新增/新行，**包括未提交和未跟踪的工作**），会话 TODO/FIXME、死导入；非零计数触发 3 次打击，除非阶段规范声明 `Cleanliness override:`）。
6. **记忆回写检查** — 是否学到了任何非显而易见的内容？如果是，在检测到的 MEM_DIR 下编写记忆文件；打印 `MEMORY_SAVED: <name>`（或 `MEMORY_SAVED: none`）。
7. 打印 `SUPERGOAL_PHASE_DONE`，更新 `STATE.md`（标记阶段 N 完成，设置当前阶段 = N+1，附加事件行）。
8. **用户中断检查** — 如果自上次轮次以来有新用户消息到达，暂停并在继续之前处理它。
9. 如果 N < 总数：循环到步骤 1 以进行阶段 N+1。
10. 如果 N == 总数：**不要**打印 `SUPERGOAL_RUN_COMPLETE`。运行**最终审计**（下一节）。仅在 `AUDIT_COMPLETE` 之后，打印 `SUPERGOAL_RUN_COMPLETE` 及 5 行摘要。`/goal` 条件现已满足并清除。

### 最终审计（循环的阶段 10 — 完成之前）

每阶段 VERIFY 块是自我报告。一个阶段可以通过自己的检查，而后续阶段静默地破坏它（阶段 2 中添加的类型在阶段 5 中被违反；运行中通过的测试在重构后中断；等等）。审计通过针对**原始** ROADMAP.md 重新验证来关闭该漏洞，而非针对运行自己的自我报告。

审计在最终阶段后运行一次。如果它发现缺口，它会编写一个集中的修复规范并重新运行自己。上限为 3 轮审计；在第 3 轮失败时，`AUDIT_HANDOFF`。

**审计步骤：**

1. 打印 `AUDIT_START` 及轮次编号、总阶段数、标准计数和去重后的强制命令集以重新运行。
2. **重新阅读 `ROADMAP.md`** — 从原始计划中拉取每个阶段的验收标准。不要信任先前的 VERIFY 摘要。
3. **阶段完整性检查** — 扫描转录：阶段 1..N 中的每个阶段是否都有 `SUPERGOAL_PHASE_DONE` 块？显示任何缺失的。
4. **重新运行聚合的强制命令** 每个一次（构建、类型检查、代码检查、完整测试套件）。显示每个的最后 ~10 行 + 退出代码。任何非零退出 → `AUDIT_GAP`。
5. **抽查可验证标准** — 对于所有阶段的每个验收标准：
   - "File X exists" / "Function Y exported" / "Config key Z set" / "No `console.log` in app code" → 通过 `ls`/`grep`/`cat` 重新检查。
   - "Screenshot showed X" / "Manual smoke test passed" / 其他非确定性检查 → 标记 `trust-prior-verify`，不要重新运行。
5b. **可交付成果检查** — 对于 `ROADMAP.md` 中的每个阶段块，解析 `**Deliverables:**` 项目符号。对于每个命名文件路径或 glob 的项目符号，运行 `bash <run-root>/repo-state.sh deliverable <Baseline ref> "<path>"` — 它检查**完整工作树**（已提交 + 暂存 + 未提交 + 已删除）与基线对比，并单独检测未跟踪的新文件。`missing`（退出 1） → `AUDIT_GAP: phase <N> deliverable "<bullet>" not present`。仓库地面真相 — 捕获 "智能体说完成但未交付"，即使运行从未提交。策略：`references/repo-state-comparison.md`。
6. 打印 `AUDIT_VERIFY` 块：
   - 每阶段状态（DONE 存在或缺失）
   - 每个强制命令的退出代码
   - 每个标准的 `pass | fail | trust-prior-verify` 及证据
   - 步骤 5b 中的 `Deliverables:` 块 — `phase N / "<bullet>": present | missing`
7. **如果有任何缺口：**
   - 打印 `AUDIT_GAPS` 及列表。
   - 编写 `<run-root>/phases/audit-fix-<round>.md` — 一个集中的修复规范，仅针对失败的标准，以原始阶段的 VERIFY 作为成功门，禁止范围蔓延。
   - 内联执行修复规范（同一智能体，同一 `/goal`，与常规阶段相同的每标准 3 次打击协议）。
   - 修复成功：循环回到步骤 1（轮次 + 1）。第 3 轮失败：打印 `AUDIT_HANDOFF`（完整缺口历史 + 建议的下一步），更新 `STATE.md` 为 `BLOCKED`，停止。不要打印 `SUPERGOAL_RUN_COMPLETE`。
8. **如果干净：**
   - 计算 `audit coverage` = `re_verified / (re_verified + trust_prior)` 为百分比（其中 `re_verified` = 标记为 `pass` 的标准 + 标记为 `present` 的可交付成果；`trust_prior` = 标记为 `trust-prior-verify` 的标准）。
   - 打印 `AUDIT_COMPLETE` 及已验证阶段、命令重新运行干净、标准 pass/trust-prior 计数、可交付成果 present/missing 计数和审计覆盖率 %。
   - 打印 `SUPERGOAL_RUN_COMPLETE`。如果 `trust_prior / (re_verified + trust_prior)` > 30%，在前面加上一个诚实横幅：`⚠ Audit coverage: X re-verified, Y trust-prior (Z%). Eyeball UI/UX before merging.` 低于 30%，打印没有警告前缀的普通覆盖率行。

审计是 "每个阶段都通过了自己的自我报告" 与 "最终状态匹配我最初批准的计划" 之间的区别。这就是标准。

### 失败恢复（3 次打击，内置于协议中）

**任何标准的第一次失败：**
1. 打印 `FAILURE_PROBE`（什么失败、尝试了什么、根本原因假设）。
2. 将探测附加到 `STATE.md` 失败日志。
3. **自动重试同一阶段一次**，将探测作为反馈注入。不要前进。

**第二次失败（自动重试也失败）：**
1. 打印 `FAILURE_ESCALATE`。
2. 在 `<run-root>/phases/phase-N.fix.md` 编写一个集中的**修复规范**（仅针对失败的标准，无范围蔓延）。
3. 内联执行修复规范（同一智能体，同一 `/goal` — 无新调度）。成功时，重新运行原始阶段的 VERIFY 块；通过时，前进到 N+1。

**第三次失败（修复规范也失败）：**
1. 打印 `FAILURE_HANDOFF` 及：失败标准、完整探测历史、尝试的三件事、建议的下一步。
2. 更新 `STATE.md`：`Status: BLOCKED`。用户接管。
3. `/goal` 条件将不满足；主机的评估器将继续评估，但智能体应停止尝试并清楚地显示移交。

这自动从脆弱环境、简单拼写错误和遗漏的依赖项中恢复。只有真正的阻塞器才会升级。

### 运行中中断

如果用户在 `/goal` 运行期间发送任何消息，智能体在下一阶段边界暂停，处理消息，并在恢复之前询问。阶段边界在 `SUPERGOAL_PHASE_DONE` 之后和阅读下一阶段规范之前。

---

## 记忆回写规则（由 PROTOCOL.md 引用）

记忆是负载承担的。未来的运行因为过去的运行写下了它们学到的内容而变得更聪明。阶段执行循环的步骤 6 引用这些规则。

**在每个阶段边界**，询问："这个阶段是否显示了未来类似任务的 Supergoal 运行会受益于知道的任何内容？"

值得保存：
- 文档中没有的库 API 怪癖
- 此运行期间确认的用户偏好（"用户接受了没有反对的纯暗色 UI"）
- 项目级事实（"认证存在于 `lib/auth/` 而非 `app/api/auth/`"）
- 失败模式 + 修复（"X 在第一次构建时总是失败；第二次构建有效"）

在检测到的 MEM_DIR 下使用标准 `name` / `description` / `metadata.type` 前置事项编写记忆文件。从 `MEMORY.md` 链接它。打印 `MEMORY_SAVED: <name>` 到转录中。如果此阶段没有什么非显而易见的：打印 `MEMORY_SAVED: none`。

**在最终阶段**，始终编写一个 `project_<slug>.md` 记忆，指向新/更改的项目（位置、技术栈、状态、ROADMAP 链接）。保证同一项目的未来 Supergoal 运行从最新状态开始。

**永远不要保存：** 秘密、瞬态任务细节、临时状态。标准是 "对未来运行有用。" 有疑问时，跳过。

---

## 操作原则（每次运行阅读）

- **一个 `/goal`，简短条件。** `/goal` 接受结束状态，而非任务正文。长内容存在于智能体从磁盘读取的文件中。这在 Claude Code 和 Codex 上都是自然形状。
- **无摩擦是目标。** 记忆 + 提示 + 侦察应回答大多数问题。描述良好的任务上零澄清问题是一个胜利。
- **适应可用工具。** 检测可用的内容（Context7、WebSearch、MCP、skill）。使用可用的；没有它优雅降级。永远不要硬要求可能不存在的工具。
- **记忆是负载承担的。** 在阶段 0 预加载，在阶段 1 显示为 "Applied from memory: …"，在每个阶段边界回写。
- **"完美" 不是停止条件 — 标准才是。** 将每个 "perfect" 转化为可观察的、可证伪的标准。
- **两个人工关卡，不再更多。** 澄清缺口（阶段 1 — 为 greenfield 走完整类别检查清单，每批最多 4 个，直到所有材料信息收集完毕；brownfield 通常为零）和计划审查（阶段 6）。之间和之后，自主。
- **循环自我愈合。** 自动重试一次，然后编写修复规范并内联执行，然后升级。不要在第一次失败时停止。
- **评估器只看到转录。** 阶段规范要求智能体将其合同 — START、命令、证据、VERIFY、DONE — 显示到对话中，而非仅仅指向文件。
- **每个阶段在精神上都是独立可交付的。** 如果阶段 3 不能自行构建/测试，切片是错误的。
- **Polish & Harden 阶段是强制性的。** 这就是 "every aspect is perfect" 的执行方式。

---

## 何时偏离工作流

- **非常小的任务**（< 1 小时的工作，单个文件）：告诉用户这不需要 Supergoal，建议直接执行。不要强制使用机器。
- **用户在接收期间反对阶段**：折叠、重新规划、继续。
- **运行中中断**：如果用户停止运行并请求更改，更新受影响的 `<run-root>/phases/phase-N.md` 规范，在其上运行 `validate-phase.sh`，然后要求用户恢复（他们可以重新调度相同的 `/goal` 或只是说 "continue"）。不需要重新启动阶段 1。

---

## 参考文件

- `references/planning-depth.md` — 什么使计划足够深入以值得 "Super"
- `references/phase-design.md` — 如何切片自动链式清洁的阶段
- `references/goal-format.md` — Claude Code + Codex 上的 `/goal` 是什么，Supergoal 的单个 `/goal` 形状，所需的转录块

## 脚本

- `scripts/detect-stack.sh` — 识别语言、包管理器、框架、构建/测试/代码检查命令（brownfield）
- `scripts/detect-env.sh` — greenfield 环境侦察
- `scripts/summarize-repo.sh` — 压缩的仓库地图（brownfield）
- `scripts/validate-phase.sh` — 检查阶段规范是否具有所需的 SUPERGOAL_PHASE_START 标记和非空的验收标准部分

## 模板

- `templates/ROADMAP.md` — 带依赖项的阶段计划
- `templates/STATE.md` — 实时进度文件
- `templates/phase-goal.txt` — 阶段规范骨架（工作、标准、证据、强制命令）
- `templates/PROTOCOL.md` — 阶段执行循环、失败恢复、记忆回写（在调度时复制到 `<run-root>/PROTOCOL.md`，`{{RUN_ROOT}}` 替换为运行根）
