[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$sourceRoot = Join-Path $repoRoot 'wiki-src'
$outputRoot = Join-Path $repoRoot 'docs\wiki'

$pages = @(
    @{ Source = 'Home.md'; Output = 'index.html'; Title = 'Wiki 首页' },
    @{ Source = 'Getting-Started.md'; Output = 'getting-started.html'; Title = '快速开始' },
    @{ Source = 'Safety-Model.md'; Output = 'safety-model.html'; Title = '安全模型' },
    @{ Source = 'Cleanup-Workflow.md'; Output = 'cleanup-workflow.html'; Title = '完整清理工作流' },
    @{ Source = 'CSV-Format.md'; Output = 'csv-format.html'; Title = 'WizTree CSV 格式' },
    @{ Source = 'Troubleshooting.md'; Output = 'troubleshooting.html'; Title = '故障排查' },
    @{ Source = 'Contributing.md'; Output = 'contributing.html'; Title = '贡献指南' }
)

$navigation = @'
<nav class="wiki-nav" aria-label="Wiki 目录">
  <a href="index.html">Wiki 首页</a>
  <a href="getting-started.html">快速开始</a>
  <a href="safety-model.html">安全模型</a>
  <a href="cleanup-workflow.html">清理工作流</a>
  <a href="csv-format.html">CSV 格式</a>
  <a href="troubleshooting.html">故障排查</a>
  <a href="contributing.html">贡献指南</a>
</nav>
'@

New-Item -ItemType Directory -Force -Path $outputRoot | Out-Null

foreach ($page in $pages) {
    $sourcePath = Join-Path $sourceRoot $page.Source
    $rendered = gh api --method POST -H 'Content-Type: text/plain' markdown/raw --input $sourcePath
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to render $($page.Source) through the GitHub Markdown API."
    }

    $rendered = $rendered.Replace('href="Home"', 'href="index.html"')
    $rendered = $rendered.Replace('href="Getting-Started"', 'href="getting-started.html"')
    $rendered = $rendered.Replace('href="Safety-Model"', 'href="safety-model.html"')
    $rendered = $rendered.Replace('href="Cleanup-Workflow"', 'href="cleanup-workflow.html"')
    $rendered = $rendered.Replace('href="CSV-Format"', 'href="csv-format.html"')
    $rendered = $rendered.Replace('href="Troubleshooting"', 'href="troubleshooting.html"')
    $rendered = $rendered.Replace('href="Contributing"', 'href="contributing.html"')

    $html = @"
<!doctype html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <meta name="theme-color" content="#07111f">
  <meta name="description" content="WizTree Disk Cleaner Wiki：$($page.Title)">
  <title>$($page.Title) · WizTree Disk Cleaner Wiki</title>
  <link rel="stylesheet" href="wiki.css">
</head>
<body>
  <a class="skip-link" href="#wiki-content">跳到主要内容</a>
  <header class="wiki-header">
    <a class="wiki-brand" href="../"><span aria-hidden="true">W</span> WizTree Disk Cleaner</a>
    <div class="wiki-actions">
      <a href="../">项目主页</a>
      <a href="https://github.com/CH-ZHOU-0512/wiztree-disk-cleaner">GitHub</a>
      <a href="https://github.com/CH-ZHOU-0512/wiztree-disk-cleaner/discussions">Discussions</a>
    </div>
  </header>
  <div class="wiki-shell">
    <aside>
      <p class="wiki-label">DOCUMENTATION</p>
      $navigation
    </aside>
    <main id="wiki-content" class="markdown-body">
      $rendered
      <footer>WizTree Disk Cleaner · MIT License · 请勿公开真实 WizTree CSV</footer>
    </main>
  </div>
</body>
</html>
"@

    $outputPath = Join-Path $outputRoot $page.Output
    Set-Content -LiteralPath $outputPath -Value $html -Encoding utf8
}

Write-Host "Generated $($pages.Count) Wiki pages in $outputRoot"
