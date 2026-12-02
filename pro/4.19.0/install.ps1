# Reanimator — установка и обновление.
# Программа ставится в Program Files\Reanimator, ярлык — в меню «Пуск», запись — в «Установленные приложения».
# Данные (история, настройки) живут отдельно: %LOCALAPPDATA%\Reanimator. Старый Graphite переезжает при первом запуске.
# -Quiet: запуск из мастера установки (Setup.exe): без окон; ошибки пишутся в -ErrFile, код выхода не 0. -NoDesktop: без ярлыка на рабочем столе.
# -Update: автообновление из самой программы (часть 24-4): окно не закрывать (Self-Check перезапустит его сам), ярлык на рабочем столе — только обновить, если он есть.
param([switch]$Quiet, [switch]$NoDesktop, [string]$ErrFile, [switch]$Update)
if ($Update) { $Quiet = [switch]$true }
Add-Type -AssemblyName System.Windows.Forms
function Say([string]$t, [string]$icon = 'Information', [string]$btn = 'OK') { if ($Quiet) { if ($ErrFile -and $icon -in 'Error', 'Warning') { Add-Content -LiteralPath $ErrFile $t -Encoding UTF8 }; return 'Cancel' }; [Windows.Forms.MessageBox]::Show($t, 'Reanimator Pro — установка', $btn, $icon) }

$me = [Security.Principal.WindowsIdentity]::GetCurrent()
if (-not ([Security.Principal.WindowsPrincipal]$me).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    try { Start-Process powershell.exe -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`"" -ErrorAction Stop }
    catch { [void](Say "Для установки нужны права администратора.`n`nЗапустите «Установить» ещё раз и нажмите «Да» в окне Windows.") }
    exit
}

$src = $PSScriptRoot
$app = Join-Path $src 'Reanimator.ps1'
$dst = Join-Path $env:ProgramFiles 'Reanimator'
$main = Join-Path $dst 'Reanimator.ps1'
function Get-Ver([string]$f) { if (Test-Path -LiteralPath $f) { [regex]::Match([IO.File]::ReadAllText($f), "\`$GrVersion = '([\d.]+)'").Groups[1].Value } }
$ver = Get-Ver $app
if (-not $ver) { [void](Say 'Файлы установщика повреждены: нет Reanimator.ps1. Распакуйте архив заново.' 'Error'); exit 1 }

# уже стоит та же или более новая версия — спросить
$have = Get-Ver $main
if ($have -and [version]$have -ge [version]$ver -and -not $Quiet) {
    if ((Say "Reanimator $have уже установлен.`n`nПоставить версию $ver заново?" 'Question' 'YesNo') -ne 'Yes') { exit }
}

# окно программы (новое или старое Graphite) должно быть закрыто: файл заменяется
function Test-Open { foreach ($n in 'Local\ReanimatorApp', 'Local\GraphiteApp') { try { $m = [Threading.Mutex]::OpenExisting($n); $m.Dispose(); return $true } catch {} }; $false }
while (-not $Update -and (Test-Open)) {
    if ((Say "Закройте окно Reanimator (или старого Graphite) и нажмите «Повтор».`n`nЕсли идёт проверка, дождитесь её конца." 'Warning' 'RetryCancel') -ne 'Retry') { exit 2 }
}

try {
    New-Item -ItemType Directory -Force $dst | Out-Null
    Copy-Item -LiteralPath $app $main -Force
    Copy-Item -LiteralPath (Join-Path $src 'icon.ico') (Join-Path $dst 'icon.ico') -Force
    Copy-Item -LiteralPath (Join-Path $src 'uninstall.ps1') (Join-Path $dst 'uninstall.ps1') -Force
    Get-ChildItem -LiteralPath $dst -File | Unblock-File
    if ((Get-FileHash -LiteralPath $main).Hash -ne (Get-FileHash -LiteralPath $app).Hash) { throw 'файл программы скопировался с ошибкой' }

    # задачи «без окна UAC» запускают программу через охранника: новый файл — новый отпечаток.
    # Установку начали вы сами, поэтому отпечаток обновляется здесь, и окно «Файл программы изменился» не появится.
    $tf = Join-Path $dst 'trusted.txt'
    if (Test-Path -LiteralPath $tf) {
        $keep = @(Get-Content -LiteralPath $tf -Encoding UTF8 | Where-Object { $_ -and -not $_.EndsWith('|' + $main) })
        Set-Content -LiteralPath $tf ($keep + ((Get-FileHash -LiteralPath $main -Algorithm SHA256).Hash + '|' + $main)) -Encoding UTF8
    }

    # старый Graphite: сама программа лежала в папке данных — убираем только её файлы и ярлык, данные переедут при первом запуске
    $old = Join-Path $env:LOCALAPPDATA 'Graphite'
    foreach ($f in 'Graphite.ps1', 'icon.ico') { $p = Join-Path $old $f; if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force } }
    $odl = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Graphite.lnk'
    if (Test-Path -LiteralPath $odl) { Remove-Item -LiteralPath $odl -Force }

    # ярлык в меню «Пуск». Если программа уже открывается без окна UAC (ярлык через wscript) — его не трогаем.
    $lnk = Join-Path ([Environment]::GetFolderPath('Programs')) 'Reanimator Pro.lnk'
    # обновление со старого русского названия: ярлык «Пуска» переименовываем (сохраняется запуск без UAC), старый ярлык рабочего стола убираем
    $olk = Join-Path ([Environment]::GetFolderPath('Programs')) ('Реаниматор' + '.lnk')
    if ((Test-Path -LiteralPath $olk) -and -not (Test-Path -LiteralPath $lnk)) { Move-Item -LiteralPath $olk -Destination $lnk -Force } elseif (Test-Path -LiteralPath $olk) { Remove-Item -LiteralPath $olk -Force }
    $odk = Join-Path ([Environment]::GetFolderPath('Desktop')) ('Реаниматор' + '.lnk'); if (Test-Path -LiteralPath $odk) { Remove-Item -LiteralPath $odk -Force }
    # переименование в «Reanimator Pro»: ярлык «Пуска» «Reanimator» переносим (сохраняется запуск без UAC), старый ярлык рабочего стола убираем
    $o2k = Join-Path ([Environment]::GetFolderPath('Programs')) 'Reanimator.lnk'
    if ((Test-Path -LiteralPath $o2k) -and -not (Test-Path -LiteralPath $lnk)) { Move-Item -LiteralPath $o2k -Destination $lnk -Force } elseif (Test-Path -LiteralPath $o2k) { Remove-Item -LiteralPath $o2k -Force }
    $o2d = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Reanimator.lnk'; if (Test-Path -LiteralPath $o2d) { Remove-Item -LiteralPath $o2d -Force }
    # ярлык без UAC оставляем, только если он ведёт в эту папку (старые тестовые ярлыки вели во временные папки — значок пропадал)
    $noUac = $false
    if (Test-Path -LiteralPath $lnk) {
        $lb = [IO.File]::ReadAllBytes($lnk); $lt = [Text.Encoding]::Unicode.GetString($lb) + [Text.Encoding]::Default.GetString($lb)
        $noUac = ($lt -match 'wscript') -and ($lt -match [regex]::Escape($dst)) -and (Test-Path -LiteralPath (Join-Path $dst 'reanimator-start.vbs'))
    }
    if (-not $noUac) {
        # служба ярлыков не понимает кириллицу в пути: собираем в TEMP и переносим байтами
        $tmp = Join-Path $env:TEMP 'reanimator-setup.lnk'
        $sc = (New-Object -ComObject WScript.Shell).CreateShortcut($tmp)
        $sc.TargetPath = "$env:windir\System32\WindowsPowerShell\v1.0\powershell.exe"
        $sc.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$main`""
        $sc.WorkingDirectory = $dst; $sc.IconLocation = "$(Join-Path $dst 'icon.ico'),0"; $sc.WindowStyle = 7
        $sc.Description = 'Проверка и исправление компьютера'
        $sc.Save()
        $b = [IO.File]::ReadAllBytes($tmp); $b[0x15] = $b[0x15] -bor 0x20   # «от имени администратора»
        [IO.File]::WriteAllBytes($lnk, $b); Remove-Item -LiteralPath $tmp -Force
    }
    # такой же ярлык на рабочем столе (копия ярлыка из «Пуска»)
    $dsk = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Reanimator Pro.lnk'
    if ($NoDesktop) { if (Test-Path -LiteralPath $dsk) { Remove-Item -LiteralPath $dsk -Force } }   # в мастере сняли галочку «Ярлык на рабочем столе»
    elseif ($Update -and -not (Test-Path -LiteralPath $dsk)) { }   # автообновление: ярлык, который вы убрали сами, не возвращаем
    else { [IO.File]::WriteAllBytes($dsk, [IO.File]::ReadAllBytes($lnk)) }

    # запись в «Установленные приложения»: оттуда же можно удалить
    $rk = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Reanimator'
    New-Item -Path $rk -Force | Out-Null
    $kb = [int]((Get-ChildItem -LiteralPath $dst -File | Measure-Object Length -Sum).Sum / 1KB)
    $vals = @{ DisplayName = 'Reanimator Pro'; DisplayVersion = $ver; Publisher = 'Reanimator'; DisplayIcon = (Join-Path $dst 'icon.ico'); InstallLocation = $dst
               UninstallString = "powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $dst 'uninstall.ps1')`""; InstallDate = (Get-Date -Format 'yyyyMMdd') }
    foreach ($k in $vals.Keys) { Set-ItemProperty -Path $rk -Name $k -Value $vals[$k] }
    Set-ItemProperty -Path $rk -Name EstimatedSize -Value $kb -Type DWord
    Set-ItemProperty -Path $rk -Name NoModify -Value 1 -Type DWord; Set-ItemProperty -Path $rk -Name NoRepair -Value 1 -Type DWord
} catch {
    [void](Say "Не получилось установить: $($_.Exception.Message)" 'Error'); exit 1
}

if ($Quiet) { exit 0 }   # мастер сам покажет «Готово» и предложит запустить
$what = if ($have) { "обновлён до версии $ver" } else { "версии $ver установлен" }
if ((Say "Готово: Reanimator Pro $what.`n`nОн в меню «Пуск» → «Reanimator Pro». Установщик можно удалить.`n`nОткрыть сейчас?" 'Information' 'YesNo') -eq 'Yes') {
    Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$main`"" -WorkingDirectory $dst
}
