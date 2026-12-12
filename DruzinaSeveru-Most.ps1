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
#      (prihlaska, roster). Data zapise do Interface\AddOns\NikoDruzina\RaidData.lua. Len officer
#      v ranku Herkonungr, Jarl alebo Hersir (overuje web). Hra subor nacita pri prihlaseni alebo /reload.
#      Od 1.5.0 web posiela len data (JSON) a Lua subor zapise most sam (ziadny kod zo servera).
# Do priecinka WoW zapisuje len ten jeden subor (RaidData.lua), iny subor neotvara, hesla ani Battle.net ucet nepouziva.
# Posiela len na adresu nizsie ($Server). Kazde odoslanie zapise do logu (menu ikony -> Otvorit log).
#
# Instalacia (subor "Spustit Most.cmd" dvojklikom): skript sa skopiruje do %APPDATA%\DruzinaSeveru,
# prida sa do ponuky Start a pri prvom spusteni otvori web, kde ho officer povoli (parovanie, ziadne kopirovanie kluca).
# 1.4.0: spusta sa s Windowsom (vypnut sa da v menu ikony), bez okna aj vo Windows Terminal (cez conhost --headless)
# a pri hodinach ma ikonu Druziny Severu (most.ico vedla skriptu).
# 1.5.0: siet bezi na pozadi (ikona nezamrzne), Znova sparovat s webom v menu, kazda kontrola zvlast,
# nastavenia sa zapisuju bezpecne (cez docasny subor), len HTTPS.
# V %APPDATA%\DruzinaSeveru su aj nastavenia a log; kluc je zasifrovany cez Windows (precita ho len tvoj ucet na tomto PC).
# Odinstalovanie: ikona pri hodinach -> Odinstalovat (zmaze skratky, nastavenia a zrusi kluc na webe).
#
# Rucne spustenie: powershell -ExecutionPolicy Bypass -File DruzinaSeveru-Most.ps1
#   -Setup     znova sparovat s webom a najst priecinok hry
#   -Once      jedna kontrola bez ikony (vypise vysledok)
#   -Key <k>   kluc z webu namiesto parovania (Officer -> Most -> Kluc rucne)
#   -Worker    len vnutorne: vlakno na pozadi (spusta ho most sam)

param([switch]$Install, [switch]$Setup, [switch]$Once, [switch]$Hidden, [string]$Key = '', [string]$Server = 'https://druzinaseveru.eu', [string]$Worker = '')

$Version = '1.5.1'
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.Windows.Forms, System.Drawing

# Len HTTPS (kluc ide v hlavicke). Vynimka: lokalny testovaci web.
$Server = $Server.TrimEnd('/')
if ($Server -notmatch '^https://' -and $Server -notmatch '^http://(127\.0\.0\.1|localhost)(:\d+)?$') {
    [Windows.Forms.MessageBox]::Show("Most posiela data len cez HTTPS ($Server nie je povoleny).", 'Most Druziny Severu') | Out-Null
    exit 1
}

# Spolocny stav ikony a vlakien na pozadi (vlakno ho dostane od ikony, pozri Start-Worker)
if (-not $MostShared) {
    $MostShared = [hashtable]::Synchronized(@{
        stop = $false; checkNow = $false; keyBad = $false; apiKey = $null; cfg = $null
        lock = New-Object Object
        shown = [hashtable]::Synchronized(@{})
        notices = New-Object 'Collections.Concurrent.ConcurrentQueue[object]'
        status = [hashtable]::Synchronized(@{ niko = 'zatial nekontrolovane'; tsm = 'zatial nekontrolovane'; auc = 'zatial nekontrolovane'; raids = 'zatial nekontrolovane'; web = 'zatial bez spojenia'; lastHello = [datetime]::MinValue })
    })
}
$script:Status = $MostShared.status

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

# Log a nastavenia zapisuje ikona aj vlakna na pozadi: vzdy len jeden naraz (zamok)
function Write-Log([string]$Text) {
    $line = '{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Text
    if ($Once) { Write-Host $line }
    [Threading.Monitor]::Enter($MostShared.lock)
    try {
        if ((Test-Path $LogFile) -and (Get-Item $LogFile).Length -gt 1MB) { Move-Item $LogFile "$LogFile.old" -Force }
        Add-Content -Path $LogFile -Value $line -Encoding UTF8
    } catch { } finally { [Threading.Monitor]::Exit($MostShared.lock) }
}

function Read-Config {
    if (Test-Path $ConfigFile) { return Get-Content $ConfigFile -Raw -Encoding UTF8 | ConvertFrom-Json }
    return [pscustomobject]@{}
}

# Najprv do docasneho suboru, potom vymena: preruseny zapis nepokazi nastavenia (ani kluc)
function Save-Config($Cfg) {
    [Threading.Monitor]::Enter($MostShared.lock)
    try {
        $tmp = "$ConfigFile.tmp"
        [IO.File]::WriteAllText($tmp, ($Cfg | ConvertTo-Json), (New-Object Text.UTF8Encoding($false)))
        # bez zalohy: [NullString]::Value, lebo PowerShell by $null poslal ako prazdnu cestu (chyba v 1.5.0)
        if (Test-Path $ConfigFile) { [IO.File]::Replace($tmp, $ConfigFile, [NullString]::Value) } else { [IO.File]::Move($tmp, $ConfigFile) }
    } finally { [Threading.Monitor]::Exit($MostShared.lock) }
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

function Invoke-Web([string]$Path, [byte[]]$Body, [bool]$Gzip, [int]$TimeoutSec = 60) {
    $headers = @{ Authorization = "Bearer $($MostShared.apiKey)" }
    $data = $Body
    if ($Gzip) { $headers['Content-Encoding'] = 'gzip'; $data = Get-Gzip $Body }
    try {
        $r = Invoke-WebRequest -Uri ($Server + $Path) -Method Post -Body $data -Headers $headers -ContentType 'application/octet-stream' -UseBasicParsing -TimeoutSec $TimeoutSec
        # odpoved je UTF-8 (mena s diakritikou), PowerShell 5.1 by ju mohol citat inak
        $text = [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray())
        return [pscustomobject]@{ ok = $true; sent = $data.Length; data = ($text | ConvertFrom-Json) }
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
    # prehliadac otvori len stranku webu, s ktorym most hovori
    if (-not ([string]$p.url).StartsWith("$Server/")) {
        Show-Message "Web vratil neocakavanu adresu na parovanie. Most ju neotvori." | Out-Null
        return $null
    }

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

$script:Tray = $null

# Oznam (bublina pri ikone): vlakno na pozadi ho len zaradi, ukaze ho ikona. Kazdy oznam raz, kym sa nezrusi.
function Show-Notice([string]$Id, [string]$Text, [string]$Kind = 'Info') {
    if ($MostShared.shown[$Id]) { return }
    $MostShared.shown[$Id] = $true
    Write-Log $Text
    $MostShared.notices.Enqueue([pscustomobject]@{ text = $Text; kind = $Kind })
}
function Clear-Notice([string]$Id) { $MostShared.shown.Remove($Id) }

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
        try {
            $aucBytes = Read-Stable $auc
            $aucAt = Get-AucScan ([Text.Encoding]::GetEncoding(28591).GetString($aucBytes))
            $aucState = 'noscan'
            if ($aucAt -gt 0) { $aucState = 'ok' }
        } catch { Write-Log "Auctionator.lua: $($_.Exception.Message)"; $aucState = 'missing' }
    }
    $accounts = @(Get-ChildItem -Path (Join-Path $Cfg.wow 'WTF\Account\*\SavedVariables\NikoDruzina.lua') -ErrorAction SilentlyContinue).Count
    $body = @{ version = $Version; wow = $true; niko = @{ found = [bool]$niko; accounts = $accounts }; tsm = @{ state = $tsmState; at = $tsmAt }; auc = @{ state = $aucState; at = $aucAt } } | ConvertTo-Json -Compress
    $r = Invoke-Web '/api/bridge/hello' ([Text.Encoding]::UTF8.GetBytes($body)) $false
    $script:Status.lastHello = Get-Date
    if (-not $r.ok) {
        if ($r.code -eq 401 -or $r.code -eq 403) {
            Set-KeyBad
        } else {
            $script:Status.web = "web nedostupny ($($r.code))"
        }
        Write-Log "Hlasenie: chyba $($r.code) $($r.error)"
        return
    }
    Clear-Notice 'key'
    $MostShared.keyBad = $false
    $script:Status.web = "spojene ako $($r.data.user)"
    if ($r.data.latest -and [version]$r.data.latest -gt [version]$Version) {
        Show-Notice 'update' "Na webe je nova verzia mosta ($($r.data.latest)). Stiahni ZIP na stranke Officer -> Most a spusti Spustit Most.cmd."
    }
    if (-not $niko) { $script:Status.niko = 'subor NikoDruzina.lua sa nenasiel (addon este nezapisal - prihlas sa do hry)' }
    try { switch ($tsmState) {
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
    } } catch { Write-Log "TSM ceny: chyba $($_.Exception.Message)" }
    try { switch ($aucState) {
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
    } } catch { Write-Log "Auctionator: chyba $($_.Exception.Message)" }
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

# --- Raidy pre addon (1.3.0, od 1.5.0 bezpecne) ---
# Jedna otvorena poziadavka (long polling): web odpovie hned po zmene raidu, inak asi o 45 s "nic nove".
# 1.5.0: web posiela len data (JSON), Lua subor zapise most sam: len tabulky, cisla, true/false a texty
# s escapovanim. Akykolvek kod zo servera sa tak do hry nedostane, aj keby web niekto zneuzil.

$LuaKey = '^[A-Za-z_][A-Za-z0-9_]{0,40}$'
$Invariant = [Globalization.CultureInfo]::InvariantCulture

function ConvertTo-LuaString([string]$Text) {
    if ($Text.Length -gt 4000) { $Text = $Text.Substring(0, 4000) }
    $s = $Text.Replace('\', '\\').Replace('"', '\"')
    if ([regex]::IsMatch($s, '[\x00-\x1f\x7f]')) {
        $s = [regex]::Replace($s, '[\x00-\x1f\x7f]', { param($m) '\' + ([int][char]$m.Value).ToString('000') })
    }
    return '"' + $s + '"'
}

# Hodnota z JSON -> Lua: len tabulky, cisla, true/false a texty. Iny typ alebo prilis hlboke data = chyba (nic sa nezapise).
function ConvertTo-LuaValue($Value, [int]$Depth = 0) {
    if ($Depth -gt 10) { throw 'data su prilis hlboke' }
    if ($null -eq $Value) { return 'nil' }
    if ($Value -is [bool]) { if ($Value) { return 'true' } else { return 'false' } }
    if ($Value -is [string]) { return ConvertTo-LuaString $Value }
    if ($Value -is [int] -or $Value -is [long] -or $Value -is [decimal]) { return $Value.ToString($Invariant) }
    if ($Value -is [double]) {
        if ([double]::IsNaN($Value) -or [double]::IsInfinity($Value)) { throw 'neplatne cislo' }
        return $Value.ToString('R', $Invariant)
    }
    if ($Value -is [Collections.IList]) {
        $items = foreach ($x in $Value) { ConvertTo-LuaValue $x ($Depth + 1) }
        return '{' + (@($items) -join ',') + '}'
    }
    if ($Value -is [Management.Automation.PSCustomObject]) {
        $parts = foreach ($p in $Value.PSObject.Properties) {
            if ($p.Name -notmatch $LuaKey) { throw "neplatny kluc v datach: $($p.Name)" }
            if ($null -ne $p.Value) { $p.Name + '=' + (ConvertTo-LuaValue $p.Value ($Depth + 1)) }
        }
        return '{' + (@($parts) -join ',') + '}'
    }
    throw "neocakavany typ v datach: $($Value.GetType().Name)"
}

# Cely subor RaidData.lua z dat webu (raids, crafters, progress); prvy riadok nesie odtlacok pre dalsiu poziadavku
function ConvertTo-RaidFile([string]$V, $Data) {
    if ($V -notmatch '^[0-9a-f]{1,40}$') { throw 'neplatny odtlacok dat' }
    $out = New-Object Text.StringBuilder
    [void]$out.Append("-- v = `"$V`"`n-- Zapisal Most Druziny Severu z dat druzinaseveru.eu. Needitovat, prepise sa pri dalsej zmene.`n")
    foreach ($pair in @(@('raids', 'NikoDruzinaRaidData'), @('crafters', 'NikoDruzinaCraftData'), @('progress', 'NikoDruzinaProgressData'))) {
        $part = $Data.($pair[0])
        if ($null -ne $part) { [void]$out.Append($pair[1] + ' = ' + (ConvertTo-LuaValue $part) + "`n") }
    }
    return $out.ToString()
}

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

# Jedno kolo: poziadavka (s $Wait caka na zmenu az ~45 s, bez neho odpovie hned), pri zmene zapise subor. Vrati, kolko sekund pockat pred dalsim kolom.
function Invoke-RaidRound($Cfg, [bool]$Wait = $true) {
    $file = Get-RaidFile $Cfg.wow
    if (-not $file) { $script:Status.raids = 'addon NikoDruzina nie je v hre'; return 300 }
    $since = $null
    if ($Wait) { $since = Get-RaidSince $file }
    $body = @{ format = 'json' }
    if ($since) { $body.since = $since }
    $r = Invoke-Web '/api/bridge/raids' ([Text.Encoding]::UTF8.GetBytes(($body | ConvertTo-Json -Compress))) $false 90
    if (-not $r.ok) {
        $script:Status.raids = "web nedostupny ($($r.code)), skusim znova"
        if ($r.code -eq 401 -or $r.code -eq 403) { Set-KeyBad; return 300 }
        return 30
    }
    if (-not $r.data.ok) {
        # officer bez ranku Herkonungr/Jarl/Hersir: raidy do hry posiela iny officer
        $script:Status.raids = 'neposiela (raidy posiela len Herkonungr, Jarl alebo Hersir)'
        return 1800
    }
    if ($r.data.unchanged) {
        if ($script:Status.raids -notlike 'aktualne*') { $script:Status.raids = 'aktualne' }
        return 0
    }
    if ($null -eq $r.data.data) { throw 'web neposlal data (stary web?)' }
    Write-RaidFile $file (ConvertTo-RaidFile $r.data.v $r.data.data)
    Write-Log "Raidy: RaidData.lua zapisany (verzia $($r.data.v))"
    $script:Status.raids = 'aktualne, zmena ' + (Get-Date -Format 'HH:mm:ss') + ' (v hre po /reload)'
    return 0
}

# Kazda cast kontroly zvlast: chyba jednej (napr. ceny z AH) nezastavi ostatne (EPGP, roster)
function Invoke-Checks($Cfg, [bool]$Force) {
    if ($Force -or ((Get-Date) - $script:Status.lastHello).TotalMinutes -ge 5) {
        try { Invoke-Hello $Cfg } catch { Write-Log "Hlasenie: chyba $($_.Exception.Message)" }
    }
    try { Invoke-NikoCheck $Cfg } catch { Write-Log "NikoDruzina.lua: chyba $($_.Exception.Message)" }
}

# --- Praca na pozadi (1.5.0) ---
# Siet bezi v dvoch vlaknach (runspace) mimo ikony: kontroly (hlasenie, EPGP, ceny) a raidy. Ikona a menu
# tak nezamrznu ani pri pomalom webe. Vlakno spusti ten isty skript s -Worker a zdiela s ikonou $MostShared.
function Invoke-Worker([string]$Kind) {
    $cfg = $MostShared.cfg
    if ($Kind -eq 'checks') {
        $force = $true
        while (-not $MostShared.stop) {
            Invoke-Checks $cfg ($force -or $MostShared.checkNow)
            $force = $false
            $MostShared.checkNow = $false
            for ($i = 0; $i -lt 60 -and -not $MostShared.stop -and -not $MostShared.checkNow; $i++) { Start-Sleep -Seconds 1 }
        }
    } elseif ($Kind -eq 'raids') {
        while (-not $MostShared.stop) {
            $wait = 60
            try { $wait = Invoke-RaidRound $cfg } catch {
                $script:Status.raids = "chyba: $($_.Exception.Message)"
                Write-Log "Raidy: chyba $($_.Exception.Message)"
            }
            for ($i = 0; $i -lt $wait -and -not $MostShared.stop; $i++) { Start-Sleep -Seconds 1 }
        }
    }
}

function Start-Worker([string]$Kind) {
    $rs = [runspacefactory]::CreateRunspace()
    $rs.ApartmentState = 'STA'
    $rs.ThreadOptions = 'ReuseThread'
    $rs.Open()
    $rs.SessionStateProxy.SetVariable('MostShared', $MostShared)
    $ps = [powershell]::Create()
    $ps.Runspace = $rs
    [void]$ps.AddCommand($PSCommandPath).AddParameter('Worker', $Kind).AddParameter('Server', $Server)
    [void]$ps.BeginInvoke()
    return $ps
}

# Kluc web odmietol: oznam s ponukou znova sparovat (klik na bublinu alebo menu ikony)
function Set-KeyBad {
    $MostShared.keyBad = $true
    $script:Status.web = 'kluc neplati (zruseny alebo uz nie si officer)'
    Show-Notice 'key' 'Most uz nema povolenie od webu. Klikni sem alebo v menu ikony na Znova sparovat s webom.' 'Warning'
}

# --- Start ---

# Vlakno na pozadi (Start-Worker): len praca so sietou, bez ikony a okien
if ($Worker) {
    Invoke-Worker $Worker
    return
}

$serverArg = ''
if ($Server -ne 'https://druzinaseveru.eu') { $serverArg = " -Server `"$Server`"" }

# Uz bezi: nic neinstalovat ani neparovat (dva mosty naraz by si prepisovali nastavenia)
if (-not $Once -and -not $Hidden) {
    $existing = $null
    if ([Threading.Mutex]::TryOpenExisting('Local\DruzinaSeveruMost', [ref]$existing)) {
        $existing.Dispose()
        Show-Message "Most uz bezi - jeho ikona je pri hodinach (mozno pod sipkou).`nNovu verziu nainstalujes tak, ze ho cez ikonu ukoncis a znova spustis Spustit Most.cmd." | Out-Null
        exit 0
    }
}
$mutex = $null
if ($Hidden) {
    $created = $false
    $mutex = New-Object Threading.Mutex($true, 'Local\DruzinaSeveruMost', [ref]$created)
    if (-not $created) { exit 0 }
}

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
$MostShared.apiKey = Get-Key $cfg
$MostShared.cfg = $cfg

if ($Once) {
    Invoke-Checks $cfg $true
    try { [void](Invoke-RaidRound $cfg $false) } catch { $script:Status.raids = "chyba $($_.Exception.Message)" }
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

# Znova sparovat s webom (zruseny kluc, novy pocitac): kod v okne, povolenie na webe, novy kluc
function Invoke-RePair {
    $k = Invoke-Pairing
    if ($k -notmatch '^[0-9a-f]{64}$') { return }
    Set-Prop $cfg 'key' (ConvertTo-SecureString $k -AsPlainText -Force | ConvertFrom-SecureString)
    Save-Config $cfg
    $MostShared.apiKey = $k
    $MostShared.keyBad = $false
    Clear-Notice 'key'
    $MostShared.checkNow = $true
    Write-Log 'Most je znova sparovany s webom'
    $script:Tray.ShowBalloonTip(5000, $Title, 'Most je znova sparovany s webom.', 'Info')
}

$script:Tray = New-Object Windows.Forms.NotifyIcon
$script:Tray.Icon = Get-TrayIcon
Update-Shortcuts $cfg
$script:Tray.Text = $Title
$script:Tray.Visible = $true
$script:Tray.add_BalloonTipClicked({ if ($MostShared.keyBad) { Invoke-RePair } })
$script:Uninstall = $false
$menu = New-Object Windows.Forms.ContextMenuStrip
$menu.Items.Add('Stav', $null, {
    $t = "Verzia $Version`nWeb: $($script:Status.web)`nNikoDruzina: $($script:Status.niko)`nTSM: $($script:Status.tsm)`nAuctionator: $($script:Status.auc)`nRaidy: $($script:Status.raids)`nHra: $($cfg.wow)"
    Show-Message $t | Out-Null
}) | Out-Null
$menu.Items.Add('Skontrolovat teraz', $null, { $MostShared.checkNow = $true }) | Out-Null
$menu.Items.Add('Znova sparovat s webom', $null, { Invoke-RePair }) | Out-Null
$menu.Items.Add('Otvorit log', $null, { Start-Process notepad.exe $LogFile }) | Out-Null
$menu.Items.Add('Otvorit stranku Most', $null, { Start-Process "$Server/#/bridge" }) | Out-Null
$auto = New-Object Windows.Forms.ToolStripMenuItem('Spustat s Windowsom')
$auto.Checked = Test-Path $StartupLink
$auto.add_Click({ Set-AutoStart (-not (Test-Path $StartupLink)) $cfg; $auto.Checked = Test-Path $StartupLink })
$menu.Items.Add($auto) | Out-Null
$menu.Items.Add('Odinstalovat', $null, {
    if ((Show-Message "Odinstalovat Most z tohto pocitaca?`n`nZmaze skratky, nastavenia a log a zrusi kluc na webe. Subory hry sa nemenia." 'YesNo') -ne 'Yes') { return }
    $r = Invoke-Web '/api/bridge/bye' ([Text.Encoding]::UTF8.GetBytes('{}')) $false 15
    if (-not $r.ok) {
        # log sa zmaze: upozornit hned, kym je co citat
        $ans = Show-Message "Kluc sa na webe nepodarilo zrusit ($($r.code) $($r.error)).`nZrus ho rucne na webe v Officer -> Most (pocitac $env:COMPUTERNAME).`n`nOdinstalovat aj tak?" 'YesNo'
        if ($ans -ne 'Yes') { return }
    }
    $script:Uninstall = $true
    $script:Tray.Visible = $false
    [Windows.Forms.Application]::Exit()
}) | Out-Null
$menu.Items.Add('Ukoncit', $null, { $script:Tray.Visible = $false; [Windows.Forms.Application]::Exit() }) | Out-Null
$script:Tray.ContextMenuStrip = $menu

Write-Log "Most $Version spusteny (hra: $($cfg.wow))"
if (-not $cfg.welcomed) {
    # len pri prvom spusteni, nie pri kazdom starte Windows
    $script:Tray.ShowBalloonTip(10000, $Title, 'Most bezi ako ikona pri hodinach (pravym klikom menu). Spusta sa so systemom Windows; vypnes to v menu ikony.', 'Info')
    Set-Prop $cfg 'welcomed' $true
    Save-Config $cfg
}

# Siet na pozadi; ikona len ukazuje oznamy z vlakien (bublina)
$workers = @((Start-Worker 'checks'), (Start-Worker 'raids'))
$uiTimer = New-Object Windows.Forms.Timer
$uiTimer.Interval = 1000
$uiTimer.add_Tick({
    $n = $null
    while ($MostShared.notices.TryDequeue([ref]$n)) { $script:Tray.ShowBalloonTip(8000, $Title, $n.text, $n.kind) }
})
$uiTimer.Start()
[Windows.Forms.Application]::Run()
$uiTimer.Stop()
$MostShared.stop = $true
$script:Tray.Dispose()
if ($mutex) { $mutex.ReleaseMutex() }
if ($script:Uninstall) {
    foreach ($f in @($StartupLink, $StartMenuLink)) { if (Test-Path $f) { Remove-Item $f -Force } }
    Remove-Item -Path $Dir -Recurse -Force -ErrorAction SilentlyContinue
    Show-Message 'Most je odinstalovany. Stiahnuty priecinok so skriptom mozes zmazat.' | Out-Null
} else {
    Write-Log 'Most ukonceny'
}
# vlakna mozu prave cakat na web: proces sa ukonci aj s nimi
[Environment]::Exit(0)
