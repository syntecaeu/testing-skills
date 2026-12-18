# SessionStart hook (matcher compact): po compacte vlozi do kontextu cestu k zapisu session zo skillu zbal-session,
# aby pokracovanie nezaviselo od toho, ci si ju zhrnutie compactu zapamatalo.
# Zapis hlada podla session_id v priecinku zapisov (ZAPISY_DIR, inak podadresar zapisy v lokalnom datovom adresari skilly)
# ako <cas>_<id8>_zapis.md, berie najnovsi.
# Ked zapis nie je (zbalenie sa nerobilo), mlci - compact bez zapisu je bezny compact.
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new() } catch { }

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

# Hook nesmie rusit pracu: pri akejkolvek chybe (zly JSON, necitatelny subor) ticho skonci s kodom 0.
try {
  $text_vstupu = [IO.StreamReader]::new([Console]::OpenStandardInput(), [System.Text.UTF8Encoding]::new($false)).ReadToEnd()
  if (-not $text_vstupu.Trim()) { exit 0 }
  $vstup = $text_vstupu | ConvertFrom-Json
  if ("$($vstup.session_id)" -notmatch '^[A-Za-z0-9-]{8,}\z') { exit 0 }   # id ide do mena suboru
  $adresar = if ($env:ZAPISY_DIR) { $env:ZAPISY_DIR } else { Get-AdresarDat 'zapisy' }
  if (-not (Test-Path -LiteralPath $adresar)) { exit 0 }
  $id8 = "$($vstup.session_id)".Substring(0, 8)
  $zapis = Get-ChildItem -LiteralPath $adresar -Filter "*_${id8}_zapis.md" -File | Sort-Object Name | Select-Object -Last 1
  if (-not $zapis) { exit 0 }

  $prazdne = @(Select-String -LiteralPath $zapis.FullName -Pattern '^<!-- SLOT').Count
  $archiv = $zapis.FullName -replace '_zapis\.md$', '_ziadosti.md'
  $text = "Session bola zbalena skillom zbal-session. Skor nez urobis cokolvek ine, precitaj CELY zapis " +
    "$($zapis.FullName) (Read) - su v nom doslovne ziadosti pouzivatela, rozhodnutia s dovodmi, zistenia, " +
    "slepe ulicky a dalsi krok. Archiv celych ziadosti $archiv necitaj cely, len Grepom na '## Zxx' s -A."
  if ($prazdne) {
    $text += " POZOR: zapis ma $prazdne nevyplnenych slotov (<!-- SLOT) - zbalenie nebolo dokoncene, povedz to pouzivatelovi."
  }
  @{ hookSpecificOutput = @{ hookEventName = 'SessionStart'; additionalContext = $text } } | ConvertTo-Json -Compress -Depth 5
}
catch { }
exit 0
