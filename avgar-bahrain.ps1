& {
$session=@{id='';last=[datetime]::MinValue;names=[Collections.Generic.List[string]]::new()}
$endpoint='https://avgar-bahrain-live.brightcargo17.chatgpt.site/push'
function Publish-Step($stage,$count=0,$hits=0,$share=$false){
 if(!$session.id){return}
 if($stage -eq 7 -and ([datetime]::UtcNow-$session.last).TotalSeconds -lt 5){return}
 $session.last=[datetime]::UtcNow
 $payload=@{id=$session.id;stage=$stage;count=$count;hits=$hits}
 if($share){$payload.names=$session.names.ToArray()}
 try{
 $reply=Invoke-RestMethod -Uri $endpoint -Method Post -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes(($payload|ConvertTo-Json -Compress))) -TimeoutSec 8 -MaximumRedirection 0 -ErrorAction Stop
 if(!$reply.ok){throw 'offline'}
 }catch{Write-Warning 'Отправка не подтверждена. Проверьте код и соединение. Дальше проверка только локальная.';$session.id=''}
}
Add-Type -AssemblyName Microsoft.VisualBasic
$ErrorActionPreference='Stop'
function Invoke-Checks {
$ErrorActionPreference='SilentlyContinue'
# 1. ПРОВЕРКА ПРОЦЕССОВ ИГРЫ И СКРЫТЫХ МОДУЛЕЙ В ОЗУ
Write-Host "`n[1/7] Анализ процессов Minecraft и загруженных библиотек..." -ForegroundColor Cyan
Write-Progress -Activity 'avgar × bahrain' -Status 'Этап 1 из 7' -PercentComplete 0
Publish-Step 1
Write-Output "`n[1/7] Анализ процессов Minecraft и загруженных библиотек..."
$mc = Get-Process -Name "javaw", "java"
if ($mc) {
    foreach ($p in $mc) {
        Write-Output "  Процесс: $($p.Name) | PID: $($p.Id) | Запуск: $($p.StartTime) | Потоков: $($p.Threads.Count)"
        $mods = $p.Modules | Where-Object {
            $_.FileName -notmatch "Windows\\System32|Windows\\SysWOW64|Java|jdk|jre|NVIDIA|AMD|Intel|OpenAL|lwjgl|glfw|jemalloc|ucrtbase"
        }
        if ($mods) {
            Write-Output "  [!] ОБНАРУЖЕНЫ СТОРОННИЕ DLL В ПАМЯТИ ИГРЫ:"
            $mods | Select-Object ModuleName, FileName | Format-Table -AutoSize
        } else {
            Write-Output "  Сторонних DLL с диска нет."
        }
    }
} else {
    Write-Output "  Игра сейчас не запущена."
}

# 2. ПРОВЕРКА ВСЕХ НЕСТАНДАРТНЫХ ПРОЦЕССОВ В ПАМЯТИ ПК
Write-Host "`n[2/7] Проверка активных процессов вне системных папок..." -ForegroundColor Cyan
Write-Progress -Activity 'avgar × bahrain' -Status 'Этап 2 из 7' -PercentComplete 14
Publish-Step 2
Write-Output "`n[2/7] Проверка активных процессов вне системных папок..."
$suspProcs = Get-CimInstance Win32_Process | Where-Object {
    $_.ExecutablePath -and
    $_.ExecutablePath -notmatch "C:\\Windows|C:\\Program Files|C:\\ProgramData|AppData\\Local\\Programs|Discord|Steam|Telegram|Yandex|Google"
}
if ($suspProcs) {
    $suspProcs | Select-Object Name, ProcessId, ExecutablePath | Format-Table -AutoSize
} else {
    Write-Output "  Подозрительных активных процессов не найдено."
}

# 3. ПРОВЕРКА РЕЕСТРА ЗАПУСКОВ: BAM + RUNMRU (WIN+R) + USERASSIST
Write-Host "`n[3/7] Проверка реестра запусков (BAM и история Win+R)..." -ForegroundColor Cyan
Write-Progress -Activity 'avgar × bahrain' -Status 'Этап 3 из 7' -PercentComplete 29
Publish-Step 3
Write-Output "`n[3/7] Проверка реестра запусков (BAM и история Win+R)..."
# История Win+R (RunMRU)
$runMru = Get-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\RunMRU"
if ($runMru) {
    $runMru.PSObject.Properties | Where-Object { $_.Name -match "^[a-z]$" } | ForEach-Object {
        Write-Output "  [Win+R]: $($_.Value)"
    }
}
# BAM (Все запущенные EXE за сессию, даже удаленные)
$bamPaths = @("HKLM:\SYSTEM\CurrentControlSet\Services\bam\State\UserSettings\*", "HKLM:\SYSTEM\CurrentControlSet\Services\bam\UserSettings\*")
foreach ($bp in $bamPaths) {
    Get-ItemProperty -Path $bp | ForEach-Object {
        $_.PSObject.Properties | Where-Object {
            $_.Name -match "\\Device\\HarddiskVolume" -and
            $_.Name -notmatch "Windows\\System32|Windows\\SysWOW64|Program Files|NVIDIA|Discord|Steam|Telegram|Yandex|Chrome|Edge"
        } | ForEach-Object {
            $clean = $_.Name -replace "\\Device\\HarddiskVolume\d+", "C:"
            Write-Output "  [BAM Запуск]: $clean"
        }
    }
}

# 4. ПРОВЕРКА PREFETCH (СЛЕДЫ ЗАПУСКА ЗА ПОСЛЕДНИЕ 48 ЧАСОВ)
Write-Host "`n[4/7] Проверка Prefetch (несистемные запуски за 48 часов)..." -ForegroundColor Cyan
Write-Progress -Activity 'avgar × bahrain' -Status 'Этап 4 из 7' -PercentComplete 43
Publish-Step 4
Write-Output "`n[4/7] Проверка Prefetch (несистемные запуски за 48 часов)..."
$pf = Get-ChildItem -Path "C:\Windows\Prefetch\*.pf" | Where-Object {
    $_.LastWriteTime -gt (Get-Date).AddHours(-48) -and
    $_.Name -notmatch "SVCHOST|CONHOST|RUNDLL32|CMD|POWERSHELL|CHROME|DISCORD|STEAM|EXPLORER|SEARCH|RUNTIME|TASKMGR|DLLHOST|NOTEPAD|MSEDGE|BACKGROUND|APPLICATIONFRAME|CONSENT|SMART|COMPATTEL|WMI|SIHOST|CTFMON|AUDIODG|SYSTEMSETTINGS"
} | Sort-Object LastWriteTime -Descending
if ($pf) {
    $pf | Select-Object Name, LastWriteTime | Format-Table -AutoSize
} else {
    Write-Output "  Подозрительных Prefetch-записей за 48 часов нет."
}

# 5. ПРОВЕРКА СЕТИ И DNS-КЭША
Write-Host "`n[5/7] Проверка DNS-кэша на домены читов/лоадеров..." -ForegroundColor Cyan
Write-Progress -Activity 'avgar × bahrain' -Status 'Этап 5 из 7' -PercentComplete 57
Publish-Step 5
Write-Output "`n[5/7] Проверка DNS-кэша на домены читов/лоадеров..."
$dns = Get-DnsClientCache | Where-Object {
    $_.Entry -match "system|dlc|cheat|auth|loader|unhook|destruct|bypass|inject" -and
    $_.Entry -notmatch "microsoft|windows|google|yandex|vk|mail|steam|discord|mojang|minecraft"
}
if ($dns) {
    Write-Output "  [!] НАЙДЕНЫ ПОДОЗРИТЕЛЬНЫЕ ДОМЕНЫ:"
    $dns | Select-Object Entry, Data | Format-Table -AutoSize
} else {
    Write-Output "  DNS-кэш чист."
}

# 6. ПРОВЕРКА ИСТОРИИ КОМАНД (С ФИЛЬТРОМ ВАШИХ ПРОВЕРОК)
Write-Host "`n[6/7] Проверка истории консоли (очищенная от прошлых проверок)..." -ForegroundColor Cyan
Write-Progress -Activity 'avgar × bahrain' -Status 'Этап 6 из 7' -PercentComplete 71
Publish-Step 6
Write-Output "`n[6/7] Проверка истории консоли (очищенная от прошлых проверок)..."
$hist = (Join-Path $env:APPDATA "Microsoft\Windows\PowerShell\PSReadLine\ConsoleHost_history.txt")
if (Test-Path $hist) {
    $cleanHist = Get-Content $hist | Where-Object {
        $_ -match "system|dlc|python|py |pip |inject|pymem|\.py|curl|wget|iwr|invoke" -and
        $_ -notmatch "Get-DnsClientCache|HarddiskVolume|Get-CimInstance|Get-WinEvent|HistorySavePath|Write-Output|Clear-Host|ErrorActionPreference|Get-ChildItem|Select-String"
    }
    if ($cleanHist) {
        Write-Output "  [!] Найдены сторонние команды:"
        $cleanHist | ForEach-Object { Write-Output "    -> $_" }
    } else {
        Write-Output "  Сторонних команд в истории PowerShell нет."
    }
}


}
$script:report=''
$script:files=@()
function Test-Candidate($f){
    if($f -isnot [IO.FileInfo] -or $f.Name -notmatch 'systemdlc|system_dlc|sysdlc|systemclient'){return $false}
    if($f.FullName -match '\\(Windows|\$Recycle\.Bin|System Volume Information|WindowsApps|Recovery|Prefetch)(\\|$)' -or $f.Extension -in '.log','.pf','.evtx','.etl','.dmp'){return $false}
    if([IO.DriveInfo]::new($f.Directory.Root.Name).DriveType -ne 'Fixed'){return $false}
    for($part=$f;$null -ne $part;){
        if($part -is [IO.DirectoryInfo] -and !$part.Parent){break}
        if($part.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::System)){return $false}
        if($part -is [IO.FileInfo]){$part=$part.Directory}else{$part=$part.Parent}
    }
    return $true
}
function Invoke-Action($action,$id){
    if($action -eq 'scan'){
        $script:report=''
        $script:files=@()
        Invoke-Checks | Out-Host
        $list=[Collections.Generic.List[object]]::new()
        $all=[Collections.Generic.List[string]]::new()
        $roots=@(Get-PSDrive -PSProvider FileSystem | Where-Object {$_.Used -gt 0 -and !$_.DisplayRoot -and $_.Root -match '^[A-Za-z]:\\$' -and [IO.DriveInfo]::new($_.Root).DriveType -ne 'Network'} | Select-Object -ExpandProperty Root -Unique)
        $seen=0
        foreach($root in $roots){
            Write-Host "[7/7] Проверка $root" -ForegroundColor Cyan
            Write-Progress -Activity "avgar × bahrain" -Status "Поиск на $root" -PercentComplete -1
            Get-ChildItem -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue | Where-Object {
                $seen++; if($seen % 2000 -eq 0){Write-Progress -Activity "avgar × bahrain" -Status "Диск $root · Объектов $seen · Совпадений $($all.Count)" -PercentComplete -1}
                if($seen % 2000 -eq 0){Publish-Step 7 $seen $all.Count}
                $_.FullName -notmatch '\\Windows\\WinSxS|\\Windows\\servicing|\\Program Files\\WindowsApps' -and
                $_.Name -match 'systemdlc|system_dlc|sysdlc|systemclient'
            } | ForEach-Object {
                $f=$_
                $all.Add("$($f.FullName) · $($f.LastWriteTime)")
                if($f -is [IO.FileInfo] -and $session.names.Count -lt 100 -and $f.Name -notmatch "[\p{Cc}\p{Cf}]"){$session.names.Add($f.Name)}
                if(Test-Candidate $f){$list.Add(@{path=$f.FullName;size=$f.Length;stamp=$f.LastWriteTimeUtc.Ticks})}
            }
        }
        $script:files=$list.ToArray()
        $script:report=[guid]::NewGuid().ToString('N')
        return @{id=$script:report;all=$all.ToArray();paths=@($script:files | ForEach-Object {$_.path});count=$seen}
    }
    if(!$script:report -or $id -cne $script:report){throw 'Expired'}
    $batch=$script:files
    $script:files=@()
    $script:report=''
    if($action -eq 'clear'){return '{}'}
    if($action -ne 'recycle'){throw 'Invalid'}
    $failed=[Collections.Generic.List[string]]::new()
    foreach($entry in $batch){
        try {
            $f=Get-Item -LiteralPath $entry.path -Force
            if(!(Test-Candidate $f) -or $f.Length -ne $entry.size -or $f.LastWriteTimeUtc.Ticks -ne $entry.stamp){throw 'Changed'}
            [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($f.FullName,'OnlyErrorDialogs','SendToRecycleBin','ThrowException')
        } catch {$failed.Add($entry.path)}
    }
    return (@{failed=$failed.ToArray();done=$batch.Count-$failed.Count}|ConvertTo-Json -Compress)
}


Write-Host "avgar × bahrain · $endpoint"
Write-Host 'Сканер покажет историю команд, запусков и DNS в этой консоли. Не показывайте экран с личными данными.'
Write-Host 'Владельцу сеанса можно передать этапы и счётчики. Только после отдельного согласия — до 100 имён файлов. Передавайте данные только знакомому получателю. Доступ к отчёту длится час.'
$code=(Read-Host 'Введите код от владельца панели или Enter для локального режима').Trim()
if($code){
 if($code -notmatch '^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$'){Write-Warning 'Неверный код';return}
 if((Read-Host 'Разрешить передачу этапов и счётчиков? Введите 1 для согласия') -eq '1'){$session.id=$code}
}
if((Read-Host 'Начать проверку? Введите 1 для согласия') -ne '1'){return}
try {$r=Invoke-Action scan} finally {Write-Progress -Activity 'avgar × bahrain' -Completed}
Write-Host "Проверено объектов: $($r.count). Совпадений: $($r.all.Count)"
$r.all | Out-Host
if($session.id){
 $share=$false
 if($session.names.Count){
 Write-Host "Список для отправки владельцу сеанса $($session.id) на $endpoint"
 $session.names | ForEach-Object {Write-Host "• $_"}
 $share=(Read-Host 'Отправить именно эти имена без путей? Введите ДА для согласия, иначе Enter') -eq 'ДА'
 }
 Publish-Step 8 $r.count $r.all.Count $share
 if($session.id){Write-Host 'Итоговые счётчики переданы.';if($share){Write-Host 'Имена переданы.'}}
}
if($r.paths.Count){
 Add-Type -AssemblyName System.Windows.Forms
 $form=New-Object Windows.Forms.Form
 $form.Text='avgar × bahrain · Проверьте список перед удалением'
 $form.Size=New-Object Drawing.Size(760,440)
 $box=New-Object Windows.Forms.TextBox
 $box.Multiline=$true
 $box.ReadOnly=$true
 $box.ScrollBars='Both'
 $box.WordWrap=$false
 $box.Lines=[string[]]$r.paths
 $box.Dock='Fill'
 $button=New-Object Windows.Forms.Button
 $button.Dock='Bottom'
 $button.Height=50
 $button.Text="Переместить перечисленные файлы в корзину ($($r.paths.Count))"
 $button.DialogResult='Yes'
 $form.Controls.Add($box)
 $form.Controls.Add($button)
 $choice=$form.ShowDialog()
 $form.Dispose()
 if($choice -eq 'Yes' -and [Windows.Forms.MessageBox]::Show("Совпадение имени не доказывает использование читов. Удалить все файлы из списка?",'Подтверждение','YesNo','Warning','Button2') -eq 'Yes'){
 $result=Invoke-Action recycle $r.id | ConvertFrom-Json
 Write-Host "Отправлено в корзину: $($result.done). Пропущено: $($result.failed.Count)"
 $result.failed | Out-Host
 }
}
}
