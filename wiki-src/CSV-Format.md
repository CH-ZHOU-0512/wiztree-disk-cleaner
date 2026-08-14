# WizTree CSV 格式

本项目依据 WizTree 官方 CSV 导出格式解析数据。

## 基础列

```text
File Name, Size, Allocated, Modified, Attributes, Files, Folders
```

脚本按列名读取，因此允许新版本附加额外列。

## 文件和目录

- 目录的 `File Name` 以反斜杠 `\` 结尾。
- 目录的 `Size` 和 `Allocated` 包含其所有子项。
- 文件行描述单个文件。

不能把所有目录的 `Allocated` 相加，因为父目录和子目录会重复计算同一批文件。本项目使用文件行计算有效总空间，目录行只用于排名和上下文。

## 硬链接

WizTree 会在非零 `Allocated` 数字前添加一个前导零，表示该文件是硬链接，不应再次计入磁盘占用。

示例：

```text
普通文件:  4096
硬链接:   04096
```

分析器保留原始文本，识别前导零后把该行的有效分配空间记为零。

## 修改时间

默认格式为：

```text
yyyy/MM/dd HH:mm:ss
```

辅助导出脚本使用 `/exportUTCTime=1`，便于跨时区比较。如果手工导出使用本地时间，应在报告中注明。

## 推荐导出

```powershell
WizTree64.exe "C:" `
  /export="D:\disk-reports\c-drive.csv" `
  /admin=1 `
  /exportfolders=1 `
  /exportfiles=1 `
  /sortby=2 `
  /exportUTCTime=1 `
  /exportdrivecapacity=1
```

建议：

- 同时导出文件和目录；
- 避免未记录的 include/exclude 过滤；
- 保留 CSV 原文件，不直接修改；
- 不要将包含真实路径的 CSV 提交到 Git。

## 官方资料

- [WizTree CSV 导出说明](https://www.diskanalyzer.com/guide#exporting-wiztree-file-data-to-csv-file)
- [WizTree 命令行导出说明](https://www.diskanalyzer.com/guide#command-line-csv-export)
