# Dedicated server test: starts a real `--server` process, then two headless clients and an old-version
# client against it, then stops the server with /stop and restarts it to check the world was saved and reloads.
# Usage: powershell -File tests/run_server.ps1 [-Godot <path>]  (or set GODOT)
param(
	[string]$Godot = $(if ($env:GODOT) { $env:GODOT } else { "godot" })
)
$project = Split-Path -Parent $PSScriptRoot
$work = Join-Path $env:TEMP "dh_server"
if (Test-Path $work) { Remove-Item -Recurse -Force $work }
New-Item -ItemType Directory -Force $work | Out-Null
$port = 9123
$data = Join-Path $work "data"
$cfg = Join-Path $work "server.cfg"
$dataToml = $data.Replace("\", "/")
$env:DEAD_HOURS_TEST_MAPS = "1"  # lets the server run the Town map
Set-Content $cfg "[server]`nname=`"Test Server`"`nmap=`"town`"`nport=$port`nmax_players=4`nadmins=`"srv-test-A`"`nsave_dir=`"$dataToml`"`n"
$fails = 0

function Start-Server {
	$psi = New-Object System.Diagnostics.ProcessStartInfo
	$psi.FileName = $Godot
	$psi.Arguments = "--headless --path `"$project`" -- --server --config `"$cfg`""
	$psi.UseShellExecute = $false
	$psi.RedirectStandardInput = $true
	$psi.RedirectStandardOutput = $true
	$psi.RedirectStandardError = $true
	$psi.CreateNoWindow = $true
	$p = [System.Diagnostics.Process]::Start($psi)
	$p.BeginOutputReadLine()
	$p.BeginErrorReadLine()
	return ,$p
}
function Wait-Log($pattern, $seconds) {
	$limit = [DateTime]::Now.AddSeconds($seconds)
	while ([DateTime]::Now -lt $limit) {
		$log = Join-Path $data "server.log"
		if ((Test-Path $log) -and (Select-String -Path $log -Pattern $pattern -Quiet)) { return $true }
		Start-Sleep -Milliseconds 300
	}
	return $false
}
function Check($name, $cond) {
	if ($cond) { Write-Output "PASS  $name" } else { Write-Output "FAIL  $name"; $script:fails++ }
}
function Start-Client($script, $arguments, $name) {
	Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput "$work\$name.out" -RedirectStandardError "$work\$name.err" `
		-ArgumentList (@("--headless", "--path", "`"$project`"", "--script", $script, "--") + $arguments)
}

Write-Output "== dedicated server test =="
$srv = Start-Server
Check "server booted and is ready" (Wait-Log "Ready\." 60)
$a = Start-Client "res://tests/srv_client.gd" @("A", "$port") "clientA"
Start-Sleep -Seconds 12
$b = Start-Client "res://tests/srv_client.gd" @("B", "$port") "clientB"
$bad = Start-Client "res://tests/mp_badclient.gd" @("$port") "bad"
foreach ($p in @($a, $b, $bad)) {
	if (-not $p.WaitForExit(150000)) { Write-Output "TIMEOUT: killing pid $($p.Id)"; Stop-Process -Id $p.Id -Force; $fails++ }
}
foreach ($n in @("clientA", "clientB", "bad")) {
	Get-Content "$work\$n.out" | Where-Object { $_ -match "FAIL|done" } | ForEach-Object { Write-Output "[$n] $_" }
}
if ((Get-Content "$work\clientA.out" | Select-String "client A done: 0 failure").Count -eq 0) { $fails++ }
if ((Get-Content "$work\clientB.out" | Select-String "client B done: 0 failure").Count -eq 0) { $fails++ }
if ((Get-Content "$work\bad.out" | Select-String "badclient done: 0 failure").Count -eq 0) { $fails++ }

# Commands go through the console file: stdin is not available when this script runs without a console.
Set-Content (Join-Path $data "console.txt") "/players`n/kick nobody"
Start-Sleep -Seconds 3
Set-Content (Join-Path $data "console.txt") "/stop"
Check "server stops on /stop" ($srv.WaitForExit(30000))
if (-not $srv.HasExited) { Stop-Process -Id $srv.Id -Force }
$log = Get-Content (Join-Path $data "server.log") -Raw
Check "log: new world" ($log -match "Loaded a new world")
Check "log: clients connected" ($log -match "Peer \d+ connected")
Check "log: console command answered" ($log -match "0 players" -and $log -match "No player called nobody")
Check "log: graceful shutdown" ($log -match "Saved\. Bye\.")
Check "world file saved" ((Get-ChildItem $data -Filter "world_*.json").Count -eq 1)

Write-Output "== restart: world reloads =="
$srv2 = Start-Server
Check "server boots again" (Wait-Log "Loaded saved world" 60)
Set-Content (Join-Path $data "console.txt") "/stop"
Check "second server stops" ($srv2.WaitForExit(30000))
if (-not $srv2.HasExited) { Stop-Process -Id $srv2.Id -Force }

if ($fails -eq 0) { Write-Output "SERVER TEST PASSED" } else { Write-Output "$fails server check(s) FAILED" }
exit $fails
