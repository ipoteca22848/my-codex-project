& {
$session=@{id='';sender=[guid]::NewGuid().ToString('N');last=[datetime]::MinValue;names=@();connected=$false}
$endpoint='https://avgar-bahrain-live.brightcargo17.chatgpt.site'
Add-Type -AssemblyName System.Net.Http
function Invoke-Panel($route,$data){
 $data.id=$session.id
 $data.sender=$session.sender
 $json=ConvertTo-Json -InputObject $data -Compress -Depth 4
 $handler=[Net.Http.HttpClientHandler]::new()
 $handler.AllowAutoRedirect=$false
 $handler.UseCookies=$false
 if($PSVersionTable.PSVersion.Major -le 5 -and $handler.PSObject.Properties['SslProtocols']){
  try{$handler.SslProtocols=[Security.Authentication.SslProtocols]::Tls12}catch [System.NotSupportedException]{}
 }
 $client=[Net.Http.HttpClient]::new($handler)
 $client.Timeout=[TimeSpan]::FromSeconds(30)
 $client.DefaultRequestHeaders.ExpectContinue=$false
 $client.DefaultRequestHeaders.Accept.ParseAdd('application/json')
 $client.DefaultRequestHeaders.UserAgent.ParseAdd('AvgarBahrain/2.1')
 try{
  for($tryNo=1;$tryNo -le 3;$tryNo++){
   $body=[Net.Http.StringContent]::new($json,[Text.Encoding]::UTF8,'application/json')
   $response=$null
   $status=0
   try{
    $response=$client.PostAsync("$endpoint/$route",$body).GetAwaiter().GetResult()
    $status=[int]$response.StatusCode
    if($status -ne 200){throw "HTTP $status"}
    $content=$response.Content.ReadAsStringAsync().GetAwaiter().GetResult()
    $res=ConvertFrom-Json -InputObject $content -ErrorAction Stop
    if($res.ok -eq $true -or $null -ne $res.pick){return $res}
    throw 'Unexpected reply'
   }catch{
    $cause=$_.Exception.GetBaseException()
    if($status -eq 404){throw 'Код не найден или истёк. Создайте новый сеанс.'}
    if($status -eq 403){throw 'HTTP 403. Доступ отклонён. Проверьте код и убедитесь, что сеанс не занят.'}
    if($status -eq 407){throw 'HTTP 407. Прокси требует входа.'}
    if($status -ge 300 -and $status -lt 400){throw "HTTP $status. Сеть перенаправила запрос. Проверьте вход в сеть."}
    if($status -eq 200){throw 'HTTP 200, но ответ не соответствует формату панели. Проверьте доступность сайта в этой сети.'}
    if($status -gt 0){
     $reason="HTTP $status"
     if($status -notin 408,409,429,500,502,503,504){throw $reason}
    }elseif($cause -is [OperationCanceledException]){$reason='Сайт не ответил за 30 секунд'}
    elseif($cause -is [Security.Authentication.AuthenticationException]){throw "Ошибка защищённого соединения TLS: $($cause.Message)"}
    elseif($cause -is [Net.Sockets.SocketException]){$reason="Сетевая ошибка $($cause.SocketErrorCode): $($cause.Message)"}
    else{$reason="$($cause.GetType().Name): $($cause.Message)"}
    if($tryNo -eq 3){throw $reason}
    Write-Warning "$reason. Автоматический повтор $tryNo из 2. На сайте ничего нажимать не нужно."
    Start-Sleep -Seconds (2*$tryNo)
   }finally{
    if($response){$response.Dispose()}
    $body.Dispose()
   }
  }
 }finally{$client.Dispose()}
}
function Publish-Step($stage,$count=0,$hits=0,$share=$false){
 if(!$session.id){return}
 if($stage -eq 7 -and $count -gt 0 -and ([datetime]::UtcNow-$session.last).TotalSeconds -lt 5){return}
 $session.last=[datetime]::UtcNow
 $payload=@{stage=$stage;count=$count;hits=$hits}
 if($share){$payload.names=$session.names}
 try{
  $null=Invoke-Panel push $payload
  $session.connected=$true
 }catch{
  $session.connected=$false
  Write-Warning "Этап $stage не подтверждён. $($_.Exception.Message)"
 }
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
        Publish-Step 7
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

                if((Test-Candidate $f) -and $f.FullName -notmatch "[\p{Cc}\p{Cf}]"){$list.Add(@{path=$f.FullName;size=$f.Length;stamp=$f.LastWriteTimeUtc.Ticks})}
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


Write-Host "avgar × bahrain 2.1 · $endpoint"
Write-Host 'Сканер покажет историю команд, запусков и DNS в этой консоли. Не показывайте экран с личными данными.'
Write-Host 'Владельцу сеанса можно передать этапы и счётчики. Только после отдельного согласия — до 100 имён файлов. Передавайте данные только знакомому получателю. Доступ к отчёту длится час.'
$code=(Read-Host 'Введите код от владельца панели или Enter для локального режима').Trim()
if($code){
 if($code -notmatch '^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$'){Write-Warning 'Неверный код';return}
 if((Read-Host 'Разрешить передачу этапов и счётчиков? Введите 1 для согласия') -eq '1'){$session.id=$code.ToLowerInvariant()}
}
if((Read-Host 'Начать проверку? Введите 1 для согласия') -ne '1'){return}
if($session.id){
 Publish-Step 1
 if(!$session.connected){Write-Warning 'Проверка не началась. Проверьте соединение и код.';return}
 Write-Host 'Соединение подтверждено сайтом. Передача включена.' -ForegroundColor Green
}else{Write-Host 'Локальная проверка. Передача отключена.'}
try {$r=Invoke-Action scan} finally {Write-Progress -Activity 'avgar × bahrain' -Completed}
Write-Host "Проверено объектов: $($r.count). Совпадений: $($r.all.Count)"
$r.all | Out-Host
if($session.id){
 $session.names=@($script:files | Select-Object -First 100 | ForEach-Object {[IO.Path]::GetFileName($_.path)})
 $share=$false
 if($session.names.Count){
  Write-Host "Можно отправить эти имена без путей владельцу сеанса $($session.id). Он сможет предложить одну позицию для проверки."
  for($i=0;$i -lt $session.names.Count;$i++){Write-Host "$($i+1). $($session.names[$i])"}
  $share=(Read-Host 'Передать список и ждать предложения до 3 минут? ДА или Enter для отказа') -eq 'ДА'
 }
 Publish-Step 8 $r.count $r.all.Count $share
 if(!$session.connected){Write-Warning 'Получение итогов не подтверждено.';return}
 Write-Host 'Сайт подтвердил получение итогов.' -ForegroundColor Green
 if(!$share){return}
 Write-Host 'Ожидание предложения. Ctrl+C завершает сеанс на этом ПК. Без вашего выбора ничего не удалится.'
 $until=[datetime]::UtcNow.AddMinutes(3)
 $pick=-1
 while([datetime]::UtcNow -lt $until){
  $reply=Invoke-Panel question @{}
  $pick=[int]$reply.pick
  if($pick -ge 0){break}
  Start-Sleep -Seconds 4
 }
 if($pick -lt 0 -or $pick -ge $session.names.Count){Write-Host 'Предложений нет.';return}
 $entry=$script:files[$pick]
 Write-Host "Предложение № $($pick+1). Проверьте путь и размер на этом ПК:" -ForegroundColor Yellow
 Write-Host $entry.path
 Write-Host "$($entry.size) байт"
 $answer=2
 $choice=Read-Host 'Для перемещения в корзину введите номер показанного файла. Enter — отклонить'
 if($choice -ceq [string]($pick+1)){
  Add-Type -AssemblyName System.Windows.Forms
  $local=$script:files[([int]$choice-1)]
  if([Windows.Forms.MessageBox]::Show("Переместить в корзину только этот файл?`n$($local.path)`n$($local.size) байт",'Подтвердите действие','YesNo','Warning','Button2') -eq 'Yes'){
   $script:files=@($local)
   $result=Invoke-Action recycle $r.id | ConvertFrom-Json
   if($result.done -eq 1){$answer=1;Write-Host 'Перемещено в корзину'}else{$answer=3;Write-Warning 'Файл изменился или недоступен.'}
  }
 }
 if($answer -eq 2){Write-Host 'Отклонено. Файлы не изменены.'}
 $null=Invoke-Panel answer @{pick=$pick;answer=$answer}
 return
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


