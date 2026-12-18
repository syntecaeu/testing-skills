# Vytiahne z prepisu session (JSONL) vsetky ziadosti pouzivatela doslovne a pripravi kostru zapisu.
# Ziadosti nesumarizuje model, ale tento skript - preto sa pri zbaleni nestrati ziadna, ani poslana pocas prace
# (v prepise je ako attachment queued_command, nie ako user zaznam). Vytvori dva subory v priecinku zapisov
# (premenna ZAPISY_DIR, inak podadresar zapisy v lokalnom datovom adresari skilly):
#   <cas>_<id8>_ziadosti.md  archiv - vsetky ziadosti cele, aj megabajtove vlozene payloady (do kontextu necitat cele)
#   <cas>_<id8>_zapis.md     kostra zapisu - ziadosti skratene na -Strop znakov a prazdne sloty, ktore vyplni agent
# Prepis hlada v <CLAUDE_CONFIG_DIR>/projects, ak je premenna nastavena, inak v ~/.claude/projects.
# Na stdout da len cesty, pocty a predosly zapis tej istej session.
param(
  [string]$SessionId = $env:CLAUDE_CODE_SESSION_ID,
  [int]$Strop = 1500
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

if (-not $SessionId) { throw 'Chyba SessionId a CLAUDE_CODE_SESSION_ID je prazdna.' }
$konfig = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $HOME '.claude' }
$projekty = Join-Path $konfig 'projects'
$prepis = Get-ChildItem -LiteralPath $projekty -Recurse -Filter "$SessionId.jsonl" -File -ErrorAction SilentlyContinue |
  Select-Object -First 1
if (-not $prepis) { throw "Prepis $SessionId.jsonl sa v $projekty nenasiel." }

$adresar = if ($env:ZAPISY_DIR) { $env:ZAPISY_DIR } else { Get-AdresarDat 'zapisy' }
New-Item -ItemType Directory -Force $adresar | Out-Null
$id8 = $SessionId.Substring(0, 8)
$predosly = Get-ChildItem -LiteralPath $adresar -Filter "*_${id8}_zapis.md" -File | Sort-Object Name | Select-Object -Last 1
$predpona = Join-Path $adresar ("{0}_{1}" -f (Get-Date -Format 'yyyyMMdd-HHmm'), $id8)
$archiv = "${predpona}_ziadosti.md"
$zapis = "${predpona}_zapis.md"

# Text spravy bez systemovych blokov; obrazky ako znacka, slash prikaz ako "/prikaz argumenty".
function Text-Spravy($obsah) {
  if ($obsah -is [string]) { $casti = @($obsah) }
  else {
    $casti = foreach ($x in $obsah) {
      switch ($x.type) { 'text' { $x.text } 'image' { '[obrazok]' } 'document' { '[dokument]' } }
    }
  }
  $t = [regex]::Replace(($casti -join "`n"), '(?s)<system-reminder>.*?</system-reminder>', '')
  $prikaz = [regex]::Match($t, '(?s)<command-name>(.*?)</command-name>.*?<command-args>(.*?)</command-args>')
  if ($prikaz.Success) { $t = ($prikaz.Groups[1].Value + ' ' + $prikaz.Groups[2].Value) }
  Maskuj $t.Trim()
}

# Nahradí credentials v texte za ****. Volá sa na všetko, čo skript píše na disk alebo na výstup.
# Najprv presné hodnoty z $script:Tajne (token, session skriptu), potom tvary: PEM, hlavička Authorization, Bearer/Basic, JWT,
# tokeny so známou predponou, heslo v URL, XML element a meno=hodnota (aj JSON s escapovanými úvodzovkami). Meno ostáva, maskuje sa hodnota.
# Viacriadkový text maskuj naraz, až potom deľ na riadky. Telo je vo všetkých kópiách rovnaké, tests/kontrola.ps1 to porovnáva.
function Skry-Tajomstva([string]$Text) {
    if ([string]::IsNullOrEmpty($Text)) { return $Text }
    foreach ($h in $script:Tajne) { if ($h) { $Text = $Text.Replace([string]$h, '****') } }
    $kluc = '(?:password|passwd|passphrase|pwd|heslo|secret|token|session|sessid|api[_-]?key|access[_-]?key|private[_-]?key)(?:[_-]?(?:id|key|value))?'
    $vzory = @(
        @('(-----BEGIN [A-Z0-9 ]*PRIVATE KEY(?: BLOCK)?-----)(?:[\s\S]{0,20000}?(?=-----END [A-Z0-9 ]*PRIVATE KEY)|[^"''<]*)', '${1}****'),
        @('(?i)(Authorization\\*["'']?\s*[:=]\s*\\*["'']?(?:(?:Basic|Bearer|Digest|Token|ApiKey|Negotiate|NTLM|OAuth)[ \t]+)?)[^\s"''\\,;]+', '${1}****'),
        @('(?i)\b(Bearer|Basic)(\s+)(?=[A-Z0-9._~+/=-]*(?:[0-9=]|(?-i:[a-z][A-Z]))|[A-Z0-9._~+/=-]{24})[A-Z0-9._~+/=-]{6,}', '${1}${2}****'),
        @('eyJ[A-Za-z0-9_=-]{10,}(?:\.[A-Za-z0-9_=-]*)+', '****'),
        @('(gl(?:pat|ptt|dt|rt|cbt|soat|ft)-)[A-Za-z0-9_.-]+', '${1}****'),
        @('(gh[pousr]_|github_pat_|gl(?:sa|c)_|AT(?:ATT|CTT|BB)|xox[abeprs]-)[A-Za-z0-9_=.-]{8,}', '${1}****'),
        @('(?<![A-Z0-9])(A[KS]IA)[A-Z0-9]{16}(?![A-Z0-9])', '${1}****'),
        @('(://[^\s/:@"''<>]*:)[^\s/"''<>]+@', '${1}****@'),
        @("(?i)((?:<|&lt;)(?:[\w.-]+:)?[\w.-]*$kluc(?:\s[^<>]*?)?(?:>|&gt;))(?:<!\[CDATA\[[\s\S]*?\]\]>|[^<]+?)(?=</|&lt;/)", '${1}****'),
        @("(?i)(?<k>$kluc(?:\\*[""'])?[*``]*\s*(?:=>|[:=]|%3[AD])(?!\s*[""'\\]*\*{4})[*``]*\s*[``]*)(?:(?<q>\\+[""'])(?:\\.?|[^\\\r\n])*?(?=(?<!\\)\k<q>|[\r\n]|\z)|(?<q>[""'])(?:\\.?|[^\\\r\n])*?(?=\k<q>|[\r\n]|\z)|(?!(?:null|true|false|undefined)(?:[^\w-]|\z))[^\s""';,&<>\[\]{}()\\][^\s""';,&<>]*?(?=[\])}``\\]*(?:[\s""';,&<>]|\z)))", '${k}${q}****')
    )
    foreach ($v in $vzory) { $Text = [regex]::Replace($Text, $v[0], $v[1]) }
    $Text
}

# Credentials sa do zapisu nedostanu ani vtedy, ked ich pouzivatel vlozil do spravy. Pocet novych **** je pocet najdenych.
$script:maskovane = 0
function Maskuj([string]$t) {
  $m = Skry-Tajomstva $t
  $script:maskovane += [math]::Max(0, [regex]::Matches($m, '\*{4}').Count - [regex]::Matches($t, '\*{4}').Count)
  $m
}

$polozky = [System.Collections.Generic.List[object]]::new()
$tokeny = 0
$precitany = $null
$nazov = $null
foreach ($riadok in [IO.File]::ReadLines($prepis.FullName)) {
  if (-not $riadok) { continue }
  try { $z = $riadok | ConvertFrom-Json -Depth 50 } catch { continue }

  # Nazov session z bocneho panela - posledny vyhrava (premenovanie). Prepis po zmazani session zmizne, preto ide do zapisu.
  if ($z.type -eq 'custom-title' -and $z.customTitle) { $nazov = Maskuj $z.customTitle; continue }
  if ($z.type -eq 'assistant' -and $z.message.usage) {
    $u = $z.message.usage
    $tokeny = [int64]$u.input_tokens + [int64]$u.cache_creation_input_tokens + [int64]$u.cache_read_input_tokens
  }
  # Zapis inej session precitany v tejto ("najdi posledny zapis") - nova session ma ine ID, retaz by sa inak prerusila.
  if ($z.type -eq 'assistant') {
    foreach ($c in @($z.message.content)) {
      if ($c.type -eq 'tool_use' -and $c.name -eq 'Read' -and "$($c.input.file_path)" -match '_([0-9a-f]{8})_zapis\.md$' -and $Matches[1] -ne $id8) {
        $precitany = $c.input.file_path
      }
    }
  }
  if ($z.type -eq 'system' -and $z.subtype -eq 'compact_boundary') {
    $polozky.Add([pscustomobject]@{ Druh = 'ZNACKA'; Cas = $z.timestamp; Text = "compact ($($z.compactMetadata.trigger), $($z.compactMetadata.preTokens) tokenov)" })
    continue
  }
  if ($z.isCompactSummary) {
    $polozky.Add([pscustomobject]@{ Druh = 'ZNACKA'; Cas = $z.timestamp; Text = 'zhrnutie compactu vlozene do kontextu - ziadosti pred nim su vyssie v tomto zapise, prepis compact neskracuje' })
    continue
  }
  if ($z.type -eq 'attachment' -and $z.attachment.type -eq 'queued_command' -and "$($z.attachment.origin)" -match 'human') {
    $polozky.Add([pscustomobject]@{ Druh = 'POCAS PRACE'; Cas = $z.timestamp; Text = (Text-Spravy $z.attachment.prompt) })
    continue
  }
  if ($z.type -ne 'user' -or $z.isMeta) { continue }
  $t = Text-Spravy $z.message.content
  if (-not $t) { continue }                                              # len tool_result
  if ($t -match '^<(task-notification|local-command-std)') { continue }  # nie su od cloveka
  $polozky.Add([pscustomobject]@{ Druh = 'ZIADOST'; Cas = $z.timestamp; Text = $t })
}

# Vlastny zapis ma prednost - predosly zapis inej session je uz prenesony v nom.
if (-not $predosly -and $precitany -and (Test-Path -LiteralPath $precitany)) { $predosly = Get-Item -LiteralPath $precitany }

function Cas($p) { if ($p.Cas) { ([datetime]$p.Cas).ToLocalTime().ToString('dd.MM. HH:mm') } }
$n = 0
foreach ($p in $polozky) { if ($p.Druh -ne 'ZNACKA') { $n++; $p | Add-Member Cislo ('Z{0:d2}' -f $n) } }
$plot = '````'   # styri backticky: vlozeny text moze sam obsahovat ``` blok
$kontext = if ($tokeny) { "~$([math]::Round($tokeny / 1000)) tis. tokenov" } else { 'nezistene' }

# Archiv: vsetko cele.
$a = [System.Text.StringBuilder]::new()
[void]$a.AppendLine("# Ziadosti session $id8 - doslovne a cele`n`nPrepis: ``$($prepis.FullName)```n")
foreach ($p in $polozky) {
  if (-not $p.Cislo) { [void]$a.AppendLine("--- $(Cas $p) $($p.Text) ---`n"); continue }
  $poc = if ($p.Druh -eq 'POCAS PRACE') { ' (poslane pocas prace)' } else { '' }
  [void]$a.AppendLine("## $($p.Cislo) - $(Cas $p)$poc`n`n${plot}text`n$($p.Text)`n$plot`n")
}
[IO.File]::WriteAllText($archiv, $a.ToString(), [System.Text.UTF8Encoding]::new($false))

# Kostra zapisu: ziadosti skratene, pri kazdej slot na vysledok.
$s = [System.Text.StringBuilder]::new()
[void]$s.AppendLine(@"
# Zapis session $id8 - $(Get-Date -Format 'dd.MM.yyyy HH:mm')

- Nazov: $(if ($nazov) { $nazov } else { 'nezistene' })
- Session: ``$SessionId``, kontext pri zbaleni $kontext
- Ziadosti cele (aj vlozene vypisy): ``$archiv`` - hladaj Grepom podla ``## Zxx``, necitaj cely
- Predosly zapis: $(if ($predosly) { "``$($predosly.FullName)``" } else { 'ziadny' })

## Stav teraz

<!-- SLOT: na com sa prave robi, v ktorom kroku, co je rozrobene (subor, prikaz, beh). 2-5 viet. -->

## Ziadosti a co z nich vzniklo

"@)
foreach ($p in $polozky) {
  if (-not $p.Cislo) { [void]$s.AppendLine("*--- $(Cas $p) $($p.Text) ---*`n"); continue }
  $t = $p.Text
  if ($t.Length -gt $Strop) { $t = $t.Substring(0, $Strop) + "`n...[skratene, +$($t.Length - $Strop) znakov - cele v archive pod $($p.Cislo)]" }
  $poc = if ($p.Druh -eq 'POCAS PRACE') { ' (poslane pocas prace)' } else { '' }
  [void]$s.AppendLine("### $($p.Cislo) - $(Cas $p)$poc`n`n${plot}text`n$t`n$plot`n")
  [void]$s.AppendLine("<!-- SLOT $($p.Cislo): co si z toho pochopil, co si urobil a zistil, vysledok (hotove / rozrobene / zamietnute / nahradene Zyy). -->`n")
}
[void]$s.AppendLine(@"
## Rozhodnutia

<!-- SLOT: | # | Rozhodnutie | Preco | Kto (pouzivatel / agent na poverenie) | Zamietnute alternativy a preco | Ziadost | -->

## Zistenia

<!-- SLOT: fakt + dokaz (subor:riadok, tiket, correlation, prikaz a jeho vystup) + ci je dokazane alebo hypoteza. -->

## Slepe ulicky

<!-- SLOT: co sa skusalo a nefungovalo a preco - aby sa to po zbaleni neskusalo znova. -->

## Otvorene a dalsi krok

<!-- SLOT: co caka na pouzivatela, co caka na agenta, presny dalsi krok (prikaz, subor). -->

## Subory a artefakty

<!-- SLOT: zmenene subory (git status), tikety, MR, vystupy behov - s cestou. -->
"@)
[IO.File]::WriteAllText($zapis, $s.ToString(), [System.Text.UTF8Encoding]::new($false))

"Zapis (kostra):  $zapis"
"Archiv ziadosti: $archiv"
"Predosly zapis:  $(if ($predosly) { $predosly.FullName } else { 'ziadny' })"
"Ziadosti: $n (pocas prace $(@($polozky | Where-Object Druh -eq 'POCAS PRACE').Count), skratenych nad $Strop znakov $(@($polozky | Where-Object { $_.Cislo -and $_.Text.Length -gt $Strop }).Count)), kontext $kontext"
if ($script:maskovane) { "Zamaskovane credentials: $script:maskovane - v ziadostiach boli tokeny/hesla; upozorni pouzivatela, token ber ako prezradeny a treba ho vymenit" }
