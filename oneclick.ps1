#Requires -Version 5.1
<#
.SYNOPSIS
  Adobe 断网 —— 一键入口 / One-click entry
.DESCRIPTION
  双击 run-oneclick.bat 或直接运行本脚本即可。会自动请求管理员权限，
  然后：扫描 -> 创建出站阻断规则 -> 回显结果。
  加 -NonInteractive 时不暂停（供 AI agent / 自动化调用）。
.PARAMETER NonInteractive
  不等待键盘输入，适合 agent 或脚本调用。
#>
[CmdletBinding()]
param([switch]$NonInteractive)
$ErrorActionPreference = 'Stop'

# --- 自我提权 ---
$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$pr = New-Object Security.Principal.WindowsPrincipal($id)
if(-not $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){
  Write-Host '正在申请管理员权限...' -ForegroundColor Yellow
  $arg = '-NoProfile -ExecutionPolicy Bypass -File "' + $PSCommandPath + '"'
  if($NonInteractive){ $arg += ' -NonInteractive' }
  Start-Process powershell -Verb RunAs -ArgumentList $arg
  exit
}

$here = Split-Path -Parent $PSCommandPath
$main = Join-Path $here 'scripts\AdobeBlocker.ps1'
if(-not (Test-Path $main)){ Write-Host ('找不到主脚本: ' + $main) -ForegroundColor Red; if(-not $NonInteractive){ Read-Host '按回车退出' }; exit 1 }

Write-Host ''
Write-Host '========================================' -ForegroundColor Cyan
Write-Host ' Adobe 断网工具 - 一键执行' -ForegroundColor Cyan
Write-Host '========================================' -ForegroundColor Cyan
Write-Host ''
Write-Host '[1/2] 扫描本机 Adobe 程序...' -ForegroundColor Yellow
& $main -Action Scan
Write-Host ''
Write-Host '[2/2] 创建出站阻断规则...' -ForegroundColor Yellow
& $main -Action Block
Write-Host ''
& $main -Action Status
Write-Host ''
Write-Host '完成。Adobe 系应用已断网。' -ForegroundColor Green
Write-Host '如需恢复联网，运行 run-unblock.bat。' -ForegroundColor Green
Write-Host ''
if(-not $NonInteractive){ Read-Host '按回车退出' }
