# Runs the two-process headless multiplayer test: host first, then a client joining 127.0.0.1.
# Usage: powershell -File tests/run_mp.ps1 [-Godot <path to godot exe>]  (or set the GODOT environment variable)
param(
	[string]$Godot = $(if ($env:GODOT) { $env:GODOT } else { "godot" })
)
$project = Split-Path -Parent $PSScriptRoot
$out = Join-Path $env:TEMP "dh_mp"
New-Item -ItemType Directory -Force $out | Out-Null

function Start-Godot($script, $name) {
	Start-Process -FilePath $Godot -PassThru -NoNewWindow `
		-ArgumentList "--headless", "--path", "`"$project`"", "--script", $script `
		-RedirectStandardOutput "$out\$name.out" -RedirectStandardError "$out\$name.err"
}

$hostProc = Start-Godot "res://tests/mp_host.gd" "host"
Start-Sleep -Seconds 6
$clientProc = Start-Godot "res://tests/mp_client.gd" "client"
$badProc = Start-Godot "res://tests/mp_badclient.gd" "badclient"

$limit = [DateTime]::Now.AddSeconds(220)
foreach ($p in @($hostProc, $clientProc, $badProc)) {
	$left = [int]($limit - [DateTime]::Now).TotalMilliseconds
	if ($left -lt 1000) { $left = 1000 }
	if (-not $p.WaitForExit($left)) {
		Write-Output "TIMEOUT: killing pid $($p.Id)"
		Stop-Process -Id $p.Id -Force
	}
}
Write-Output "===== HOST ====="
Get-Content "$out\host.out"
Write-Output "===== CLIENT ====="
Get-Content "$out\client.out"
Write-Output "===== OLD-VERSION CLIENT ====="
Get-Content "$out\badclient.out"
Write-Output "===== STDERR (errors only) ====="
Get-Content "$out\host.err", "$out\client.err" | Where-Object { $_ -match "ERROR|SCRIPT" }

# Each side must say it finished with no failed check; a timeout or a crash prints no such line.
$bad = @("host", "client", "badclient") | Where-Object { -not (Select-String -Quiet -Pattern "$_ done: 0 failure" -Path "$out\$_.out") }
if ($bad) {
	Write-Output "FAILED: $($bad -join ', ')"
	exit 1
}
Write-Output "ALL PASSED"
