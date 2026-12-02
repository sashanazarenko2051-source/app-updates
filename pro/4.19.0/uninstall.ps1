# Reanimator — удаление. Возвращает схему питания (если был включён ускоритель), удаляет задачи, ярлык, папку программы
# и запись в «Установленных приложениях». Историю и настройки удаляет только по вашему «Да».
Add-Type -AssemblyName System.Windows.Forms
function Say([string]$t, [string]$icon = 'Information', [string]$btn = 'OK') { [Windows.Forms.MessageBox]::Show($t, 'Reanimator — удаление', $btn, $icon) }

$me = [Security.Principal.WindowsIdentity]::GetCurrent()
if (-not ([Security.Principal.WindowsPrincipal]$me).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    try { Start-Process powershell.exe -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`"" -ErrorAction Stop }
    catch { [void](Say 'Для удаления нужны права администратора. Запустите удаление ещё раз и нажмите «Да».') }
    exit
}
if ((Say "Удалить Reanimator с этого компьютера?" 'Question' 'YesNo') -ne 'Yes') { exit }

function Test-Open { try { $m = [Threading.Mutex]::OpenExisting('Local\ReanimatorApp'); $m.Dispose(); $true } catch { $false } }
while (Test-Open) {
    if ((Say 'Закройте окно Reanimator и нажмите «Повтор».' 'Warning' 'RetryCancel') -ne 'Retry') { exit }
}

$dst = Join-Path $env:ProgramFiles 'Reanimator'
$data = Join-Path $env:LOCALAPPDATA 'Reanimator'
$left = @()
Set-Location -LiteralPath $env:TEMP

# 1. ускоритель: вернуть прежнюю схему питания, индексацию и режим Lenovo
$tf = Join-Path $data 'turbo.json'
if (Test-Path -LiteralPath $tf) {
    try {
        $j = Get-Content -LiteralPath $tf -Raw | ConvertFrom-Json
        if ($j.Prev) { powercfg /setactive $j.Prev | Out-Null }
        if ($j.Dup -and $j.Dup -ne $j.Prev) { powercfg /delete $j.Dup | Out-Null }
        if ($j.Search) { Start-Service WSearch -ErrorAction SilentlyContinue }
        if ($j.Mode) {
            $gz = Get-CimInstance -Namespace root\WMI -ClassName LENOVO_GAMEZONE_DATA -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($gz) { [void](Invoke-CimMethod -InputObject $gz -MethodName SetSmartFanMode -Arguments @{ Data = [uint32]$j.Mode }) }
        }
        Remove-Item -LiteralPath $tf -Force
    } catch { $left += 'схема питания ускорителя (выберите обычную: Параметры → Система → Питание)' }
}

# 2. фоновые процессы и задачи Windows
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.ProcessId -ne $PID -and "$($_.CommandLine)" -match 'reanimator-(watch|keep)\.ps1' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Get-Process adb, scrcpy -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$dst\*" } | Stop-Process -Force -ErrorAction SilentlyContinue
try {
    $ts = New-Object -ComObject Schedule.Service; $ts.Connect(); $root = $ts.GetFolder('\')
    foreach ($tn in 'Reanimator', 'ReanimatorBoost', 'ReanimatorBoostKeep', 'Reanimator присмотр') {
        if ($(try { $root.GetTask($tn) } catch { $null })) { try { $root.DeleteTask($tn, 0) } catch { $left += "задача «$tn»" } }
    }
} catch { $left += 'задачи Планировщика' }

# 3. ярлыки и запись в «Установленных приложениях»
foreach ($l in @((Join-Path ([Environment]::GetFolderPath('Programs')) ('Реаниматор' + '.lnk')), (Join-Path ([Environment]::GetFolderPath('Desktop')) ('Реаниматор' + '.lnk')), (Join-Path ([Environment]::GetFolderPath('Programs')) 'Reanimator.lnk'), (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Reanimator.lnk'), (Join-Path ([Environment]::GetFolderPath('Programs')) 'Reanimator Pro.lnk'), (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Reanimator Pro.lnk'),(Join-Path ([Environment]::GetFolderPath('Startup')) 'Реаниматор — после переустановки.lnk'))) {
    if (Test-Path -LiteralPath $l) { Remove-Item -LiteralPath $l -Force -ErrorAction SilentlyContinue }
}
Remove-Item -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Reanimator' -Recurse -Force -ErrorAction SilentlyContinue

# 4. папка программы (вместе с охранником, присмотром и скачанными adb/scrcpy)
if (Test-Path -LiteralPath $dst) {
    Remove-Item -LiteralPath $dst -Recurse -Force -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $dst) { $left += "папка $dst (удалите после перезагрузки)" }
}

# 5. данные — только по согласию
if ((Test-Path -LiteralPath $data) -and (Say "Удалить и историю проверок, настройки и «Карантин» (копии того, что Reanimator отключал)?`n`nНет — они останутся и пригодятся, если поставить Reanimator снова." 'Question' 'YesNo') -eq 'Yes') {
    Remove-Item -LiteralPath $data, (Join-Path $env:ProgramData 'Reanimator') -Recurse -Force -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $data) { $left += "папка $data" }
}

if ($left.Count) { [void](Say ("Reanimator удалён, но осталось:`n• " + ($left -join "`n• ")) 'Warning') }
else { [void](Say 'Reanimator удалён.') }
