<#
.SYNOPSIS
    Opens a play-test room (B1-07, or B1-09 for the employee-borne lesson) or the frozen street
    in a normal game window to play it.

.DESCRIPTION
    Click in the window to take the mouse; Esc gives it back. F1 shows the controls, F3 cycles
    the graphics preset (low, balanced, high). With -Autopilot the room plays itself unseen,
    saves screenshots and playtest_report.json to -Out, and exits with 0 when every check
    passed.

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File tools\play.ps1
.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File tools\play.ps1 -Quality low
.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File tools\play.ps1 -Scene surface
.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File tools\play.ps1 -Scene wearer
.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File tools\play.ps1 -Scene shaft
.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File tools\play.ps1 -Autopilot -Out build\playtest\check
#>
param(
    # room: the B1-07 test room; its exit leads on to ledge (B1-08), ice (B1-10) and wearer.
    # ledge: the fallen locker is the step up. ice: the floor hides the vessel. wearer: the B1-09 room paid with the wearer's own time (P33).
    # surface: the frozen street at 16:47. shaft: the glass lift down the central shaft (C28).
    [ValidateSet('room', 'ledge', 'ice', 'wearer', 'surface', 'shaft')]
    [string] $Scene = 'room',
    [ValidateSet('low', 'balanced', 'high')]
    [string] $Quality = 'balanced',
    [switch] $Autopilot,
    # Unseen like -Autopilot, but only looks round and touches the props (tour_report.json).
    [switch] $Tour,
    [string] $Out = '',
    # Autopilot only: drawn frames per simulated second (physics stays at 60 ticks) and the
    # window size. Fewer and smaller frames make a check run finish sooner on a slow GPU.
    [ValidateSet(20, 30, 60)]
    [int] $Fps = 60,
    [string] $Size = '1600x900'
)

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$GameDir = Join-Path $Root 'game'
$Godot = Join-Path $Root '.tools\godot\Godot_v4.8-stable_win64.exe'
if ($Autopilot -or $Tour) {
    # The console build waits for the run and passes its exit code through.
    $Godot = Join-Path $Root '.tools\godot\Godot_v4.8-stable_win64_console.exe'
}
if (-not (Test-Path $Godot)) {
    throw "Godot not found at $Godot (run tools\dev.ps1 import once)"
}
$scenePath = @{
    room    = 'res://stages/playtest/playtest_room.tscn'
    ledge   = 'res://stages/playtest/playtest_ledge.tscn'
    ice     = 'res://stages/playtest/playtest_ice.tscn'
    wearer  = 'res://stages/playtest/playtest_wearer.tscn'
    surface = 'res://stages/playtest/playtest_surface.tscn'
    shaft   = 'res://stages/playtest/playtest_shaft.tscn'
}[$Scene]
$arguments = @('--path', $GameDir, '--rendering-driver', 'vulkan')
# Without -Quality the game uses the quality chosen in its settings; checks always fix it.
$userArguments = @()
if ($Autopilot -or $Tour -or $PSBoundParameters.ContainsKey('Quality')) {
    $userArguments += "--quality=$Quality"
}
if ($Autopilot -or $Tour) {
    if ($Out -eq '') {
        $Out = Join-Path $Root 'build\playtest\autopilot'
    }
    $Out = [System.IO.Path]::GetFullPath($Out)
    New-Item -ItemType Directory -Force -Path $Out | Out-Null
    # A fixed step keeps the run reproducible.
    $arguments += @('--windowed', '--resolution', $Size, '--fixed-fps', "$Fps")
    $userArguments += @($(if ($Tour) { '--tour' } else { '--autopilot' }), "--out=$($Out -replace '\\', '/')")
}
$arguments += @($scenePath, '--') + $userArguments
if ($Autopilot -or $Tour) {
    # On a desktop of its own: no window, no focus, no task bar button.
    . (Join-Path $PSScriptRoot 'hidden.ps1')
    $code = Invoke-Hidden $Godot $arguments
    Write-Host "exit $code, report in $Out"
    exit $code
}
Start-Process -FilePath $Godot -ArgumentList $arguments
