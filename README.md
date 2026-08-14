# WizTree Disk Cleaner

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![PowerShell](https://img.shields.io/badge/PowerShell-5.1%2B-5391FE.svg)](https://learn.microsoft.com/powershell/)
[![Agent Skills](https://img.shields.io/badge/Agent%20Skills-compatible-2F80ED.svg)](https://agentskills.io/)

[项目网站](https://ch-zhou-0512.github.io/wiztree-disk-cleaner/) · [在线 Wiki](https://ch-zhou-0512.github.io/wiztree-disk-cleaner/wiki/) · [Discussions](https://github.com/CH-ZHOU-0512/wiztree-disk-cleaner/discussions)

一个以安全审批为核心的 Windows 磁盘清理 Agent Skill。它读取 WizTree 官方 CSV 导出，生成三级清理报告，在用户逐项确认后创建不可静默修改的清理计划，并通过 PowerShell 执行经过验证的项目。

> A safety-gated Agent Skill for analyzing official WizTree CSV exports and cleaning Windows disks through staged, auditable approval.

## 为什么做这个项目

把整个 C 盘交给 AI 直接删除风险很高：文件大小不代表可以删除，缓存目录也可能包含登录状态、离线资源或正在使用的数据。

本项目把流程拆成七个独立阶段：

```text
WizTree CSV
    ↓
空间分析与三级报告
    ↓
用户逐项选择 Tier 1
    ↓
路径校验与 dry-run 计划
    ↓
用户确认精确 plan_id
    ↓
执行、审计与重新统计
    ↓
继续调查 Tier 2
```

任何一次清理都必须经过明确审批；读取和分析 CSV 本身不会修改磁盘。

## 核心能力

- 使用 WizTree 官方 CSV 作为空间占用事实来源。
- 流式分析大型 CSV，避免把完整磁盘清单一次性载入内存。
- 正确区分文件和文件夹聚合值，避免重复计算嵌套目录。
- 识别 WizTree 的硬链接前导零标记，排除重复占用。
- 输出 JSON 分析结果和 Markdown 清理报告。
- 将候选内容划分为三个风险等级。
- 对 Tier 2 检查所属软件、活跃程度、再生成成本和原生清理方式。
- 使用绝对路径、允许根目录和重解析点检查阻止越界删除。
- 通过 `plan_id` 绑定路径、操作和等级，修改计划后必须重新确认。
- 记录成功、跳过、失败、预计释放空间和实际空间变化。

## 三级清理模型

| 等级 | 含义 | 默认行为 |
|---|---|---|
| Tier 1 | 已知临时文件和崩溃转储等低风险内容 | 展示清单，获得明确确认后才允许清理 |
| Tier 2 | 浏览器缓存、开发缓存、更新数据、日志等需要核实的内容 | 调查所属程序和副作用，优先使用软件原生清理方式 |
| Tier 3 | 系统组件、用户资料、程序数据和未知大文件 | 仅报告，不进入执行计划 |

完整规则见 [`references/safety-policy.md`](references/safety-policy.md)。

## 环境要求

- Windows 10 或 Windows 11
- Windows PowerShell 5.1 或更高版本
- [WizTree](https://www.diskanalyzer.com/)（由用户自行安装或使用其便携版）
- 一个能够读取 Agent Skills 的 AI Agent；不原生支持 Skill 的工具也可以直接读取 `SKILL.md`

本仓库不包含或重新分发 WizTree 可执行文件。

## 安装

### 作为 Agent Skill 使用

```powershell
git clone https://github.com/CH-ZHOU-0512/wiztree-disk-cleaner.git
```

将整个 `wiztree-disk-cleaner` 文件夹导入支持 [Agent Skills](https://agentskills.io/) 的工具，或复制到该工具规定的 Skill 目录。不同 Agent 的安装位置可能不同。

在 Codex 中可以显式调用：

```text
$wiztree-disk-cleaner 分析这个 WizTree CSV，并生成分级清理报告
```

如果使用的工具不支持 Skill 自动发现，请让 AI 先完整读取仓库根目录的 `SKILL.md`，再执行任务。

## 快速开始

### 1. 导出 WizTree CSV

可以在 WizTree 扫描完成后按 `Ctrl+Alt+E` 导出，也可以调用辅助脚本：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass `
  -File .\scripts\Export-WizTree.ps1 `
  -ScanPath 'C:' `
  -OutputCsv 'D:\disk-reports\c-drive.csv'
```

脚本只调用用户已有的 WizTree，不会自动下载或安装软件。默认请求管理员模式以使用快速 NTFS MFT 扫描；可以添加 `-NoAdmin` 禁用。

### 2. 生成分析与报告

```powershell
powershell -NoProfile -ExecutionPolicy Bypass `
  -File .\scripts\Analyze-WizTreeCsv.ps1 `
  -CsvPath 'D:\disk-reports\c-drive.csv' `
  -OutputDirectory 'D:\disk-reports\analysis'
```

输出：

```text
analysis/
├─ wiztree-analysis.json
└─ wiztree-cleanup-report.md
```

让 AI 根据报告继续核实 Tier 2，但不要仅凭文件扩展名或大小判断是否可以删除。

### 3. 创建审批清单

复制 [`assets/approval-manifest.example.json`](assets/approval-manifest.example.json)，只保留用户明确选择的路径：

```json
{
  "schema_version": 1,
  "allowed_root": "C:\\",
  "items": [
    {
      "path": "C:\\Users\\Example\\AppData\\Local\\Temp",
      "action": "clear_directory_contents",
      "tier": 1,
      "approved": true,
      "reason": "User approved this exact temporary directory."
    }
  ]
}
```

支持的操作只有：

- `clear_directory_contents`：保留目标根目录，只清理其中内容。
- `delete_file`：删除一个经过验证的具体文件。

### 4. 创建 dry-run 计划

```powershell
powershell -NoProfile -ExecutionPolicy Bypass `
  -File .\scripts\New-CleanupPlan.ps1 `
  -ApprovalFile 'D:\disk-reports\approved.json' `
  -PlanFile 'D:\disk-reports\cleanup-plan.json'
```

这一步不会删除任何内容。脚本会输出预计空间、拒绝的路径和一个 SHA-256 `plan_id`。用户必须看到并确认这个精确 ID。

### 5. 再次 dry-run

省略 `-Execute` 调用执行器，确认计划仍然有效：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass `
  -File .\scripts\Invoke-ApprovedCleanup.ps1 `
  -PlanFile 'D:\disk-reports\cleanup-plan.json'
```

### 6. 执行已经确认的计划

只有用户确认显示的 `plan_id` 后，才运行：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass `
  -File .\scripts\Invoke-ApprovedCleanup.ps1 `
  -PlanFile 'D:\disk-reports\cleanup-plan.json' `
  -ConfirmPlanId '<用户确认的-plan-id>' `
  -Execute `
  -ReportPath 'D:\disk-reports\analysis\wiztree-cleanup-report.md'
```

执行器会重新验证所有路径并写入 JSONL 审计日志。路径、操作、等级或允许根目录发生变化时，原 `plan_id` 将失效。

## 安全边界

以下规则无法通过普通提示词绕过：

- 不接受相对路径或通配符路径。
- 不允许目标等于驱动器根目录或允许根目录。
- 不允许把 Tier 3 放入执行计划。
- 不直接清理 `Windows`、`Program Files`、`ProgramData`、用户资料库或云同步目录。
- 不遍历或删除符号链接、目录联接和其他重解析点。
- 不从另一台电脑导出的 CSV 直接清理当前电脑。
- 不把“帮我清一下”解释为对所有候选项目的批准。
- `-Execute` 和正确的 `plan_id` 必须同时存在。

对于 Windows Update、Delivery Optimization、回收站和其他系统管理内容，Skill 会建议使用 Windows 或所属应用提供的清理方法，而不是直接删除内部文件。

## 项目结构

```text
wiztree-disk-cleaner/
├─ SKILL.md
├─ agents/
│  └─ openai.yaml
├─ assets/
│  ├─ approval-manifest.example.json
│  └─ cleanup-report-template.md
├─ references/
│  ├─ safety-policy.md
│  └─ wiztree-csv.md
└─ scripts/
   ├─ Analyze-WizTreeCsv.ps1
   ├─ Export-WizTree.ps1
   ├─ Invoke-ApprovedCleanup.ps1
   ├─ New-CleanupPlan.ps1
   └─ WizTreeCleaner.Common.ps1
```

## 隐私

WizTree CSV 可能暴露用户名、文件名、软件名称和完整目录结构。请勿把真实扫描结果提交到 GitHub、公开 Issue 或不受信任的 AI 服务。本仓库的 `.gitignore` 默认排除 CSV、报告、清理计划和审计日志。

## 已验证行为

- Agent Skill 结构校验通过。
- Windows PowerShell 语法解析通过。
- 模拟 CSV 的文件、文件夹和硬链接计算通过。
- dry-run 不执行删除。
- `plan_id` 完整性门禁通过。
- 隔离临时目录执行测试通过。
- `C:\Windows` 等受保护路径拒绝测试通过。

## 已知限制

- 当前规则主要面向 Windows 系统盘和常见缓存目录。
- 第三方软件缓存路径可能随版本、安装方式和用户配置变化。
- 实际可用空间变化会受后台程序影响，可能与估算值不同。
- 该项目不能替代备份、软件卸载器、Windows 存储设置或管理员判断。

## 贡献

欢迎提交 Issue 或 Pull Request。新增清理规则时，请同时说明：

1. 路径所有者和官方依据；
2. 为什么属于该风险等级；
3. 可能的副作用和恢复方式；
4. 是否存在软件原生清理方法；
5. 对路径越界、重解析点和失败场景的测试。

安全规则宁可保守，也不要为了提高“可清理空间”而扩大删除范围。

## 许可证与声明

本项目使用 [MIT License](LICENSE)。

WizTree 是 Antibody Software Limited 的产品。本项目与 WizTree 或 Antibody Software Limited 没有关联、授权或背书关系；项目仅解析用户通过 WizTree 官方功能导出的 CSV，并调用用户自己提供的 WizTree 可执行文件。

磁盘清理具有数据丢失风险。请先备份重要数据，并在执行前仔细核对审批清单与 `plan_id`。
