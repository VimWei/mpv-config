#Requires -RunAsAdministrator
<#
.SYNOPSIS
    清理旧第三方 mpv 安装包残留的注册表项，并把文件关联统一到官方 mpv 的
    io.mpv.file ProgID（含图标修复）。

.DESCRIPTION
    适用场景：先装过第三方 mpv 安装包，后来换成官方 mpv 包并用 `mpv --register`
    以普通用户身份重新注册（官方注册在 HKCU）。旧第三方在 HKLM 留下的
    io.mpv.<ext> ProgID 指向已不存在的 installer\mpv-icon.ico，导致资源管理器
    显示未知文件图标。

    本脚本以管理员身份运行，做以下事情：
      1. 备份涉及到的注册表键到 %USERPROFILE%\mpv-regbackup-<时间戳>\
      2. 收集原 mpv 关联过的视频/音频扩展名（含旧第三方扩展名，如 .vob / .mts）
      3. 删除 HKLM 下所有旧第三方残留（io.mpv.* 按扩展名 ProgID、Capabilities、
         Applications\mpv.exe、App Paths、RegisteredApplications、Uninstall、
         AutoplayHandlers）
      4. 把这些视频/音频扩展名映射到官方 io.mpv.file（HKCU Capabilities + SupportedTypes）
      5. 给官方 io.mpv.file 补上 DefaultIcon -> <mpv.exe>,0（官方注册本身不写，
         Win10 下会显示空白页图标）
      6. 通知 Shell 刷新图标

    之后请以普通用户身份在 VimReader 中触发「恢复 mpv 默认播放器」
    （使用更新后的 MpvDefaults.ahk），把各视频/音频扩展名的 UserChoice 重写为
    io.mpv.file。

    如尚未用官方 mpv 注册过，请先以普通用户（勿用管理员）运行一次
    mpv-register.bat / `mpv.com --register`，再运行本脚本。
#>
[CmdletBinding()]
param(
    [string]$MpvExe = ''
)

$ErrorActionPreference = 'Stop'

if (-not $MpvExe) {
    # 自动查找 mpv.exe：脚本所在目录及其上级目录（如 ...\mpv\portable_config\python\xxx -> ...\mpv\mpv.exe），再查 PATH
    $candidates = @()
    $dir = $PSScriptRoot
    for ($i = 0; $i -lt 6 -and $dir; $i++) {
        $candidates += (Join-Path $dir 'mpv.exe')
        $parent = Split-Path -Parent $dir
        if ($parent -eq $dir) { break }
        $dir = $parent
    }
    $cmd = Get-Command mpv.exe -ErrorAction SilentlyContinue
    if ($cmd) { $candidates += $cmd.Source }
    $MpvExe = $candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
}
if (-not $MpvExe -or -not (Test-Path -LiteralPath $MpvExe)) {
    throw "找不到 mpv.exe；请用 -MpvExe 指定路径，例如：-MpvExe C:\Apps\mpv\mpv.exe"
}
$MpvExe = (Resolve-Path -LiteralPath $MpvExe).Path
$MpvDir = Split-Path -Parent $MpvExe

$BackupDir = Join-Path $env:USERPROFILE ('mpv-regbackup-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory -Force -Path $BackupDir | Out-Null

function Convert-ToPsPath([string]$RegPath) {
    return ($RegPath -replace '^(HKLM|HKCU)\\', '$1:\')
}
function Export-Key([string]$RegPath, [string]$Name) {
    $ps = Convert-ToPsPath $RegPath
    if (Test-Path -LiteralPath $ps) {
        & reg.exe export $RegPath (Join-Path $BackupDir ($Name + '.reg')) /y *> $null
    }
}
function Del-Key([string]$RegPath) {
    $ps = Convert-ToPsPath $RegPath
    if (Test-Path -LiteralPath $ps) {
        & reg.exe delete $RegPath /f *> $null
    }
}
function Del-Val([string]$RegPath, [string]$Name) {
    $ps = Convert-ToPsPath $RegPath
    if (Test-Path -LiteralPath $ps) {
        & reg.exe delete $RegPath /v $Name /f *> $null
    }
}
function Set-Val([string]$RegPath, [string]$Name, [string]$Value) {
    $ps = Convert-ToPsPath $RegPath
    if (-not (Test-Path -LiteralPath $ps)) {
        New-Item -Path $ps -Force | Out-Null
    }
    New-ItemProperty -LiteralPath $ps -Name $Name -Value $Value -PropertyType String -Force | Out-Null
}
function Get-Vals([string]$RegPath) {
    $ps = Convert-ToPsPath $RegPath
    if (-not (Test-Path -LiteralPath $ps)) { return @() }
    $p = Get-ItemProperty -LiteralPath $ps
    return @($p.PSObject.Properties | Where-Object { $_.Name -notlike 'PS*' })
}
function Get-MediaType([string]$Ext) {
    foreach ($hive in 'HKLM', 'HKCU') {
        $ps = "${hive}:\Software\Classes\$Ext"
        if (Test-Path -LiteralPath $ps) {
            $pt = (Get-ItemProperty -LiteralPath $ps -ErrorAction SilentlyContinue).PerceivedType
            if ($pt) { return ([string]$pt).ToLowerInvariant() }
        }
    }
    return ''
}
function Remove-MpvAutoplay([string]$Hive) {
    $handlers = "${Hive}:\Software\Microsoft\Windows\CurrentVersion\Explorer\AutoplayHandlers\Handlers"
    if (Test-Path -LiteralPath $handlers) {
        Get-ChildItem -LiteralPath $handlers -ErrorAction SilentlyContinue |
            Where-Object { $_.PSChildName -like 'MpvPlay*' } |
            ForEach-Object { Del-Key "$Hive\Software\Microsoft\Windows\CurrentVersion\Explorer\AutoplayHandlers\Handlers\$($_.PSChildName)" }
    }
    $events = "${Hive}:\Software\Microsoft\Windows\CurrentVersion\Explorer\AutoplayHandlers\EventHandlers"
    if (Test-Path -LiteralPath $events) {
        Get-ChildItem -LiteralPath $events -ErrorAction SilentlyContinue | ForEach-Object {
            $vals = (Get-ItemProperty -LiteralPath $_.PSPath -ErrorAction SilentlyContinue).PSObject.Properties |
                Where-Object { $_.Name -like 'MpvPlay*' }
            foreach ($v in $vals) {
                Del-Val ("$Hive\Software\Microsoft\Windows\CurrentVersion\Explorer\AutoplayHandlers\EventHandlers\" + $_.PSChildName) $v.Name
            }
        }
    }
}

$CapHKCU = 'HKCU\Software\Clients\Media\mpv\Capabilities\FileAssociations'
$CapHKLM = 'HKLM\SOFTWARE\Clients\Media\mpv\Capabilities\FileAssociations'
$OfficialProgId = 'io.mpv.file'

# ---------- 1. 确认官方注册位于哪个 hive ----------
$OfficialRoot = $null
if (@(Get-Vals $CapHKCU | Where-Object { $_.Value -eq $OfficialProgId }).Count -gt 0) {
    $OfficialRoot = 'HKCU'
} elseif (@(Get-Vals $CapHKLM | Where-Object { $_.Value -eq $OfficialProgId }).Count -gt 0) {
    $OfficialRoot = 'HKLM'
}
if (-not $OfficialRoot) {
    Write-Host '未检测到官方 mpv 注册（io.mpv.file）。' -ForegroundColor Yellow
    Write-Host "请先以普通用户（不要用管理员）运行一次：`"$MpvDir\mpv-register.bat`"（或 mpv.com --register），然后再运行本脚本。"
    exit 1
}
Write-Host "官方 mpv 注册位置：$OfficialRoot"

# ---------- 2. 收集需要设为 mpv 默认的媒体扩展名（视频 + 音频） ----------
$VideoExts = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
$AudioExts = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
function Add-MediaExt([string]$Ext) {
    if (-not $Ext) { return }
    $Ext = $Ext.Trim()
    if (-not $Ext.StartsWith('.')) { $Ext = '.' + $Ext }
    $mt = Get-MediaType $Ext
    if ($mt -eq 'video') {
        [void]$VideoExts.Add($Ext)
    } elseif ($mt -eq 'audio' -or $Ext -ieq '.dff') {
        # .dff 是 DSD 音频，Windows 未给它设置 PerceivedType
        [void]$AudioExts.Add($Ext)
    }
}
# 兜底音频扩展名（旧第三方 mpv 安装包 + 官方 mpv 支持过的音频/播放列表格式），
# 保证旧 HKLM 残留已被清理的电脑也能得到一致的音频覆盖
$DefaultAudioExts = @(
    '3ga','3ga2','a52','aac','ac3','adt','adts','aif','aifc','aiff','amr','ape','au','awb','ay',
    'cue','dff','dsf','dts','dts-hd','dtshd','eac3','f4a','flac','gbs','gym','hes','kss','lpcm',
    'm1a','m2a','m3u','m3u8','m4a','mka','mlp','mp1','mp2','mp3','mpc','nsf','nsfe','oga','ogg',
    'opus','pcm','pls','ra','sap','shn','snd','spc','spx','tak','thd','thd+ac3','true-hd','truehd',
    'tta','vgm','vgz','wav','weba','wma','wv'
)
foreach ($ext in $DefaultAudioExts) { Add-MediaExt $ext }

foreach ($cap in @($CapHKCU, $CapHKLM)) {
    foreach ($v in Get-Vals $cap) {
        $prog = [string]$v.Value
        if ($v.Name -like '.*' -and $prog -like 'io.mpv.*') { Add-MediaExt $v.Name }
    }
}
$fileExtsRoot = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts'
if (Test-Path -LiteralPath $fileExtsRoot) {
    foreach ($e in Get-ChildItem -LiteralPath $fileExtsRoot) {
        $uc = Get-ItemProperty -LiteralPath (Join-Path $e.PSPath 'UserChoice') -ErrorAction SilentlyContinue
        if ($uc.ProgId -like 'io.mpv.*') { Add-MediaExt $e.PSChildName }
    }
}
$MediaExts = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
foreach ($ext in $VideoExts) { [void]$MediaExts.Add($ext) }
foreach ($ext in $AudioExts) { [void]$MediaExts.Add($ext) }
Write-Host "需要保留的媒体扩展名：视频 $($VideoExts.Count) 个，音频 $($AudioExts.Count) 个（合计 $($MediaExts.Count) 个）"

# ---------- 3. 备份 ----------
Export-Key 'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts' 'HKCU_FileExts'
Export-Key 'HKLM\Software\Classes\Applications\mpv.exe' 'HKLM_Classes_Applications_mpv.exe'
Export-Key 'HKCU\Software\Classes\Applications\mpv.exe' 'HKCU_Classes_Applications_mpv.exe'
Export-Key 'HKLM\Software\Clients\Media\mpv' 'HKLM_Clients_Media_mpv'
Export-Key 'HKCU\Software\Clients\Media\mpv' 'HKCU_Clients_Media_mpv'
Export-Key 'HKLM\Software\RegisteredApplications' 'HKLM_RegisteredApplications'
Export-Key 'HKCU\Software\RegisteredApplications' 'HKCU_RegisteredApplications'
Export-Key 'HKLM\Software\Microsoft\Windows\CurrentVersion\App Paths\mpv.exe' 'HKLM_AppPaths_mpv.exe'
Export-Key 'HKLM\Software\Microsoft\Windows\CurrentVersion\App Paths\mpv.com' 'HKLM_AppPaths_mpv.com'
Export-Key 'HKCU\Software\Microsoft\Windows\CurrentVersion\App Paths\mpv.exe' 'HKCU_AppPaths_mpv.exe'
Export-Key 'HKCU\Software\Microsoft\Windows\CurrentVersion\App Paths\mpv.com' 'HKCU_AppPaths_mpv.com'
Export-Key 'HKLM\Software\Microsoft\Windows\CurrentVersion\Uninstall\mpv' 'HKLM_Uninstall_mpv'
Export-Key 'HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\mpv' 'HKCU_Uninstall_mpv'
Export-Key 'HKLM\Software\Microsoft\Windows\CurrentVersion\Explorer\AutoplayHandlers\Handlers' 'HKLM_AutoplayHandlers'
Export-Key 'HKLM\Software\Microsoft\Windows\CurrentVersion\Explorer\AutoplayHandlers\EventHandlers' 'HKLM_AutoplayEventHandlers'
Export-Key 'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\AutoplayHandlers\Handlers' 'HKCU_AutoplayHandlers'
Export-Key 'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\AutoplayHandlers\EventHandlers' 'HKCU_AutoplayEventHandlers'
foreach ($hive in 'HKLM', 'HKCU') {
    $psClasses = "${hive}:\Software\Classes"
    if (Test-Path -LiteralPath $psClasses) {
        Get-ChildItem -LiteralPath $psClasses -ErrorAction SilentlyContinue |
            Where-Object { $_.PSChildName -like 'io.mpv.*' } |
            ForEach-Object {
                Export-Key "$hive\Software\Classes\$($_.PSChildName)" ("${hive}_Classes_" + $_.PSChildName)
            }
    }
}

# ---------- 4. 清理残留 / 统一到单一官方注册 ----------
$KeepOfficialClassNames = @('io.mpv.file', 'io.mpv.url')
if ($OfficialRoot -eq 'HKCU') {
    # 删除 HKLM 下全部 mpv 注册（旧第三方 + 可能存在的重复官方注册）
    foreach ($k in Get-ChildItem -LiteralPath 'HKLM:\Software\Classes' -ErrorAction SilentlyContinue |
                     Where-Object { $_.PSChildName -like 'io.mpv.*' }) {
        Del-Key "HKLM\Software\Classes\$($k.PSChildName)"
    }
    foreach ($ext in 'exe', 'com') {
        Del-Key "HKLM\Software\Microsoft\Windows\CurrentVersion\App Paths\mpv.$ext"
    }
    Del-Key 'HKLM\Software\Classes\Applications\mpv.exe'
    Del-Key 'HKLM\Software\Clients\Media\mpv'
    Del-Key 'HKLM\Software\Microsoft\Windows\CurrentVersion\Uninstall\mpv'
    Del-Val 'HKLM\Software\RegisteredApplications' 'mpv'
    Remove-MpvAutoplay 'HKLM'

    # 清理 HKCU 中可能残留的旧按扩展名 ProgID（保留官方 file/url）
    foreach ($k in Get-ChildItem -LiteralPath 'HKCU:\Software\Classes' -ErrorAction SilentlyContinue |
                     Where-Object { $_.PSChildName -like 'io.mpv.*' -and $_.PSChildName -notin $KeepOfficialClassNames }) {
        Del-Key "HKCU\Software\Classes\$($k.PSChildName)"
    }
} else {
    # 官方注册位于 HKLM：保留官方键，只清 HKCU 重复/残留，以及 HKLM 的旧按扩展名 ProgID
    foreach ($ext in 'exe', 'com') {
        Del-Key "HKCU\Software\Microsoft\Windows\CurrentVersion\App Paths\mpv.$ext"
    }
    Del-Key 'HKCU\Software\Classes\Applications\mpv.exe'
    Del-Key 'HKCU\Software\Clients\Media\mpv'
    Del-Key 'HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\mpv'
    Del-Val 'HKCU\Software\RegisteredApplications' 'mpv'
    foreach ($k in Get-ChildItem -LiteralPath 'HKCU:\Software\Classes' -ErrorAction SilentlyContinue |
                     Where-Object { $_.PSChildName -like 'io.mpv.*' }) {
        Del-Key "HKCU\Software\Classes\$($k.PSChildName)"
    }
    Remove-MpvAutoplay 'HKCU'

    $keepClass = $KeepOfficialClassNames + @('io.mpv.bluray', 'io.mpv.cdda', 'io.mpv.dvd', 'io.mpv.dvda')
    foreach ($k in Get-ChildItem -LiteralPath 'HKLM:\Software\Classes' -ErrorAction SilentlyContinue |
                     Where-Object { $_.PSChildName -like 'io.mpv.*' -and $_.PSChildName -notin $keepClass }) {
        Del-Key "HKLM\Software\Classes\$($k.PSChildName)"
    }
    # 清理 HKLM Capabilities 里指向已失效旧 ProgID 的值
    foreach ($v in Get-Vals $CapHKLM) {
        if ([string]$v.Value -ne $OfficialProgId) {
            if ($MediaExts.Contains($v.Name)) {
                Set-Val $CapHKLM $v.Name $OfficialProgId
            } else {
                Del-Val $CapHKLM $v.Name
            }
        }
    }
}

# ---------- 5. 补齐 Capabilities / SupportedTypes / DefaultIcon ----------
$CapTarget = if ($OfficialRoot -eq 'HKCU') { $CapHKCU } else { $CapHKLM }
$SupTarget = if ($OfficialRoot -eq 'HKCU') {
    'HKCU\Software\Classes\Applications\mpv.exe\SupportedTypes'
} else {
    'HKLM\Software\Classes\Applications\mpv.exe\SupportedTypes'
}
$FileProgKey = if ($OfficialRoot -eq 'HKCU') {
    'HKCU\Software\Classes\io.mpv.file'
} else {
    'HKLM\Software\Classes\io.mpv.file'
}
foreach ($ext in $MediaExts) {
    Set-Val $CapTarget $ext $OfficialProgId
    Set-Val $SupTarget $ext ''
}
Set-Val "$FileProgKey\DefaultIcon" '(Default)' "$MpvExe,0"

# 通知 Shell 刷新文件关联/图标
Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class MpvFixShellNotify {
    [DllImport("shell32.dll")] public static extern void SHChangeNotify(int eventId, uint flags, IntPtr item1, IntPtr item2);
}
"@
[MpvFixShellNotify]::SHChangeNotify(0x08000000, 0, [IntPtr]::Zero, [IntPtr]::Zero)

Write-Host ''
Write-Host "完成。备份位于：$BackupDir" -ForegroundColor Green
Write-Host "视频/音频扩展名已映射到 ${OfficialRoot}\...\io.mpv.file，DefaultIcon = $MpvExe,0"
Write-Host '下一步：以普通用户身份在 VimReader 中触发「恢复 mpv 默认播放器」，重写 UserChoice。'
