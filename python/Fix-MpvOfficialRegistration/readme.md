# Fix-MpvOfficialRegistration

清理旧第三方 mpv 安装包遗留的注册表关联，并把视频和音频文件的默认关联统一到官方 mpv 的 `io.mpv.file` ProgID，同时修复资源管理器里媒体文件显示“未知文件”图标的问题。

## 适用场景

- 曾经使用过第三方 mpv 安装包，后来改用了官方 mpv 包；
- 资源管理器中视频文件显示为空白/未知图标；
- 已用官方 mpv 执行过 `mpv --register`（官方注册在 HKCU，或管理员注册在 HKLM）。

根因：旧第三方包在 HKLM 写入了一批按扩展名区分的 ProgID（`io.mpv.mkv`、`io.mpv.mpeg4` 等），其 `DefaultIcon` 指向已不存在的 `installer\mpv-icon.ico`；而官方的 `mpv --register` 只注册单个 `io.mpv.file`，且不写 `DefaultIcon`。

## 操作步骤

### 1. 注册官方 mpv（普通用户）

在目标电脑上，以**普通用户**（不要用管理员）运行一次：

```bat
C:\Apps\mpv\mpv-register.bat
```

或命令：

```powershell
C:\Apps\mpv\mpv.com --no-config --register
```

> 必须用普通用户运行：管理员运行会把官方注册写进 HKLM（脚本也支持，但普通用户注册到 HKCU 是默认推荐方式）。

### 2. 运行修复脚本（管理员）

以管理员身份打开 PowerShell，在本目录下执行：

```powershell
powershell -ExecutionPolicy Bypass -File .\Fix-MpvOfficialRegistration.ps1
```

脚本会自动向上查找 `mpv.exe`（如 `C:\Apps\mpv\mpv.exe`）；找不到时可用 `-MpvExe` 指定：

```powershell
powershell -ExecutionPolicy Bypass -File .\Fix-MpvOfficialRegistration.ps1 -MpvExe C:\Apps\mpv\mpv.exe
```

如使用 PowerShell 7（`pwsh`），把上面的 `powershell` 换成 `pwsh` 即可，脚本同样兼容。也可在管理员 `pwsh` 窗口中直接执行：

```powershell
& 'C:\Apps\mpv\portable_config\python\Fix-MpvOfficialRegistration\Fix-MpvOfficialRegistration.ps1'
```

脚本会：

1. 将涉及的注册表键备份到 `%USERPROFILE%\mpv-regbackup-<时间戳>\`
2. 自动识别官方注册位于 HKCU 还是 HKLM
3. 收集原先 mpv 关联过的所有视频/音频扩展名（含 `.vob`、`.mts` 等旧第三方视频扩展名，以及 `.ape`、`.wv`、`.cue` 等音频/播放列表格式；附一份音频兜底列表，旧残留已清理的电脑也能得到一致覆盖）
4. 删除 HKLM 下旧第三方残留的 `io.mpv.<ext>`、Capabilities、Applications、App Paths、RegisteredApplications、Uninstall、AutoplayHandlers 项
5. 把这些视频/音频扩展名统一映射到官方 `io.mpv.file`（HKCU/HKLM Capabilities 与 SupportedTypes）
6. 给 `io.mpv.file` 补上 `DefaultIcon = <mpv.exe 路径>,0`（官方注册不写，Win10 下会显示空白页图标）
7. 通知 Shell 刷新图标

### 3. 重写默认播放器（普通用户）

以**普通用户**身份在 VimReader 中触发「恢复 mpv 默认播放器」菜单。

该功能使用的 `C:\Apps\VimReader\lib\system\MpvDefaults.ahk` 需为已适配官方注册的版本：它从 HKCU（兼容 HKLM）的 `Clients\Media\mpv\Capabilities\FileAssociations` 读取扩展名 → `io.mpv.file` 映射，重写 `PerceivedType=video/audio` 扩展名（含 `.dff`）的 `UserChoice`（ProgId + Hash），因此 mpv 也会成为默认音乐播放器，原本属于 foobar2000 / 夸克等的音频关联会被改为 mpv；图片等其它关联不受影响。

### 4. 刷新图标

刷新资源管理器（F5）或重启一次资源管理器；若仍显示旧图标，可注销/重启系统刷新图标缓存。

## 注意事项

- **脚本需要管理员权限**：开头有 `#Requires -RunAsAdministrator`。
- **脚本编码为 UTF-8 with BOM**：Windows PowerShell 5.1 读取无 BOM 的 UTF-8 时会把中文按 ANSI 解码，导致中文引号/注释破坏语法；若用编辑器修改脚本，请保留 UTF-8 BOM。
- **mpv.exe 路径**：脚本会自动向上查找同目录及上级目录的 `mpv.exe`；若位置不标准，请用 `-MpvExe` 指定。
- **处理视频和音频格式**：`PerceivedType` 为 `video` / `audio` 的扩展名（以及 `.dff`）会被收集并映射；图片、文档等其它关联保持不变。
- **幂等**：可重复运行，无副作用。
- **以后重新注册官方 mpv**：如果执行过 `mpv --unregister` 再 `--register`，`DefaultIcon` 会再次缺失、扩展名也会回到官方默认的 20 个视频 + 官方音频列表；重新运行本脚本即可恢复（会结合内置音频兜底列表、现有 UserChoice / Capabilities 重新收集）。
- **回滚**：备份目录里的 `.reg` 文件可双击导入恢复改动前的注册表状态，导入前请确认目标键。
- **其他电脑**：每台电脑都需要带过去：
  - 本目录的 `Fix-MpvOfficialRegistration.ps1`
  - 新版 `C:\Apps\VimReader\lib\system\MpvDefaults.ahk`

## 手动验证建议

修复完成后检查：

```powershell
# 旧第三方 ProgID 应只剩官方的 file/url
Get-ChildItem 'Registry::HKEY_CLASSES_ROOT' |
  Where-Object { $_.PSChildName -like 'io.mpv*' } |
  Select-Object -ExpandProperty PSChildName

# 视频/音频扩展名的 UserChoice 应指向 io.mpv.file（如 .mp4、.mp3、.flac）
Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\.mp4\UserChoice' |
  Select-Object ProgId
Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\.mp3\UserChoice' |
  Select-Object ProgId

# 统计指向 io.mpv.file 的 UserChoice 数量（本机参考值：视频 78 + 音频 65 = 143）
Get-ChildItem 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts' | ForEach-Object {
  $uc = Get-ItemProperty (Join-Path $_.PSPath 'UserChoice') -ErrorAction SilentlyContinue
  if ($uc.ProgId -eq 'io.mpv.file') { $_.PSChildName }
} | Measure-Object

# 官方 ProgID 的图标
Get-ItemProperty 'HKCU:\Software\Classes\io.mpv.file\DefaultIcon' -ErrorAction SilentlyContinue
```
