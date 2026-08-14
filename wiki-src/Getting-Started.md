# 快速开始

本页帮助你从零生成第一份磁盘清理报告。完成本页不会删除任何文件。

## 1. 准备环境

需要：

- Windows 10 或 Windows 11；
- Windows PowerShell 5.1 或更高版本；
- 用户自行安装或下载的 WizTree；
- 支持 Agent Skills 的 AI 工具，或能够完整读取 `SKILL.md` 的 Agent。

克隆仓库：

```powershell
git clone https://github.com/CH-ZHOU-0512/wiztree-disk-cleaner.git
Set-Location .\wiztree-disk-cleaner
```

## 2. 加载 Skill

在支持 Agent Skills 的工具中导入整个仓库目录。以 Codex 为例，可以显式调用：

```text
$wiztree-disk-cleaner 分析我的 C 盘 WizTree CSV，先只生成报告，不做清理
```

如果工具不能自动发现 Skill，请要求它先完整读取根目录的 `SKILL.md`，再继续。

## 3. 导出 CSV

### 图形界面

1. 打开 WizTree。
2. 扫描 `C:`。
3. 确保导出包含文件和文件夹，且没有意外的筛选条件。
4. 按 `Ctrl+Alt+E` 导出 CSV。

### PowerShell 辅助脚本

```powershell
powershell -NoProfile -ExecutionPolicy Bypass `
  -File .\scripts\Export-WizTree.ps1 `
  -ScanPath 'C:' `
  -OutputCsv 'D:\disk-reports\c-drive.csv'
```

如果不希望出现管理员权限请求，添加 `-NoAdmin`。非管理员模式通常扫描更慢。

## 4. 生成分析报告

```powershell
powershell -NoProfile -ExecutionPolicy Bypass `
  -File .\scripts\Analyze-WizTreeCsv.ps1 `
  -CsvPath 'D:\disk-reports\c-drive.csv' `
  -OutputDirectory 'D:\disk-reports\analysis'
```

输出文件：

- `wiztree-analysis.json`：机器可读的统计与候选分组；
- `wiztree-cleanup-report.md`：用户可读的三级清理报告。

## 5. 审阅第一份报告

重点检查：

- CSV 是否来自当前电脑和当前磁盘状态；
- Tier 1 的根路径是否准确；
- 是否存在仍在使用或不断变化的文件；
- 大文件是否属于用户工作成果；
- Tier 2 是否有软件原生清理方法。

此时不要创建 `-Execute` 命令。下一步请阅读[完整清理工作流](Cleanup-Workflow)。

## 常见第一条提示词

```text
使用 wiztree-disk-cleaner：读取 D:\disk-reports\c-drive.csv，生成报告；
先核实 Tier 1 的确切路径和预计空间，不要删除任何内容。
```
