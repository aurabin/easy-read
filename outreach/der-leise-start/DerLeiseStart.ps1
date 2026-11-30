param(
  [switch]$Bauen,
  [switch]$Pruefen,
  [switch]$Installieren,
  [switch]$Echt,
  [int]$Festplatte = -1,
  [switch]$Hilfe
)

$ErrorActionPreference = "Stop"
$BuildRoot = Join-Path $env:USERPROFILE "DerLeiseStart"
$IsoPath = Join-Path $BuildRoot "asm-llm-usb.iso"
$HashPath = Join-Path $BuildRoot "asm-llm-usb.iso.sha256"
$Distro = "Ubuntu-22.04"

function Write-Step([string]$Text) {
  Write-Host ""
  Write-Host "==> $Text" -ForegroundColor Cyan
}

function Write-Warn([string]$Text) {
  Write-Host ""
  Write-Host "ACHTUNG: $Text" -ForegroundColor Yellow
}

function Test-Admin {
  $identitaet = [Security.Principal.WindowsIdentity]::GetCurrent()
  $prinzipal = New-Object Security.Principal.WindowsPrincipal($identitaet)
  return $prinzipal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Start-Elevated {
  $argumente = @(
    "-NoProfile",
    "-ExecutionPolicy", "Bypass",
    "-File", "`"$PSCommandPath`"",
    "-Installieren",
    "-Echt"
  )
  if ($Festplatte -ge 0) {
    $argumente += "-Festplatte"
    $argumente += $Festplatte.ToString()
  }
  Start-Process -FilePath "powershell.exe" -Verb RunAs -ArgumentList $argumente
  Write-Host "Ein Administrator-Fenster wird geoeffnet."
}

function Get-WslText($Ausgabe) {
  return (($Ausgabe -join "`n").Replace([string][char]0, "")).Trim()
}

function Test-Wsl {
  $befehl = Get-Command wsl.exe -ErrorAction SilentlyContinue
  if ($null -eq $befehl) {
    throw "WSL fehlt. Installiere zuerst WSL2 und Ubuntu-22.04."
  }
  $distros = Get-WslText (& wsl.exe --list --quiet)
  if ($distros -notmatch "(?m)^$Distro\s*$") {
    throw "Ubuntu-22.04 fehlt. Starte: wsl --install -d Ubuntu-22.04"
  }
}

function Test-Cpu {
  Write-Step "Pruefe den Prozessor."
  $text = Get-WslText (& wsl.exe -d $Distro -- lscpu)
  foreach ($flag in @("avx2", "fma", "f16c")) {
    if ($text -notmatch "(^|\s)$flag(\s|$)") {
      throw "Der Prozessor fehlt: $flag. llm.asm kann auf diesem PC nicht starten."
    }
  }
  Write-Host "Der Prozessor passt."
}

function Test-Speicher {
  Write-Step "Pruefe Speicherplatz und Arbeitsspeicher."
  New-Item -ItemType Directory -Path $BuildRoot -Force | Out-Null
  $laufwerk = [IO.DriveInfo]::new((Split-Path $BuildRoot -Qualifier))
  if ($laufwerk.AvailableFreeSpace -lt 5GB) {
    throw "Es fehlen mindestens 5 GB freier Speicherplatz."
  }
  $ram = (Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory
  if ($ram -lt 3GB) {
    throw "llm.asm braucht mindestens 3 GB Arbeitsspeicher. Empfohlen sind 4 GB."
  }
  Write-Host "Speicherplatz und Arbeitsspeicher reichen."
}

function Install-WslPakete {
  Write-Step "Stelle die Linux-Bauteile bereit."
  $pakete = @(
    "nasm", "binutils", "make", "python3", "python3-numpy",
    "curl", "ca-certificates", "git",
    "grub-pc-bin", "grub-efi-amd64-bin", "grub-common",
    "dosfstools", "mtools", "xorriso", "qemu-system-x86", "ovmf"
  ) -join " "
  & wsl.exe -d $Distro -u root -- apt-get update
  if ($LASTEXITCODE -ne 0) { throw "apt-get update ist fehlgeschlagen." }
  & wsl.exe -d $Distro -u root -- apt-get install -y $pakete
  if ($LASTEXITCODE -ne 0) { throw "Die Linux-Bauteile konnten nicht installiert werden." }
}

function Start-Build {
  Test-Wsl
  Test-Cpu
  Test-Speicher
  Install-WslPakete
  Write-Step "Baue llm.asm. Der erste Download kann lange dauern."
  $skript = Get-WslText (& wsl.exe -d $Distro -- wslpath -u (Join-Path $PSScriptRoot "bauen.sh"))
  $ausgabe = Get-WslText (& wsl.exe -d $Distro -- wslpath -u $BuildRoot)
  & wsl.exe -d $Distro -- bash $skript $ausgabe
  if ($LASTEXITCODE -ne 0) { throw "Der Bau ist fehlgeschlagen. Die vorherige Meldung zeigt den Grund." }
  Write-Host ""
  Write-Host "Fertig: $IsoPath"
  Write-Host "Waehle jetzt Menuepunkt 2: Pruefen."
}

function Test-Iso {
  if (-not (Test-Path -LiteralPath $IsoPath)) {
    throw "Die ISO-Datei fehlt. Waehle zuerst Menuepunkt 1: Bauen."
  }
  $erwartet = $null
  if (Test-Path -LiteralPath $HashPath) {
    $zeile = Get-Content -LiteralPath $HashPath -First 1
    if ($zeile -match "^([0-9a-fA-F]{64})") {
      $erwartet = $Matches[1].ToLowerInvariant()
    }
  }
  $ist = (Get-FileHash -LiteralPath $IsoPath -Algorithm SHA256).Hash.ToLowerInvariant()
  if ($null -ne $erwartet -and $ist -ne $erwartet) {
    throw "Die ISO-Datei passt nicht zur Pruefsumme. Baue sie neu."
  }
}

function Start-Test {
  Test-Wsl
  Test-Iso
  Write-Step "Pruefe BIOS und UEFI auf virtuellen Festplatten."
  $skript = Get-WslText (& wsl.exe -d $Distro -- wslpath -u (Join-Path $PSScriptRoot "pruefen.py"))
  $iso = Get-WslText (& wsl.exe -d $Distro -- wslpath -u $IsoPath)
  $ausgabe = Get-WslText (& wsl.exe -d $Distro -- wslpath -u $BuildRoot)
  & wsl.exe -d $Distro -- python3 $skript $iso $ausgabe
  if ($LASTEXITCODE -ne 0) { throw "Die Bootpruefung ist fehlgeschlagen. Siehe die Logs im Pruefungsordner." }
  Write-Host ""
  Write-Host "PASS: BIOS und UEFI booten von einer Festplatte."
}

function Format-Groesse([long]$Bytes) {
  if ($Bytes -ge 1TB) { return "{0:N2} TB" -f ($Bytes / 1TB) }
  if ($Bytes -ge 1GB) { return "{0:N2} GB" -f ($Bytes / 1GB) }
  return "{0:N2} MB" -f ($Bytes / 1MB)
}

function Get-SystemFestplatten {
  $nummern = @()
  $nummern += @(Get-Partition | Where-Object { $_.IsSystem -or $_.IsBoot } | Select-Object -ExpandProperty DiskNumber -Unique)
  $windowsLaufwerk = (Split-Path $env:SystemDrive -Qualifier).TrimEnd(":")
  $windowsPartition = Get-Partition -DriveLetter $windowsLaufwerk -ErrorAction SilentlyContinue
  if ($null -ne $windowsPartition) { $nummern += $windowsPartition.DiskNumber }
  return @($nummern | Select-Object -Unique)
}

function Assert-GleicheFestplatte($Alt, $Neu) {
  if ($Alt.Size -ne $Neu.Size) { throw "Die Festplattengroesse hat sich geaendert. Abbruch." }
  if ($Alt.UniqueId -and $Neu.UniqueId -and $Alt.UniqueId -ne $Neu.UniqueId) {
    throw "Die Festplattennummer zeigt jetzt auf ein anderes Geraet. Abbruch."
  }
  if ($Alt.SerialNumber -and $Neu.SerialNumber -and $Alt.SerialNumber -ne $Neu.SerialNumber) {
    throw "Die Seriennummer passt nicht mehr. Abbruch."
  }
  if (-not $Alt.UniqueId -and -not $Alt.SerialNumber -and $Alt.FriendlyName -ne $Neu.FriendlyName) {
    throw "Der Festplattenname passt nicht mehr. Abbruch."
  }
}

function Write-IsoAufFestplatte($Datentraeger, [long]$Laenge, [string]$Hash) {
  $geraet = "\\.\PhysicalDrive$($Datentraeger.Number)"
  $quelle = [IO.File]::OpenRead($IsoPath)
  $ziel = New-Object IO.FileStream($geraet, [IO.FileMode]::Open, [IO.FileAccess]::Write, [IO.FileShare]::None, 8MB, [IO.FileOptions]::WriteThrough)
  $puffer = New-Object byte[] (8MB)
  $geschrieben = [long]0
  try {
    while (($gelesen = $quelle.Read($puffer, 0, $puffer.Length)) -gt 0) {
      $ziel.Write($puffer, 0, $gelesen)
      $geschrieben += $gelesen
      $prozent = [Math]::Min(100, [int](100 * $geschrieben / $Laenge))
      Write-Progress -Activity "Schreibe llm.asm auf die Festplatte" -Status "$prozent %" -PercentComplete $prozent
    }
    $ziel.Flush($true)
  }
  finally {
    $ziel.Dispose()
    $quelle.Dispose()
  }
  Write-Progress -Activity "Schreibe llm.asm auf die Festplatte" -Completed

  Write-Step "Lese die geschriebenen Daten zur Kontrolle zurueck."
  $pruefung = New-Object IO.FileStream($geraet, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::None, 8MB)
  $sha = [Security.Cryptography.SHA256]::Create()
  $rest = $Laenge
  try {
    while ($rest -gt 0) {
      $wunsch = [int][Math]::Min($puffer.Length, $rest)
      $gelesen = $pruefung.Read($puffer, 0, $wunsch)
      if ($gelesen -le 0) { throw "Die Festplatte liefert nicht genug Daten zur Kontrolle." }
      $sha.TransformBlock($puffer, 0, $gelesen, $null, 0) | Out-Null
      $rest -= $gelesen
    }
    $sha.TransformFinalBlock(@(), 0, 0) | Out-Null
  }
  finally {
    $pruefung.Dispose()
    $sha.Dispose()
  }
  $zurueck = [BitConverter]::ToString($sha.Hash).Replace("-", "").ToLowerInvariant()
  if ($zurueck -ne $Hash) {
    throw "Die Kontrolle ist fehlgeschlagen. Die Festplatte bleibt offline. Starte den PC nicht neu."
  }
}

function Start-Install {
  if ($Echt -and -not (Test-Admin)) {
    Start-Elevated
    return
  }
  if (-not $Echt) {
    Write-Host "TROCKENLAUF: Es wird nichts geschrieben und nichts geloescht." -ForegroundColor Yellow
  }
  Test-Iso
  $isoLaenge = (Get-Item -LiteralPath $IsoPath).Length
  $isoHash = (Get-FileHash -LiteralPath $IsoPath -Algorithm SHA256).Hash.ToLowerInvariant()
  $systemFestplatten = Get-SystemFestplatten

  Write-Step "Waehle die leere Zielfestplatte."
  $datentraeger = @(Get-Disk | Sort-Object Number)
  if ($datentraeger.Count -eq 0) { throw "Keine Festplatte gefunden." }

  foreach ($platte in $datentraeger) {
    $status = "frei"
    if ($systemFestplatten -contains $platte.Number) { $status = "GESPERRT: Windows" }
    elseif ($platte.IsReadOnly) { $status = "GESPERRT: schreibgeschuetzt" }
    elseif (-not $platte.IsOffline -and $platte.Size -lt $isoLaenge) { $status = "zu klein" }
    Write-Host ("{0,2}  {1,-36} {2,10}  {3}" -f $platte.Number, $platte.FriendlyName, (Format-Groesse $platte.Size), $status)
  }

  if (-not $Echt) {
    Write-Host ""
    Write-Host "Trockenlauf beendet. Es wurde nichts veraendert."
    Write-Host "Zum echten Schreiben, nur nach sorgfaeltiger Pruefung der Nummer:"
    Write-Host "  DerLeiseStart.ps1 -Installieren -Echt -Festplatte <Nummer>"
    return
  }

  if ($Festplatte -lt 0) {
    $eingabe = Read-Host "Festplattennummer"
    if (-not [int]::TryParse($eingabe, [ref]$Festplatte)) { throw "Das ist keine Festplattennummer." }
  }
  $ziel = $datentraeger | Where-Object { $_.Number -eq $Festplatte } | Select-Object -First 1
  if ($null -eq $ziel) { throw "Diese Festplatte gibt es nicht." }
  if ($systemFestplatten -contains $ziel.Number) { throw "Abbruch: Das ist die Windows-Festplatte." }
  if ($ziel.IsReadOnly) { throw "Abbruch: Die Festplatte ist schreibgeschuetzt." }
  if ($ziel.Size -lt $isoLaenge) { throw "Abbruch: Die Festplatte ist zu klein." }

  $partitionen = @(Get-Partition -DiskNumber $ziel.Number -ErrorAction SilentlyContinue)
  Write-Host ""
  Write-Host "Zielfestplatte: $($ziel.Number)"
  Write-Host "Name: $($ziel.FriendlyName)"
  Write-Host "Groesse: $(Format-Groesse $ziel.Size)"
  Write-Host "Seriennummer: $($ziel.SerialNumber)"
  Write-Host "Partitionen: $($partitionen.Count)"
  if ($partitionen.Count -gt 0) {
    foreach ($partition in $partitionen) {
      Write-Host "  Partition $($partition.PartitionNumber): Laufwerk $($partition.DriveLetter), $(Format-Groesse $partition.Size)"
    }
  }

  Write-Warn "Alle Daten auf dieser Festplatte werden geloescht. Es gibt kein Zurueck."
  $nummer = Read-Host "Tippe zur Kontrolle noch einmal die Festplattennummer"
  if ($nummer -ne $ziel.Number.ToString()) { throw "Abbruch: Die Nummern sind verschieden." }
  $bestaetigung = Read-Host "Tippe ALLE DATEN LOESCHEN"
  if ($bestaetigung -cne "ALLE DATEN LOESCHEN") { throw "Abbruch: Keine Bestaetigung." }

  $secureBoot = $false
  try { $secureBoot = Confirm-SecureBootUEFI } catch { $secureBoot = $false }
  if ($secureBoot) {
    Write-Warn "Secure Boot ist an. Das llm.asm-Startmedium ist nicht signiert. Du musst Secure Boot im BIOS abschalten."
    $secureBestaetigung = Read-Host "Tippe SECURE BOOT AUS"
    if ($secureBestaetigung -cne "SECURE BOOT AUS") { throw "Abbruch: Secure Boot ist nicht bestaetigt." }
  }

  $aktuell = Get-Disk -Number $ziel.Number
  Assert-GleicheFestplatte $ziel $aktuell
  if (-not $aktuell.IsOffline) {
    Set-Disk -Number $ziel.Number -IsOffline $true -ErrorAction Stop
  }
  if ((Get-Disk -Number $ziel.Number).PartitionStyle -ne "RAW") {
    Clear-Disk -Number $ziel.Number -RemoveData -RemoveOEM -Confirm:$false -ErrorAction Stop
  }

  $writeOk = $false
  try {
    Write-IsoAufFestplatte $ziel $isoLaenge $isoHash
    $writeOk = $true
  }
  finally {
    if ($writeOk) {
      Set-Disk -Number $ziel.Number -IsOffline $false -ErrorAction Stop
      Update-HostStorageCache -ErrorAction SilentlyContinue
    }
  }

  Write-Host ""
  Write-Host "FERTIG: llm.asm steht auf Festplatte $($ziel.Number)." -ForegroundColor Green
  Write-Host "1. Fahre den PC herunter."
  Write-Host "2. Waehle im BIOS diese Festplatte als Startgeraet."
  Write-Host "3. Schalte Secure Boot aus, falls es noch an ist."
  Write-Host "4. Starte den PC. Du solltest asm-llm> sehen."
}

function Show-Hilfe {
  Write-Host "Der leise Start"
  Write-Host ""
  Write-Host "Bauen:    DerLeiseStart.ps1 -Bauen"
  Write-Host "Pruefen:  DerLeiseStart.ps1 -Pruefen"
  Write-Host "Festplatten pruefen (Trockenlauf, schreibt nichts): DerLeiseStart.ps1 -Installieren"
  Write-Host "Echt installieren (loescht die Festplatte): DerLeiseStart.ps1 -Installieren -Echt"
  Write-Host ""
  Write-Host "Die echte Installation loescht die gewaehlte Festplatte."
}

if ($Hilfe) {
  Show-Hilfe
  exit 0
}

try {
  if ($Bauen) { Start-Build }
  elseif ($Pruefen) { Start-Test }
  elseif ($Installieren) { Start-Install }
  else {
    Write-Host "Der leise Start" -ForegroundColor Cyan
    Write-Host "llm.asm auf einer leeren Festplatte installieren."
    Write-Host ""
    Write-Host "1. Startmedium bauen"
    Write-Host "2. BIOS und UEFI pruefen"
    Write-Host "3. Festplatten pruefen (Trockenlauf, schreibt nichts)"
    Write-Host "0. Beenden"
    $wahl = Read-Host "Wahl"
    switch ($wahl) {
      "1" { Start-Build }
      "2" { Start-Test }
      "3" { Start-Install }
      "0" { exit 0 }
      default { throw "Diese Auswahl gibt es nicht." }
    }
  }
}
catch {
  Write-Host ""
  Write-Host "FEHLER: $($_.Exception.Message)" -ForegroundColor Red
  exit 1
}
