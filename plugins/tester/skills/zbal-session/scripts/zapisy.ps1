# Vypise posledne zapisy session z priecinka zapisov (ZAPISY_DIR, inak podadresar zapisy v lokalnom datovom adresari skilly)
# - na vyber, v ktorom pokracovat v novej session.
# Nova session ma ine ID, takze zapis podla session_id nenajde (to robi len hook po compacte); tu sa vybera podla obsahu.
# Pri kazdom zapise: nazov session, cas, id8, projekt (adresar prepisu), prva ziadost, zaciatok "Stav teraz", nevyplnene sloty, cesta.
# Default najnovsi zapis kazdej session (starsie su v nom prenesene), $Pocet najcerstvejsich bez ohladu na datum; -Vsetky ukaze aj tie.
# Prepisy hlada v <CLAUDE_CONFIG_DIR>/projects, ak je premenna nastavena, inak v ~/.claude/projects.
param(
  [int]$Pocet = 5,
  [switch]$Vsetky
)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new()

# Datovy adresar aplikacie. Kopia tejto funkcie je v kazdom skripte, ktory uklada data
# (skilly sa instaluju po jednom); telo musi ostat identicke, tests/kontrola.ps1 to porovnava.
function Get-AdresarDat([string]$Podadresar) {
    $zaklad = if ($env:SKILLY_DATA_DIR) { $env:SKILLY_DATA_DIR }
              elseif ($env:LOCALAPPDATA) { $env:LOCALAPPDATA }
              elseif ($env:XDG_DATA_HOME) { $env:XDG_DATA_HOME }
              else { Join-Path $(if ($env:HOME) { $env:HOME } else { $HOME }) '.local/share' }
    $dir = Join-Path $zaklad 'skilly'
    $adresare = @($dir)
    if ($Podadresar) { $dir = Join-Path $dir $Podadresar; $adresare += $dir }
    foreach ($d in $adresare) {
        if (Test-Path -LiteralPath $d) { continue }
        New-Item -ItemType Directory -Path $d -Force | Out-Null
        if (-not $IsWindows) { & chmod 700 $d }
    }
    $dir
}

$adresar = if ($env:ZAPISY_DIR) { $env:ZAPISY_DIR } else { Get-AdresarDat 'zapisy' }
if (-not (Test-Path -LiteralPath $adresar)) { "Ziadne zapisy - adresar $adresar neexistuje."; exit 0 }
$konfig = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $HOME '.claude' }
$projekty = Join-Path $konfig 'projects'
$subory = Get-ChildItem -LiteralPath $adresar -Filter '*_zapis.md' -File | Sort-Object Name -Descending
if (-not $Vsetky) { $subory = $subory | Group-Object { $_.Name.Split('_')[1] } | ForEach-Object { $_.Group[0] } | Sort-Object Name -Descending }
$subory = @($subory | Select-Object -First $Pocet)
if (-not $subory) { 'Ziadne zapisy.'; exit 0 }

function Skrat([string]$t, [int]$n) { $t = ($t -replace '\s+', ' ').Trim(); if ($t.Length -gt $n) { $t.Substring(0, $n) + '…' } else { $t } }

$i = 0
foreach ($f in $subory) {
  $i++
  $text = [IO.File]::ReadAllText($f.FullName)
  $sessionId = [regex]::Match($text, '- Session: `([0-9a-f-]{36})`').Groups[1].Value
  $projekt = '?'
  # Nazov zapisuje ziadosti.ps1; zapis bez nazvu ho skusi zistit z prepisu, kym existuje.
  $nazov = [regex]::Match($text, '(?m)^- Nazov: (.+)$').Groups[1].Value.Trim()
  if ($nazov -eq 'nezistene') { $nazov = '' }
  if ($sessionId) {
    $prepis = Get-ChildItem -LiteralPath $projekty -Recurse -Filter "$sessionId.jsonl" -File -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($prepis) {
      $projekt = $prepis.Directory.Name
      if (-not $nazov) {
        $t = Select-String -LiteralPath $prepis.FullName -Pattern '"type":"custom-title"' | Select-Object -Last 1
        if ($t) { $nazov = ($t.Line | ConvertFrom-Json).customTitle }
      }
    } else { $projekt = 'prepis uz neexistuje' }
  }
  if (-not $nazov) { $nazov = '(nazov nezisteny)' }
  $stav = [regex]::Match($text, '(?s)## Stav teraz\s*(.*?)\n## ').Groups[1].Value
  $prva = [regex]::Match($text, '(?s)### Z\d+[^\n]*\n\s*````text\n(.*?)\n````').Groups[1].Value
  $ziadosti = [regex]::Matches($text, '(?m)^### Z\d+').Count
  $sloty = [regex]::Matches($text, '(?m)^<!-- SLOT').Count
  $dt = [datetime]::ParseExact($f.Name.Substring(0, 13), 'yyyyMMdd-HHmm', $null)
  $den = switch (((Get-Date).Date - $dt.Date).Days) { 0 { 'dnes' } 1 { 'vcera' } default { "pred $_ dnami" } }
  $cas = "$($dt.ToString('dd.MM.yyyy HH:mm')) ($den)"

  "[$i] $nazov"
  "    $cas  session $($f.Name.Split('_')[1])  projekt $projekt  ziadosti $ziadosti$(if ($sloty) { "  NEDOKONCENY ($sloty prazdnych slotov)" })"
  "    Prva ziadost: $(Skrat $prva 160)"
  "    Stav:         $(Skrat $stav 220)"
  "    $($f.FullName)"
  ''
}
