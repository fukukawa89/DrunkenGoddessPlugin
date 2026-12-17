param(
    [string]$GameDir = "",
    [string]$Ue4ssZip = "",
    [switch]$SkipBuild
)

$ErrorActionPreference = "Stop"

function Resolve-GameDir {
    param([string]$ExplicitDir)

    if (-not [string]::IsNullOrWhiteSpace($ExplicitDir)) {
        return $ExplicitDir
    }

    $steamRoots = New-Object System.Collections.Generic.List[string]
    $regLocations = @(
        @{ Path = "HKCU:\Software\Valve\Steam"; Name = "SteamPath" },
        @{ Path = "HKLM:\SOFTWARE\WOW6432Node\Valve\Steam"; Name = "InstallPath" },
        @{ Path = "HKLM:\SOFTWARE\Valve\Steam"; Name = "InstallPath" }
    )
    foreach ($entry in $regLocations) {
        try {
            $val = (Get-ItemProperty -Path $entry.Path -Name $entry.Name -ErrorAction SilentlyContinue).($entry.Name)
            if (-not [string]::IsNullOrWhiteSpace($val)) {
                $normalized = $val -replace "/", "\"
                if (-not $steamRoots.Contains($normalized)) {
                    $steamRoots.Add($normalized)
                }
            }
        } catch { }
    }

    $libraryRoots = New-Object System.Collections.Generic.List[string]
    foreach ($root in $steamRoots) {
        if (-not $libraryRoots.Contains($root)) { $libraryRoots.Add($root) }
        $vdfPath = Join-Path $root "steamapps\libraryfolders.vdf"
        if (Test-Path $vdfPath) {
            $vdfContent = Get-Content -Path $vdfPath -Raw -Encoding UTF8
            $matches = [regex]::Matches($vdfContent, '"path"\s+"([^"]+)"')
            foreach ($m in $matches) {
                $lib = ($m.Groups[1].Value -replace '\\\\', '\')
                if (-not $libraryRoots.Contains($lib)) { $libraryRoots.Add($lib) }
            }
        }
    }

    foreach ($lib in $libraryRoots) {
        $candidate = Join-Path $lib "steamapps\common\PUKEY_GODDESS_SHOT_TRICK"
        $win64 = Join-Path $candidate "PUKEY_GODDESS_SHOT_TRICK\Binaries\Win64"
        if (Test-Path $win64) {
            return $candidate
        }
    }

    throw "未自动检测到游戏目录，请通过 -GameDir 指定 Steam 游戏根目录，例如：`n  .\scripts\install.ps1 -GameDir `"C:\Program Files (x86)\Steam\steamapps\common\PUKEY_GODDESS_SHOT_TRICK`""
}

$RepoRoot = Split-Path -Parent $PSScriptRoot
$GameDir = Resolve-GameDir -ExplicitDir $GameDir
$Win64Dir = Join-Path $GameDir "PUKEY_GODDESS_SHOT_TRICK\Binaries\Win64"
$Ue4ssDir = Join-Path $Win64Dir "ue4ss"
$TargetModDir = Join-Path $Ue4ssDir "Mods\DrunkenGoddessHelper"
$SourceModDir = Join-Path $RepoRoot "mods\DrunkenGoddessHelper"
$PanelProj = Join-Path $RepoRoot "overlay\DrunkenGoddessPanel\DrunkenGoddessPanel.csproj"
$PanelOutDir = Join-Path $SourceModDir "panel"

if (-not (Test-Path $Win64Dir)) {
    throw "未找到游戏目录: $Win64Dir"
}

Write-Host "已定位游戏目录: $GameDir" -ForegroundColor Green

if ($SkipBuild) {
    Write-Host "[1/4] 跳过面板编译（使用已有 panel 目录产物）..." -ForegroundColor Yellow
} else {
    $dotnetCmd = Get-Command dotnet -ErrorAction SilentlyContinue
    if ($dotnetCmd) {
        Write-Host "[1/4] 编译多语言悬浮控制面板..." -ForegroundColor Cyan
        dotnet build $PanelProj -c Release -o $PanelOutDir
        if ($LASTEXITCODE -ne 0) { throw "面板编译失败，请确认已安装 .NET 9 SDK。" }
    } elseif (Test-Path (Join-Path $PanelOutDir "DrunkenGoddessPanel.exe")) {
        Write-Host "[1/4] 未检测到 dotnet SDK，沿用预编译悬浮面板。" -ForegroundColor Yellow
    } else {
        throw "未检测到 dotnet 命令且不存在预编译面板，请先安装 .NET 9 SDK 或下载 Release 预编译包。"
    }
}

if (-not (Test-Path (Join-Path $Ue4ssDir "UE4SS.dll"))) {
    if ([string]::IsNullOrWhiteSpace($Ue4ssZip)) {
        $depsDir = Join-Path $RepoRoot "deps"
        if (Test-Path $depsDir) {
            $foundZip = Get-ChildItem -Path $depsDir -Filter "UE4SS*.zip" -File | Sort-Object LastWriteTime -Descending | Select-Object -First 1
            if ($foundZip) { $Ue4ssZip = $foundZip.FullName }
        }
    }

    if ([string]::IsNullOrWhiteSpace($Ue4ssZip) -or -not (Test-Path $Ue4ssZip)) {
        throw ("未在游戏目录检测到 UE4SS，且未找到本地 UE4SS 压缩包。`n" +
               "请先从 https://github.com/UE4SS-RE/RE-UE4SS/releases 下载 UE4SS v4.0.0+（实验版/正式版），然后任选一种方式：`n" +
               "  1. 将压缩包直接解压到: $Win64Dir`n" +
               "  2. 将压缩包放入本仓库的 deps\ 目录后重新运行本脚本`n" +
               "  3. 运行时指定参数: -Ue4ssZip `"<UE4SS压缩包路径>`"")
    }

    Write-Host "[2/4] 解压 UE4SS 到游戏目录..." -ForegroundColor Cyan
    Expand-Archive -Path $Ue4ssZip -DestinationPath $Win64Dir -Force
} else {
    Write-Host "[2/4] 检测到 UE4SS 已安装，保留现有核心文件。" -ForegroundColor Green
}

Write-Host "[3/4] 部署 DrunkenGoddessHelper 插件..." -ForegroundColor Cyan
if (Test-Path $TargetModDir) { Remove-Item -Recurse -Force $TargetModDir }
Copy-Item -Path $SourceModDir -Destination $TargetModDir -Recurse -Force
$IpcDir = Join-Path $TargetModDir "ipc"
if (Test-Path $IpcDir) { Remove-Item -Recurse -Force $IpcDir }
New-Item -ItemType Directory -Force -Path $IpcDir | Out-Null

Write-Host "[4/4] 配置 UE4SS-settings.ini 与 mods.txt..." -ForegroundColor Cyan
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

$IniPath = Join-Path $Ue4ssDir "UE4SS-settings.ini"
$ini = [System.IO.File]::ReadAllText($IniPath, [System.Text.Encoding]::UTF8).TrimStart([char]0xFEFF)
$ini = $ini -replace "bForceGUObjectArrayForIteration\s*=\s*false", "bForceGUObjectArrayForIteration = true"
$ini = $ini -replace "EnableHotReloadSystem\s*=\s*0", "EnableHotReloadSystem = 1"
$ini = $ini -replace "GuiConsoleEnabled\s*=\s*0", "GuiConsoleEnabled = 1"
$ini = $ini -replace "GuiConsoleVisible\s*=\s*1", "GuiConsoleVisible = 0"
# 移除可能指向外部开发目录的 +ModsFolderPaths 以避免重复加载同名插件
$ini = [regex]::Replace($ini, "(?m)^\+ModsFolderPaths\s*=.*\r?\n?", "")
[System.IO.File]::WriteAllText($IniPath, $ini, $Utf8NoBom)

$ModsTxt = Join-Path $Ue4ssDir "Mods\mods.txt"
$mods = [System.IO.File]::ReadAllText($ModsTxt, [System.Text.Encoding]::UTF8).TrimStart([char]0xFEFF)
if ($mods -notmatch "(?m)^DrunkenGoddessHelper\s*:") {
    $mods = "DrunkenGoddessHelper : 1`r`n" + $mods
}
[System.IO.File]::WriteAllText($ModsTxt, $mods, $Utf8NoBom)
[System.IO.File]::WriteAllText((Join-Path $TargetModDir "enabled.txt"), "", $Utf8NoBom)

Write-Host "`n安装完成！请直接从 Steam 启动《酒鬼女神的酒诡》。" -ForegroundColor Green
Write-Host "按 F1 或 Insert 可随时显示/隐藏控制面板。" -ForegroundColor Yellow
