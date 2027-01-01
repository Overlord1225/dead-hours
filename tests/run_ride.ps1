# Players together: a host with clients A, B and C, then the same three on a dedicated server (tests/ride.gd).
# Usage: powershell -File tests/run_ride.ps1 [-Godot <path>] [-Port <udp port>] [-Only hosted|server]  (or set GODOT)
param(
	[string]$Godot = $(if ($env:GODOT) { $env:GODOT } else { "godot" }),
	[int]$Port = 18940,
	[string]$Only = ""
)
$project = Split-Path -Parent $PSScriptRoot
$work = Join-Path $env:TEMP "dh_ride_$Port"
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
function Test-Clients($kind, $serverPort) {
	$script = @("--script", "res://tests/ride.gd", "--")
	$started = @{}
	foreach ($role in @("B", "C", "A")) {  # A conducts, so it joins last
		$started[$role] = Start-Game "$kind$role" ($script + @($role, "$serverPort", $kind))
		Wait-Text "$kind$role" "UP $role"
	}
	foreach ($role in @("A", "B", "C")) {
		$p = $started[$role]
		if (-not $p.WaitForExit($(if ($role -eq "A") { 420000 } else { 30000 }))) { Write-Output "TIMEOUT: killing pid $($p.Id)"; Stop-Process -Id $p.Id -Force }
	}
	foreach ($role in @("A", "B", "C")) {
		$n = "$kind$role"
		Get-Content "$work\$n.out" | Where-Object { $_ -match "FAIL|NOTE|done:" -or ($role -eq "A" -and $_ -match "PASS") } | ForEach-Object { Write-Output "[$n] $_" }
		$errors = @(Select-String -Path "$work\$n.err" -Pattern 'SCRIPT ERROR|Node not found: "World/.*/Sync"')
		if ($errors.Count -gt 0) { Write-Output "FAIL  [$n] $($errors.Count) error(s), first: $($errors[0].Line)"; $script:fails++ }
	}
	if (-not (Select-String -Path "$work\${kind}A.out" -Pattern "A done: 0 failure" -Quiet)) { $script:fails++ }
}

if ($Only -ne "server") {
	Write-Output "== hosted game =="
	$h = Start-Game "host" @("--script", "res://tests/ride.gd", "--", "host", "$Port", "hosted")
	Wait-Text "host" "UP host"
	Test-Clients "hosted" $Port
	if (-not $h.WaitForExit(10000)) { Stop-Process -Id $h.Id -Force }
	$errors = @(Select-String -Path "$work\host.err" -Pattern 'SCRIPT ERROR')
	if ($errors.Count -gt 0) { Write-Output "FAIL  [host] $($errors.Count) error(s), first: $($errors[0].Line)"; $fails++ }
	Get-Content "$work\host.out" | Where-Object { $_ -match "FAIL|NOTE" } | ForEach-Object { Write-Output "[host] $_" }
}
if ($Only -ne "hosted") {
	Write-Output "== dedicated server =="
	$sp = $Port + 10
	$data = (Join-Path $work "data").Replace("\", "/")
	$env:DEAD_HOURS_TEST_MAPS = "1"  # lets the server run the Town map
	Set-Content "$work\server.cfg" "[server]`nname=`"Ride`"`nmap=`"town`"`nport=$sp`nmax_players=4`nadmins=`"ride-A`"`nsave_dir=`"$data`"`n"
	$s = Start-Game "server" @("--", "--server", "--config", "`"$work\server.cfg`"")
	Wait-Text "server" "Ready\."
	Test-Clients "server" $sp
	if (-not $s.HasExited) { Stop-Process -Id $s.Id -Force }
	$errors = @(Select-String -Path "$work\server.err" -Pattern 'SCRIPT ERROR')
	if ($errors.Count -gt 0) { Write-Output "FAIL  [server] $($errors.Count) error(s), first: $($errors[0].Line)"; $fails++ }
}

Write-Output "---- ride: $fails failure(s) ----"
exit $(if ($fails -gt 0) { 1 } else { 0 })
