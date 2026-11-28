#Requires -Version 5.1
<# 恢复联网：删除本工具创建的全部防火墙规则。加 -NonInteractive 不暂停。#>
[CmdletBinding()]
param([switch]$NonInteractive)
$ErrorActionPreference = 'Stop'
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
& $main -Action Unblock
Write-Host ''
Write-Host '已恢复 Adobe 联网。' -ForegroundColor Green
if(-not $NonInteractive){ Read-Host '按回车退出' }
