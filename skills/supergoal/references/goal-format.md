# `/goal` 格式参考

## `/goal` 到底是什么

`/goal <终态条件>` 是 Claude Code 和 Codex（Codex CLI）中都可用的宿主斜杠命令（host slash command）。它**不是**任务描述，而是一个**可衡量的终态条件**，一个快速评估器在每次智能体（agent）回合后检查该条件是否成立。智能体持续工作——运行工具、编辑文件——直到条件满足，控制权才返回给用户。

关键含义：

1. **条件要简短。** 在 `/goal` 参数中塞入冗长的任务正文是错误的写法。长内容应放在智能体从磁盘读取的文件中。
2. **评估器只能看到对话记录（transcript）。** 条件必须按照智能体自身输出就能证明的方式措辞（"X 已打印"、"Y 退出码已显示"、"Z 文件数量已报告"）。评估器不会独立运行工具或读取文件。
3. **宿主行为：**
   - **Claude Code**：一个轻量快速模型（Haiku）每回合检查条件；"否" → 继续，并给出原因作为指导；"是" → 清除目标，返回控制权。
   - **Codex**：自动延续循环（auto-continuation loop）将目标驱动到终止状态（complete / budget_limited / paused / cleared）。五个子命令：`/goal <objective>`、`/goal`（状态）、`/goal pause`、`/goal resume`、`/goal clear`。

## Supergoal 的单 `/goal` 形态

Supergoal 每次运行使用**一个** `/goal`，由用户在第 7 阶段结束时调度。斜杠命令在 Claude Code 和 Codex 上都只能由用户输入触发——规划器（planner）无法在自己的消息文本中触发 `/goal`。第 7 阶段的工作是将所有阶段规格写入磁盘，然后打印一个可复制的 `/goal` 代码块。用户粘贴一次；从此运行变为自主执行。

条件是（`<run-root>` 是本次运行的命名空间产物目录，例如 `.supergoal/add-dark-mode-Ab3Kx9`；规划器在打印代码块前替换为具体路径，因此粘贴的行携带真实目录——绝不使用占位符）：

```
Execute all phases of <run-root>/ROADMAP.md sequentially.
Read <run-root>/phases/phase-N.md for each phase; do the work;
run mandatory commands; print SUPERGOAL_PHASE_VERIFY then
SUPERGOAL_PHASE_DONE for each phase; follow the failure-recovery
protocol in <run-root>/PROTOCOL.md if any criterion fails. After
the last phase, run the FINAL AUDIT in <run-root>/PROTOCOL.md (re-verify
against <run-root>/ROADMAP.md; re-run aggregated mandatory commands;
spot-check criteria; on gaps, write <run-root>/phases/audit-fix-<round>.md
and execute inline). Only after AUDIT_COMPLETE, print
SUPERGOAL_RUN_COMPLETE.

Done when SUPERGOAL_RUN_COMPLETE appears in the transcript with
one SUPERGOAL_PHASE_DONE per phase, AUDIT_COMPLETE printed before
SUPERGOAL_RUN_COMPLETE, and no FAILURE_HANDOFF or AUDIT_HANDOFF
this run.
```

这在两个宿主上都有效。没有逐阶段的 `/goal` 调度，也没有跨会话链——一旦激活，单个 `/goal` 会话读取 PROTOCOL.md，遍历每个阶段规格，运行最终审计，仅在审计通过后才完成。

## 必需的对话记录块（Supergoal 专用）

阶段规格和 PROTOCOL.md 要求智能体在执行期间打印这些命名块。它们是人类可读评估器（你，正在观看）和宿主评估器都依赖的内容。

### `SUPERGOAL_PHASE_START`（每阶段一次，执行开始时）

```
SUPERGOAL_PHASE_START
Phase: <N> of <total> — <name>
Task: <one-line from ROADMAP.md>
Type: <greenfield|brownfield|bugfix|refactor|ui>
Mandatory commands: <comma-separated list>
Acceptance criteria: <count>
Evidence required: <comma-separated types>
Depends on phases: <list, or "none">
```

### `SUPERGOAL_PHASE_VERIFY`（每阶段一次，DONE 之前）

```
SUPERGOAL_PHASE_VERIFY
Acceptance:
- <criterion 1>: <pass|fail> — <evidence>
- <criterion 2>: <pass|fail> — <evidence>
...
Engineering:
- build: <pass|fail>
- typecheck: <pass|fail>
- lint: <pass|fail|pre-existing>
- tests: <pass|fail|N pre-existing>
Cleanliness (grep `repo-state.sh added-lines` vs Baseline ref — incl. uncommitted + untracked; non-zero unless phase spec sets "Cleanliness override:"):
- debug prints added (console.log / print / etc.): <count>
- session TODO/FIXME added: <count>
- dead imports added: <count>
Files changed: <count>
Notable diffs:
- <file>: <one-line summary>
```

### `MEMORY_SAVED`（每阶段一次，VERIFY 与 DONE 之间）

```
MEMORY_SAVED: <memory-name>     (or "none — nothing non-obvious this phase")
```

### `SUPERGOAL_PHASE_DONE`（每阶段一次，阶段最终块）

```
SUPERGOAL_PHASE_DONE
Phase <N> complete. STATE.md updated.
```

### `AUDIT_START`（每轮审计一次，最后一个阶段之后）

```
AUDIT_START
Round: <1|2|3>
Phases to verify: <N>
Criteria to re-check: <count>
Commands to re-run: <comma-separated, deduplicated set>
```

### `AUDIT_VERIFY`（每轮审计一次，重新检查完成后）

```
AUDIT_VERIFY
Per-phase completeness:
- Phase 1: <DONE present | DONE missing>
- Phase 2: ...
Re-run mandatory commands:
- <cmd>: exit <code> — <last line>
- ...
Acceptance criteria spot-check:
- Phase 1 / "<criterion>": <pass | fail | trust-prior-verify> — <evidence>
- ...
Deliverables (complete-working-tree check vs Baseline ref via repo-state.sh):
- Phase 1 / "<deliverable bullet>": <present | missing> — <repo-state.sh deliverable evidence>
- Phase 2 / "<deliverable bullet>": <present | missing> — <evidence>
- ...
Summary: <pass count> pass, <fail count> fail, <trust count> trust-prior, <missing count> deliverable-gaps
```

### `AUDIT_GAPS`（仅当本轮发现差距时）

```
AUDIT_GAPS
Round: <N>
Gaps:
- <gap 1>: <details>
- <gap 2>: <details>
Writing fix spec at <run-root>/phases/audit-fix-<N>.md, executing inline.
```

### `AUDIT_COMPLETE`（零差距——在 SUPERGOAL_RUN_COMPLETE 之前发出）

```
AUDIT_COMPLETE
Rounds: <N>
Phases re-verified: <count>
Commands re-run clean: <count>
Acceptance criteria: <pass count> pass / <0> fail / <trust count> trust-prior
Deliverables: <present count> present / <0> missing
Audit coverage: <re_verified> re-verified / <trust> trust-prior (<pct>%)
```

### `AUDIT_HANDOFF`（3 轮审计全部失败——停止）

```
AUDIT_HANDOFF
Round: 3
Persistent gaps:
- <gap>
- ...
Three audit rounds attempted; fix specs at <run-root>/phases/audit-fix-{1,2,3}.md
Suggested next move: <one line>
STATE.md updated to BLOCKED.
```

### `SUPERGOAL_RUN_COMPLETE`（一次，在 AUDIT_COMPLETE 之后）

```
SUPERGOAL_RUN_COMPLETE
[⚠ Audit coverage: <re_verified> re-verified, <trust_prior> trust-prior (<pct>%). Eyeball UI/UX before merging.]   ← only when trust-prior fraction > 30%
Audit coverage: <re_verified> re-verified, <trust_prior> trust-prior (<pct>%).
All <N> phases complete. Audit passed in <rounds> round(s).
Summary: <5 lines max — what shipped, what changed, what to verify manually>
```

第一个横幅**仅在** trust-prior 超过总检查数的 30% 时打印。低于 30% 时，只出现普通的 `Audit coverage:` 行——同样的诚实，没有虚假警报。

## 失败块（由恢复协议使用）

### `FAILURE_PROBE`（首次失败）

```
FAILURE_PROBE
Phase: <N> — <name>
Failed criterion: <text>
Tried: <what was attempted>
Hypothesis: <root cause guess>
Next: auto-retry with probe injected
```

### `FAILURE_ESCALATE`（第二次失败——修复规格）

```
FAILURE_ESCALATE
Phase: <N> — <name>
Failed criterion: <text>
Retry probe history:
  attempt 1: <summary>
  attempt 2: <summary>
Writing fix spec at <run-root>/phases/phase-<N>.fix.md
```

### `FAILURE_HANDOFF`（第三次失败——停止）

```
FAILURE_HANDOFF
Phase: <N> — <name>
Failed criterion: <text>
Three attempts tried:
  1. <summary>
  2. <summary>
  3. <fix spec summary>
Suggested next move: <one line>
STATE.md updated to BLOCKED. User intervention required.
```

## 反模式

- **不要把长任务内容塞进 `/goal` 参数。** 使用简短条件；将工作放入文件。
- **不要让条件成为评估器无法从对话记录验证的内容。** "测试通过" 是错误的（评估器无法运行测试）；"`SUPERGOAL_PHASE_DONE` 已为所有阶段打印" 是正确的。
- **不要跨会话链式调用 `/goal` 命令。** 一次运行 = 一个 `/goal`。智能体在该会话内部循环。
- **不要为了节省空间而跳过证据。** 文件没有字符预算——要详尽。
