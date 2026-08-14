# 故障排查

## 找不到 WizTree 可执行文件

错误：

```text
WizTree executable was not found.
```

显式指定路径：

```powershell
.\scripts\Export-WizTree.ps1 `
  -WizTreePath 'D:\Tools\WizTree\WizTree64.exe' `
  -ScanPath 'C:' `
  -OutputCsv 'D:\disk-reports\c-drive.csv'
```

本项目不会自动下载或安装 WizTree。

## 管理员权限提示

默认导出请求 `/admin=1`，以便 WizTree 使用快速 NTFS MFT 扫描。添加 `-NoAdmin` 可以禁用，但扫描可能更慢或看到的数据不同。

## CSV 缺少必需列

确认导出的是 WizTree 文件/目录数据，不是文件类型汇总；基础列必须包含：

```text
File Name, Size, Allocated, Modified, Attributes, Files, Folders
```

重新扫描并导出，不要手工重命名列。

## 报告显示 ParseWarnings

可能原因：

- 某行路径为空；
- `Allocated` 不是整数；
- CSV 被电子表格软件修改；
- 编码或引号结构损坏。

保留原始 CSV，使用文本编辑器检查警告附近的数据。不要为了消除警告而猜测数值。

## 审批项被拒绝

常见原因：

- 路径不存在或已经变化；
- 不是绝对路径；
- 包含通配符；
- 目标等于允许根目录；
- 声明的 Tier 与内部分类不一致；
- 类别要求 Windows 或应用原生清理；
- 路径是重解析点；
- 目标属于 Tier 3。

不要通过扩大 `allowed_root` 或降低 Tier 来绕过拒绝。先确认目标身份和正确处理方法。

## plan_id 不匹配

计划内容、允许根目录、路径、动作或 Tier 已发生变化。重新运行 `New-CleanupPlan.ps1`，向用户展示新计划并重新确认。

## 有文件无法删除

锁定文件会记录为失败，不会强制终止所属应用或服务。建议：

1. 查看审计日志中的确切路径和错误；
2. 正常关闭所属软件；
3. 使用软件原生清理功能；
4. 重新生成一份当前计划；
5. 不要使用强制终止系统服务作为默认解决方式。

## 实际释放空间小于估算

可能原因：

- 文件被锁定；
- 后台程序同时写入新数据；
- 文件系统延迟更新；
- 删除的文件进入了其他保留机制；
- 硬链接或稀疏文件的逻辑大小与实际占用不同。

以重新扫描后的 WizTree 结果为准，不要只依赖单次空闲空间差值。

## PowerShell 执行策略阻止脚本

示例使用 `-ExecutionPolicy Bypass` 只影响当前新建的 PowerShell 进程，不修改全局策略。也可以先审查脚本，再根据组织政策使用允许的签名或执行方式。

## 仍然无法解决

在 [Q&A Discussions](https://github.com/CH-ZHOU-0512/wiztree-disk-cleaner/discussions/categories/q-a) 提问。提交前删除用户名、完整路径和其他隐私数据，不要上传真实 CSV。
