& {
Add-Type -AssemblyName Microsoft.VisualBasic
$ErrorActionPreference='Stop'
function Invoke-Checks {
$ErrorActionPreference='SilentlyContinue'
# 1. ПРОВЕРКА ПРОЦЕССОВ ИГРЫ И СКРЫТЫХ МОДУЛЕЙ В ОЗУ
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
        $out=Invoke-Checks | Out-String -Width 4000
        $list=[Collections.Generic.List[object]]::new()
        $all=[Collections.Generic.List[string]]::new()
        $roots=@(Get-PSDrive -PSProvider FileSystem | Where-Object {$_.Used -gt 0 -and !$_.DisplayRoot -and $_.Root -match '^[A-Za-z]:\\$' -and [IO.DriveInfo]::new($_.Root).DriveType -ne 'Network'} | Select-Object -ExpandProperty Root -Unique)
        foreach($root in $roots){
            Get-ChildItem -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue | Where-Object {
                $_.FullName -notmatch '\\Windows\\WinSxS|\\Windows\\servicing|\\Program Files\\WindowsApps' -and
                $_.Name -match 'systemdlc|system_dlc|sysdlc|systemclient'
            } | ForEach-Object {
                $f=$_
                $all.Add("$($f.FullName) · $($f.LastWriteTime)")
                if(Test-Candidate $f){$list.Add(@{path=$f.FullName;size=$f.Length;stamp=$f.LastWriteTimeUtc.Ticks})}
            }
        }
        $script:files=$list.ToArray()
        $script:report=[guid]::NewGuid().ToString('N')
        return (@{id=$script:report;detail=$out;roots=$roots;all=$all.ToArray();paths=@($script:files | ForEach-Object {$_.path})}|ConvertTo-Json -Compress -Depth 4)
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


$origin='http://127.0.0.1:18764'
$token=[guid]::NewGuid().ToString('N')
$html=@'
<!doctype html><html lang="ru"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>avgar × bahrain · Проверка Minecraft</title>
<style>
*{box-sizing:border-box}body{margin:0;background:#101517;color:#eff5f5;font:16px/1.5 "Segoe UI",sans-serif}main{max-width:920px;margin:auto;padding:5vh 5vw}header,.row{display:flex;align-items:center;justify-content:space-between;gap:14px;flex-wrap:wrap}header{font-weight:700;letter-spacing:2px}small,label{color:#82ebc5;letter-spacing:0;font-size:14px}h1{font-size:clamp(30px,5vw,48px);line-height:1.12;letter-spacing:-1px;margin:55px 0 15px}p,footer{color:#afbec1}section{background:#192225;border:1px solid #304043;border-radius:20px;margin:30px 0;padding:24px}button,label{cursor:pointer}button{background:#86f0c7;color:#10271f;border:none;border-radius:10px;font:bold 15px "Segoe UI";padding:14px 20px}button+button{background:transparent;color:#dae6e8;border:1px solid #526163}button:disabled{opacity:.45;cursor:default}button:hover:enabled{filter:brightness(1.15)}article{border-top:1px solid #354447;padding:15px 0;overflow-wrap:anywhere}article b{color:#ffd093}article p{margin:4px 0}footer{font-size:14px}input{max-width:100%}h2{font-size:21px}#summary{color:#82ebc5}
pre{white-space:pre-wrap;overflow-wrap:anywhere;font:14px/1.6 Consolas,monospace}summary{cursor:pointer;color:#86f0c7}#trash{background:#ffbc92;color:#321b11}button[hidden]{display:none}header{text-transform:none}
</style><main><header>◎ avgar × bahrain <small>● Только на этом ПК</small></header>
<h1>Проверка Minecraft</h1><p>Java и DLL · Процессы · Win+R и BAM · Prefetch за 48 часов · DNS · История PowerShell · Файлы и папки на локальных дисках</p>
<section><div class=row><button id=run>Начать проверку</button><button id=clear disabled>Очистить отчёт</button></div>
<h2 id=summary aria-live=polite>Проверка ещё не запускалась</h2>
<pre id=paths></pre><button id=trash hidden>Переместить все в корзину</button>
<div id=results></div></section>
<footer>Совпадение имени не доказывает использование читов. Проверьте список перед удалением. В корзину попадут только перечисленные обычные файлы с именами, содержащими systemdlc, system_dlc, sysdlc или systemclient, на фиксированных дисках. Папки, системные объекты, ссылки и журналы Windows исключены из удаления. Недоступные записи могут быть пропущены. Отчёт содержит личные данные, включая команды PowerShell.</footer></main>
<script>
const el=id=>document.getElementById(id),run=el('run'),wipe=el('clear'),trash=el('trash'),summary=el('summary'),results=el('results'),paths=el('paths')
let id=''
async function post(action){
 const r=await fetch('/'+action,{method:'POST',headers:{'X-Scan':'SCAN_TOKEN','X-Report':id}})
 if(!r.ok)throw Error()
 return r.json()
}
function group(title,lines){
 const d=document.createElement('details'),s=document.createElement('summary'),p=document.createElement('pre')
 s.textContent=title;p.textContent=lines;d.append(s,p);results.append(d)
}
function reset(){results.replaceChildren();paths.textContent='';trash.hidden=true;id='';wipe.disabled=true;summary.textContent='Проверка ещё не запускалась'}
wipe.onclick=()=>{if(id)post('clear').catch(()=>{});reset()}
window.onpagehide=reset
run.onclick=async()=>{
 reset();run.disabled=true;summary.textContent='Проверяем ПК и локальные диски… Это может занять несколько минут.'
 try{
 const data=await post('scan');id=data.id
 summary.textContent='Файлов для переноса в корзину — '+data.paths.length
 paths.textContent=data.paths.join('\n')
 trash.hidden=!data.paths.length
 group('[7/7] Все совпадения на дисках '+data.roots.join(', ')+' · '+data.all.length,data.all.join('\n')||'Совпадений нет')
 for(const part of data.detail.trim().split(/(?=\[\d\/7\])/)){
 const [title,...lines]=part.trim().split('\n');if(title)group(title,lines.join('\n').trim()||'Нет данных')
 }
 }catch{summary.textContent='Проверка не завершена. Обновите страницу и повторите попытку.'}
 finally{run.disabled=wipe.disabled=false}
}
trash.onclick=async()=>{
 if(!confirm('Переместить в корзину все файлы из списка выше? Среди них могут быть обычные файлы.'))return
 trash.hidden=run.disabled=wipe.disabled=true
 summary.textContent='Переносим файлы…'
 try{
 const r=await post('recycle');id=''
 summary.textContent='Отправлено в корзину — '+r.done+' · Пропущено — '+r.failed.length
 paths.textContent=r.failed.length?'Не удалось перенести или файл изменился:\n'+r.failed.join('\n'):'Разделы ниже показывают результаты до удаления.'
 }catch{summary.textContent='Не удалось подтвердить результат. Проверьте корзину и повторите сканирование.'}
 finally{run.disabled=wipe.disabled=false}
}
</script></html>

'@
$html=$html.Replace('SCAN_TOKEN',$token)
$server=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,18764)
$server.ExclusiveAddressUse=$true
$server.Start()
Write-Host "$origin   Ctrl+C to stop"
Start-Process $origin
try {
while($true){
    $client=$server.AcceptTcpClient()
    try {
        $client.ReceiveTimeout=2500
        $stream=$client.GetStream()
        $reader=[IO.StreamReader]::new($stream)
        $request=$reader.ReadLine()
        $headers=@{}
        for($i=0;$i -lt 64;$i++){
            $line=$reader.ReadLine()
            if(!$line){break}
            if($line -match '^([^:]+):\s*(.*)$'){$headers[$Matches[1]]=$Matches[2]}
        }
        $status='403 Forbidden'
        $body='Denied'
        $type='text/plain'
        if($headers.Host -eq '127.0.0.1:18764'){
            if($request -eq 'GET / HTTP/1.1'){
                $status='200 OK';$body=$html;$type='text/html'
            } elseif($headers.Origin -eq $origin -and $headers['X-Scan'] -ceq $token -and $request -match '^POST /(scan|recycle|clear) HTTP/1.1$'){
                $type='application/json'
                try {$action=$Matches[1];$body=Invoke-Action $action $headers["X-Report"];$status='200 OK'} catch {$body='{}';$status='500 Error';Write-Warning $_.Exception.Message}
            }
        }
        $bytes=[Text.Encoding]::UTF8.GetBytes($body)
        $head="HTTP/1.1 $status`r`nContent-Type: $type; charset=utf-8`r`nContent-Length: $($bytes.Length)`r`nCache-Control: no-store`r`nContent-Security-Policy: default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; connect-src 'self'; frame-ancestors 'none'`r`nConnection: close`r`n`r`n"
        $data=[Text.Encoding]::ASCII.GetBytes($head)
        $stream.Write($data,0,$data.Length)
        $stream.Write($bytes,0,$bytes.Length)
    } catch {} finally {$client.Dispose();$body=$null;$bytes=$null}
}
} finally {$server.Stop()}



}

