# Late join test: a host with a zombie and vehicles, client A, then client B once A is in the world. After that
# the same two clients on a dedicated server. Fails if a copy of an older node stands still on a client.
# Usage: powershell -File tests/run_late_join.ps1 [-Godot <path>] [-Port <udp port>]  (or set GODOT)
param(
	[string]$Godot = $(if ($env:GODOT) { $env:GODOT } else { "godot" }),
	[int]$Port = 18910
)
$project = Split-Path -Parent $PSScriptRoot
$work = Join-Path $env:TEMP "dh_late_$Port"
if (Test-Path $work) { Remove-Item -Recurse -Force $work }
New-Item -ItemType Directory -Force $work | Out-Null
$fails = 0

function Start-Game($name, $arguments) {
	$p = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput "$work\$name.out" -RedirectStandardError "$work\$name.err" `
		-ArgumentList (@("--headless", "--path", "`"$project`"") + $arguments)
	$null = $p.Handle  # keeps ExitCode readable
	return $p
}
function Wait-Text($name, $pattern) {
	$limit = [DateTime]::Now.AddSeconds(60)
	while ([DateTime]::Now -lt $limit) {
		if (Select-String -Path "$work\$name.out" -Pattern $pattern -Quiet) { return }
		Start-Sleep -Milliseconds 300
	}
	Write-Output "FAIL  $name never printed $pattern"
	$script:fails++
}
function Test-Clients($prefix, $serverPort) {
	$script = @("--script", "res://tests/late_join.gd", "--")
	$a = Start-Game "${prefix}A" ($script + @("A", "$serverPort"))
	Wait-Text "${prefix}A" "UP A"
	Start-Sleep -Seconds 3
	$b = Start-Game "${prefix}B" ($script + @("B", "$serverPort"))
	foreach ($p in @($b, $a)) {
		if (-not $p.WaitForExit(120000)) { Write-Output "TIMEOUT: killing pid $($p.Id)"; Stop-Process -Id $p.Id -Force }
	}
	foreach ($n in @("${prefix}A", "${prefix}B")) {
		Get-Content "$work\$n.out" | Where-Object { $_ -match "PASS|FAIL|done" } | ForEach-Object { Write-Output "[$n] $_" }
		if (-not (Select-String -Path "$work\$n.out" -Pattern "done: 0 failure" -Quiet)) { $script:fails++ }
		$lost = @(Select-String -Path "$work\$n.err" -Pattern 'Node not found: "World/.*/Sync"')
		if ($lost.Count -gt 0) { Write-Output "FAIL  [$n] $($lost.Count) synchronizer path(s) arrived before their node"; $script:fails++ }
	}
}

Write-Output "== hosted game =="
$h = Start-Game "host" @("--script", "res://tests/late_join.gd", "--", "host", "$Port")
Wait-Text "host" "UP host"
Test-Clients "hosted" $Port
if (-not $h.HasExited) { Stop-Process -Id $h.Id -Force }

Write-Output "== dedicated server =="
$sp = $Port + 10
$data = (Join-Path $work "data").Replace("\", "/")
$env:DEAD_HOURS_TEST_MAPS = "1"  # lets the server run the Town map
Set-Content "$work\server.cfg" "[server]`nname=`"Late`"`nmap=`"town`"`nport=$sp`nmax_players=4`nsave_dir=`"$data`"`n"
$s = Start-Game "server" @("--", "--server", "--config", "`"$work\server.cfg`"")
Wait-Text "server" "Ready\."
Test-Clients "server" $sp
if (-not $s.HasExited) { Stop-Process -Id $s.Id -Force }

Write-Output "---- late join: $fails failure(s) ----"
exit $(if ($fails -gt 0) { 1 } else { 0 })
