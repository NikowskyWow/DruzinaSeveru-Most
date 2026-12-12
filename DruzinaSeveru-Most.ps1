# Most Druziny Severu (S9) - posiela data z WoW Forever na druzinaseveru.eu
#
# Co robi (a nic ine):
#   1. Cita subor addonu NikoDruzina: WTF\Account\<ucet>\SavedVariables\NikoDruzina.lua
#      (EPGP zaznamy + roster gildy, ktory addon officera zapise pri odhlaseni alebo /reload).
#      Posle ho, ked sa zmeni.
#   2. Cita ceny z TSM desktop app: Interface\AddOns\TradeSkillMaster_AppHelper\AppData.lua.
#      Posle ich, len ked su novsie nez tie, co uz web ma (posle ich jeden officer, nie vsetci).
#   3. Cita ceny z addonu Auctionator: WTF\Account\<ucet>\SavedVariables\Auctionator.lua.
#      Z neho posle LEN cenovu databazu a cas posledneho velkeho skenu (nie historiu predajov, zoznamy ani nastavenia),
#      a len ked je sken novsi nez ten, co uz web ma.
#   4. Raz za 5 minut povie webu svoju verziu a ktore subory nasiel (vidia to officeri na stranke Most).
#   5. Raidy pre addon (1.3.0): drzi u webu jednu otvorenu poziadavku, web odpovie hned po zmene raidu
#      (prihlaska, roster). Hotovy subor zapise do Interface\AddOns\NikoDruzina\RaidData.lua. Len officer
#      v ranku Herkonungr, Jarl alebo Hersir (overuje web). Hra subor nacita pri prihlaseni alebo /reload.
# Do priecinka WoW zapisuje len ten jeden subor (RaidData.lua), iny subor neotvara, hesla ani Battle.net ucet nepouziva.
# Posiela len na adresu nizsie ($Server). Kazde odoslanie zapise do logu (menu ikony -> Otvorit log).
#
# Instalacia (subor "Spustit Most.cmd" dvojklikom): skript sa skopiruje do %APPDATA%\DruzinaSeveru,
# prida sa do ponuky Start a pri prvom spusteni otvori web, kde ho officer povoli (parovanie, ziadne kopirovanie kluca).
# 1.4.0: spusta sa s Windowsom (vypnut sa da v menu ikony), bez okna aj vo Windows Terminal (cez conhost --headless)
# a pri hodinach ma ikonu Druziny Severu (most.ico vedla skriptu).
# V %APPDATA%\DruzinaSeveru su aj nastavenia a log; kluc je zasifrovany cez Windows (precita ho len tvoj ucet na tomto PC).
# Odinstalovanie: ikona pri hodinach -> Odinstalovat (zmaze skratky, nastavenia a zrusi kluc na webe).
#
# Rucne spustenie: powershell -ExecutionPolicy Bypass -File DruzinaSeveru-Most.ps1
#   -Setup     znova sparovat s webom a najst priecinok hry
#   -Once      jedna kontrola bez ikony (vypise vysledok)
#   -Key <k>   kluc z webu namiesto parovania (Officer -> Most -> Kluc rucne)

param([switch]$Install, [switch]$Setup, [switch]$Once, [switch]$Hidden, [string]$Key = '', [string]$Server = 'https://druzinaseveru.eu')

$Version = '1.4.0'
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.Windows.Forms, System.Drawing, System.Net.Http

$Dir = Join-Path $env:APPDATA 'DruzinaSeveru'
$ConfigFile = Join-Path $Dir 'most.json'
$LogFile = Join-Path $Dir 'most.log'
$InstallPath = Join-Path $Dir 'DruzinaSeveru-Most.ps1'
$IconFile = Join-Path $Dir 'most.ico'
# Windows 11 otvara powershell vo Windows Terminal, ktory -WindowStyle Hidden ignoruje (okno ostane otvorene).
# conhost.exe --headless spusti konzolu bez okna; na starsich Windows ostane priame spustenie.
$Conhost = Join-Path $env:SystemRoot 'System32\conhost.exe'
$Title = 'Most Druziny Severu'
$StartupLink = Join-Path ([Environment]::GetFolderPath('Startup')) 'Most Druziny Severu.lnk'
$StartMenuLink = Join-Path ([Environment]::GetFolderPath('Programs')) 'Most Druziny Severu.lnk'
$PowerShell = Join-Path $PSHOME 'powershell.exe'
New-Item -ItemType Directory -Force -Path $Dir | Out-Null

# --- Log a nastavenia ---

function Write-Log([string]$Text) {
    $line = '{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Text
    if ($Once) { Write-Host $line }
    if ((Test-Path $LogFile) -and (Get-Item $LogFile).Length -gt 1MB) { Move-Item $LogFile "$LogFile.old" -Force }
    Add-Content -Path $LogFile -Value $line -Encoding UTF8
}

function Read-Config {
    if (Test-Path $ConfigFile) { return Get-Content $ConfigFile -Raw -Encoding UTF8 | ConvertFrom-Json }
    return [pscustomobject]@{}
}

function Save-Config($Cfg) {
    $Cfg | ConvertTo-Json | Set-Content -Path $ConfigFile -Encoding UTF8
}

function Set-Prop($Obj, [string]$Name, $Value) {
    if ($Obj.PSObject.Properties[$Name]) { $Obj.$Name = $Value } else { $Obj | Add-Member -NotePropertyName $Name -NotePropertyValue $Value }
}

function Get-Key($Cfg) {
    if (-not $Cfg.key) { return $null }
    try {
        $sec = ConvertTo-SecureString $Cfg.key
        return [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec))
    } catch { return $null }
}

function Show-Message([string]$Text, [string]$Buttons = 'OK') {
    return [Windows.Forms.MessageBox]::Show($Text, $Title, $Buttons)
}

# --- Skratky (ponuka Start, spustanie s Windowsom) ---

# Prikaz na spustenie bez okna: conhost --headless powershell ... (ak conhost nie je, priamo powershell)
function Get-Launch([string]$Script, [string]$Extra = '') {
    $ps = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$Script`" -Hidden$Extra"
    if (Test-Path $Conhost) { return @{ exe = $Conhost; args = "--headless `"$PowerShell`" $ps" } }
    return @{ exe = $PowerShell; args = $ps }
}

function New-Shortcut([string]$Path) {
    $launch = Get-Launch $InstallPath
    $sh = New-Object -ComObject WScript.Shell
    $lnk = $sh.CreateShortcut($Path)
    $lnk.TargetPath = $launch.exe
    $lnk.Arguments = $launch.args
    $lnk.WorkingDirectory = $Dir
    $lnk.WindowStyle = 7
    if (Test-Path $IconFile) { $lnk.IconLocation = "$IconFile,0" } else { $lnk.IconLocation = "$PowerShell,0" }
    $lnk.Description = 'Most Druziny Severu: EPGP, roster, ceny z AH a raidy pre addon'
    $lnk.Save()
}

# Spustanie s Windowsom: predvolene zapnute, vypnutie z menu si most zapamata (autostartOff)
function Set-AutoStart([bool]$On, $Cfg = $null) {
    if ($On) { New-Shortcut $StartupLink; Write-Log 'Spustanie s Windowsom: zapnute' }
    elseif (Test-Path $StartupLink) { Remove-Item $StartupLink -Force; Write-Log 'Spustanie s Windowsom: vypnute' }
    if ($Cfg) { Set-Prop $Cfg 'autostartOff' (-not $On); Save-Config $Cfg }
}

# Skratky v novej podobe (bez okna, ikona gildy): pri kazdom starte, aby ich mali aj starsie instalacie
function Update-Shortcuts($Cfg) {
    try {
        New-Shortcut $StartMenuLink
        if (-not $Cfg.autostartOff) { New-Shortcut $StartupLink }
    } catch { Write-Log "Skratky: chyba $($_.Exception.Message)" }
}

# Ikona pri hodinach: znak gildy (most.ico), inak ikona PowerShellu
function Get-TrayIcon {
    if (Test-Path $IconFile) {
        try { return New-Object Drawing.Icon($IconFile, [Windows.Forms.SystemInformation]::SmallIconSize) } catch { }
    }
    return [Drawing.Icon]::ExtractAssociatedIcon($PowerShell)
}

# --- Priecinok hry ---

function Test-WowDir([string]$Path) {
    return $Path -and (Test-Path (Join-Path $Path 'WTF')) -and (Test-Path (Join-Path $Path 'Interface'))
}

function Find-WowDir {
    $candidates = @()
    try {
        $reg = Get-ItemProperty 'HKLM:\SOFTWARE\WOW6432Node\Blizzard Entertainment\World of Warcraft' -ErrorAction Stop
        if ($reg.InstallPath) { $candidates += (Join-Path (Split-Path ($reg.InstallPath.TrimEnd('\')) -Parent) '_forever_') }
    } catch { }
    foreach ($drive in (Get-PSDrive -PSProvider FileSystem | Select-Object -ExpandProperty Root)) {
        $candidates += (Join-Path $drive 'Program Files (x86)\World of Warcraft\_forever_')
        $candidates += (Join-Path $drive 'Program Files\World of Warcraft\_forever_')
        $candidates += (Join-Path $drive 'World of Warcraft\_forever_')
        $candidates += (Join-Path $drive 'Games\World of Warcraft\_forever_')
    }
    foreach ($c in $candidates) { if (Test-WowDir $c) { return $c } }
    return $null
}

# --- Web ---

# Odpoved je UTF-8, PowerShell 5.1 ju v chybe precita ako Latin-1
function Get-WebError($Err) {
    $code = 0
    if ($Err.Exception.Response) { $code = [int]$Err.Exception.Response.StatusCode }
    $msg = $Err.Exception.Message
    if ($Err.ErrorDetails -and $Err.ErrorDetails.Message) {
        $raw = [Text.Encoding]::UTF8.GetString([Text.Encoding]::GetEncoding(28591).GetBytes($Err.ErrorDetails.Message))
        try { $msg = ($raw | ConvertFrom-Json).error } catch { $msg = $raw }
    }
    return [pscustomobject]@{ ok = $false; code = $code; error = $msg }
}

function Get-Gzip([byte[]]$Bytes) {
    $ms = New-Object IO.MemoryStream
    $gz = New-Object IO.Compression.GZipStream($ms, [IO.Compression.CompressionMode]::Compress)
    $gz.Write($Bytes, 0, $Bytes.Length)
    $gz.Close()
    return ,$ms.ToArray()   # ciarka: pole bajtov vratit cele, nie po prvkoch
}

function Invoke-Web([string]$Path, [byte[]]$Body, [bool]$Gzip) {
    $headers = @{ Authorization = "Bearer $script:ApiKey" }
    $data = $Body
    if ($Gzip) { $headers['Content-Encoding'] = 'gzip'; $data = Get-Gzip $Body }
    try {
        $r = Invoke-WebRequest -Uri ($Server + $Path) -Method Post -Body $data -Headers $headers -ContentType 'application/octet-stream' -UseBasicParsing -TimeoutSec 60
        return [pscustomobject]@{ ok = $true; sent = $data.Length; data = ($r.Content | ConvertFrom-Json) }
    } catch {
        $e = Get-WebError $_
        $e | Add-Member -NotePropertyName sent -NotePropertyValue $data.Length
        return $e
    }
}

# Parovanie (este bez kluca)
function Invoke-Pair([string]$Path, $Obj) {
    try {
        $body = [Text.Encoding]::UTF8.GetBytes(($Obj | ConvertTo-Json -Compress))
        $r = Invoke-WebRequest -Uri ($Server + $Path) -Method Post -Body $body -ContentType 'application/json' -UseBasicParsing -TimeoutSec 30
        return [pscustomobject]@{ ok = $true; data = ($r.Content | ConvertFrom-Json) }
    } catch { return Get-WebError $_ }
}

# --- Parovanie: kod v okne, web sa otvori, officer klikne Povolit, kluc si skript vyzdvihne sam ---

function Invoke-Pairing {
    $start = Invoke-Pair '/api/bridge/pair/start' @{ computer = $env:COMPUTERNAME }
    if (-not $start.ok) {
        Show-Message "Web $Server nie je dostupny ($($start.code) $($start.error)). Skus to o chvilu znova." | Out-Null
        return $null
    }
    $p = $start.data
    $script:PairKey = $null

    $form = New-Object Windows.Forms.Form
    $form.Text = $Title
    $form.Size = New-Object Drawing.Size(440, 300)
    $form.StartPosition = 'CenterScreen'
    $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $form.TopMost = $true
    $info = New-Object Windows.Forms.Label
    $info.Text = "V prehliadaci sa otvorila stranka druzinaseveru.eu.`nOver, ze je tam rovnaky kod, a klikni Povolit tento pocitac.`n(Ak nie si prihlaseny, prihlas sa cez Discord.)"
    $info.Location = New-Object Drawing.Point(20, 15)
    $info.Size = New-Object Drawing.Size(390, 60)
    $code = New-Object Windows.Forms.Label
    $code.Text = $p.code
    $code.Font = New-Object Drawing.Font('Consolas', 30, [Drawing.FontStyle]::Bold)
    $code.TextAlign = 'MiddleCenter'
    $code.Location = New-Object Drawing.Point(20, 80)
    $code.Size = New-Object Drawing.Size(390, 60)
    $state = New-Object Windows.Forms.Label
    $state.Text = 'Cakam na povolenie na webe...'
    $state.TextAlign = 'MiddleCenter'
    $state.Location = New-Object Drawing.Point(20, 145)
    $state.Size = New-Object Drawing.Size(390, 30)
    $open = New-Object Windows.Forms.Button
    $open.Text = 'Otvorit stranku znova'
    $open.Location = New-Object Drawing.Point(60, 200)
    $open.Size = New-Object Drawing.Size(160, 30)
    $open.add_Click({ Start-Process $p.url })
    $cancel = New-Object Windows.Forms.Button
    $cancel.Text = 'Zrusit'
    $cancel.Location = New-Object Drawing.Point(240, 200)
    $cancel.Size = New-Object Drawing.Size(120, 30)
    $cancel.add_Click({ $form.Close() })
    $form.Controls.AddRange(@($info, $code, $state, $open, $cancel))

    $timer = New-Object Windows.Forms.Timer
    $timer.Interval = 3000
    $timer.add_Tick({
        $r = Invoke-Pair '/api/bridge/pair/poll' @{ secret = $p.secret }
        if (-not $r.ok) { $state.Text = 'Web neodpoveda, skusam znova...'; return }
        switch ($r.data.status) {
            'approved' {
                $timer.Stop()
                $script:PairKey = $r.data.key
                $state.Text = "Povolil $($r.data.user). Hotovo."
                $form.Refresh()
                Start-Sleep -Milliseconds 800
                $form.Close()
            }
            'expired' { $timer.Stop(); $state.Text = 'Kod vyprsal (10 minut). Zatvor okno a spusti Most znova.' }
            'taken' { $timer.Stop(); $state.Text = 'Kod uz bol pouzity. Spusti Most znova.' }
        }
    })
    $form.add_Shown({ Start-Process $p.url; $timer.Start() })
    $form.ShowDialog() | Out-Null
    $timer.Stop()
    return $script:PairKey
}

# --- Prve spustenie: parovanie, priecinok hry, spustanie s Windowsom ---

function Invoke-Setup($Cfg) {
    $k = $Key.Trim().ToLower()
    if (-not $k) { $k = Invoke-Pairing }
    if ($k -notmatch '^[0-9a-f]{64}$') { return $false }
    Set-Prop $Cfg 'key' (ConvertTo-SecureString $k -AsPlainText -Force | ConvertFrom-SecureString)
    $wow = Find-WowDir
    if (-not $wow) {
        Show-Message 'Nenasiel som WoW Forever. V dalsom okne vyber priecinok _forever_ (je v nom WTF a Interface).' | Out-Null
        $dlg = New-Object Windows.Forms.FolderBrowserDialog
        $dlg.Description = 'Priecinok WoW Forever (_forever_, je v nom WTF a Interface)'
        if ($dlg.ShowDialog() -ne 'OK' -or -not (Test-WowDir $dlg.SelectedPath)) {
            Show-Message 'V tomto priecinku nie je WTF ani Interface. Spusti Most znova.' | Out-Null
            return $false
        }
        $wow = $dlg.SelectedPath
    }
    Set-Prop $Cfg 'wow' $wow
    Save-Config $Cfg
    # 1.4.0: so systemom Windows sa spusta bez otazky (vypnut sa da v menu ikony)
    if (-not $Cfg.autostartOff) { Set-AutoStart $true }
    Write-Log "Nastavene: priecinok hry $wow"
    return $true
}

# --- Subory ---

function Get-NikoFile([string]$Wow) {
    $files = @(Get-ChildItem -Path (Join-Path $Wow 'WTF\Account\*\SavedVariables\NikoDruzina.lua') -ErrorAction SilentlyContinue)
    if (-not $files.Count) { return $null }
    return $files | Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
}

function Get-TsmFile([string]$Wow) {
    $f = Join-Path $Wow 'Interface\AddOns\TradeSkillMaster_AppHelper\AppData.lua'
    if (Test-Path $f) { return Get-Item $f }
    return $null
}

# Najnovsi cas stiahnutia cien realmu (unix sekundy) z hlaviciek sekcii
function Get-TsmTime($File) {
    $text = [IO.File]::ReadAllText($File.FullName)
    $max = 0
    foreach ($m in [regex]::Matches($text, 'LoadData\("AUCTIONDB_NON_COMMODITY_[A-Z_]+","[^"]+",\[\[return \{downloadTime=(\d+)')) {
        $t = [long]$m.Groups[1].Value
        if ($t -gt $max) { $max = $t }
    }
    return $max
}

function Get-AucFile([string]$Wow) {
    $files = @(Get-ChildItem -Path (Join-Path $Wow 'WTF\Account\*\SavedVariables\Auctionator.lua') -ErrorAction SilentlyContinue)
    if (-not $files.Count) { return $null }
    return $files | Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
}

# Cas posledneho velkeho skenu Auctionatora (unix sekundy), 0 = ziadny
function Get-AucScan([string]$Text) {
    $max = 0
    foreach ($m in [regex]::Matches($Text, '\["TimeOfLast(?:Browse|Replicate|GetAll)Scan"\] = (\d+)')) {
        $t = [long]$m.Groups[1].Value
        if ($t -gt $max) { $max = $t }
    }
    return $max
}

# Z Auctionator.lua len cenova databaza + cas skenu; historia predajov, nakupne zoznamy a nastavenia sa neposielaju
function Get-AucPrices([byte[]]$Bytes, [long]$Scan) {
    $latin = [Text.Encoding]::GetEncoding(28591)
    $text = $latin.GetString($Bytes)
    $start = $text.IndexOf("AUCTIONATOR_PRICE_DATABASE = {")
    if ($start -lt 0) { return $null }
    $end = $text.IndexOf("`nAUCTIONATOR_", $start + 10)
    if ($end -lt 0) { $end = $text.Length }
    $head = $latin.GetBytes("AUCTIONATOR_SAVEDVARS = {`n[`"TimeOfLastBrowseScan`"] = $Scan,`n}`n")
    $len = $end - $start
    $out = New-Object byte[] ($head.Length + $len)
    [Array]::Copy($head, 0, $out, 0, $head.Length)
    [Array]::Copy($Bytes, $start, $out, $head.Length, $len)
    return ,$out
}

# Subor, ktory hra prave zapisuje, moze byt zamknuty: precitat az ked je zapis hotovy
function Read-Stable($File) {
    for ($i = 0; $i -lt 5; $i++) {
        try {
            $before = (Get-Item $File.FullName).LastWriteTimeUtc
            $bytes = [IO.File]::ReadAllBytes($File.FullName)
            if ((Get-Item $File.FullName).LastWriteTimeUtc -eq $before) { return ,$bytes }
        } catch { }
        Start-Sleep -Seconds 2
    }
    throw 'subor sa neda precitat (hra ho prave zapisuje)'
}

# --- Kontroly ---

$script:ApiKey = $null   # kluc pre web (parameter -Key je len pre rucne zadanie)
$script:Status = @{ niko = 'zatial nekontrolovane'; tsm = 'zatial nekontrolovane'; auc = 'zatial nekontrolovane'; raids = 'zatial nekontrolovane'; web = 'zatial bez spojenia'; lastHello = [datetime]::MinValue }
$script:Shown = @{}
$script:Tray = $null

function Show-Notice([string]$Id, [string]$Text, [string]$Kind = 'Info') {
    if ($script:Shown[$Id]) { return }
    $script:Shown[$Id] = $true
    Write-Log $Text
    if ($script:Tray) { $script:Tray.ShowBalloonTip(8000, $Title, $Text, $Kind) }
}
function Clear-Notice([string]$Id) { $script:Shown.Remove($Id) }

function Invoke-Hello($Cfg) {
    $niko = Get-NikoFile $Cfg.wow
    $tsm = Get-TsmFile $Cfg.wow
    $tsmState = 'missing'; $tsmAt = 0
    if ($tsm) {
        $tsmAt = Get-TsmTime $tsm
        $tsmState = 'stale'
        if ($tsmAt -gt 0 -and ([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - $tsmAt) -lt 6 * 3600) { $tsmState = 'ok' }
    }
    $auc = Get-AucFile $Cfg.wow
    $aucState = 'missing'; $aucAt = 0; $aucBytes = $null
    if ($auc) {
        $aucBytes = Read-Stable $auc
        $aucAt = Get-AucScan ([Text.Encoding]::GetEncoding(28591).GetString($aucBytes))
        $aucState = 'noscan'
        if ($aucAt -gt 0) { $aucState = 'ok' }
    }
    $accounts = @(Get-ChildItem -Path (Join-Path $Cfg.wow 'WTF\Account\*\SavedVariables\NikoDruzina.lua') -ErrorAction SilentlyContinue).Count
    $body = @{ version = $Version; wow = $true; niko = @{ found = [bool]$niko; accounts = $accounts }; tsm = @{ state = $tsmState; at = $tsmAt }; auc = @{ state = $aucState; at = $aucAt } } | ConvertTo-Json -Compress
    $r = Invoke-Web '/api/bridge/hello' ([Text.Encoding]::UTF8.GetBytes($body)) $false
    $script:Status.lastHello = Get-Date
    if (-not $r.ok) {
        if ($r.code -eq 401 -or $r.code -eq 403) {
            $script:Status.web = 'kluc neplati (zruseny alebo uz nie si officer)'
            Show-Notice 'key' 'Most uz nema povolenie od webu. Spusti ho znova z ponuky Start s -Setup alebo cez Spustit Most.cmd a povol ho na webe.' 'Warning'
        } else {
            $script:Status.web = "web nedostupny ($($r.code))"
        }
        Write-Log "Hlasenie: chyba $($r.code) $($r.error)"
        return
    }
    Clear-Notice 'key'
    $script:Status.web = "spojene ako $($r.data.user)"
    if ($r.data.latest -and [version]$r.data.latest -gt [version]$Version) {
        Show-Notice 'update' "Na webe je nova verzia mosta ($($r.data.latest)). Stiahni ZIP na stranke Officer -> Most a spusti Spustit Most.cmd."
    }
    if (-not $niko) { $script:Status.niko = 'subor NikoDruzina.lua sa nenasiel (addon este nezapisal - prihlas sa do hry)' }
    switch ($tsmState) {
        'missing' {
            $script:Status.tsm = 'TSM desktop app nie je (TradeSkillMaster_AppHelper)'
            if ($aucState -eq 'missing') {
                Show-Notice 'prices' 'Na tomto PC nie je TSM desktop app ani Auctionator - ceny z AH sa z neho neposielaju (EPGP a roster idu dalej).' 'Warning'
            }
        }
        'stale' {
            $script:Status.tsm = 'ceny TSM su starsie nez 6 h (bezi TSM desktop app?)'
            if ($aucState -ne 'ok') { Show-Notice 'tsmstale' 'Ceny TSM su starsie nez 6 hodin - spusti TSM desktop app, nech ich obnovuje.' 'Warning' }
        }
        'ok' {
            Clear-Notice 'tsmstale'
            $webAt = 0
            if ($r.data.tsmAt) { $webAt = [DateTimeOffset]::Parse($r.data.tsmAt).ToUnixTimeSeconds() }
            if ($tsmAt -gt $webAt) {
                $u = Invoke-Web '/api/bridge/tsm' (Read-Stable $tsm) $true
                if ($u.ok) { Write-Log ("TSM ceny odoslane ({0} KB): {1}, itemov {2}" -f [math]::Round($u.sent / 1KB), $u.data.status, $u.data.items) }
                else { Write-Log "TSM ceny: chyba $($u.code) $($u.error)" }
            }
            $script:Status.tsm = 'ceny TSM v poriadku (' + [DateTimeOffset]::FromUnixTimeSeconds($tsmAt).LocalDateTime.ToString('HH:mm') + ')'
        }
    }
    switch ($aucState) {
        'missing' { $script:Status.auc = 'Auctionator nie je' }
        'noscan' { $script:Status.auc = 'Auctionator zatial nespravil velky sken' }
        'ok' {
            $when = [DateTimeOffset]::FromUnixTimeSeconds($aucAt).LocalDateTime.ToString('d.M. HH:mm')
            $script:Status.auc = "posledny velky sken $when"
            $webAuc = 0
            if ($r.data.aucAt) { $webAuc = [DateTimeOffset]::Parse($r.data.aucAt).ToUnixTimeSeconds() }
            if ($aucAt -gt $webAuc) {
                $u = Invoke-Web '/api/bridge/auc' (Get-AucPrices $aucBytes $aucAt) $true
                if ($u.ok) { Write-Log ("Auctionator (sken {0}) odoslany ({1} KB): {2}, itemov {3}" -f $when, [math]::Round($u.sent / 1KB), $u.data.status, $u.data.items) }
                else { Write-Log "Auctionator: chyba $($u.code) $($u.error)" }
            }
        }
    }
}

function Invoke-NikoCheck($Cfg) {
    $niko = Get-NikoFile $Cfg.wow
    if (-not $niko) { return }
    $stamp = $niko.LastWriteTimeUtc.Ticks.ToString()
    if ($Cfg.nikoStamp -eq $stamp) {
        if ($script:Status.niko -like 'zatial*') { $script:Status.niko = 'bez zmeny od ' + $niko.LastWriteTime.ToString('d.M. HH:mm') }
        return
    }
    $bytes = Read-Stable $niko
    $sha = [BitConverter]::ToString((New-Object Security.Cryptography.SHA256Managed).ComputeHash($bytes)).Replace('-', '')
    if ($Cfg.nikoSha -eq $sha) { Set-Prop $Cfg 'nikoStamp' $stamp; Save-Config $Cfg; return }
    $u = Invoke-Web '/api/bridge/niko' $bytes $true
    if (-not $u.ok) {
        Write-Log "NikoDruzina.lua: chyba $($u.code) $($u.error)"
        $script:Status.niko = "posledne odoslanie zlyhalo ($($u.code))"
        return
    }
    Set-Prop $Cfg 'nikoStamp' $stamp
    Set-Prop $Cfg 'nikoSha' $sha
    Save-Config $Cfg
    $ep = 'bez EPGP'; if ($u.data.epgp) { $ep = "EPGP +$($u.data.epgp.added) (zname $($u.data.epgp.known))" }
    $ro = $u.data.roster.status
    Write-Log ("NikoDruzina.lua odoslany ({0} KB): {1}, roster {2}" -f [math]::Round($u.sent / 1KB), $ep, $ro)
    $script:Status.niko = 'odoslane ' + (Get-Date -Format 'HH:mm') + ", $ep, roster $ro"
}

# --- Raidy pre addon (1.3.0) ---
# Jedna otvorena poziadavka (long polling): web odpovie hned po zmene raidu, inak asi o 45 s "nic nove".
# Bezi na pozadi (HttpClient), casovac kazdu sekundu len pozrie, ci uz prisla odpoved: ikona nezamrzne.
$script:RaidClient = $null
$script:RaidTask = $null
$script:RaidPauseUntil = [datetime]::MinValue

function Get-RaidFile([string]$Wow) {
    $addon = Join-Path $Wow 'Interface\AddOns\NikoDruzina'
    if (-not (Test-Path $addon)) { return $null }
    return Join-Path $addon 'RaidData.lua'
}

# Odtlacok dat v zapisanom subore (v = "..."): ked subor chyba alebo je prazdny, pyta sa vsetko znova
function Get-RaidSince([string]$File) {
    if (-not $File -or -not (Test-Path $File)) { return $null }
    $m = [regex]::Match([IO.File]::ReadAllText($File), 'v = "([0-9a-f]+)"')
    if ($m.Success) { return $m.Groups[1].Value }
    return $null
}

function Write-RaidFile([string]$File, [string]$Text) {
    $tmp = "$File.tmp"
    [IO.File]::WriteAllText($tmp, $Text, (New-Object Text.UTF8Encoding($false)))
    Move-Item -Path $tmp -Destination $File -Force
}

function Start-RaidPoll($Cfg) {
    if ($script:RaidTask -or (Get-Date) -lt $script:RaidPauseUntil) { return }
    $file = Get-RaidFile $Cfg.wow
    if (-not $file) { $script:Status.raids = 'addon NikoDruzina nie je v hre'; $script:RaidPauseUntil = (Get-Date).AddMinutes(5); return }
    if (-not $script:RaidClient) {
        $script:RaidClient = New-Object System.Net.Http.HttpClient
        $script:RaidClient.Timeout = [TimeSpan]::FromSeconds(90)
    }
    $since = Get-RaidSince $file
    $body = '{}'
    if ($since) { $body = '{"since":"' + $since + '"}' }
    $req = New-Object System.Net.Http.HttpRequestMessage([System.Net.Http.HttpMethod]::Post, ($Server + '/api/bridge/raids'))
    $req.Headers.Add('Authorization', "Bearer $script:ApiKey")
    $req.Content = New-Object System.Net.Http.StringContent($body, [Text.Encoding]::UTF8, 'application/json')
    $script:RaidTask = $script:RaidClient.SendAsync($req)
}

# Volat casto (casovac 1 s): spracuje hotovu odpoved a hned zacne dalsie cakanie
function Invoke-RaidPoll($Cfg) {
    try {
        if (-not $script:RaidTask) { Start-RaidPoll $Cfg; return }
        if (-not $script:RaidTask.IsCompleted) { return }
        $task = $script:RaidTask
        $script:RaidTask = $null
        if ($task.IsFaulted -or $task.IsCanceled) {
            $script:Status.raids = 'web nedostupny, skusim znova o 30 s'
            $script:RaidPauseUntil = (Get-Date).AddSeconds(30)
            return
        }
        $res = $task.Result
        $code = [int]$res.StatusCode
        $text = $res.Content.ReadAsStringAsync().Result
        if ($code -ne 200) {
            $script:Status.raids = "chyba webu ($code)"
            $script:RaidPauseUntil = (Get-Date).AddSeconds(60)
            Write-Log "Raidy: chyba $code"
            return
        }
        $data = $text | ConvertFrom-Json
        if (-not $data.ok) {
            # officer bez ranku Herkonungr/Jarl/Hersir: raidy do hry posiela iny officer
            $script:Status.raids = 'neposiela (raidy posiela len Herkonungr, Jarl alebo Hersir)'
            $script:RaidPauseUntil = (Get-Date).AddMinutes(30)
            return
        }
        $file = Get-RaidFile $Cfg.wow
        if ($data.file -and $file) {
            Write-RaidFile $file $data.file
            Write-Log "Raidy: RaidData.lua zapisany (verzia $($data.v))"
            $script:Status.raids = 'aktualne, zmena ' + (Get-Date -Format 'HH:mm:ss') + ' (v hre po /reload)'
        } elseif ($script:Status.raids -notlike 'aktualne*') {
            $script:Status.raids = 'aktualne'
        }
        Start-RaidPoll $Cfg
    } catch {
        $script:RaidTask = $null
        $script:RaidPauseUntil = (Get-Date).AddSeconds(60)
        Write-Log "Raidy: chyba $($_.Exception.Message)"
    }
}

# Jednorazovo (-Once): bez cakania, zapise aktualny stav
function Invoke-RaidOnce($Cfg) {
    $file = Get-RaidFile $Cfg.wow
    if (-not $file) { $script:Status.raids = 'addon NikoDruzina nie je v hre'; return }
    $r = Invoke-Web '/api/bridge/raids' ([Text.Encoding]::UTF8.GetBytes('{}')) $false
    if (-not $r.ok) { $script:Status.raids = "chyba $($r.code) $($r.error)"; return }
    if (-not $r.data.ok) { $script:Status.raids = 'neposiela (raidy posiela len Herkonungr, Jarl alebo Hersir)'; return }
    Write-RaidFile $file $r.data.file
    $script:Status.raids = "RaidData.lua zapisany (verzia $($r.data.v))"
}

function Invoke-Checks($Cfg, [bool]$Force) {
    try {
        if ($Force -or ((Get-Date) - $script:Status.lastHello).TotalMinutes -ge 5) { Invoke-Hello $Cfg }
        Invoke-NikoCheck $Cfg
    } catch {
        Write-Log "Chyba: $($_.Exception.Message)"
    }
}

# --- Start ---

$serverArg = ''
if ($Server -ne 'https://druzinaseveru.eu') { $serverArg = " -Server `"$Server`"" }

# instalacia z rozbaleneho ZIP-u: kopia do %APPDATA% (stiahnuty priecinok sa potom moze zmazat) + ponuka Start
if ($Install) {
    if ($PSCommandPath -ne $InstallPath) { Copy-Item -Path $PSCommandPath -Destination $InstallPath -Force }
    $icon = Join-Path (Split-Path -Parent $PSCommandPath) 'most.ico'
    if ((Test-Path $icon) -and ($icon -ne $IconFile)) { Copy-Item -Path $icon -Destination $IconFile -Force }
    New-Shortcut $StartMenuLink
    if (Test-Path $StartupLink) { New-Shortcut $StartupLink }
    Write-Log "Nainstalovana verzia $Version do $InstallPath"
}

$cfg = Read-Config
if ($Setup -or $Key -or -not (Get-Key $cfg) -or -not (Test-WowDir $cfg.wow)) {
    if (-not (Invoke-Setup $cfg)) { exit 1 }
}
$script:ApiKey = Get-Key $cfg

if ($Once) {
    Invoke-Checks $cfg $true
    try { Invoke-RaidOnce $cfg } catch { $script:Status.raids = "chyba $($_.Exception.Message)" }
    Write-Host "Web: $($script:Status.web)`nNikoDruzina: $($script:Status.niko)`nTSM: $($script:Status.tsm)`nAuctionator: $($script:Status.auc)`nRaidy: $($script:Status.raids)"
    exit 0
}

# spustenie z instalacie alebo konzoly: bezi nainstalovana kopia bez okna (ikona pri hodinach)
if (-not $Hidden) {
    $target = $PSCommandPath
    if (Test-Path $InstallPath) { $target = $InstallPath }
    $launch = Get-Launch $target $serverArg
    Start-Process $launch.exe -ArgumentList $launch.args -WindowStyle Hidden
    exit 0
}

$created = $false
$mutex = New-Object Threading.Mutex($true, 'Local\DruzinaSeveruMost', [ref]$created)
if (-not $created) {
    Show-Message "Most uz bezi - jeho ikona je pri hodinach (mozno pod sipkou).`nNovu verziu spustis tak, ze ho cez ikonu ukoncis a spustis znova z ponuky Start." | Out-Null
    exit 0
}

$script:Tray = New-Object Windows.Forms.NotifyIcon
$script:Tray.Icon = Get-TrayIcon
Update-Shortcuts $cfg
$script:Tray.Text = $Title
$script:Tray.Visible = $true
$script:Uninstall = $false
$menu = New-Object Windows.Forms.ContextMenuStrip
$menu.Items.Add('Stav', $null, {
    $t = "Verzia $Version`nWeb: $($script:Status.web)`nNikoDruzina: $($script:Status.niko)`nTSM: $($script:Status.tsm)`nAuctionator: $($script:Status.auc)`nRaidy: $($script:Status.raids)`nHra: $($cfg.wow)"
    Show-Message $t | Out-Null
}) | Out-Null
$menu.Items.Add('Skontrolovat teraz', $null, { Invoke-Checks $cfg $true }) | Out-Null
$menu.Items.Add('Otvorit log', $null, { Start-Process notepad.exe $LogFile }) | Out-Null
$menu.Items.Add('Otvorit stranku Most', $null, { Start-Process "$Server/#/bridge" }) | Out-Null
$auto = New-Object Windows.Forms.ToolStripMenuItem('Spustat s Windowsom')
$auto.Checked = Test-Path $StartupLink
$auto.add_Click({ Set-AutoStart (-not (Test-Path $StartupLink)) $cfg; $auto.Checked = Test-Path $StartupLink })
$menu.Items.Add($auto) | Out-Null
$menu.Items.Add('Odinstalovat', $null, {
    if ((Show-Message "Odinstalovat Most z tohto pocitaca?`n`nZmaze skratky, nastavenia a log a zrusi kluc na webe. Subory hry sa nemenia." 'YesNo') -ne 'Yes') { return }
    $r = Invoke-Web '/api/bridge/bye' ([Text.Encoding]::UTF8.GetBytes('{}')) $false
    if (-not $r.ok) { Write-Log "Zrusenie kluca na webe: chyba $($r.code) - zrus ho rucne na stranke Most" }
    $script:Uninstall = $true
    $script:Tray.Visible = $false
    [Windows.Forms.Application]::Exit()
}) | Out-Null
$menu.Items.Add('Ukoncit', $null, { $script:Tray.Visible = $false; [Windows.Forms.Application]::Exit() }) | Out-Null
$script:Tray.ContextMenuStrip = $menu

Write-Log "Most $Version spusteny (hra: $($cfg.wow))"
if (-not $cfg.welcomed) {
    # len pri prvom spusteni, nie pri kazdom starte Windows
    $script:Tray.ShowBalloonTip(8000, $Title, 'Most bezi. Ikona je tu pri hodinach (pravym klikom menu: stav, log, ukoncit).', 'Info')
    Set-Prop $cfg 'welcomed' $true
    Save-Config $cfg
}
Invoke-Checks $cfg $true
$timer = New-Object Windows.Forms.Timer
$timer.Interval = 60000
$timer.add_Tick({ Invoke-Checks $cfg $false })
$timer.Start()
# raidy: kazdu sekundu pozriet odpoved na otvorenu poziadavku (samotne cakanie bezi na pozadi)
$raidTimer = New-Object Windows.Forms.Timer
$raidTimer.Interval = 1000
$raidTimer.add_Tick({ Invoke-RaidPoll $cfg })
$raidTimer.Start()
[Windows.Forms.Application]::Run()
$timer.Stop()
$raidTimer.Stop()
$script:Tray.Dispose()
$mutex.ReleaseMutex()
if ($script:Uninstall) {
    foreach ($f in @($StartupLink, $StartMenuLink)) { if (Test-Path $f) { Remove-Item $f -Force } }
    Remove-Item -Path $Dir -Recurse -Force -ErrorAction SilentlyContinue
    Show-Message 'Most je odinstalovany. Stiahnuty priecinok so skriptom mozes zmazat.' | Out-Null
    exit 0
}
Write-Log 'Most ukonceny'
