# Death rules test: a real `--server` process and two headless clients (A is admin).
# Usage: powershell -File tests/run_rules.ps1 [-Godot <path>]  (or set GODOT)
param(
	[string]$Godot = $(if ($env:GODOT) { $env:GODOT } else { "godot" })
)
$project = Split-Path -Parent $PSScriptRoot
$work = Join-Path $env:TEMP "dh_rules"
if (Test-Path $work) { Remove-Item -Recurse -Force $work }
New-Item -ItemType Directory -Force $work | Out-Null
$port = 9143
$data = Join-Path $work "data"
$cfg = Join-Path $work "server.cfg"
$dataToml = $data.Replace("\", "/")
$env:DEAD_HOURS_TEST_MAPS = "1"  # lets the server run the Town map
Set-Content $cfg "[server]`nrespawn=`"on`"`nname=`"Rules Test`"`nmap=`"town`"`nport=$port`nmax_players=4`nadmins=`"rules-test-A`"`nsave_dir=`"$dataToml`"`npassword=`"open sesame`"`n"
$fails = 0

function Start-Server($cfg) {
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

Write-Output "== rules test =="
$srv = Start-Server $cfg
Check "server booted and is ready" (Wait-Log "Ready\." 60)
$a = Start-Client "res://tests/rules_client.gd" @("A", "$port") "clientA"
Start-Sleep -Seconds 3
$b = Start-Client "res://tests/rules_client.gd" @("B", "$port") "clientB"
$old = Start-Client "res://tests/mp_badclient.gd" @("$port") "badclient"
foreach ($p in @($a, $b, $old)) {
	if (-not $p.WaitForExit(180000)) { Write-Output "TIMEOUT: killing pid $($p.Id)"; Stop-Process -Id $p.Id -Force; $fails++ }
}
foreach ($n in @("clientA", "clientB", "badclient")) {
	Get-Content "$work\$n.out" | Where-Object { $_ -match "FAIL|done" } | ForEach-Object { Write-Output "[$n] $_" }
}
if ((Get-Content "$work\clientA.out" | Select-String "client A done: 0 failure").Count -eq 0) { $fails++ }
if ((Get-Content "$work\clientB.out" | Select-String "client B done: 0 failure").Count -eq 0) { $fails++ }

if ((Get-Content "$work\badclient.out" | Select-String "badclient done: 0 failure").Count -eq 0) { $fails++ }
Check "the password is not in server.log" (-not (Select-String -Path (Join-Path $data "server.log") -SimpleMatch -Pattern "open sesame" -Quiet))

Set-Content (Join-Path $data "console.txt") "/stop"
Check "server stops on /stop" ($srv.WaitForExit(30000))
if (-not $srv.HasExited) { Stop-Process -Id $srv.Id -Force }

# A second server with a whitelist and its own data folder.
$port = 9153
$data = Join-Path $work "data2"
$cfg2 = Join-Path $work "server2.cfg"
Set-Content $cfg2 "[server]`nname=`"Whitelist Test`"`nmap=`"town`"`nport=$port`nmax_players=4`nadmins=`"rules-test-A`"`nsave_dir=`"$($data.Replace('\', '/'))`"`npassword=`"open sesame`"`nwhitelist=`"on`"`n"
$srv = Start-Server $cfg2
Check "whitelist server is ready" (Wait-Log "Ready\." 60)
$a = Start-Client "res://tests/rules_client.gd" @("A", "$port", "white") "whiteA"
Start-Sleep -Seconds 3
$b = Start-Client "res://tests/rules_client.gd" @("B", "$port", "white") "whiteB"
foreach ($p in @($a, $b)) {
	if (-not $p.WaitForExit(180000)) { Write-Output "TIMEOUT: killing pid $($p.Id)"; Stop-Process -Id $p.Id -Force; $fails++ }
}
foreach ($n in @("whiteA", "whiteB")) {
	Get-Content "$work\$n.out" | Where-Object { $_ -match "FAIL|done" } | ForEach-Object { Write-Output "[$n] $_" }
	if ((Get-Content "$work\$n.out" | Select-String "done: 0 failure").Count -eq 0) { $fails++ }
}
Set-Content (Join-Path $data "console.txt") "/stop"
Check "whitelist server stops on /stop" ($srv.WaitForExit(30000))
if (-not $srv.HasExited) { Stop-Process -Id $srv.Id -Force }

# A third server with permadeath: dead stays dead, also after a restart that asks for permadeath off.
$port = 9163
$data = Join-Path $work "data3"
$cfg3 = Join-Path $work "server3.cfg"
$text = "[server]`nname=`"Permadeath Test`"`nmap=`"town`"`nport=$port`nmax_players=4`nsave_dir=`"$($data.Replace('\', '/'))`"`npassword=`"open sesame`"`n"
foreach ($step in @("perma", "gone")) {
	if ($step -eq "gone") {
		$text += "respawn=`"on`"`n"
		Remove-Item (Join-Path $data "server.log")
	}
	Set-Content $cfg3 $text
	$srv = Start-Server $cfg3
	Check "$step server is ready" (Wait-Log "Ready\." 60)
	if ($step -eq "gone") { Check "the file's respawn=on is warned about and ignored" (Wait-Log "respawn in the settings file is ignored" 10) }
	$b = Start-Client "res://tests/rules_client.gd" @("B", "$port", $step) $step
	if (-not $b.WaitForExit(180000)) { Write-Output "TIMEOUT: killing pid $($b.Id)"; Stop-Process -Id $b.Id -Force; $fails++ }
	Get-Content "$work\$step.out" | Where-Object { $_ -match "FAIL|done" } | ForEach-Object { Write-Output "[$step] $_" }
	if ((Get-Content "$work\$step.out" | Select-String "done: 0 failure").Count -eq 0) { $fails++ }
	Set-Content (Join-Path $data "console.txt") "/stop"
	Check "$step server stops on /stop" ($srv.WaitForExit(30000))
	if (-not $srv.HasExited) { Stop-Process -Id $srv.Id -Force }
}

if ($fails -eq 0) { Write-Output "RULES TEST PASSED" } else { Write-Output "$fails rules check(s) FAILED" }
exit $fails
