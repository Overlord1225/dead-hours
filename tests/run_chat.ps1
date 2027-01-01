# Chat and admin command test: a real `--server` process and two headless clients (A is admin).
# Usage: powershell -File tests/run_chat.ps1 [-Godot <path>]  (or set GODOT)
param(
	[string]$Godot = $(if ($env:GODOT) { $env:GODOT } else { "godot" })
)
$project = Split-Path -Parent $PSScriptRoot
$work = Join-Path $env:TEMP "dh_chat"
if (Test-Path $work) { Remove-Item -Recurse -Force $work }
New-Item -ItemType Directory -Force $work | Out-Null
$port = 9133
$data = Join-Path $work "data"
$cfg = Join-Path $work "server.cfg"
$dataToml = $data.Replace("\", "/")
$env:DEAD_HOURS_TEST_MAPS = "1"  # lets the server run the Town map
Set-Content $cfg "[server]`nname=`"Chat Test`"`nmap=`"town`"`nport=$port`nmax_players=4`nadmins=`"srv-test-A`"`nsave_dir=`"$dataToml`"`n"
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

Write-Output "== chat test =="
$srv = Start-Server
Check "server booted and is ready" (Wait-Log "Ready\." 60)
$a = Start-Client "res://tests/chat_client.gd" @("A", "$port") "clientA"
Start-Sleep -Seconds 3
$b = Start-Client "res://tests/chat_client.gd" @("B", "$port") "clientB"
foreach ($p in @($a, $b)) {
	if (-not $p.WaitForExit(240000)) { Write-Output "TIMEOUT: killing pid $($p.Id)"; Stop-Process -Id $p.Id -Force; $fails++ }
}
foreach ($n in @("clientA", "clientB")) {
	Get-Content "$work\$n.out" | Where-Object { $_ -match "FAIL|done" } | ForEach-Object { Write-Output "[$n] $_" }
}
if ((Get-Content "$work\clientA.out" | Select-String "client A done: 0 failure").Count -eq 0) { $fails++ }
if ((Get-Content "$work\clientB.out" | Select-String "client B done: 0 failure").Count -eq 0) { $fails++ }

Set-Content (Join-Path $data "console.txt") "/stop"
Check "server stops on /stop" ($srv.WaitForExit(30000))
if (-not $srv.HasExited) { Stop-Process -Id $srv.Id -Force }
$log = Get-Content (Join-Path $data "server.log") -Raw
Check "log: chat is recorded" ($log -match "ClientA \(\d+\): near")

Write-Output "== restart: rules changed in game stay =="
$srv = Start-Server
Check "server keeps the difficulty set in game" (Wait-Log "Difficulty is hardcore\. \(changed in game" 60)
Set-Content (Join-Path $data "console.txt") "/stop"
if (-not $srv.WaitForExit(30000)) { Stop-Process -Id $srv.Id -Force }

if ($fails -eq 0) { Write-Output "CHAT TEST PASSED" } else { Write-Output "$fails chat check(s) FAILED" }
exit $fails
