[CmdletBinding()]
param(
    [string]$Godot,
    [switch]$Windowed
)

$ErrorActionPreference = 'Stop'
$project = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if (-not $Godot) {
    $exe = Get-Command 'Godot_v*_console.exe' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $exe) {
        $exe = Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_*\*_console.exe" | Select-Object -First 1
        $Godot = $exe.FullName
    } else {
        $Godot = $exe.Source
    }
}
if (-not $Godot -or -not (Test-Path -LiteralPath $Godot -PathType Leaf)) {
    throw 'Supply the Godot 4.7.2 console executable with -Godot.'
}
$run = Join-Path ([IO.Path]::GetTempPath()) ('frontier-tests-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $run
Write-Output "Evidence: $run"
$failed = [Collections.Generic.List[string]]::new()

function Start-Suite($Name, [string[]]$Options) {
    $arguments = @('--path', $project, '--log-file', (Join-Path $run "$Name.engine.log")) + $Options
    $quoted = $arguments | ForEach-Object { '"' + $_ + '"' }
    return Start-Process -FilePath $Godot -ArgumentList $quoted -WorkingDirectory $project -PassThru -WindowStyle Hidden -RedirectStandardOutput (Join-Path $run "$Name.out") -RedirectStandardError (Join-Path $run "$Name.err")
}

function Check-Suite($Name, $Process, $Marker, $Timeout = 90) {
    if (-not $Process.WaitForExit($Timeout * 1000)) {
        $Process.Kill()
        $Process.WaitForExit()
        $failed.Add("$Name (timeout)")
        return
    }
    $lines = @(Get-Content -LiteralPath (Join-Path $run "$Name.out") -Encoding UTF8) + @(Get-Content -LiteralPath (Join-Path $run "$Name.err") -Encoding UTF8)
    $errorsFound = @($lines | Select-String '^\s*(SCRIPT ERROR:|ERROR:|FAIL |WARNING:.*leaked at exit)')
    if ($Process.ExitCode -ne 0 -or $errorsFound.Count -or ($Marker -and -not ($lines -match $Marker))) {
        $failed.Add($Name)
        Write-Output "FAIL $Name (exit $($Process.ExitCode))"
        $lines | Select-Object -Last 35 | Write-Output
    } else {
        Write-Output "PASS $Name"
    }
}

$previousCapture = $env:FRONTIER_SCREENSHOTS
try {
    $env:FRONTIER_SCREENSHOTS = if ($Windowed) { $run } else { $null }
    Check-Suite 'import' (Start-Suite 'import' @('--headless', '--import')) ''
    if ($failed.Count) { throw "Import failed. See $run" }
    $suites = @(
        @('systems','p2p3_system_test','P2/P3 system checks: PASS'),
        @('raid','frontier_raid_test','P5 module checks: PASS'),
        @('lobby','frontier_playtest','Frontier playtest failures: 0'),
        @('walk','frontier_walk_test','Walk and harvest failures: 0'),
        @('recovery','frontier_recovery_test','Build combat and recovery failures: 0'),
        @('reach','frontier_weapon_reach_test','Weapon reach failures: 0'),
        @('equipment','frontier_equipment_test','Equipment playtest failures: 0'),
        @('fishing','frontier_fishing_test','Fishing playtest failures: 0')
    )
    foreach ($suite in $suites) {
        $options = @('--disable-vsync', '--fixed-fps', '60', '--script', "res://tests/$($suite[1]).gd")
        if (-not $Windowed -or $suite[0] -in @('systems','raid')) { $options = @('--headless') + $options }
        Check-Suite $suite[0] (Start-Suite $suite[0] $options) $suite[2]
    }

    $udp = [Net.Sockets.UdpClient]::new([Net.IPEndPoint]::new([Net.IPAddress]::Loopback, 0))
    try { $port = $udp.Client.LocalEndPoint.Port } finally { $udp.Dispose() }
    $network = @('--headless','--max-fps','60','--script','res://tests/frontier_coop_test.gd','--')
    $server = Start-Suite 'host' ($network + @('host', $port, $run))
    try {
        $client = Start-Suite 'client' ($network + @('client', $port, $run))
        try {
            Check-Suite 'client' $client 'Co-op client failures: 0' 35
            Check-Suite 'host' $server 'Co-op host failures: 0' 35
        } finally {
            if (-not $client.HasExited) { $client.Kill() }
        }
    } finally {
        if (-not $server.HasExited) { $server.Kill() }
    }
} finally {
    $env:FRONTIER_SCREENSHOTS = $previousCapture
}
if ($failed.Count) { throw ("Failed suites: " + ($failed -join ', ') + ". See $run") }
Write-Output "All gameplay suites passed. Evidence: $run"
