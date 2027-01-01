# Cross-City drive test (Phase 7.8): a dedicated City server, a driver and a passenger. The driver pours a can into a
# pickup near a gas station, drives to the pump, fills up, drives about 500 m on into unloaded streets and parks. Then the server
# stops (saves), restarts from its save, and a third client checks the vehicle stands where it was left.
# Usage: powershell -File tests/run_city_drive.ps1 [-Godot <path>]  (or set GODOT)
param(
	[string]$Godot = $(if ($env:GODOT) { $env:GODOT } else { "godot" })
)
$project = Split-Path -Parent $PSScriptRoot
$work = Join-Path $env:TEMP "dh_citydrive"
if (Test-Path $work) { Remove-Item -Recurse -Force $work }
New-Item -ItemType Directory -Force $work | Out-Null
$port = 9124
$data = Join-Path $work "data"
$cfg = Join-Path $work "server.cfg"
$result = Join-Path $work "parked.json"
$dataToml = $data.Replace("\", "/")
Set-Content $cfg "[server]`nname=`"City Drive Test`"`nmap=`"city`"`nport=$port`nmax_players=4`nsave_dir=`"$dataToml`"`n"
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
function Start-Client($role, $name) {
	Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput "$work\$name.out" -RedirectStandardError "$work\$name.err" `
		-ArgumentList @("--headless", "--path", "`"$project`"", "--script", "res://tests/city_drive_client.gd", "--", $role, "$port", "`"$result`"")
}
function Stop-ServerClean($srv) {
	Set-Content (Join-Path $data "console.txt") "/stop"
	if (-not $srv.WaitForExit(60000)) { Stop-Process -Id $srv.Id -Force }
}

Write-Output "== city drive test =="
$srv = Start-Server
Check "City server booted and is ready" (Wait-Log "Ready\." 180)
$a = Start-Client "A" "clientA"
Start-Sleep -Seconds 20
$b = Start-Client "B" "clientB"
foreach ($p in @($a, $b)) {
	if (-not $p.WaitForExit(420000)) { Write-Output "TIMEOUT: killing pid $($p.Id)"; Stop-Process -Id $p.Id -Force; $fails++ }
}
foreach ($n in @("clientA", "clientB")) {
	Get-Content "$work\$n.out" | Where-Object { $_ -match "FAIL|done|info:" } | ForEach-Object { Write-Output "[$n] $_" }
}
Check "driver finished with no failure" ((Get-Content "$work\clientA.out" | Select-String "client A done: 0 failure").Count -eq 1)
Check "passenger finished with no failure" ((Get-Content "$work\clientB.out" | Select-String "client B done: 0 failure").Count -eq 1)
Stop-ServerClean $srv
$log = Get-Content (Join-Path $data "server.log") -Raw
Check "server saved on stop" ($log -match "Saved\. Bye\.")

Write-Output "== saved world holds the parked vehicle =="
$worlds = Get-ChildItem $data -Filter "world_*.json"
Check "one world file" ($worlds.Count -eq 1)
if ($worlds.Count -eq 1 -and (Test-Path $result)) {
	$exp = Get-Content $result -Raw | ConvertFrom-Json
	$save = Get-Content $worlds[0].FullName -Raw | ConvertFrom-Json
	$v = $save.vehicles.($exp.vid)
	Check "saved world has the vehicle" ($null -ne $v)
	if ($null -ne $v) {
		$dx = [double]$v.pos[0] - [double]$exp.x
		$dz = [double]$v.pos[2] - [double]$exp.z
		Check "saved position matches where it was parked" ([Math]::Sqrt($dx * $dx + $dz * $dz) -lt 0.5)
		Check "save is version 5 with weather and beds" (($save.version -eq 5) -and ($null -ne $save.weather) -and ($null -ne $save.beds))
		Check "saved fuel matches" ([Math]::Abs([double]$v.fuel - [double]$exp.fuel) -lt 0.2)
	}
} else {
	Check "driver left its result file" $false
}

Write-Output "== restart: the vehicle is where it was left =="
$srv2 = Start-Server
Check "City server boots from the save" (Wait-Log "Loaded saved world" 180)
$readyLimit = [DateTime]::Now.AddSeconds(120)
while ([DateTime]::Now -lt $readyLimit -and (Select-String -Path (Join-Path $data "server.log") -Pattern "Ready\." ).Count -lt 2) { Start-Sleep -Milliseconds 300 }
Check "second boot is ready" ((Select-String -Path (Join-Path $data "server.log") -Pattern "Ready\." ).Count -ge 2)
if (Test-Path $result) {
	$c = Start-Client "C" "clientC"
	if (-not $c.WaitForExit(180000)) { Write-Output "TIMEOUT: killing pid $($c.Id)"; Stop-Process -Id $c.Id -Force; $fails++ }
	Get-Content "$work\clientC.out" | Where-Object { $_ -match "FAIL|done" } | ForEach-Object { Write-Output "[clientC] $_" }
	Check "reload client finished with no failure" ((Get-Content "$work\clientC.out" | Select-String "client C done: 0 failure").Count -eq 1)
}
Stop-ServerClean $srv2

if ($fails -eq 0) { Write-Output "CITY DRIVE TEST PASSED" } else { Write-Output "$fails city drive check(s) FAILED" }
exit $fails
