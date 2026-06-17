# 仓库状态比较 —— 唯一策略

无论是**最终审计的可交付物检查**还是**每阶段的整洁度检查**，都问同一个问题：*自运行开始以来，这个仓库发生了什么变化？* 这是唯一的、规范的答案。其他所有文档（PROTOCOL.md、SKILL.md、goal-format.md、phase-design.md）都引用它。

## 陷阱：`git diff <baseline>..HEAD`

两点范围比较的是两个**提交**。自主运行的 supergoal 经常将工作保留为**未提交**状态 —— 暂存、未暂存，或全新的未跟踪文件。对于未提交的运行，`git diff <baseline>..HEAD` 是**空的**：

- 可交付物检查会将已发布的文件报告为"缺失"；并且
- 整洁度 grep 会报告"0 个调试打印 / 0 个 TODO / 0 个死导入"，无论实际写了什么。

基线（`Baseline ref:` 在 `<run-root>/STATE.md` 中）在阶段 7 分派时捕获，在任何阶段运行之前。到完成时，工作树 —— 不仅仅是 `HEAD` —— 保存了结果。因此比较必须是**基线 → 工作树**，而不是**基线 → HEAD**。

## 策略：完整工作树状态与基线比较

| 内容 | 方式 | 捕获 |
|------|------|------|
| 跟踪的更改 | `git diff <baseline>`（单个修订版 —— **不**带 `..HEAD`） | 已提交、已暂存、未暂存，**以及**已删除的跟踪文件 |
| 未跟踪的文件 | `git ls-files --others --exclude-standard` | 从未 `git add` 过的全新可交付物 |
| 无效/不可用的基线 | 文件系统存在性检查（`-e`、`git ls-files`） | `no-git` 哨兵值、无效 sha 或非仓库目录 |

`git diff <baseline>`（单个修订版参数）将**工作树**与基线提交进行比较，因此它已经包含了暂存 + 未暂存的更改*以及*基线之后的任何提交。未跟踪文件在 diff 中不可见，因此它们被**单独**且**有意地**检测。当基线无法解析为提交时，每个检查都会降级为"该路径现在是否存在？" —— 覆盖范围降至仅存在性检查，审计应诚实地报告这一点。

**被忽略的文件被有意排除在未跟踪检测之外。** `--exclude-standard` 遵守 `.gitignore`，因此 `.gitignore` 的文件*不会*被报告为未跟踪的可交付物，其内容也*不会*通过 `added-lines` 被送入整洁度 grep。这是有意为之 —— 被忽略的路径通常是临时的构建输出或日志，不是发布产物。值得注意的两个后果：(a) 被忽略的可交付物仍然通过存在性回退读取为 `present`（它存在于磁盘上），只是不会被标记为 `untracked new file`；(b) 仅存在于被忽略文件中的调试输出会逃脱整洁度计数 —— 如果一个阶段合理地发布了此类输出并希望它被检查，在阶段规范中声明 `Cleanliness override:` 而不是依赖 grep。

## 实现：`scripts/repo-state.sh`

不要手写 git 咒语 —— 单修订版与范围的区分正是此脚本要防止的错误。使用这个辅助脚本，它封装了上面的表格，并且从不修改仓库或索引。在阶段 7，它被复制到 `PROTOCOL.md` 旁边，进入 `<run-root>/`（本次运行的命名空间产物目录，例如 `.supergoal/add-dark-mode-Ab3Kx9`），因此 `/goal` 会话将其作为 `bash <run-root>/repo-state.sh` 调用。

```
bash <run-root>/repo-state.sh deliverable   <baseline> <path>
    -> "present — <evidence>" (exit 0) | "missing" (exit 1)
       evidence 区分：与基线相比已更改 / 未跟踪的新文件 /
       存在但未更改 / 基线不可用

bash <run-root>/repo-state.sh changed-files <baseline>
    -> 自基线以来更改的换行分隔路径（跟踪的 + 未跟踪的 + 删除的）

bash <run-root>/repo-state.sh added-lines   <baseline>
    -> 自基线以来每条添加/新行：跟踪 diff 的 '+' 行加上
       每个未跟踪文件的完整内容。通过管道传给 grep 进行整洁度计数。
```

路径参数需要加引号 —— 可交付物路径可能包含空格。

### 审计可交付物检查

对于每个命名路径/全局模式的 `**Deliverables:**` 要点：

```
bash <run-root>/repo-state.sh deliverable "$(baseline)" "<path>"
```

`missing`（退出码 1）→ `AUDIT_GAP: phase <N> deliverable "<bullet>" not present in working tree or diff`。

### 每阶段整洁度检查

```
bash <run-root>/repo-state.sh added-lines "$(baseline)" > /tmp/sg-added
grep -cE 'console\.log|console\.error' /tmp/sg-added   # JS/TS 调试打印（按技术栈调整）
grep -cE '\b(TODO|FIXME|XXX)\b'        /tmp/sg-added   # 会话中添加的 TODO/FIXME
# 死导入：检查添加的导入行在其文件中的使用情况
```

因为 `added-lines` 包含未跟踪文件的完整内容，所以全新创建的、从未提交的文件中的调试打印也会被捕获 —— 这是旧的 `..HEAD` grep 完全遗漏的情况。

## 向后兼容性

转录标记（`SUPERGOAL_PHASE_VERIFY` 整洁度部分、`AUDIT_VERIFY` `Deliverables:` 块、`AUDIT_GAP`、`AUDIT_COMPLETE`）和 3 次违规语义保持不变。只有*真相来源*从提交范围转移到了完整工作树，并添加了未跟踪检测。一个仅存在但未更改的可交付物仍然读取为 `present`，与旧的 `ls`/`git ls-files` 回退完全相同。

## 行尾（跨平台）

`repo-state.sh` 和所有其他 `*.sh` 通过 `.gitattributes`（`*.sh text eol=lf`）强制使用 LF。在 Windows 上，`core.autocrlf=true` 会导致 CRLF shebang（`#!/usr/bin/env bash␍`）产生"bad interpreter"失败，因此这些脚本必须强制使用 LF。`eol=lf` 按路径覆盖 `core.autocrlf`，所以无论用户的全局 git 配置如何，消费者都能获得 LF。
