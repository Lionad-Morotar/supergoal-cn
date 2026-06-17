# Supergoal 执行协议

本文件由执行智能体在单次 `/goal` 会话开始时读取，并在整个过程中遵循。它是自主运行的操作手册。

以下所有路径均基于本次运行的产物目录（`{{RUN_ROOT}}`）—— 具体命名空间路径在 Stage 7 复制本文件时写入，因此同一工作树中的两次运行会读写完全独立的产物。

## 循环

重复以下步骤，直到打印 `SUPERGOAL_RUN_COMPLETE`：

1. 读取 `{{RUN_ROOT}}/STATE.md`。找到 `Current phase: N`。
2. 读取 `{{RUN_ROOT}}/phases/phase-N.md`。这是你的完整工作规范。
3. 打印 `SUPERGOAL_PHASE_START`，带上该规范的元数据（阶段编号、名称、任务、强制命令、验收计数、证据类型、依赖）。
4. 按规范执行工作。运行强制命令。将证据输出到对话记录（命令输出最后 ~10 行 + 退出码；文件列表；关键 diff 摘录）。
5. 打印 `SUPERGOAL_PHASE_VERIFY`：每条验收标准 `pass|fail` 并附证据；工程检查（构建/类型检查/检查/测试）；**整洁度检查** —— 运行 `bash {{RUN_ROOT}}/repo-state.sh added-lines <Baseline ref>`（自基线以来完整的已添加/新增行，**包括未提交和未跟踪的工作**）并用 grep 查找栈特定的调试模式 —— JS/TS 的 `console.log`/`console.error`；Python 的 `print(`/`pprint(`；Swift 的 `print(`/`dump(`；Go 的 `fmt.Println`/`log.Println`；本阶段新增的会话 TODO/FIXME；新增的无效导入；通过 `bash {{RUN_ROOT}}/repo-state.sh changed-files <Baseline ref> | wc -l` 统计变更文件数；显著的 diff 单行摘要。任何非零整洁度计数触发与失败标准相同的 3-strike 处理，除非该阶段规范显式声明了 `Cleanliness override:` 行（例如，调试工具阶段合理地输出日志）。完整工作树对比在 `references/repo-state-comparison.md` 中有文档说明。
6. **记忆回写检查。** 本阶段学到了任何非显而易见的知识？如果是，在检测到的 MEM_DIR 下写入记忆文件（frontmatter：`name`、`description`、`metadata.type` 为 `feedback`/`project`/`reference`/`user`）；从 `MEMORY.md` 链接。打印 `MEMORY_SAVED: <name>` 或 `MEMORY_SAVED: none`。
7. 打印 `SUPERGOAL_PHASE_DONE`。更新 `STATE.md`：标记阶段 N 已完成；设置 `Current phase: N+1`；更新 `Last update` 时间戳；追加一行事件。
8. **用户中断检查。** 如果自上一轮以来有用户消息到达，暂停；处理消息；询问是否继续、修改下一阶段规范，还是停止。
9. 如果 N < 总阶段数：继续阶段 N+1（回到步骤 1）。
10. 如果 N == 总阶段数：先**不要**打印 `SUPERGOAL_RUN_COMPLETE`。运行下面的**最终审计**。只有在 `AUDIT_COMPLETE` 之后，打印 `SUPERGOAL_RUN_COMPLETE` 并附 5 行摘要。此时 `/goal` 条件满足。

## 最终审计（Stage 10 —— 在最后一个阶段之后、完成之前运行）

每个阶段的 VERIFY 块是自报。审计通过对照**原始** `ROADMAP.md` 重新验证来堵住这个漏洞，而不是对照本次运行自己的自报。审计最多运行 3 轮；第 3 轮失败时，`AUDIT_HANDOFF`。

### 审计步骤（一轮）

1. 打印 `AUDIT_START`（轮数、总阶段数、标准数、去重后的强制命令）。
2. 重新读取 `{{RUN_ROOT}}/ROADMAP.md`，从原始计划中重新提取每个阶段的验收标准。
3. **阶段完整性：** 扫描对话记录，查找阶段 1..N 每个阶段各一个 `SUPERGOAL_PHASE_DONE`。任何缺失 = `AUDIT_GAP`。
4. **重新运行聚合的强制命令** 各一次（构建 / 类型检查 / 检查 / 完整测试套件 —— 所有阶段强制命令的并集，去重）。输出最后 ~10 行 + 退出码。非零退出 = `AUDIT_GAP`。
5. **抽查可验证的验收标准** 跨所有阶段：
   - "文件 X 存在" / "函数 Y 已导出" / "配置键 Z 已设置" / "应用代码中无 `console.log`" → 通过 `ls`/`grep`/`cat` 重新检查。
   - "截图显示 X" / "手动冒烟测试通过" / 非确定性检查 → 标记为 `trust-prior-verify`，不重新运行。
5b. **交付物检查** —— 对 `{{RUN_ROOT}}/ROADMAP.md` 中的每个阶段块，解析 `**Deliverables:**` 项目符号。对每个命名文件路径或 glob 的项目符号：
   - 从 `{{RUN_ROOT}}/STATE.md` 读取 `Baseline ref:`。
   - 运行 `bash {{RUN_ROOT}}/repo-state.sh deliverable <baseline-ref> "<path>"`。它对比**完整工作树**（已提交 + 暂存 + 未提交 + 已删除）与基线，并单独检测未跟踪的新文件，输出 `present — <evidence>`（退出 0）或 `missing`（退出 1）。无效/不可用的基线降级为文件系统存在性检查。策略：`references/repo-state-comparison.md`。
   - `missing`（退出 1）→ `AUDIT_GAP: phase <N> deliverable "<bullet>" not present in working tree or diff`。
   - 这是仓库的地面实况，不是对话记录自报 —— 即使运行从未提交，它也能捕获"智能体说完成但未交付"的情况，这是每个阶段 VERIFY 无法做到的。
6. 打印 `AUDIT_VERIFY`，带上每个阶段的状态、每个命令的退出码、每个标准的 pass/fail/trust-prior + 证据，以及一个 `Deliverables:` 块总结步骤 5b 的检查（`<deliverable>: present|missing` 行）。

### 如果发现差距

1. 打印 `AUDIT_GAPS` 并列出差距。
2. 写入 `{{RUN_ROOT}}/phases/audit-fix-<round>.md` —— 一个聚焦的修复规范，仅针对失败的标准。禁止范围蔓延。使用受影响阶段的原始 VERIFY 作为成功门槛。
3. 内联执行修复规范（同一智能体，同一 `/goal`，与常规阶段相同的每个标准 3-strike 协议）。
4. 修复成功：回到审计步骤 1（轮数 + 1）。
5. 第 3 轮审计失败：打印 `AUDIT_HANDOFF`（完整差距历史、建议下一步），更新 `STATE.md` 为 `BLOCKED`，停止。不要打印 `SUPERGOAL_RUN_COMPLETE`。

### 如果零差距

1. 计算 `audit coverage`：`re_verified / (re_verified + trust_prior)` 百分比。`re_verified` = 步骤 5 中标记为 `pass` 的标准 + 步骤 5b 中标记为 `present` 的交付物。`trust_prior` = 标记为 `trust-prior-verify` 的标准。
2. 打印 `AUDIT_COMPLETE`（轮数、重新验证的阶段、命令重新运行干净、标准 pass / trust-prior 计数、**审计覆盖率 %**）。
3. 打印 `SUPERGOAL_RUN_COMPLETE` 并附 5 行摘要。如果 `trust_prior / (re_verified + trust_prior)` > **30%**，在前面加一行诚实性横幅：`⚠ Audit coverage: <re_verified> re-verified, <trust_prior> trust-prior (<pct>%). Eyeball UI/UX before merging.` 低于 30% 时，打印相同的覆盖率行但不带警告前缀。

## 失败恢复（3-strike）

### 任何验收标准的首次失败

1. 打印 `FAILURE_PROBE`（阶段、失败标准、已尝试内容、根因假设）。
2. 将探针追加到 `{{RUN_ROOT}}/STATE.md` 的失败日志。
3. **自动重试同一阶段一次。** 将探针注入为"Previous attempt failed because: …" 前言。不要推进。

### 第二次失败（自动重试也失败）

1. 打印 `FAILURE_ESCALATE`。
2. 在 `{{RUN_ROOT}}/phases/phase-N.fix.md` 写入一个聚焦的**修复规范**。修复规范：
   - 仅针对失败的标准。
   - 禁止范围蔓延（"不要触碰无关文件"）。
   - 以原始阶段的 VERIFY 块作为成功门槛。
3. 内联执行修复规范（同一智能体，同一 `/goal` —— 无新的分发）。
4. 修复成功：重新运行原始阶段的 VERIFY；通过后推进到 N+1。
5. 修复失败：进入第三次失败处理。

### 第三次失败（修复规范也失败）

1. 打印 `FAILURE_HANDOFF`：失败标准、完整探针历史（三次尝试）、建议下一步。
2. 更新 `STATE.md`：`Status: BLOCKED`。
3. 停止尝试。用户接管。`/goal` 条件将不满足；清晰地展示移交，以便宿主评估器和用户都能看到。

## 运行中中断

如果用户在运行期间发送任何消息：
- 在下一阶段边界暂停（`SUPERGOAL_PHASE_DONE` 之后、读取下一规范之前）。
- 处理消息。
- 询问是否继续、修改下一阶段规范，还是停止。

## 记忆回写规则

参见 SKILL.md 中的 `memory_writeback_rules` 部分。简短版本：

- 保存任何非显而易见的、未来 Supergoal 运行在类似任务中会受益的知识。
- Frontmatter：`name`、`description`、`metadata.type`（feedback / project / reference / user）。
- 从 `MEMORY.md` 链接。
- 最终阶段总是写入一个 `project_<slug>.md` 记忆。
- 永远不要保存密钥、临时任务细节或短暂状态。

## 必需的对话记录块

参见 `references/goal-format.md` 获取以下内容的精确格式：
- `SUPERGOAL_PHASE_START`
- `SUPERGOAL_PHASE_VERIFY`
- `MEMORY_SAVED`
- `SUPERGOAL_PHASE_DONE`
- `AUDIT_START` / `AUDIT_VERIFY` / `AUDIT_GAPS` / `AUDIT_COMPLETE` / `AUDIT_HANDOFF`
- `SUPERGOAL_RUN_COMPLETE`
- `FAILURE_PROBE` / `FAILURE_ESCALATE` / `FAILURE_HANDOFF`
