# 完整清理工作流

## 阶段 1：获取当前 CSV

优先使用当前电脑、当前时刻导出的 WizTree CSV。记录：

- 绝对路径；
- 文件修改时间；
- 扫描的驱动器；
- 是否使用过滤器；
- 是否包含文件和文件夹。

来自另一台电脑的 CSV 只能分析，不能直接用于本机清理。

## 阶段 2：生成第一份报告

运行 `Analyze-WizTreeCsv.ps1`。脚本会流式读取 CSV，并输出：

- 文件、目录和硬链接行数；
- 根据文件行计算的有效分配空间；
- 最大文件和目录；
- Tier 1、Tier 2 候选分组；
- Tier 3 大空间证据。

## 阶段 3：调查 Tier 2

针对每个有意义的候选，记录：

| 字段 | 需要回答的问题 |
|---|---|
| 所有者 | 哪个软件或 Windows 组件创建它？ |
| 活跃度 | 最近何时修改？是否仍在变化？ |
| 再生成成本 | 删除后要下载、编译或登录吗？ |
| 原生方法 | 软件是否提供清理按钮或命令？ |
| 恢复方式 | 是否有备份、回收站或重新生成路径？ |
| 建议 | 保留、清理一部分、全部清理，还是迁移？ |

## 阶段 4：逐项审批

从 `assets/approval-manifest.example.json` 创建清单。每项必须包含：

- 精确路径；
- `clear_directory_contents` 或 `delete_file`；
- Tier 1 或 Tier 2；
- `approved: true`；
- 人类可以理解的原因。

不要把报告中的所有复选框默认选中。

## 阶段 5：创建 dry-run 计划

```powershell
powershell -NoProfile -ExecutionPolicy Bypass `
  -File .\scripts\New-CleanupPlan.ps1 `
  -ApprovalFile 'D:\disk-reports\approved.json' `
  -PlanFile 'D:\disk-reports\cleanup-plan.json'
```

脚本会：

1. 规范化路径；
2. 拒绝范围错误和受保护类别；
3. 估算字节；
4. 输出 plan ID；
5. 明确说明尚未删除内容。

如果有一项被拒绝，不会生成部分执行计划。先修正或移除拒绝项，再重新生成。

## 阶段 6：确认并执行

先省略 `-Execute` 再次 dry-run：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass `
  -File .\scripts\Invoke-ApprovedCleanup.ps1 `
  -PlanFile 'D:\disk-reports\cleanup-plan.json'
```

把显示的路径、总空间和 `plan_id` 展示给用户。用户确认精确 ID 后：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass `
  -File .\scripts\Invoke-ApprovedCleanup.ps1 `
  -PlanFile 'D:\disk-reports\cleanup-plan.json' `
  -ConfirmPlanId '<confirmed-plan-id>' `
  -Execute
```

## 阶段 7：复查

执行完成后：

1. 查看结果 JSON；
2. 查看 JSONL 审计日志；
3. 将成功、跳过、失败写回 Markdown；
4. 区分“预计删除字节”和“实际可用空间变化”；
5. 重新导出 WizTree CSV；
6. 再决定是否进入 Tier 2 下一轮。

后台程序会同时写入磁盘，所以实际可用空间变化不一定等于删除文件大小。
