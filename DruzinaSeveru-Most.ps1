# Most Druziny Severu (S9) - posiela data z WoW Forever na druzinaseveru.eu
#
# Co robi (a nic ine):
#   1. Cita subor addonu NikoDruzina: WTF\Account\<ucet>\SavedVariables\NikoDruzina.lua
#      (EPGP zaznamy + roster gildy, ktory addon officera zapise pri odhlaseni alebo /reload).
#      Posle ho, ked sa zmeni.
#   2. Cita ceny z TSM desktop app: Interface\AddOns\TradeSkillMaster_AppHelper\AppData.lua.
#      Posle ich, len ked su novsie nez tie, co uz web ma (posle ich jeden officer, nie vsetci).
#   3. Raz za 5 minut povie webu svoju verziu a ci najde oba subory (vidia to officeri na stranke Most).
# Do priecinka WoW nic nezapisuje, iny subor neotvara, hesla ani Battle.net ucet nepouziva.
# Posiela len na adresu nizsie ($Server). Kazde odoslanie zapise do logu (menu ikony -> Otvorit log).
# Nastavenia a log: %APPDATA%\DruzinaSeveru\ (kluc je zasifrovany cez Windows, precita ho len tvoj ucet na tomto PC).
#
# Spustenie: powershell -ExecutionPolicy Bypass -File DruzinaSeveru-Most.ps1
#   -Setup  znova zadat kluc a priecinok hry
#   -Once   jedna kontrola bez ikony (vypise vysledok)

param([switch]$Setup, [switch]$Once, [switch]$Hidden, [string]$Server = 'https://druzinaseveru.eu')

$Version = '1.0.0'
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.Windows.Forms, System.Drawing, Microsoft.VisualBasic

$Dir = Join-Path $env:APPDATA 'DruzinaSeveru'
$ConfigFile = Join-Path $Dir 'most.json'
$LogFile = Join-Path $Dir 'most.log'
$Title = 'Most Druziny Severu'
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

# --- Prve spustenie: kluc, priecinok hry, spustanie s Windowsom ---

function Invoke-Setup($Cfg) {
    $msg = "Vloz kluc z webu ($Server -> Officer -> Most -> Novy kluc).`nKluc smie len nahravat data a mozes ho kedykolvek zrusit."
    $key = [Microsoft.VisualBasic.Interaction]::InputBox($msg, $Title, '').Trim()
    if ($key -notmatch '^[0-9a-fA-F]{64}$') {
        [Windows.Forms.MessageBox]::Show('Kluc ma 64 znakov (0-9, a-f). Skus to znova.', $Title) | Out-Null
        return $false
    }
    Set-Prop $Cfg 'key' (ConvertTo-SecureString $key.ToLower() -AsPlainText -Force | ConvertFrom-SecureString)
    $wow = Find-WowDir
    if (-not $wow) {
        $dlg = New-Object Windows.Forms.FolderBrowserDialog
        $dlg.Description = 'Vyber priecinok WoW Forever (ten, v ktorom je WTF a Interface, zvycajne _forever_).'
        if ($dlg.ShowDialog() -ne 'OK' -or -not (Test-WowDir $dlg.SelectedPath)) {
            [Windows.Forms.MessageBox]::Show('V tomto priecinku nie je WTF ani Interface. Spusti most znova s -Setup.', $Title) | Out-Null
            return $false
        }
        $wow = $dlg.SelectedPath
    }
    Set-Prop $Cfg 'wow' $wow
    Save-Config $Cfg
    if (-not $Cfg.autostartAsked) {
        $ans = [Windows.Forms.MessageBox]::Show('Spustat most automaticky so systemom Windows?', $Title, 'YesNo')
        Set-AutoStart ($ans -eq 'Yes')
        Set-Prop $Cfg 'autostartAsked' $true
        Save-Config $Cfg
    }
    Write-Log "Nastavene: priecinok hry $wow"
    return $true
}

$StartupLink = Join-Path ([Environment]::GetFolderPath('Startup')) 'Most Druziny Severu.lnk'
function Set-AutoStart([bool]$On) {
    if ($On) {
        $sh = New-Object -ComObject WScript.Shell
        $lnk = $sh.CreateShortcut($StartupLink)
        $lnk.TargetPath = Join-Path $PSHOME 'powershell.exe'
        $lnk.Arguments = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Hidden"
        $lnk.WorkingDirectory = $Dir
        $lnk.Save()
        Write-Log 'Spustanie s Windowsom: zapnute'
    } elseif (Test-Path $StartupLink) {
        Remove-Item $StartupLink -Force
        Write-Log 'Spustanie s Windowsom: vypnute'
    }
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

# Najnovsi cas stiahnutia cien realmu (unix sekundy) z hlaviciek sekcii, bez citania celych dat
function Get-TsmTime($File) {
    $text = [IO.File]::ReadAllText($File.FullName)
    $max = 0
    foreach ($m in [regex]::Matches($text, 'LoadData\("AUCTIONDB_NON_COMMODITY_[A-Z_]+","[^"]+",\[\[return \{downloadTime=(\d+)')) {
        $t = [long]$m.Groups[1].Value
        if ($t -gt $max) { $max = $t }
    }
    return $max
}

function Get-Gzip([byte[]]$Bytes) {
    $ms = New-Object IO.MemoryStream
    $gz = New-Object IO.Compression.GZipStream($ms, [IO.Compression.CompressionMode]::Compress)
    $gz.Write($Bytes, 0, $Bytes.Length)
    $gz.Close()
    return ,$ms.ToArray()   # ciarka: pole bajtov vratit cele, nie po prvkoch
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

# --- Web ---

function Invoke-Web([string]$Path, [byte[]]$Body, [bool]$Gzip) {
    $headers = @{ Authorization = "Bearer $script:Key" }
    $data = $Body
    if ($Gzip) { $headers['Content-Encoding'] = 'gzip'; $data = Get-Gzip $Body }
    try {
        $r = Invoke-WebRequest -Uri ($Server + $Path) -Method Post -Body $data -Headers $headers -ContentType 'application/octet-stream' -UseBasicParsing -TimeoutSec 60
        return [pscustomobject]@{ ok = $true; sent = $data.Length; data = ($r.Content | ConvertFrom-Json) }
    } catch {
        $code = 0
        if ($_.Exception.Response) { $code = [int]$_.Exception.Response.StatusCode }
        $msg = $_.Exception.Message
        if ($_.ErrorDetails -and $_.ErrorDetails.Message) {
            # odpoved je UTF-8, PowerShell 5.1 ju precita ako Latin-1
            $raw = [Text.Encoding]::UTF8.GetString([Text.Encoding]::GetEncoding(28591).GetBytes($_.ErrorDetails.Message))
            try { $msg = ($raw | ConvertFrom-Json).error } catch { $msg = $raw }
        }
        return [pscustomobject]@{ ok = $false; code = $code; sent = $data.Length; error = $msg }
    }
}

# --- Kontroly ---

$script:Key = $null
$script:Status = @{ niko = 'zatial nekontrolovane'; tsm = 'zatial nekontrolovane'; web = 'zatial bez spojenia'; lastHello = [datetime]::MinValue }
$script:Shown = @{}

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
    $accounts = @(Get-ChildItem -Path (Join-Path $Cfg.wow 'WTF\Account\*\SavedVariables\NikoDruzina.lua') -ErrorAction SilentlyContinue).Count
    $body = @{ version = $Version; wow = $true; niko = @{ found = [bool]$niko; accounts = $accounts }; tsm = @{ state = $tsmState; at = $tsmAt } } | ConvertTo-Json -Compress
    $r = Invoke-Web '/api/bridge/hello' ([Text.Encoding]::UTF8.GetBytes($body)) $false
    $script:Status.lastHello = Get-Date
    if (-not $r.ok) {
        if ($r.code -eq 401 -or $r.code -eq 403) {
            $script:Status.web = 'kluc neplati (zruseny alebo uz nie si officer)'
            Show-Notice 'key' 'Kluc neplati - vytvor si novy na webe (Officer -> Most) a spusti most s -Setup.' 'Warning'
        } else {
            $script:Status.web = "web nedostupny ($($r.code))"
        }
        Write-Log "Hlasenie: chyba $($r.code) $($r.error)"
        return
    }
    Clear-Notice 'key'
    $script:Status.web = "spojene ako $($r.data.user)"
    if ($r.data.latest -and [version]$r.data.latest -gt [version]$Version) {
        Show-Notice 'update' "Na webe je nova verzia mosta ($($r.data.latest)). Stiahni ju na stranke Officer -> Most."
    }
    if (-not $niko) { $script:Status.niko = 'subor NikoDruzina.lua sa nenasiel (addon este nezapisal - prihlas sa do hry)' }
    switch ($tsmState) {
        'missing' {
            $script:Status.tsm = 'chyba TSM desktop app (TradeSkillMaster_AppHelper)'
            Show-Notice 'tsm' 'Na tomto PC chyba TSM desktop app - ceny z AH sa z neho neposielaju (EPGP a roster idu dalej). Nainstaluj ju z tradeskillmaster.com.' 'Warning'
        }
        'stale' {
            $script:Status.tsm = 'ceny TSM su starsie nez 6 h (bezi TSM desktop app?)'
            Show-Notice 'tsmstale' 'Ceny TSM su starsie nez 6 hodin - spusti TSM desktop app, nech ich obnovuje.' 'Warning'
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

function Invoke-Checks($Cfg, [bool]$Force) {
    try {
        if ($Force -or ((Get-Date) - $script:Status.lastHello).TotalMinutes -ge 5) { Invoke-Hello $Cfg }
        Invoke-NikoCheck $Cfg
    } catch {
        Write-Log "Chyba: $($_.Exception.Message)"
    }
}

# --- Start ---

$cfg = Read-Config
if ($Setup -or -not (Get-Key $cfg) -or -not (Test-WowDir $cfg.wow)) {
    if (-not (Invoke-Setup $cfg)) { exit 1 }
}
$script:Key = Get-Key $cfg

if ($Once) {
    Invoke-Checks $cfg $true
    Write-Host "Web: $($script:Status.web)`nNikoDruzina: $($script:Status.niko)`nTSM: $($script:Status.tsm)"
    exit 0
}

# z konzoly sa most spusti znova bez okna (bezi v liste pri hodinach)
if (-not $Hidden) {
    Start-Process (Join-Path $PSHOME 'powershell.exe') -ArgumentList "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Hidden" -WindowStyle Hidden
    Write-Host 'Most bezi v liste pri hodinach (ikona Most Druziny Severu).'
    exit 0
}

$created = $false
$mutex = New-Object Threading.Mutex($true, 'Local\DruzinaSeveruMost', [ref]$created)
if (-not $created) { exit 0 }   # uz bezi

$script:Tray = New-Object Windows.Forms.NotifyIcon
$script:Tray.Icon = [Drawing.Icon]::ExtractAssociatedIcon((Join-Path $PSHOME 'powershell.exe'))
$script:Tray.Text = $Title
$script:Tray.Visible = $true
$menu = New-Object Windows.Forms.ContextMenuStrip
$menu.Items.Add('Stav', $null, {
    $t = "Verzia $Version`nWeb: $($script:Status.web)`nNikoDruzina: $($script:Status.niko)`nTSM: $($script:Status.tsm)`nHra: $($cfg.wow)"
    [Windows.Forms.MessageBox]::Show($t, $Title) | Out-Null
}) | Out-Null
$menu.Items.Add('Skontrolovat teraz', $null, { Invoke-Checks $cfg $true }) | Out-Null
$menu.Items.Add('Otvorit log', $null, { Start-Process notepad.exe $LogFile }) | Out-Null
$menu.Items.Add('Otvorit stranku Most', $null, { Start-Process "$Server/#/bridge" }) | Out-Null
$auto = New-Object Windows.Forms.ToolStripMenuItem('Spustat s Windowsom')
$auto.Checked = Test-Path $StartupLink
$auto.add_Click({ Set-AutoStart (-not (Test-Path $StartupLink)); $auto.Checked = Test-Path $StartupLink })
$menu.Items.Add($auto) | Out-Null
$menu.Items.Add('Ukoncit', $null, { $script:Tray.Visible = $false; [Windows.Forms.Application]::Exit() }) | Out-Null
$script:Tray.ContextMenuStrip = $menu

Write-Log "Most $Version spusteny (hra: $($cfg.wow))"
Invoke-Checks $cfg $true
$timer = New-Object Windows.Forms.Timer
$timer.Interval = 60000
$timer.add_Tick({ Invoke-Checks $cfg $false })
$timer.Start()
[Windows.Forms.Application]::Run()
$script:Tray.Dispose()
$mutex.ReleaseMutex()
Write-Log 'Most ukonceny'
