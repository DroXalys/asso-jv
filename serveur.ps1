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

# GameTDB : boites 3D deja rendues (dossiers cover3D telechargees sur gametdb.com et placees dans donnees\)
$script:C3d = $null
function Get-Cover3dIndex {
  if ($null -ne $script:C3d) { return $script:C3d }
  $idx = @{}
  foreach ($d in (Get-ChildItem -LiteralPath $DataDir -Directory -Recurse -Filter 'cover3D' -ErrorAction SilentlyContinue)) {
    foreach ($f in (Get-ChildItem -LiteralPath $d.FullName -Recurse -File -Filter '*.png' -ErrorAction SilentlyContinue)) {
      $k = $f.BaseName.ToUpperInvariant()
      if (-not $idx.ContainsKey($k)) { $idx[$k] = $f.FullName }
    }
  }
  $script:C3d = $idx
  return $idx
}

if (-not (Test-Path -LiteralPath $IndexFile)) {
  Write-Host "ERREUR : index.html introuvable a cote de serveur.ps1" -ForegroundColor Red
  Read-Host "Appuyez sur Entree pour fermer"; exit 1
}

$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add($Url)
try { $listener.Start() }
catch {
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
    if ($method -eq 'GET' -and ($path -eq '/' -or $path -eq '/index.html')) {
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
    elseif ($method -eq 'GET' -and $path -eq '/api/gametdb/titles') {
      $tf = Join-Path $DataDir 'wiitdb.txt'
      if (Test-Path -LiteralPath $tf) { Send-Bytes $res 200 'text/plain; charset=utf-8' ([System.IO.File]::ReadAllBytes($tf)) }
      else { Send-Text $res 404 'wiitdb.txt absent du dossier donnees' }
    }
    elseif ($method -eq 'GET' -and $path.StartsWith('/api/gametdb/img/')) {
      $gid = [System.IO.Path]::GetFileNameWithoutExtension($path).ToUpperInvariant()
      $gi = Get-Cover3dIndex
      if ($gid -match '^[A-Z0-9]{4,6}$' -and $gi.ContainsKey($gid)) { Send-Bytes $res 200 'image/png' ([System.IO.File]::ReadAllBytes($gi[$gid])) }
      else { Send-Text $res 404 'Image introuvable' }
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
