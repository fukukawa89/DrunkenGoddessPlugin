param(
    [string]$GameDir = "",
    [switch]$RemoveUE4SS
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

    throw "未自动检测到游戏目录，请通过 -GameDir 指定 Steam 游戏根目录，例如：`n  .\scripts\uninstall.ps1 -GameDir `"C:\Program Files (x86)\Steam\steamapps\common\PUKEY_GODDESS_SHOT_TRICK`""
}

$GameDir = Resolve-GameDir -ExplicitDir $GameDir
$Win64Dir = Join-Path $GameDir "PUKEY_GODDESS_SHOT_TRICK\Binaries\Win64"
$Ue4ssDir = Join-Path $Win64Dir "ue4ss"
$TargetModDir = Join-Path $Ue4ssDir "Mods\DrunkenGoddessHelper"

if (Test-Path $TargetModDir) {
    Remove-Item -Recurse -Force $TargetModDir
    Write-Host "已移除插件目录: $TargetModDir" -ForegroundColor Green
} else {
    Write-Host "未检测到已安装的插件目录: $TargetModDir" -ForegroundColor Yellow
}

$ModsTxt = Join-Path $Ue4ssDir "Mods\mods.txt"
if (Test-Path $ModsTxt) {
    $Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    $mods = [System.IO.File]::ReadAllText($ModsTxt, [System.Text.Encoding]::UTF8).TrimStart([char]0xFEFF)
    $mods = [regex]::Replace($mods, "(?m)^DrunkenGoddessHelper\s*:.*\r?\n?", "")
    [System.IO.File]::WriteAllText($ModsTxt, $mods, $Utf8NoBom)
}

if ($RemoveUE4SS) {
    if (Test-Path $Ue4ssDir) { Remove-Item -Recurse -Force $Ue4ssDir }
    $ProxyDll = Join-Path $Win64Dir "dwmapi.dll"
    if (Test-Path $ProxyDll) { Remove-Item -Force $ProxyDll }
    Write-Host "已彻底卸载 UE4SS 及代理 DLL。" -ForegroundColor Green
} else {
    Write-Host "提示：如需连同 UE4SS 一并卸载，请加参数 -RemoveUE4SS。" -ForegroundColor Yellow
}
