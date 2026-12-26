<#
.SYNOPSIS
    Bakes the LightmapGI of one or more scenes and verifies the result.

.DESCRIPTION
    Godot 4.8 cannot bake lightmaps headless or from a script, so this driver runs a windowed
    editor with the dot_bake plugin (game/addons/dot_bake), which presses the editor's own
    "Bake Lightmaps" button for every scene, saves it and quits. Godot's exit code after a
    bake is not trustworthy, so the result is judged by the output files and the log:

      1. import             headless --import (classes and resources up to date)
      2. prepare            snapshot of <scene>.lmbake and <scene>.exr (bake_cli.gd)
      3. bake               windowed editor, --language en, Vulkan, with a timeout
      4. verify             outputs changed, one OK line per scene, no BAKE_ERROR / SCRIPT ERROR
         (3 and 4 repeat, up to -Attempts times, only when the GPU driver reset during the bake)

    The Godot editor ignores game/override.cfg, so for the duration of the run the driver
    appends override.cfg (when present) and, if needed, an [editor_plugins] line enabling
    dot_bake to the working copy of game/project.godot. The editor may also rewrite
    project.godot when it saves. Either way the file is restored byte for byte afterwards, so
    no change to project.godot survives a bake.

    The editor window opens on a hidden desktop of its own (tools/hidden.ps1), so the bake never
    shows on the screen or takes the focus. Needs a real GPU and a desktop session. Exit code 0 when every scene
    baked and verified.

.EXAMPLE
    pwsh tools/bake/bake.ps1 -Scenes res://tests/visual/scenes/lookdev_room.tscn
.EXAMPLE
    pwsh tools/dev.ps1 bake -BakeArgs @('-Scenes', 'res://stages/edu_01/edu_01.tscn')
#>
[CmdletBinding()]
param(
    # Scenes to bake (res:// paths), each with one LightmapGI node.
    [Parameter(Mandatory = $true)]
    [string[]] $Scenes,
    # Seconds the editor may run before it is killed.
    [int] $TimeoutSeconds = 1800,
    # Where the editor window opens (x,y in screen pixels). The default is far off-screen so a
    # bake never covers the desktop or takes the focus; a window keeps rendering there.
    [ValidatePattern('^-?\d+,-?\d+$')]
    [string] $WindowPosition = '-20000,200',
    # Attempts when the GPU driver resets during a bake ("Vulkan device was lost": known on the
    # integrated Radeon, docs/tech/research/rendering.md section 2.4). Other failures never retry.
    [ValidateRange(1, 5)]
    [int] $Attempts = 3,
    # rendering/lightmapping/bake_performance/max_rays_per_pass for this run; 0 keeps the value
    # of project.godot (1: the safest and slowest). Bake time is roughly proportional to
    # (atlas texels / region_size^2) * (rays of the quality / this value), so a large room at
    # 1 ray per pass takes tens of minutes; 8 was stable on the integrated Radeon.
    [ValidateRange(0, 64)]
    [int] $RaysPerPass = 0
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$GameDir = Join-Path $RepoRoot 'game'
$LogDir = Join-Path $RepoRoot 'build\logs'
$StateDir = Join-Path $RepoRoot 'build\bake'
$GodotExe = $env:GODOT_BIN
if ([string]::IsNullOrEmpty($GodotExe)) {
    $GodotExe = Join-Path $RepoRoot '.tools\godot\Godot_v4.8-stable_win64_console.exe'
}
$PluginCfg = 'res://addons/dot_bake/plugin.cfg'
$ProjectFile = Join-Path $GameDir 'project.godot'
$OverrideFile = Join-Path $GameDir 'override.cfg'
$SceneList = ($Scenes | ForEach-Object { $_ -split ',' } | Where-Object { $_ }) -join ','

function Invoke-Godot([string[]] $Arguments, [int] $Seconds, [string] $LogFile) {
    $all = @('--log-file', ($LogFile -replace '\\', '/')) + $Arguments
    $quoted = $all | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } }
    if ($Arguments -notcontains '--headless') {
        . (Join-Path $RepoRoot 'tools\hidden.ps1')
        return Invoke-Hidden $GodotExe $all $Seconds
    }
    $process = Start-Process -FilePath $GodotExe -ArgumentList $quoted -NoNewWindow -PassThru
    $null = $process.Handle  # keeps ExitCode readable after the process ends
    if (-not $process.WaitForExit($Seconds * 1000)) {
        Write-Host "timed out after $Seconds s; killing Godot" -ForegroundColor Red
        & taskkill.exe /PID $process.Id /T /F | Out-Null
        return 124
    }
    $process.WaitForExit()
    return $process.ExitCode
}

function Get-BakeProjectText([string] $Original) {
    # Later sections and keys override earlier ones when Godot parses project.godot.
    $text = $Original.TrimEnd() + "`n"
    if (Test-Path -LiteralPath $OverrideFile) {
        $text += "`n; --- appended by tools/bake/bake.ps1 from override.cfg, restored after the bake ---`n"
        $text += (Get-Content -LiteralPath $OverrideFile -Raw).TrimEnd() + "`n"
    }
    if ($RaysPerPass -gt 0) {
        $text += "`n[rendering]`n`nlightmapping/bake_performance/max_rays_per_pass=$RaysPerPass`n"
    }
    if ($text -notmatch [regex]::Escape($PluginCfg)) {
        $enabled = [regex]::Matches($text, '(?m)^enabled=PackedStringArray\((.*)\)\s*$')
        $list = if ($enabled.Count -gt 0) { $enabled[$enabled.Count - 1].Groups[1].Value + ', ' } else { '' }
        $text += "`n[editor_plugins]`n`nenabled=PackedStringArray($list`"$PluginCfg`")`n"
    }
    return $text
}

if (-not (Test-Path -LiteralPath $GodotExe)) {
    Write-Host "Godot not found: $GodotExe (run tools/setup.ps1 or set GODOT_BIN)" -ForegroundColor Red
    exit 2
}
New-Item -ItemType Directory -Force -Path $LogDir, $StateDir | Out-Null
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$stateFile = Join-Path $StateDir "state-$stamp.json"
$projectBytes = [System.IO.File]::ReadAllBytes($ProjectFile)
$exitCode = 1

# One pass: a failed step leaves with 'break', so the report and 'exit $exitCode' below always
# run. ('return' here would end the script with exit code 0.)
do {
try {
    $original = [System.Text.Encoding]::UTF8.GetString($projectBytes)
    $bakeText = Get-BakeProjectText $original
    if ($bakeText -ne $original) {
        [System.IO.File]::WriteAllText($ProjectFile, $bakeText, (New-Object System.Text.UTF8Encoding($false)))
        Write-Host 'project.godot extended for the bake (override.cfg and the dot_bake plugin); restored afterwards'
    }

    Write-Host "== bake: import"
    $code = Invoke-Godot @('--headless', '--path', $GameDir, '--import') 600 (Join-Path $LogDir 'bake-import.log')
    if ($code -ne 0) { Write-Host "import failed ($code)" -ForegroundColor Red; $exitCode = $code; break }

    Write-Host "== bake: prepare $SceneList"
    $code = Invoke-Godot @('--headless', '--path', $GameDir, '-s', 'res://addons/dot_bake/bake_cli.gd', '--', '--prepare', "--scenes=$SceneList", "--state=$($stateFile -replace '\\', '/')") 120 (Join-Path $LogDir 'bake-prepare.log')
    if ($code -ne 0) { Write-Host "prepare failed ($code)" -ForegroundColor Red; $exitCode = 2; break }

    for ($attempt = 1; $attempt -le $Attempts; $attempt++) {
        $bakeLog = Join-Path $LogDir "bake-$stamp-$attempt.log"
        Write-Host "== bake: editor, attempt $attempt of $Attempts (log $bakeLog)"
        $started = Get-Date
        $code = Invoke-Godot @('--editor', '--language', 'en', '--path', $GameDir, '--rendering-driver', 'vulkan', '--windowed', '--position', $WindowPosition, '--resolution', '1280x720', '--', "--bake=$SceneList") $TimeoutSeconds $bakeLog
        Write-Host ("editor exited with {0} after {1:N0} s (the exit code alone proves nothing)" -f $code, ((Get-Date) - $started).TotalSeconds)
        if ($code -eq 124) { $exitCode = 124; break }

        Write-Host "== bake: verify"
        $verifyLog = Join-Path $LogDir 'bake-verify.log'
        $code = Invoke-Godot @('--headless', '--path', $GameDir, '-s', 'res://addons/dot_bake/bake_cli.gd', '--', '--verify', "--scenes=$SceneList", "--state=$($stateFile -replace '\\', '/')", "--log=$($bakeLog -replace '\\', '/')") 120 $verifyLog
        Get-Content -LiteralPath $verifyLog | Where-Object { $_ -match 'DOT_BAKE PROBLEM|bake_cli:' } | ForEach-Object { Write-Host $_ }
        $exitCode = $code
        if ($code -eq 0) { break }
        $deviceLost = Select-String -LiteralPath $bakeLog -Pattern 'Vulkan device was lost' -Quiet
        if (-not $deviceLost) { break }
        Write-Host 'the GPU driver reset during the bake (Vulkan device lost)' -ForegroundColor Yellow
        Start-Sleep -Seconds 5
    }
}
finally {
    $now = [System.IO.File]::ReadAllBytes($ProjectFile)
    if ([Convert]::ToBase64String($now) -ne [Convert]::ToBase64String($projectBytes)) {
        [System.IO.File]::WriteAllBytes($ProjectFile, $projectBytes)
        Write-Host 'restored project.godot'
    }
}
} while ($false)

if ($exitCode -eq 0) {
    Write-Host 'ok   bake' -ForegroundColor Green
}
else {
    Write-Host "FAIL bake ($exitCode)" -ForegroundColor Red
}
exit $exitCode
