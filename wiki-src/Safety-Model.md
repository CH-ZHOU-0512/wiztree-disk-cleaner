# 安全模型

删除是不可逆或难以恢复的操作，因此本项目不把安全仅交给提示词。AI 负责分析和解释，PowerShell 负责确定性的路径、等级和计划校验。

## 三级风险

### Tier 1：低风险，但仍需确认

只允许范围明确、可再生成、通常不承载用户工作成果的内容，例如：

- `%LOCALAPPDATA%\Temp` 的内容；
- `C:\Windows\Temp` 中未锁定的内容；
- 用户 `AppData\Local\CrashDumps`。

限制：

- 用户必须逐项批准；
- `clear_directory_contents` 保留根目录；
- 锁定文件失败后跳过并记录；
- 路径身份不明确时升级到 Tier 2。

### Tier 2：调查后给选择

可能包括：

- 浏览器、着色器和应用缓存；
- npm、pip、NuGet、Gradle 等开发缓存；
- Windows Update、Delivery Optimization 和诊断数据；
- 回收站、旧日志、安装包、构建产物和模型缓存；
- 虚拟机和容器数据。

必须调查：

1. 谁创建并使用这些文件；
2. 文件是否仍在变化；
3. 清理后是否需要重新下载或重新登录；
4. 是否有软件原生清理命令；
5. 是否有备份或可恢复方式。

Windows Update、Delivery Optimization 和回收站等类别虽然是 Tier 2，但原始文件删除仍会被阻止，必须使用 Windows 支持的方法。

### Tier 3：只报告

任何 Tier 3 都不能进入执行计划，包括：

- `Windows`、`Program Files`、`ProgramData`；
- `System Volume Information`、恢复和启动内容；
- 用户 Desktop、Documents、Downloads、Pictures、Music、Videos；
- OneDrive 等同步根目录；
- 源码、数据库、邮件、聊天记录、凭据、虚拟磁盘；
- pagefile、hiberfil、驱动存储和未知大文件。

可以提供 Windows 设置、卸载器或迁移建议，但不能直接删除。

## 路径门禁

执行计划只接受：

- 绝对本地路径；
- 严格位于 `allowed_root` 下的路径；
- 不包含 `*`、`?`、`[`、`]` 的路径；
- 当前真实存在的单一文件或目录；
- 不是符号链接、目录联接或其他重解析点的根目录；
- 通过内部分类器验证为 Tier 1 或允许原始清理的 Tier 2。

## plan_id

计划 ID 是以下内容的 SHA-256 摘要：

- 规范化后的允许根目录；
- 每个规范化目标路径；
- 每个操作；
- 每个风险等级。

修改任何一项都会生成不同 ID。执行器会重新计算 ID，并要求：

```text
-Execute + 正确的 -ConfirmPlanId
```

缺少任意一项都只会 dry-run 或直接失败。

## 递归清理边界

执行 `clear_directory_contents` 时：

- 根目录本身被保留；
- 每个子项再次检查是否仍位于边界内；
- 遇到重解析点会跳过，不会跟随到另一个位置；
- 每个成功、跳过和失败都会写入 JSONL 审计日志。

## 威胁模型

本项目主要防止：

- AI 根据文件大小过度推断；
- 用户的一句宽泛授权被扩大解释；
- 通配符或相对路径导致范围扩大；
- 计划展示后被静默修改；
- 目录联接把删除引向批准范围外；
- CSV 来自另一台电脑却在当前电脑执行；
- Tier 3 被错误降级。

它不能防止管理员主动修改脚本、伪造输入或绕开 Skill 直接执行其他删除命令。
