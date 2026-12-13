# ============================================================
#  Serveur local du Club Jeux Video
#  - Aucune installation : utilise PowerShell, integre a Windows
#  - Fonctionne sans internet (adresse http://localhost:8765)
#  - Donnees : donnees\base.json  /  copies : donnees\sauvegardes
#  Laisser cette fenetre ouverte pendant l'utilisation de l'appli.
# ============================================================
$ErrorActionPreference = 'Stop'
$Port         = 8765
$Root         = $PSScriptRoot
$IndexFile    = Join-Path $Root 'index.html'
$DataDir      = Join-Path $Root 'donnees'
$BackupDir    = Join-Path $DataDir 'sauvegardes'
$DbFile       = Join-Path $DataDir 'base.json'
$JournalDir   = Join-Path $DataDir 'journal-archives'
$KeepBackups  = 60
$Url          = "http://localhost:$Port/"
$PhotoPort    = 8766          # photos prises avec un telephone (meme reseau Wi-Fi / partage de connexion)
$PhotoDir     = Join-Path $DataDir 'photos'
$PhotoPage    = Join-Path $Root 'photo.html'
$script:Sessions = @{}
$script:Lan = $false

New-Item -ItemType Directory -Force -Path $BackupDir | Out-Null
$Utf8 = New-Object System.Text.UTF8Encoding($false)
# Version de la base = date de derniere modification du fichier (stable si le serveur redemarre)
function Get-Rev { if (Test-Path -LiteralPath $DbFile) { [string](Get-Item -LiteralPath $DbFile).LastWriteTimeUtc.Ticks } else { '0' } }
$script:Rev = Get-Rev

function Send-Bytes($res, [int]$code, [string]$type, $bytes) {
  $res.StatusCode = $code
  $res.ContentType = $type
  $res.Headers.Add('Cache-Control', 'no-store')
  if ($null -eq $bytes) { $bytes = New-Object byte[] 0 }
  $res.ContentLength64 = $bytes.Length
  if ($bytes.Length -gt 0) { $res.OutputStream.Write($bytes, 0, $bytes.Length) }
}
function Send-Text($res, [int]$code, [string]$text) {
  Send-Bytes $res $code 'text/plain; charset=utf-8' ($Utf8.GetBytes($text))
}
function Backup-Daily {
  # Avant la premiere modification du jour, on garde une copie de la base
  if (-not (Test-Path -LiteralPath $DbFile)) { return }
  $b = Join-Path $BackupDir ('base-' + (Get-Date -Format 'yyyy-MM-dd') + '.json')
  if (-not (Test-Path -LiteralPath $b)) {
    Copy-Item -LiteralPath $DbFile -Destination $b
    Get-ChildItem -LiteralPath $BackupDir -Filter 'base-*.json' |
      Sort-Object Name -Descending | Select-Object -Skip $KeepBackups |
      Remove-Item -Force
  }
}
function Write-Db([byte[]]$bytes) {
  $tmp = $DbFile + '.tmp'
  [System.IO.File]::WriteAllBytes($tmp, $bytes)
  if (Test-Path -LiteralPath $DbFile) {
    try { [System.IO.File]::Replace($tmp, $DbFile, $DbFile + '.bak') }
    catch { Copy-Item -LiteralPath $tmp -Destination $DbFile -Force; Remove-Item -LiteralPath $tmp -Force }
  } else {
    [System.IO.File]::Move($tmp, $DbFile)
  }
}

# ---------- Photos de l'etat (telephone) ----------
# Le PC ouvre une "session" (lien a usage unique, 30 min) ; le telephone qui scanne le QR code n'a acces
# qu'a cette session : envoyer / retirer ses photos. Le reste de l'appli n'est jamais servi sur ce port.
function New-Token {
  $b = New-Object byte[] 12
  [System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($b)
  $abc = 'abcdefghjkmnpqrstuvwxyz23456789'
  -join ($b | ForEach-Object { $abc[$_ % $abc.Length] })
}
function Read-Body($req, [int64]$max) {
  if ($req.ContentLength64 -gt $max) { return $null }
  $ms = New-Object System.IO.MemoryStream
  $req.InputStream.CopyTo($ms)
  if ($ms.Length -gt $max) { return $null }
  return ,$ms.ToArray()
}
function Send-Json($res, [string]$json) { Send-Bytes $res 200 'application/json; charset=utf-8' ($Utf8.GetBytes($json)) }
function Get-LanIps {
  $l = @()
  foreach ($ni in [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
    if ($ni.OperationalStatus -ne 'Up' -or $ni.NetworkInterfaceType -eq 'Loopback') { continue }
    $p = $ni.GetIPProperties()
    $gw = @($p.GatewayAddresses | Where-Object { $_.Address.AddressFamily -eq 'InterNetwork' -and $_.Address.ToString() -ne '0.0.0.0' }).Count -gt 0
    foreach ($a in $p.UnicastAddresses) {
      if ($a.Address.AddressFamily -ne 'InterNetwork') { continue }
      $ip = $a.Address.ToString()
      if ($ip.StartsWith('169.254.') -or $ip.StartsWith('127.')) { continue }
      $l += [pscustomobject]@{ ip = $ip; gw = $gw }
    }
  }
  # d'abord les cartes reseau qui ont une passerelle (le partage de connexion), pas les cartes virtuelles
  @($l | Sort-Object @{ e = { -not $_.gw } } | ForEach-Object { $_.ip })
}
function Get-Session([string]$tok) {
  $now = Get-Date
  foreach ($k in @($script:Sessions.Keys)) { if ($script:Sessions[$k].exp -lt $now) { $script:Sessions.Remove($k) } }
  if ($script:Sessions.ContainsKey($tok)) { $s = $script:Sessions[$tok]; $s.exp = $now.AddMinutes(30); return $s }
  return $null
}
function Test-PhotoName([string]$f) { return $f -cmatch '^\d{4}-\d{2}/\d{8}-\d{6}-[a-z0-9]{6}\.jpg$' }
function Get-PhotoPath([string]$f) { Join-Path $PhotoDir ($f -replace '/', '\') }
function Remove-Photo([string]$f) {
  if (-not (Test-PhotoName $f)) { return $false }
  $p = Get-PhotoPath $f
  if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force }
  foreach ($s in $script:Sessions.Values) { foreach ($x in @($s.files)) { if ($x.f -eq $f) { $s.files.Remove($x) } } }
  return $true
}
function Invoke-Phone($req, $res) {
  # Requetes des telephones (port photos) : uniquement les pages et envois lies a une session valide
  $path = $req.Url.AbsolutePath; $method = $req.HttpMethod
  if ($path -eq '/favicon.ico') { Send-Bytes $res 204 'text/plain' $null; return }
  if ($path -notmatch '^/p/([a-z0-9]{12})(/(info|up|del))?$') { Send-Text $res 404 'Introuvable'; return }
  $tok = $Matches[1]; $act = $Matches[3]
  if (-not $act -and $method -eq 'GET') { Send-Bytes $res 200 'text/html; charset=utf-8' ([System.IO.File]::ReadAllBytes($PhotoPage)); return }
  $s = Get-Session $tok
  if (-not $s) { Send-Text $res 404 'Lien expire'; return }
  if ($act -eq 'info' -and $method -eq 'GET') { $s.seen = $true; Send-Json $res $s.data; return }
  if ($act -eq 'up' -and $method -eq 'POST') {
    $k = [string]$req.QueryString['k']
    if (-not ($s.keys -ccontains $k)) { Send-Text $res 400 'Article inconnu'; return }
    if ($s.files.Count -ge 80) { Send-Text $res 429 'Trop de photos'; return }
    $bytes = Read-Body $req 8000000
    if ($null -eq $bytes -or $bytes.Length -lt 100 -or $bytes[0] -ne 0xFF -or $bytes[1] -ne 0xD8) { Send-Text $res 400 'Image invalide'; return }
    $m = Get-Date -Format 'yyyy-MM'
    New-Item -ItemType Directory -Force -Path (Join-Path $PhotoDir $m) | Out-Null
    do { $f = $m + '/' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + (New-Token).Substring(0, 6) + '.jpg' } while (Test-Path -LiteralPath (Get-PhotoPath $f))
    [System.IO.File]::WriteAllBytes((Get-PhotoPath $f), $bytes)
    [void]$s.files.Add([pscustomobject]@{ k = $k; f = $f })
    $s.seen = $true
    Send-Json $res ('{"f":"' + $f + '"}')
    Write-Host ((Get-Date -Format 'HH:mm:ss') + '  photo recue (' + [int]($bytes.Length / 1024) + ' Ko)') -ForegroundColor DarkGray
    return
  }
  if ($act -eq 'del' -and $method -eq 'POST') {
    $f = [string]$req.QueryString['f']
    if (-not (@($s.files | Where-Object { $_.f -eq $f }).Count)) { Send-Text $res 404 'Photo inconnue'; return }
    [void](Remove-Photo $f); Send-Text $res 200 'ok'; return
  }
  Send-Text $res 404 'Introuvable'
}


if (-not (Test-Path -LiteralPath $IndexFile)) {
  Write-Host "ERREUR : index.html introuvable a cote de serveur.ps1" -ForegroundColor Red
  Read-Host "Appuyez sur Entree pour fermer"; exit 1
}

function Start-Listener($prefixes) {
  $l = New-Object System.Net.HttpListener
  foreach ($p in $prefixes) { $l.Prefixes.Add($p) }
  $l.Start()
  try { $l.TimeoutManager.EntityBody = [TimeSpan]::FromSeconds(30); $l.TimeoutManager.HeaderWait = [TimeSpan]::FromSeconds(15) } catch {}
  return $l
}
$listener = $null
# Port des photos : ouvert aux telephones du reseau seulement si Autoriser-Photos-Telephone.bat a ete lance une fois
try { $listener = Start-Listener @($Url, "http://+:$PhotoPort/"); $script:Lan = $true } catch { $listener = $null }
if (-not $listener) { try { $listener = Start-Listener @($Url) } catch { $listener = $null } }
if (-not $listener) {

  Write-Host ""
  Write-Host "Le serveur n'a pas pu demarrer sur le port $Port." -ForegroundColor Yellow
  Write-Host "Il est probablement DEJA lance dans une autre fenetre : ouverture de l'appli..."
  Start-Process $Url
  Start-Sleep -Seconds 4
  exit 0
}

Clear-Host
Write-Host "==============================================================" -ForegroundColor Magenta
Write-Host "   CLUB JEUX VIDEO  -  serveur local demarre" -ForegroundColor Magenta
Write-Host "==============================================================" -ForegroundColor Magenta
Write-Host ""
Write-Host "   Adresse de l'appli : $Url" -ForegroundColor Cyan
Write-Host "   (a ouvrir dans n'importe quel navigateur de ce PC)"
Write-Host ""
Write-Host "   Base de donnees    : $DbFile"
Write-Host "   Copies automatiques: $BackupDir"
Write-Host "   Archives du journal: $JournalDir"
if ($script:Lan) { Write-Host "   Photos (telephone) : actif, port $PhotoPort" -ForegroundColor Green }
else { Write-Host "   Photos (telephone) : non autorise (lancer Autoriser-Photos-Telephone.bat une fois)" -ForegroundColor DarkYellow }
Write-Host ""
Write-Host "   >>> LAISSEZ CETTE FENETRE OUVERTE (vous pouvez la reduire)." -ForegroundColor Yellow
Write-Host "   >>> Fermez-la pour arreter le serveur."
Write-Host ""
Start-Process $Url

while ($listener.IsListening) {
  $ctx = $listener.GetContext()
  $req = $ctx.Request
  $res = $ctx.Response
  try {
    $path   = $req.Url.AbsolutePath
    $method = $req.HttpMethod
    if ($req.LocalEndPoint.Port -eq $PhotoPort) {
      Invoke-Phone $req $res
    }
    elseif (-not $req.IsLocal) {
      Send-Text $res 403 'Interdit'
    }
    elseif ($method -eq 'POST' -and $path -eq '/api/photo-session') {
      # Le PC ouvre une session photo : {"phase":"depart|retour","club":"...","items":[{"k":"ref","nom":"...",...}]}
      $bytes = Read-Body $req 200000
      $text = if ($bytes) { $Utf8.GetString($bytes) } else { '' }
      $o = $null; try { $o = $text | ConvertFrom-Json } catch {}
      $keys = @(); if ($o) { $keys = @($o.items | ForEach-Object { [string]$_.k }) }
      if (-not $o -or -not $keys.Count -or @($keys | Where-Object { $_ -cnotmatch '^[A-Za-z0-9 _.-]{1,40}$' }).Count) { Send-Text $res 400 'Donnees invalides' }
      else {
        $tok = New-Token
        [void](Get-Session '')
        $script:Sessions[$tok] = @{ exp = (Get-Date).AddMinutes(30); data = $text; keys = $keys; files = (New-Object System.Collections.ArrayList); seen = $false }
        $ips = @(Get-LanIps | ForEach-Object { '"' + $_ + '"' }) -join ','
        Send-Json $res ('{"token":"' + $tok + '","lan":' + $(if ($script:Lan) { 'true' } else { 'false' }) + ',"port":' + $PhotoPort + ',"ips":[' + $ips + ']}')
      }
    }
    elseif ($method -eq 'GET' -and $path -match '^/api/photo-session/([a-z0-9]{12})$') {
      $s = Get-Session $Matches[1]
      if (-not $s) { Send-Text $res 404 'Session expiree' }
      else {
        $fs = @($s.files | ForEach-Object { '{"k":"' + $_.k + '","f":"' + $_.f + '"}' }) -join ','
        Send-Json $res ('{"seen":' + $(if ($s.seen) { 'true' } else { 'false' }) + ',"files":[' + $fs + ']}')
      }
    }
    elseif ($method -eq 'GET' -and $path -eq '/api/photo-status') {
      $ips = @(Get-LanIps | ForEach-Object { '"' + $_ + '"' }) -join ','
      Send-Json $res ('{"lan":' + $(if ($script:Lan) { 'true' } else { 'false' }) + ',"port":' + $PhotoPort + ',"ips":[' + $ips + ']}')
    }
    elseif ($method -eq 'GET' -and $path.StartsWith('/photos/')) {
      $f = $path.Substring(8)
      if ((Test-PhotoName $f) -and (Test-Path -LiteralPath (Get-PhotoPath $f))) { Send-Bytes $res 200 'image/jpeg' ([System.IO.File]::ReadAllBytes((Get-PhotoPath $f))) }
      else { Send-Text $res 404 'Introuvable' }
    }
    elseif ($method -eq 'POST' -and $path -eq '/api/photo-del') {
      # Une ou plusieurs photos (une par ligne) : retiree dans le formulaire, ou formulaire annule
      $bytes = Read-Body $req 500000
      $names = @(); if ($bytes) { $names = @($Utf8.GetString($bytes) -split "`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }
      $n = 0; foreach ($f in $names) { if (Remove-Photo $f) { $n++ } }
      Send-Text $res 200 ([string]$n)
      if ($names.Count -gt 1) { Write-Host ((Get-Date -Format 'HH:mm:ss') + '  photos supprimees (formulaire annule) : ' + $n) -ForegroundColor DarkGray }
    }
    elseif ($method -eq 'POST' -and $path -match '^/api/photo-session/([a-z0-9]{12})/fin$') {
      # Formulaire valide ou annule : le lien du telephone ne marche plus
      $script:Sessions.Remove($Matches[1]); Send-Text $res 200 'ok'
    }
    elseif ($method -eq 'POST' -and $path -eq '/api/photo-gc') {
      # Menage : supprime les photos qui ne sont plus liees a aucune location (formulaire annule, duree de conservation depassee)
      # La liste a garder vient de l'appli ; une photo de moins de 2 jours n'est jamais supprimee (formulaire peut-etre encore ouvert)
      $bytes = Read-Body $req 20000000
      $lines = @(); if ($bytes) { $lines = @($Utf8.GetString($bytes) -split "`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }
      if ($null -eq $bytes -or [string]$lines.Count -ne [string]$req.Headers['X-Keep-Count']) { Send-Text $res 400 'Liste incomplete' }
      else {
        $keep = New-Object 'System.Collections.Generic.HashSet[string]'
        foreach ($l in $lines) { [void]$keep.Add($l) }
        foreach ($s in $script:Sessions.Values) { foreach ($x in $s.files) { [void]$keep.Add($x.f) } }
        $lim = (Get-Date).AddDays(-2); $n = 0
        if (Test-Path -LiteralPath $PhotoDir) {
          foreach ($x in @(Get-ChildItem -LiteralPath $PhotoDir -Recurse -File -Filter '*.jpg')) {
            if (-not $keep.Contains($x.Directory.Name + '/' + $x.Name) -and $x.LastWriteTime -lt $lim) { Remove-Item -LiteralPath $x.FullName -Force; $n++ }
          }
          Get-ChildItem -LiteralPath $PhotoDir -Directory | Where-Object { -not @(Get-ChildItem -LiteralPath $_.FullName -Force).Count } | Remove-Item -Force
        }
        Send-Text $res 200 ([string]$n)
        if ($n) { Write-Host ((Get-Date -Format 'HH:mm:ss') + '  photos supprimees (menage) : ' + $n) -ForegroundColor DarkGray }
      }
    }
    elseif ($method -eq 'GET' -and ($path -eq '/' -or $path -eq '/index.html')) {
      Send-Bytes $res 200 'text/html; charset=utf-8' ([System.IO.File]::ReadAllBytes($IndexFile))
    }
    elseif ($method -eq 'GET' -and $path -eq '/api/rev') {
      Send-Text $res 200 $script:Rev
    }
    elseif ($method -eq 'GET' -and $path -eq '/api/db') {
      $res.Headers.Add('X-Rev', $script:Rev)
      $bytes = $null
      if (Test-Path -LiteralPath $DbFile) { $bytes = [System.IO.File]::ReadAllBytes($DbFile) }
      Send-Bytes $res 200 'application/json; charset=utf-8' $bytes
    }
    elseif ($method -eq 'PUT' -and $path -eq '/api/db') {
      if ($req.Headers['X-Base-Rev'] -ne $script:Rev) {
        # La base a ete modifiee depuis un autre navigateur entre-temps
        Send-Text $res 409 $script:Rev
      } else {
        $ms = New-Object System.IO.MemoryStream
        $req.InputStream.CopyTo($ms)
        $bytes = $ms.ToArray()
        $text = $Utf8.GetString($bytes).Trim()
        if (-not ($text.StartsWith('{') -and $text.EndsWith('}'))) {
          Send-Text $res 400 'Donnees invalides'
        } else {
          Backup-Daily
          Write-Db $bytes
          $script:Rev = Get-Rev
          if ($script:Rev -eq $req.Headers['X-Base-Rev']) { $script:Rev = [string]([int64]$script:Rev + 1) }
          Send-Text $res 200 $script:Rev
          Write-Host ((Get-Date -Format 'HH:mm:ss') + '  modifications enregistrees') -ForegroundColor DarkGray
        }
      }
    }
    elseif ($method -eq 'POST' -and $path -eq '/api/journal-archive') {
      # Copie CSV du journal des actions, faite automatiquement avant qu'on le vide (le nom est choisi ici, jamais par le navigateur)
      $ms = New-Object System.IO.MemoryStream
      $req.InputStream.CopyTo($ms)
      $bytes = $ms.ToArray()
      if ($bytes.Length -eq 0 -or $bytes.Length -gt 20000000) {
        Send-Text $res 400 'Donnees invalides'
      } else {
        New-Item -ItemType Directory -Force -Path $JournalDir | Out-Null
        $base = 'journal-' + (Get-Date -Format 'yyyy-MM-dd_HH-mm-ss')
        $name = $base + '.csv'; $n = 1
        while (Test-Path -LiteralPath (Join-Path $JournalDir $name)) { $name = $base + '-' + $n + '.csv'; $n++ }
        [System.IO.File]::WriteAllBytes((Join-Path $JournalDir $name), $bytes)
        Send-Text $res 200 $name
        Write-Host ((Get-Date -Format 'HH:mm:ss') + '  journal archive : ' + $name) -ForegroundColor DarkGray
      }
    }
    elseif ($method -eq 'POST' -and $path -eq '/api/purge-backups') {
      # Apres activation du chiffrement : supprime les anciennes copies restees EN CLAIR (jamais la base, ni les copies chiffrees)
      $n = 0
      $cands = @(Get-ChildItem -LiteralPath $BackupDir -Filter 'base-*.json' -ErrorAction SilentlyContinue)
      if (Test-Path -LiteralPath ($DbFile + '.bak')) { $cands += Get-Item -LiteralPath ($DbFile + '.bak') }
      foreach ($f in $cands) {
        $head = [System.IO.File]::ReadAllText($f.FullName, $Utf8).TrimStart()
        if (-not ($head -match '^\{\s*"enc"\s*:\s*[12]')) { Remove-Item -LiteralPath $f.FullName -Force; $n++ }
      }
      Send-Text $res 200 ([string]$n)
      Write-Host ((Get-Date -Format 'HH:mm:ss') + '  copies en clair supprimees : ' + $n) -ForegroundColor DarkGray
    }
    elseif ($method -eq 'GET' -and $path -eq '/api/rawg/games') {
      # Relais vers la base de jeux RAWG (Outils > Idees d'achat). Seule la liste des jeux est accessible ;
      # la requete ne contient que la cle RAWG et des criteres de recherche (plateformes, genres, dates).
      try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $wc = New-Object System.Net.WebClient
        $wc.Headers.Add('User-Agent', 'ClubJV-Gestion')
        $bytes = $wc.DownloadData('https://api.rawg.io/api/games' + $req.Url.Query)
        Send-Bytes $res 200 'application/json; charset=utf-8' $bytes
      }
      catch [System.Net.WebException] {
        $code = 502
        if ($_.Exception.Response) { $code = [int]$_.Exception.Response.StatusCode }
        Send-Text $res $code 'RAWG indisponible'
      }
    }
    elseif ($path -eq '/favicon.ico') {
      Send-Bytes $res 204 'text/plain' $null
    }
    else {
      Send-Text $res 404 'Introuvable'
    }
  }
  catch {
    Write-Host ('Erreur : ' + $_.Exception.Message) -ForegroundColor Red
    try { Send-Text $res 500 $_.Exception.Message } catch {}
  }
  finally {
    try { $res.Close() } catch {}
  }
}
