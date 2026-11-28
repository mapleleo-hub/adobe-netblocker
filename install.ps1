#Requires -Version 5.1
<#
.SYNOPSIS
  远程安装并运行 Adobe 断网（供 AI agent 或用户一行调用）。
.DESCRIPTION
  从 GitHub 下载本仓库源码到临时目录，然后执行 oneclick。
  用法（管理员 PowerShell）：
    iwr https://raw.githubusercontent.com/mapleleo-hub/adobe-netblocker/main/install.ps1 -UseBasicParsing | iex
  可选环境变量：AB_REPO_RAW 覆盖仓库 raw 基地址。
#>
$ErrorActionPreference = 'Stop'

# 自我提权
$id=[Security.Principal.WindowsIdentity]::GetCurrent()
$pr=New-Object Security.Principal.WindowsPrincipal($id)
if(-not $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){
  Write-Host '正在申请管理员权限...' -ForegroundColor Yellow
  Start-Process powershell -Verb RunAs -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -Command "iwr ' + $MyInvocation.MyCommand.Path + ' -UseBasicParsing | iex"')
  # 若通过 iex 管道运行，$MyInvocation 不可靠，直接提示手动提权
  exit
}

$raw = $env:AB_REPO_RAW
if(-not $raw){
  Write-Host '请设置环境变量 AB_REPO_RAW 指向本仓库 raw 基地址，例如：' -ForegroundColor Yellow
  Write-Host '  https://raw.githubusercontent.com/mapleleo-hub/adobe-netblocker/main' -ForegroundColor Yellow
  throw 'AB_REPO_RAW 未设置'
}

$tmp = Join-Path $env:TEMP ('adobe-netblocker-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path (Join-Path $tmp 'scripts') | Out-Null
$files = @('oneclick.ps1','scripts/AdobeBlocker.ps1')
foreach($f in $files){
  $url = $raw.TrimEnd('/') + '/' + $f
  $dst = Join-Path $tmp ($f -replace '/','\')
  Write-Host ('下载 ' + $url)
  Invoke-WebRequest -Uri $url -OutFile $dst -UseBasicParsing
}
Write-Host '开始执行一键断网...' -ForegroundColor Cyan
& (Join-Path $tmp 'oneclick.ps1') -NonInteractive