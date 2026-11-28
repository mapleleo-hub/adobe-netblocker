#Requires -Version 5.1
<#
.SYNOPSIS
  Adobe 断网工具 / Adobe Network Blocker (universal for any Windows machine)

.DESCRIPTION
  自动发现本机所有 Adobe 系可执行文件，并用 Windows 防火墙创建「出站阻断」规则，
  切断其全部网络访问（授权校验、遥测回传、更新检查等）。支持扫描/应用/撤销/查看状态，
  可打包后带到另一台电脑直接运行。所有改动均记录在案，可一键完全回滚。

.PARAMETER Action
  Scan     仅扫描并列出识别到的 Adobe 程序（不修改系统，默认）
  Block    为全部 Adobe 程序创建出站阻断防火墙规则
  Unblock  删除本工具创建的全部规则，恢复联网
  Status   查看当前由本工具创建的规则与拦截效果

.PARAMETER ExtraExe
  额外强制加入 / 排除的文件或目录（可写多个）。加前缀 '-' 表示排除。

.PARAMETER IncludeInbound
  同时阻断入站（默认只阻断出站；绝大多数联网校验为出站，出站阻断已足够）。

.PARAMETER DryRun
  与 Block 联用：只打印将要执行的规则，不真正落盘。

.EXAMPLE
  .\AdobeBlocker.ps1 -Action Scan
  .\AdobeBlocker.ps1 -Action Block
  .\AdobeBlocker.ps1 -Action Status
  .\AdobeBlocker.ps1 -Action Unblock

.NOTES
  需要管理员权限。规则名前缀固定为 'AdobeBlocker-'，便于精确撤销，绝不误删其他规则。
#>
[CmdletBinding()]
param(
  [ValidateSet('Scan','Block','Unblock','Status')]
  [string]$Action = 'Scan',
  [string[]]$ExtraExe = @(),
  [switch]$IncludeInbound,
  [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$RulePrefix = 'AdobeBlocker-'

# ---------------------------------------------------------------------------
# 0. 管理员检查
# ---------------------------------------------------------------------------
function Assert-Admin {
  $id = [Security.Principal.WindowsIdentity]::GetCurrent()
  $p  = New-Object Security.Principal.WindowsPrincipal($id)
  if (-not $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw '需要管理员权限。请右键 PowerShell -> 以管理员身份运行，再执行本脚本。'
  }
}

# ---------------------------------------------------------------------------
# 1. 第三方捆绑程序黑名单（位于 Adobe 目录内，但并非 Adobe 联网组件）
# ---------------------------------------------------------------------------
$ThirdPartyNames = @(
  'node.exe','pngquant.exe','convert.exe','flitetranscoder.exe',
  '7za.exe','vcredist_x86.exe','vcredist_x64.exe','setup.exe',
  'set-up.exe','adobegenp.exe','genp.exe','genp-3.4.14.1.exe','nsudolg.exe',
  'vc_redist.x64.exe','vc_redist.x86.exe','microsoftedgewebview2runtimeinstallerx64.exe'
)

# ---------------------------------------------------------------------------
# 2. 判断一个 exe 是否属于 Adobe 系
# ---------------------------------------------------------------------------
function Test-IsAdobeExe {
  param([System.IO.FileInfo]$File)
  $name = $File.Name.ToLower()
  foreach($t in $ThirdPartyNames){ if($name -eq $t.ToLower()){ return $false } }
  # 排除安装器、破解器、汉化补丁类（非运行中的产品程序）
  if($name -match 'setup|set-up|installer|genp|nsudo|crack|patch|uninstall'){ return $false }
  # 排除 Adobe Setup 引擎/安装辅助（自更新安装器，不是日常联网产品程序）
  if($product -match 'Adobe Setup' -or $name -match 'helperx(32|64)|platformutil|tokenresolver'){ return $false }

  $v = $File.VersionInfo
  $company = [string]$v.CompanyName
  $product = [string]$v.ProductName
  $desc    = [string]$v.FileDescription

  if($company -match 'Autodesk|McNeel|Microsoft|Node\.js|Chromium|Google'){ return $false }
  if($company -match 'Adobe'){ return $true }
  if($product -match 'Adobe'){ return $true }
  if($desc    -match 'Adobe'){ return $true }

  $p = $File.FullName
  if(($p -match '\\Adobe\\' -or $p -match '\\Adobe ') -and ($company -ne '' -or $product -ne '' -or $desc -ne '')) {
    return $false
  }
  return $false
}

# ---------------------------------------------------------------------------
# 3. 收集候选目录（注册表 + 标准目录 + 各固定盘的产品目录）
# ---------------------------------------------------------------------------
function Get-CandidateRoots {
  $roots = New-Object System.Collections.Generic.List[string]

  # 3a. 注册表卸载信息里的安装位置（Adobe 产品）
  $regPaths = @(
    'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
  )
  foreach($rp in $regPaths){
    Get-ItemProperty $rp -ErrorAction SilentlyContinue |
      Where-Object { $_.Publisher -match 'Adobe' -or $_.DisplayName -match 'Adobe' } |
      ForEach-Object {
        if($_.InstallLocation -and (Test-Path $_.InstallLocation)){ $roots.Add($_.InstallLocation) }
      }
  }

  # 3b. 标准目录
  foreach($d in @(
    (Join-Path $env:ProgramFiles 'Adobe'),
    (Join-Path ${env:ProgramFiles(x86)} 'Adobe'),
    (Join-Path $env:CommonProgramFiles 'Adobe'),
    (Join-Path ${env:CommonProgramFiles(x86)} 'Adobe')
  )){ if($d -and (Test-Path $d)){ $roots.Add($d) } }

  # 3c. 通用：在每个固定盘根往下 2 层内，找名字以 Adobe 开头的目录作为候选根。
  #     这样无论装在哪（如 D:\adobe\Adobe、D:\adobe\au），只要目录名带 Adobe 就能覆盖。
  $fixedDrives = Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue |
                 Where-Object { $_.Root -match '^[A-Za-z]:\\' } | Select-Object -ExpandProperty Root
  foreach($drv in $fixedDrives){
    # 第 1 层：盘根下直接以 Adobe 开头
    Get-ChildItem -Path $drv -Directory -ErrorAction SilentlyContinue |
      Where-Object { $_.Name -match '^Adobe' } | ForEach-Object { $roots.Add($_.FullName) }
    # 第 2 层：盘根下每个一级目录里，再找以 Adobe 开头的目录
    Get-ChildItem -Path $drv -Directory -ErrorAction SilentlyContinue | ForEach-Object {
      $l1 = $_.FullName
      Get-ChildItem -Path $l1 -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match '^Adobe' } | ForEach-Object { $roots.Add($_.FullName) }
    }
  }

  return $roots | Where-Object { $_ } | Select-Object -Unique
}

# ---------------------------------------------------------------------------
# 4. 扫描全部 Adobe exe
# ---------------------------------------------------------------------------
function Find-AdobeExecutables {
  param([string[]]$ExtraExe)
  $found = New-Object System.Collections.Generic.List[System.IO.FileInfo]
  $seen  = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)

  $roots = Get-CandidateRoots
  foreach($root in $roots){
    if(-not (Test-Path $root)){ continue }
    Get-ChildItem -Path $root -Recurse -Filter *.exe -File -ErrorAction SilentlyContinue |
      ForEach-Object { if(Test-IsAdobeExe $_){ if($seen.Add($_.FullName)){ $found.Add($_) } } }
  }
  foreach($e in ($ExtraExe | Where-Object { $_ -and -not $_.StartsWith('-') })){
    if(Test-Path $e){
      $item = Get-Item $e
      if($item.PSIsContainer){
        Get-ChildItem $item.FullName -Recurse -Filter *.exe -File -ErrorAction SilentlyContinue |
          ForEach-Object { if($seen.Add($_.FullName)){ $found.Add($_) } }
      } elseif($seen.Add($item.FullName)) { $found.Add($item) }
    }
  }
  foreach($e in ($ExtraExe | Where-Object { $_ -and $_.StartsWith('-') })){
    $pat = $e.Substring(1)
    $keep = New-Object System.Collections.Generic.List[System.IO.FileInfo]
    foreach($item in $found){ if($item.FullName -notlike $pat){ $keep.Add($item) } }
    $found = $keep
  }
  return ($found | Sort-Object FullName)
}

# ---------------------------------------------------------------------------
# 5. 防火墙规则操作
# ---------------------------------------------------------------------------
function Get-BlockerRules {
  Get-NetFirewallRule -ErrorAction SilentlyContinue |
    Where-Object { $_.DisplayName -like ($RulePrefix + '*') }
}

function Remove-BlockerRules {
  $rules = @(Get-BlockerRules)
  if($rules.Count -eq 0){ Write-Host '未发现由本工具创建的规则，无需清理。' -ForegroundColor Yellow; return }
  $rules | Remove-NetFirewallRule -ErrorAction SilentlyContinue
  Write-Host ('已删除 ' + $rules.Count + ' 条阻断规则。') -ForegroundColor Green
}

function Invoke-Block {
  param([System.IO.FileInfo[]]$Targets,[switch]$Inbound,[switch]$Dry)
  if(-not $Targets -or $Targets.Count -eq 0){ Write-Host '未找到任何 Adobe 可执行文件，未做修改。' -ForegroundColor Yellow; return }
  Remove-BlockerRules | Out-Null
  $idx = 0
  foreach($f in $Targets){
    $idx++
    $name = $RulePrefix + $idx + '_' + $f.Name
    if($Dry){
      Write-Host ('[DryRun] 将阻断出站: ' + $f.FullName)
      continue
    }
    try {
      New-NetFirewallRule -DisplayName $name -Direction Outbound -Action Block -Program $f.FullName -Profile Any -Enabled True -ErrorAction Stop | Out-Null
      Write-Host ('  [阻断出站] ' + $f.FullName) -ForegroundColor DarkGray
      if($Inbound){
        New-NetFirewallRule -DisplayName ($name + '_in') -Direction Inbound -Action Block -Program $f.FullName -Profile Any -Enabled True -ErrorAction Stop | Out-Null
      }
    } catch {
      Write-Warning ('  规则创建失败: ' + $f.FullName + ' -> ' + $_.Exception.Message)
    }
  }
  if(-not $Dry){ Write-Host ('完成：已为 ' + $Targets.Count + ' 个 Adobe 程序创建阻断规则。') -ForegroundColor Green }
}

function Show-Scan {
  param([System.IO.FileInfo[]]$Targets)
  if(-not $Targets -or $Targets.Count -eq 0){ Write-Host '未发现 Adobe 程序。' -ForegroundColor Yellow; return }
  Write-Host ('识别到 ' + $Targets.Count + ' 个 Adobe 可执行文件：') -ForegroundColor Cyan
  foreach($f in $Targets){
    $v = $f.VersionInfo
    Write-Host ('  - ' + $f.FullName)
    Write-Host ('      公司=' + $v.CompanyName + '  产品=' + $v.ProductName + '  版本=' + $v.FileVersion) -ForegroundColor DarkGray
  }
}

function Show-Status {
  $rules = @(Get-BlockerRules)
  Write-Host ('当前由本工具创建的阻断规则：' + $rules.Count + ' 条') -ForegroundColor Cyan
  $i=0
  foreach($r in $rules){
    $i++
    $prog = ($r | Get-NetFirewallApplicationFilter -ErrorAction SilentlyContinue).Program
    Write-Host ('  [' + $i + '] ' + $r.DisplayName + '  ->  ' + $prog)
    Write-Host ('      方向=' + $r.Direction + ' 动作=' + $r.Action + ' 启用=' + $r.Enabled) -ForegroundColor DarkGray
  }
  Write-Host ''
  Write-Host '当前仍在运行的 Adobe 进程：' -ForegroundColor Cyan
  Get-Process -ErrorAction SilentlyContinue |
    Where-Object { $_.Path -and $_.Path -notmatch 'MeituApp' -and ($_.Path -match 'Adobe' -or $_.Company -match 'Adobe') } |
    Select-Object Id,Name,Path | Format-Table -AutoSize | Out-String | Write-Host
}

# ---------------------------------------------------------------------------
# 6. 主流程
# ---------------------------------------------------------------------------
try { Assert-Admin } catch { Write-Host $_.Exception.Message -ForegroundColor Red; exit 1 }

Write-Host ('=== Adobe 断网工具  Action=' + $Action + ' ===') -ForegroundColor Cyan
$targets = Find-AdobeExecutables -ExtraExe $ExtraExe

switch($Action){
  'Scan'    { Show-Scan $targets }
  'Block'   { Invoke-Block -Targets $targets -Inbound:$IncludeInbound -Dry:$DryRun }
  'Unblock' { Remove-BlockerRules }
  'Status'  { Show-Status }
}
Write-Host '=== 结束 ===' -ForegroundColor Cyan