# WizTree Disk Cleaner Wiki

WizTree Disk Cleaner 是一个面向 Windows 的开放 Agent Skill：使用 WizTree 官方 CSV 作为事实来源，让 AI 分析空间占用，同时用确定性脚本约束审批与删除。

> 核心原则：**先审计，再清理；只删除用户明确批准的内容。**

## 从这里开始

- [快速开始](Getting-Started)：安装、导出 CSV、生成第一份报告。
- [安全模型](Safety-Model)：三级风险、路径规则和不可绕过的门禁。
- [完整清理工作流](Cleanup-Workflow)：从分析到执行、复查的七个阶段。
- [WizTree CSV 格式](CSV-Format)：字段语义、硬链接和目录聚合规则。
- [故障排查](Troubleshooting)：常见错误、权限问题和恢复建议。
- [贡献指南](Contributing)：如何安全地新增规则或修复脚本。

## 适用范围

这个 Skill 适合：

- C 盘空间不足，需要知道大空间去了哪里；
- 希望 AI 辅助判断缓存、日志和软件数据；
- 需要把“分析—审批—执行—复查”固定为可复用流程；
- 希望把每次清理记录在 Markdown、JSON 和 JSONL 中；
- 需要对 AI 的删除权限设置不可绕过的技术边界。

它不替代：

- 数据备份；
- Windows 存储设置或磁盘清理；
- 软件自带的卸载器和缓存管理；
- 对业务数据、虚拟磁盘、数据库和项目文件的人工判断。

## 最短使用路径

1. 用 WizTree 扫描目标盘并导出 CSV。
2. 让 Agent 加载仓库根目录的 `SKILL.md`。
3. 运行 `Analyze-WizTreeCsv.ps1` 生成 JSON 与 Markdown。
4. 审阅 Tier 1；不要直接把全部候选视为已批准。
5. 用审批清单生成 dry-run 计划并展示 `plan_id`。
6. 用户确认精确 `plan_id` 后才添加 `-Execute`。
7. 查看审计日志，重新扫描并继续调查 Tier 2。

## 重要提醒

WizTree CSV 会包含完整路径、用户名、软件名称和文件名。不要把真实扫描结果上传到公开仓库、Issue 或 Discussion。

## 相关链接

- [项目网站](https://ch-zhou-0512.github.io/wiztree-disk-cleaner/)
- [GitHub 仓库](https://github.com/CH-ZHOU-0512/wiztree-disk-cleaner)
- [Discussions](https://github.com/CH-ZHOU-0512/wiztree-disk-cleaner/discussions)
- [WizTree 官方网站](https://www.diskanalyzer.com/)
