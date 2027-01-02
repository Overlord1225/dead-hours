# Runs every headless test. Usage: powershell -File tests/run_all.ps1 [-Godot <path>]  (or set GODOT)
param(
	[string]$Godot = $(if ($env:GODOT) { $env:GODOT } else { "godot" })
)
$project = Split-Path -Parent $PSScriptRoot
$failed = 0

Write-Output "== python test =="
& python -B -m unittest discover -s (Join-Path $project "tests") -p "test_*.py"
if ($LASTEXITCODE -ne 0) { $failed++ }

Write-Output "== smoke test =="
$o = Join-Path $env:TEMP "dh_smoke.txt"
$p = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput $o -RedirectStandardError "$o.err" `
	-ArgumentList "--headless", "--fixed-fps", "60", "--path", "`"$project`"", "--script", "res://tests/smoke.gd"
if (-not $p.WaitForExit(240000)) { Stop-Process -Id $p.Id -Force; Write-Output "TIMEOUT"; $failed++ }
Get-Content $o | Where-Object { $_ -match "FAIL|done" }
if ((Get-Content $o | Select-String "done: 0 failure").Count -eq 0) { $failed++ }

Write-Output "== ui test =="
$u = Join-Path $env:TEMP "dh_ui.txt"
$p2 = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput $u -RedirectStandardError "$u.err" `
	-ArgumentList "--headless", "--path", "`"$project`"", "--script", "res://tests/ui_test.gd"
if (-not $p2.WaitForExit(60000)) { Stop-Process -Id $p2.Id -Force; Write-Output "TIMEOUT"; $failed++ }
Get-Content $u | Where-Object { $_ -match "FAIL|done" }
if ((Get-Content $u | Select-String "ui done: 0 failure").Count -eq 0) { $failed++ }

Write-Output "== multiplayer test =="
$mp = & powershell -NoProfile -File (Join-Path $PSScriptRoot "run_mp.ps1") -Godot $Godot
$mp | Where-Object { $_ -match "FAIL|done|TIMEOUT" }
if (($mp | Select-String "host done: 0 failure").Count -eq 0 -or ($mp | Select-String "client done: 0 failure").Count -eq 0 -or ($mp | Select-String "badclient done: 0 failure").Count -eq 0) { $failed++ }

Write-Output "== server unit test =="
$su = Join-Path $env:TEMP "dh_srvunit.txt"
$p3 = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput $su -RedirectStandardError "$su.err" `
	-ArgumentList "--headless", "--path", "`"$project`"", "--script", "res://tests/server_unit.gd"
if (-not $p3.WaitForExit(60000)) { Stop-Process -Id $p3.Id -Force; Write-Output "TIMEOUT"; $failed++ }
Get-Content $su | Where-Object { $_ -match "FAIL|done" }
if ((Get-Content $su | Select-String "server unit done: 0 failure").Count -eq 0) { $failed++ }

Write-Output "== combat unit test =="
$cu = Join-Path $env:TEMP "dh_combat.txt"
$p4 = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput $cu -RedirectStandardError "$cu.err" `
	-ArgumentList "--headless", "--path", "`"$project`"", "--script", "res://tests/combat_unit.gd"
if (-not $p4.WaitForExit(60000)) { Stop-Process -Id $p4.Id -Force; Write-Output "TIMEOUT"; $failed++ }
Get-Content $cu | Where-Object { $_ -match "FAIL|done" }
if ((Get-Content $cu | Select-String "combat done: 0 failure").Count -eq 0) { $failed++ }

Write-Output "== chat unit test =="
$ch = Join-Path $env:TEMP "dh_chat_unit.txt"
$pc = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput $ch -RedirectStandardError "$ch.err" `
	-ArgumentList "--headless", "--path", "`"$project`"", "--script", "res://tests/chat_unit.gd"
if (-not $pc.WaitForExit(60000)) { Stop-Process -Id $pc.Id -Force; Write-Output "TIMEOUT"; $failed++ }
Get-Content $ch | Where-Object { $_ -match "FAIL|done" }
if ((Get-Content $ch | Select-String "chat done: 0 failure").Count -eq 0) { $failed++ }

Write-Output "== touch test =="
$to = Join-Path $env:TEMP "dh_touch.txt"
$pt = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput $to -RedirectStandardError "$to.err" `
	-ArgumentList "--headless", "--path", "`"$project`"", "--script", "res://tests/touch_unit.gd"
if (-not $pt.WaitForExit(90000)) { Stop-Process -Id $pt.Id -Force; Write-Output "TIMEOUT"; $failed++ }
Get-Content $to | Where-Object { $_ -match "FAIL|done" }
if ((Get-Content $to | Select-String "touch unit done: 0 failure").Count -eq 0) { $failed++ }

Write-Output "== screens test =="
$sc = Join-Path $env:TEMP "dh_screens.txt"
$psc = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput $sc -RedirectStandardError "$sc.err" `
	-ArgumentList "--headless", "--fixed-fps", "60", "--path", "`"$project`"", "--script", "res://tests/screens_unit.gd"
if (-not $psc.WaitForExit(120000)) { Stop-Process -Id $psc.Id -Force; Write-Output "TIMEOUT"; $failed++ }
Get-Content $sc | Where-Object { $_ -match "FAIL|done" }
if ((Get-Content $sc | Select-String "screens unit done: 0 failure").Count -eq 0) { $failed++ }

Write-Output "== reach test =="
$re = Join-Path $env:TEMP "dh_reach.txt"
$pre = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput $re -RedirectStandardError "$re.err" `
	-ArgumentList "--headless", "--path", "`"$project`"", "--script", "res://tests/reach_unit.gd"
if (-not $pre.WaitForExit(90000)) { Stop-Process -Id $pre.Id -Force; Write-Output "TIMEOUT"; $failed++ }
Get-Content $re | Where-Object { $_ -match "FAIL|done" }
if ((Get-Content $re | Select-String "reach unit done: 0 failure").Count -eq 0) { $failed++ }

Write-Output "== fight test =="
$fi = Join-Path $env:TEMP "dh_fight.txt"
$pfi = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput $fi -RedirectStandardError "$fi.err" `
	-ArgumentList "--headless", "--fixed-fps", "60", "--path", "`"$project`"", "--script", "res://tests/fight_unit.gd"
if (-not $pfi.WaitForExit(90000)) { Stop-Process -Id $pfi.Id -Force; Write-Output "TIMEOUT"; $failed++ }
Get-Content $fi | Where-Object { $_ -match "FAIL|done" }
if ((Get-Content $fi | Select-String "fight unit done: 0 failure").Count -eq 0) { $failed++ }

Write-Output "== animation unit test =="
$an = Join-Path $env:TEMP "dh_anim.txt"
$pan = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput $an -RedirectStandardError "$an.err" `
	-ArgumentList "--headless", "--fixed-fps", "60", "--path", "`"$project`"", "--script", "res://tests/anim_unit.gd"
if (-not $pan.WaitForExit(90000)) { Stop-Process -Id $pan.Id -Force; Write-Output "TIMEOUT"; $failed++ }
Get-Content $an | Where-Object { $_ -match "FAIL|done" }
if ((Get-Content $an | Select-String "anim done: 0 failure").Count -eq 0) { $failed++ }

Write-Output "== detection test =="
$de = Join-Path $env:TEMP "dh_detect.txt"
$pde = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput $de -RedirectStandardError "$de.err" `
	-ArgumentList "--headless", "--fixed-fps", "60", "--path", "`"$project`"", "--script", "res://tests/detection_unit.gd"
if (-not $pde.WaitForExit(90000)) { Stop-Process -Id $pde.Id -Force; Write-Output "TIMEOUT"; $failed++ }
Get-Content $de | Where-Object { $_ -match "FAIL|failures" }
if ((Get-Content $de | Select-String "^0 failures").Count -eq 0) { $failed++ }

Write-Output "== break in test =="
$bi = Join-Path $env:TEMP "dh_breakin.txt"
$pbi = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput $bi -RedirectStandardError "$bi.err" `
	-ArgumentList "--headless", "--fixed-fps", "60", "--path", "`"$project`"", "--script", "res://tests/break_in_unit.gd"
if (-not $pbi.WaitForExit(120000)) { Stop-Process -Id $pbi.Id -Force; Write-Output "TIMEOUT"; $failed++ }
Get-Content $bi | Where-Object { $_ -match "FAIL|done" }
if ((Get-Content $bi | Select-String "break in done: 0 failure").Count -eq 0) { $failed++ }

Write-Output "== windows test =="
$wi = Join-Path $env:TEMP "dh_windows.txt"
$pwi = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput $wi -RedirectStandardError "$wi.err" `
	-ArgumentList "--headless", "--fixed-fps", "60", "--path", "`"$project`"", "--script", "res://tests/windows_unit.gd"
if (-not $pwi.WaitForExit(150000)) { Stop-Process -Id $pwi.Id -Force; Write-Output "TIMEOUT"; $failed++ }
Get-Content $wi | Where-Object { $_ -match "FAIL|done" }
if ((Get-Content $wi | Select-String "windows done: 0 failure").Count -eq 0) { $failed++ }

Write-Output "== professions test =="
$pn = Join-Path $env:TEMP "dh_professions.txt"
$ppr = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput $pn -RedirectStandardError "$pn.err" `
	-ArgumentList "--headless", "--path", "`"$project`"", "--script", "res://tests/professions_unit.gd"
if (-not $ppr.WaitForExit(90000)) { Stop-Process -Id $ppr.Id -Force; Write-Output "TIMEOUT"; $failed++ }
Get-Content $pn | Where-Object { $_ -match "FAIL|done" }
if ((Get-Content $pn | Select-String "professions unit done: 0 failure").Count -eq 0) { $failed++ }

Write-Output "== map unit test =="
$mu = Join-Path $env:TEMP "dh_map.txt"
$p5 = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput $mu -RedirectStandardError "$mu.err" `
	-ArgumentList "--headless", "--path", "`"$project`"", "--script", "res://tests/map_unit.gd"
if (-not $p5.WaitForExit(60000)) { Stop-Process -Id $p5.Id -Force; Write-Output "TIMEOUT"; $failed++ }
Get-Content $mu | Where-Object { $_ -match "FAIL|done" }
if ((Get-Content $mu | Select-String "map unit done: 0 failure").Count -eq 0) { $failed++ }

foreach ($t in @(@("saves_unit", "saves done"), @("map_update_unit", "map update done"))) {
	Write-Output "== $($t[0]) =="
	$log = Join-Path $env:TEMP "dh_$($t[0]).txt"
	$was = $env:APPDATA
	$env:APPDATA = Join-Path $env:TEMP "dh_appdata_$($t[0])"  # a user folder of its own
	New-Item -ItemType Directory -Force $env:APPDATA | Out-Null
	$ps = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput $log -RedirectStandardError "$log.err" `
		-ArgumentList "--headless", "--fixed-fps", "60", "--path", "`"$project`"", "--script", "res://tests/$($t[0]).gd"
	$env:APPDATA = $was
	if (-not $ps.WaitForExit(180000)) { Stop-Process -Id $ps.Id -Force; Write-Output "TIMEOUT"; $failed++ }
	Get-Content $log | Where-Object { $_ -match "FAIL|done" }
	if ((Get-Content $log | Select-String "$($t[1]): 0 failure").Count -eq 0) { $failed++ }
}

Write-Output "== region file test =="
$rg = Join-Path $env:TEMP "dh_region.txt"
$pr = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput $rg -RedirectStandardError "$rg.err" `
	-ArgumentList "--headless", "--path", "`"$project`"", "--script", "res://tests/region_unit.gd"
if (-not $pr.WaitForExit(60000)) { Stop-Process -Id $pr.Id -Force; Write-Output "TIMEOUT"; $failed++ }
Get-Content $rg | Where-Object { $_ -match "FAIL|done" }
if ((Get-Content $rg | Select-String "region unit done: 0 failure").Count -eq 0) { $failed++ }

Write-Output "== walls test =="
$wa = Join-Path $env:TEMP "dh_walls.txt"
$pw = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput $wa -RedirectStandardError "$wa.err" `
	-ArgumentList "--headless", "--path", "`"$project`"", "--script", "res://tests/walls_unit.gd"
if (-not $pw.WaitForExit(60000)) { Stop-Process -Id $pw.Id -Force; Write-Output "TIMEOUT"; $failed++ }
Get-Content $wa | Where-Object { $_ -match "FAIL|done" }
if ((Get-Content $wa | Select-String "walls unit done: 0 failure").Count -eq 0) { $failed++ }

Write-Output "== map checker test =="
$mc = Join-Path $env:TEMP "dh_mapcheck.txt"
$p6 = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput $mc -RedirectStandardError "$mc.err" `
	-ArgumentList "--headless", "--path", "`"$project`"", "--script", "res://tests/map_check_unit.gd"
if (-not $p6.WaitForExit(60000)) { Stop-Process -Id $p6.Id -Force; Write-Output "TIMEOUT"; $failed++ }
Get-Content $mc | Where-Object { $_ -match "FAIL|done" }
if ((Get-Content $mc | Select-String "map check unit done: 0 failure").Count -eq 0) { $failed++ }

Write-Output "== map render test =="
$mr = Join-Path $env:TEMP "dh_maprender.txt"
$p7 = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput $mr -RedirectStandardError "$mr.err" `
	-ArgumentList "--headless", "--path", "`"$project`"", "--script", "res://tests/map_render_unit.gd"
if (-not $p7.WaitForExit(60000)) { Stop-Process -Id $p7.Id -Force; Write-Output "TIMEOUT"; $failed++ }
Get-Content $mr | Where-Object { $_ -match "FAIL|done" }
if ((Get-Content $mr | Select-String "map render unit done: 0 failure").Count -eq 0) { $failed++ }

Write-Output "== building templates test =="
$tt = Join-Path $env:TEMP "dh_templates.txt"
$p8 = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput $tt -RedirectStandardError "$tt.err" `
	-ArgumentList "--headless", "--path", "`"$project`"", "--script", "res://tests/templates_unit.gd"
if (-not $p8.WaitForExit(60000)) { Stop-Process -Id $p8.Id -Force; Write-Output "TIMEOUT"; $failed++ }
Get-Content $tt | Where-Object { $_ -match "FAIL|done" }
if ((Get-Content $tt | Select-String "templates unit done: 0 failure").Count -eq 0) { $failed++ }

Write-Output "== large building test =="
$lb = Join-Path $env:TEMP "dh_large.txt"
$pl = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput $lb -RedirectStandardError "$lb.err" `
	-ArgumentList "--headless", "--path", "`"$project`"", "--script", "res://tests/large_building_unit.gd"
if (-not $pl.WaitForExit(60000)) { Stop-Process -Id $pl.Id -Force; Write-Output "TIMEOUT"; $failed++ }
Get-Content $lb | Where-Object { $_ -match "FAIL|done" }
if ((Get-Content $lb | Select-String "large building unit done: 0 failure").Count -eq 0) { $failed++ }

Write-Output "== floors test =="
$fl = Join-Path $env:TEMP "dh_floors.txt"
$pf = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput $fl -RedirectStandardError "$fl.err" `
	-ArgumentList "--headless", "--path", "`"$project`"", "--script", "res://tests/floors_unit.gd"
if (-not $pf.WaitForExit(60000)) { Stop-Process -Id $pf.Id -Force; Write-Output "TIMEOUT"; $failed++ }
Get-Content $fl | Where-Object { $_ -match "FAIL|done" }
if ((Get-Content $fl | Select-String "floors unit done: 0 failure").Count -eq 0) { $failed++ }

Write-Output "== playtest changes test =="
$pt2o = Join-Path $env:TEMP "dh_playtest.txt"
$pt2 = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput $pt2o -RedirectStandardError "$pt2o.err" `
	-ArgumentList "--headless", "--fixed-fps", "60", "--path", "`"$project`"", "--script", "res://tests/playtest_unit.gd"
if (-not $pt2.WaitForExit(240000)) { Stop-Process -Id $pt2.Id -Force; Write-Output "TIMEOUT"; $failed++ }
Get-Content $pt2o | Where-Object { $_ -match "FAIL|done" }
if ((Get-Content $pt2o | Select-String "playtest done: 0 failure").Count -eq 0) { $failed++ }

Write-Output "== floors game test =="
$fg = Join-Path $env:TEMP "dh_floors_game.txt"
$pg = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput $fg -RedirectStandardError "$fg.err" `
	-ArgumentList "--headless", "--fixed-fps", "60", "--path", "`"$project`"", "--script", "res://tests/floors_game.gd"
if (-not $pg.WaitForExit(120000)) { Stop-Process -Id $pg.Id -Force; Write-Output "TIMEOUT"; $failed++ }
Get-Content $fg | Where-Object { $_ -match "FAIL|done" }
if ((Get-Content $fg | Select-String "floors game done: 0 failure").Count -eq 0) { $failed++ }

Write-Output "== zone test =="
$zt = Join-Path $env:TEMP "dh_zone.txt"
$p10 = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput $zt -RedirectStandardError "$zt.err" `
	-ArgumentList "--headless", "--path", "`"$project`"", "--script", "res://tests/zone_unit.gd"
if (-not $p10.WaitForExit(60000)) { Stop-Process -Id $p10.Id -Force; Write-Output "TIMEOUT"; $failed++ }
Get-Content $zt | Where-Object { $_ -match "FAIL|done" }
if ((Get-Content $zt | Select-String "zone unit done: 0 failure").Count -eq 0) { $failed++ }

Write-Output "== loot unit test =="
$lu = Join-Path $env:TEMP "dh_loot.txt"
$p11 = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput $lu -RedirectStandardError "$lu.err" `
	-ArgumentList "--headless", "--path", "`"$project`"", "--script", "res://tests/loot_unit.gd"
if (-not $p11.WaitForExit(60000)) { Stop-Process -Id $p11.Id -Force; Write-Output "TIMEOUT"; $failed++ }
Get-Content $lu | Where-Object { $_ -match "FAIL|done" }
if ((Get-Content $lu | Select-String "loot unit done: 0 failure").Count -eq 0) { $failed++ }

Write-Output "== vehicle unit test =="
$vu = Join-Path $env:TEMP "dh_vehicle.txt"
$pv = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput $vu -RedirectStandardError "$vu.err" `
	-ArgumentList "--headless", "--path", "`"$project`"", "--script", "res://tests/vehicle_unit.gd"
if (-not $pv.WaitForExit(60000)) { Stop-Process -Id $pv.Id -Force; Write-Output "TIMEOUT"; $failed++ }
Get-Content $vu | Where-Object { $_ -match "FAIL|done" }
if ((Get-Content $vu | Select-String "vehicle unit done: 0 failure").Count -eq 0) { $failed++ }

Write-Output "== minimap test =="
$mm = Join-Path $env:TEMP "dh_minimap.txt"
$pmm = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput $mm -RedirectStandardError "$mm.err" `
	-ArgumentList "--headless", "--fixed-fps", "60", "--path", "`"$project`"", "--script", "res://tests/minimap_unit.gd"
if (-not $pmm.WaitForExit(120000)) { Stop-Process -Id $pmm.Id -Force; Write-Output "TIMEOUT"; $failed++ }
Get-Content $mm | Where-Object { $_ -match "FAIL|done" }
if ((Get-Content $mm | Select-String "minimap unit done: 0 failure").Count -eq 0) { $failed++ }

Write-Output "== city map test =="
$ct = Join-Path $env:TEMP "dh_city.txt"
$p9 = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput $ct -RedirectStandardError "$ct.err" `
	-ArgumentList "--headless", "--path", "`"$project`"", "--script", "res://tests/city_unit.gd"
if (-not $p9.WaitForExit(180000)) { Stop-Process -Id $p9.Id -Force; Write-Output "TIMEOUT"; $failed++ }
Get-Content $ct | Where-Object { $_ -match "FAIL|done" }
if ((Get-Content $ct | Select-String "city unit done: 0 failure").Count -eq 0) { $failed++ }

Write-Output "== suburb map test =="
$sb = Join-Path $env:TEMP "dh_suburb.txt"
$ps = Start-Process -FilePath $Godot -PassThru -NoNewWindow -RedirectStandardOutput $sb -RedirectStandardError "$sb.err" `
	-ArgumentList "--headless", "--path", "`"$project`"", "--script", "res://tests/suburb_unit.gd"
if (-not $ps.WaitForExit(1800000)) { Stop-Process -Id $ps.Id -Force; Write-Output "TIMEOUT"; $failed++ }
Get-Content $sb | Where-Object { $_ -match "FAIL|done" }
if ((Get-Content $sb | Select-String "suburb unit done: 0 failure").Count -eq 0) { $failed++ }

$srvOut = & powershell -NoProfile -File (Join-Path $PSScriptRoot "run_server.ps1") -Godot $Godot
$srvOut | Where-Object { $_ -match "FAIL|PASSED|TIMEOUT|==" }
if (($srvOut | Select-String "SERVER TEST PASSED").Count -eq 0) { $failed++ }

$chatOut = & powershell -NoProfile -File (Join-Path $PSScriptRoot "run_chat.ps1") -Godot $Godot
$chatOut | Where-Object { $_ -match "FAIL|PASSED|TIMEOUT|==" }
if (($chatOut | Select-String "CHAT TEST PASSED").Count -eq 0) { $failed++ }

$rulesOut = & powershell -NoProfile -File (Join-Path $PSScriptRoot "run_rules.ps1") -Godot $Godot
$rulesOut | Where-Object { $_ -match "FAIL|PASSED|TIMEOUT|==" }
if (($rulesOut | Select-String "RULES TEST PASSED").Count -eq 0) { $failed++ }

$cityOut = & powershell -NoProfile -File (Join-Path $PSScriptRoot "run_city_drive.ps1") -Godot $Godot
$cityOut | Where-Object { $_ -match "FAIL|PASSED|TIMEOUT|==" }
if (($cityOut | Select-String "CITY DRIVE TEST PASSED").Count -eq 0) { $failed++ }

$late = & powershell -NoProfile -File (Join-Path $PSScriptRoot "run_late_join.ps1") -Godot $Godot
$late | Where-Object { $_ -match "FAIL|done|TIMEOUT|==|late join:" }
if (($late | Select-String "late join: 0 failure").Count -eq 0) { $failed++ }

if ($failed -eq 0) { Write-Output "ALL TESTS PASSED" } else { Write-Output "$failed test group(s) FAILED" }
exit $failed
