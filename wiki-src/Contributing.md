# 贡献指南

感谢改进 WizTree Disk Cleaner。这个项目的首要目标是降低误删除风险，而不是最大化可清理空间。

## 适合贡献的内容

- 新的可验证缓存路径；
- 更准确的 Tier 分类；
- WizTree CSV 兼容性；
- PowerShell 5.1 兼容性；
- 路径规范化、重解析点和审批门禁测试；
- 文档、翻译和隐私提示；
- 报告可读性和无障碍改进。

## 新增清理规则的证据要求

Pull Request 必须说明：

1. **所有者**：哪个软件或系统组件创建该路径；
2. **官方依据**：文档、源代码或应用内说明；
3. **风险等级**：为什么是 Tier 1、Tier 2 或 Tier 3；
4. **副作用**：登录、离线、下载、编译或恢复成本；
5. **原生方法**：是否存在官方清理按钮或命令；
6. **路径边界**：用户、版本、配置或安装方式的变化；
7. **测试**：正常路径、缺失路径、重解析点和拒绝场景。

没有充分证据时，使用 Tier 3 或只增加报告提示。

## 开发检查

### PowerShell 语法

```powershell
$errors = @()
Get-ChildItem .\scripts -Filter '*.ps1' | ForEach-Object {
  $tokens = $null
  $parseErrors = $null
  [System.Management.Automation.Language.Parser]::ParseFile(
    $_.FullName,
    [ref]$tokens,
    [ref]$parseErrors
  ) | Out-Null
  $errors += $parseErrors
}
$errors
```

### 安全测试原则

- 只在明确创建的隔离测试目录中执行删除测试；
- 测试目录必须位于已知允许的缓存根下；
- 先验证 dry-run，再验证精确 plan ID；
- 验证目标根目录被保留；
- 验证 `C:\Windows`、驱动器根和用户资料被拒绝；
- 测试完成后移除自己创建的临时数据。

## 隐私要求

不要提交真实 WizTree CSV、用户名、私人文件名、组织路径、访问令牌或清理审计日志。使用完全虚构的样例数据。

## 讨论与 PR

- 不确定的设计先发到 [Ideas](https://github.com/CH-ZHOU-0512/wiztree-disk-cleaner/discussions/categories/ideas)。
- 使用小而聚焦的提交。
- 说明变更原因、用户影响和验证方法。
- 不要在同一 PR 混入无关格式化。

项目使用 [MIT License](https://github.com/CH-ZHOU-0512/wiztree-disk-cleaner/blob/main/LICENSE)。提交代码即表示你同意按该许可证发布贡献。
