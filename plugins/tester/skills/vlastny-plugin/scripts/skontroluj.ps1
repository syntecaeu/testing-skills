# Skontroluje plugin tímu postavený podľa vlastny-plugin.
# Použitie: pwsh -NoProfile -File skontroluj.ps1 -Ciel <priečinok pluginu> [-Skusky <priečinok skúšok>] [-Zdroj <meno>]
#   -Skusky  priečinok so skúškami (predvolene ako v kopiruj.ps1: <repo>/tests/skusky/<meno>/ pre <repo>/plugins/<meno>
#            v repe s tests/skusky/, inak <cieľ>/skusky/)
#   -Zdroj   meno zdrojového pluginu, na ktorého skilly cieľ nesmie odkazovať (predvolene meno tohto pluginu)
# Chyby: chýba plugin.json; skill bez SKILL.md alebo so zlou hlavičkou (name = priečinok, description neprázdny a bez ': ');
# odkaz von z cieľa alebo na neexistujúcu cestu (cez base skillu, nadradený priečinok, PSScriptRoot, CLAUDE_PLUGIN_ROOT, cesty
# adaptery, assets, frameworky, scripts v SKILL.md); odkaz /<zdroj>:<skill>; skill bez skúšky (súbor <skill>.md s blokom ## a poľami
# Profil, Zadanie, Očakávané, Znak zlyhania).
# Hlási aj nedoplnené: zástupné hodnoty pri značkách vrstvy technológie, súbory so zástupnými <…>, kostry adaptérov a skillov,
# skúšky prevzaté zo zdroja bez zmeny (bežia na vymyslenom projekte a profiloch zdroja, nie tímu).
# Exit: 0 bez chýb (nedoplnené hodnoty nie sú chyba), 1 chyby.
param(
    [string]$Ciel,
    [string]$Skusky,
    [string]$Zdroj
)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new()

$script:Chyby = 0
function Write-Chyba([string]$Text) { Write-Output "CHYBA $Text"; $script:Chyby++ }
function Get-Rel([string]$Od, [string]$Cesta) { [IO.Path]::GetRelativePath($Od, $Cesta) -replace '\\', '/' }
function Test-VRamci([string]$Koren, [string]$Cesta) {
    $r = [IO.Path]::GetRelativePath($Koren, $Cesta)
    -not ($r -match '^\.\.([/\\]|$)' -or [IO.Path]::IsPathRooted($r))
}

if (-not $Ciel) { Write-Output 'CHYBA chyba parameter -Ciel'; exit 1 }
$ciel = [IO.Path]::GetFullPath($Ciel).TrimEnd('\', '/')
$pjCesta = Join-Path $ciel '.claude-plugin/plugin.json'
if (-not (Test-Path -LiteralPath $pjCesta -PathType Leaf)) { Write-Output "CHYBA v cieli chyba .claude-plugin/plugin.json: $($ciel -replace '\\', '/')"; Write-Output 'Vysledok: CHYBY 1'; exit 1 }
$meno = $null
try { $meno = (Get-Content -LiteralPath $pjCesta -Raw -Encoding utf8 | ConvertFrom-Json).name } catch { Write-Chyba '.claude-plugin/plugin.json nie je platny JSON' }
if ($null -ne $meno -and -not $meno) { Write-Chyba '.claude-plugin/plugin.json nema name' }
if (-not $Zdroj) {
    $vlastny = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))
    $Zdroj = (Get-Content -LiteralPath (Join-Path $vlastny '.claude-plugin/plugin.json') -Raw -Encoding utf8 | ConvertFrom-Json).name
}
$rodic = Split-Path -Parent $ciel
$repo = $null
if ((Split-Path -Leaf $rodic) -eq 'plugins' -and (Test-Path -LiteralPath (Join-Path (Split-Path -Parent $rodic) 'tests/skusky') -PathType Container)) {
    $repo = Split-Path -Parent $rodic
}
if (-not $Skusky) { $Skusky = if ($repo -and $meno) { Join-Path $repo "tests/skusky/$meno" } else { Join-Path $ciel 'skusky' } }

$skillsDir = Join-Path $ciel 'skills'
$skilly = @(Get-ChildItem -LiteralPath $skillsDir -Directory -ErrorAction SilentlyContinue)
if ($skilly.Count -eq 0) { Write-Chyba 'plugin nema ziadny skill v skills/' }

# ---- hlavičky skillov ----
foreach ($s in $skilly) {
    $f = Join-Path $s.FullName 'SKILL.md'
    if (-not (Test-Path -LiteralPath $f)) { Write-Chyba "skills/$($s.Name): chyba SKILL.md"; continue }
    $r = @(Get-Content -LiteralPath $f -Encoding utf8)
    $koniec = -1
    if ($r.Count -gt 2 -and $r[0].Trim() -eq '---') { for ($i = 1; $i -lt $r.Count; $i++) { if ($r[$i].Trim() -eq '---') { $koniec = $i; break } } }
    if ($koniec -lt 2) { Write-Chyba "skills/$($s.Name)/SKILL.md: chyba hlavicka (frontmatter)"; continue }
    $h = @{}
    foreach ($x in $r[1..($koniec - 1)]) { if ($x -match '^([A-Za-z_-]+):\s*(.*)$') { $h[$Matches[1]] = $Matches[2].Trim() } }
    if ($h['name'] -ne $s.Name) { Write-Chyba "skills/$($s.Name)/SKILL.md: name '$($h['name'])' sa nerovna priecinku" }
    if (-not $h['description']) { Write-Chyba "skills/$($s.Name)/SKILL.md: prazdny description" }
    elseif ($h['description'].Contains(': ')) { Write-Chyba "skills/$($s.Name)/SKILL.md: description obsahuje ': ' (rozbije hlavicku)" }
}

# ---- odkazy ----
$znak = '[^\s`)\]"'',;*<>{}|]'
# '<base>' sa skladá po častiach, aby kontrola repa nebrala vzor za odkaz
$vzory = @("(?:<base>|\`$PSScriptRoot)?[/\\]?(?:\.\.[/\\])+$znak*", ('<base>' + "/$znak+"), "\`$\{CLAUDE_PLUGIN_ROOT\}/$znak+")
$vzorZdroja = '(?<![\w/-])/' + [regex]::Escape($Zdroj) + ':[a-z][\w-]*'
$textove = @(Get-ChildItem -LiteralPath $ciel -Recurse -File | Where-Object Extension -in '.md', '.ps1', '.json', '.txt')
foreach ($f in $textove) {
    $rel = Get-Rel $ciel $f.FullName
    $text = [IO.File]::ReadAllText($f.FullName)
    $skill = if ($rel -match '^skills/([^/]+)/') { Join-Path $skillsDir $Matches[1] } else { $f.DirectoryName }
    foreach ($v in $vzory) {
        foreach ($o in ([regex]::Matches($text, $v) | ForEach-Object { $_.Value.TrimEnd('.', ':') } | Sort-Object -Unique)) {
            if ($o.StartsWith('<base>')) { $kde = $skill; $zvysok = $o.Substring(6) }
            elseif ($o.StartsWith('$PSScriptRoot')) { $kde = $f.DirectoryName; $zvysok = $o.Substring(13) }
            elseif ($o.StartsWith('${CLAUDE_PLUGIN_ROOT}')) { $kde = $ciel; $zvysok = $o.Substring(21) }
            else { $kde = if ($f.Name -eq 'SKILL.md') { $skill } else { $f.DirectoryName }; $zvysok = $o }
            $plna = [IO.Path]::GetFullPath((Join-Path $kde $zvysok.TrimStart('/', '\')))
            if (-not (Test-VRamci $ciel $plna)) { Write-Chyba "$rel odkazuje mimo pluginu: $o" }
            elseif (-not (Test-Path -LiteralPath $plna)) { Write-Chyba "$rel odkazuje na neexistujucu cestu: $o" }
        }
    }
    if ($f.Name -eq 'SKILL.md') {
        foreach ($c in ([regex]::Matches($text, '(?<![\w./<>-])(?:adaptery|assets|frameworky|scripts)/[^\s`)\]"'',;*<>{}|]+') | ForEach-Object { $_.Value.TrimEnd('.', ':') } | Sort-Object -Unique)) {
            if (-not (Test-Path -LiteralPath (Join-Path $skill $c))) { Write-Chyba "$rel odkazuje na neexistujucu cestu: $c" }
        }
    }
    if ($Zdroj -ne $meno) {
        foreach ($o in ([regex]::Matches($text, $vzorZdroja) | ForEach-Object Value | Sort-Object -Unique)) { Write-Chyba "$rel odkazuje na skill zdrojoveho pluginu: $o (ma byt /${meno}:...)" }
    }
}

# ---- skúšky ----
foreach ($s in $skilly) {
    $sf = Join-Path $Skusky "$($s.Name).md"
    if (-not (Test-Path -LiteralPath $sf -PathType Leaf)) { Write-Chyba "skill $($s.Name) nema skusku ($(($sf -replace '\\', '/')))"; continue }
    $t = [IO.File]::ReadAllText($sf)
    $bloky = @([regex]::Split($t, '(?m)^## ') | Select-Object -Skip 1 | Where-Object {
        $_ -match '(?m)^Profil:\s*\S' -and $_ -match '(?m)^Zadanie:\s*\S' -and $_ -match '(?m)^Očakávané:\s*\S' -and $_ -match '(?m)^Znak zlyhania:\s*\S' })
    if ($bloky.Count -eq 0) { Write-Chyba "skill $($s.Name): skuska $(($sf -replace '\\', '/')) nema blok ## <id> s poliami Profil, Zadanie, Očakávané, Znak zlyhania" }
}

# ---- nedoplnené ----
$zastupne = @()
foreach ($f in (Get-ChildItem -LiteralPath $skillsDir -Recurse -File -Filter '*.md' -ErrorAction SilentlyContinue)) {
    $r = @(Get-Content -LiteralPath $f.FullName -Encoding utf8)
    for ($i = 1; $i -lt $r.Count; $i++) {
        if ($r[$i] -match '^\s*\*\*Vrstva technológie, doplní tím:\*\* <…>\s*$' -and $r[$i - 1] -match '<!-- vrstva technológie: (.*?) -->') {
            $zastupne += "  $(Get-Rel $skillsDir $f.FullName):$($i + 1) | $($Matches[1])"
        }
    }
}
Write-Output "Nedoplnene znacky vrstvy technologie: $($zastupne.Count)"
$zastupne | ForEach-Object { Write-Output $_ }
$ine = @()
foreach ($f in (Get-ChildItem -LiteralPath $skillsDir -Recurse -File -ErrorAction SilentlyContinue)) {
    $rel = Get-Rel $skillsDir $f.FullName
    $t = [IO.File]::ReadAllText($f.FullName)
    if ($rel -match '/(frameworky|adaptery)/' -and $t.Contains('<…>')) { $ine += "  $rel (zastupne <…>)" }
    if ($f.Extension -eq '.ps1' -and $t.Contains('nie je implementovaná (kostra)')) { $ine += "  $rel (kostra adaptera)" }
    if ($f.Name -eq 'SKILL.md' -and $t -match '(?m)^description:.*<') { $ine += "  $rel (skill z kostry; Claude ho nacita ako skutocny skill, kym ho tim nedoplni, nepouzivat)" }
}
# zástupná hodnota = pole, ktorého hodnota začína '<' (tvar zo vzoru); '<názov testu>' alebo `<…>` vnútri vety nie
if (Test-Path -LiteralPath $Skusky) {
    foreach ($f in (Get-ChildItem -LiteralPath $Skusky -Recurse -File -Filter '*.md')) {
        if ([IO.File]::ReadAllText($f.FullName) -match '(?m)^(Profil|Zadanie|Očakávané|Znak zlyhania):\s*<') { $ine += "  $(($f.FullName -replace '\\', '/')) (skuska so zastupnymi <…>)" }
    }
}
# skúška prevzatá zo zdroja bez zmeny (len odkazy /<zdroj>: -> /<meno>:): beží na vymyslenom projekte a profiloch zdroja
if ($repo -and $meno -and $Zdroj -and $Zdroj -ne $meno -and (Test-Path -LiteralPath $Skusky -PathType Container)) {
    $zdrojSkusky = Join-Path $repo "tests/skusky/$Zdroj"
    $vzorOdkazu = '(?<![\w/-])/' + [regex]::Escape($Zdroj) + ':(?=[a-z])'
    foreach ($f in (Get-ChildItem -LiteralPath $Skusky -File -Filter '*.md')) {
        $zf = Join-Path $zdrojSkusky $f.Name
        if ((Test-Path -LiteralPath $zf -PathType Leaf) -and
            [regex]::Replace([IO.File]::ReadAllText($zf), $vzorOdkazu, "/${meno}:") -ceq [IO.File]::ReadAllText($f.FullName)) {
            $ine += "  $(($f.FullName -replace '\\', '/')) (skuska prevzata zo zdroja bez zmeny: bezi na vymyslenom projekte a profiloch zdroja; prepis ju na projekt a profil timu)"
        }
    }
}
foreach ($p in @((Join-Path $Skusky "profily/$meno.md"), (Join-Path (Split-Path -Parent $Skusky) "profily/$meno.md")) | Select-Object -Unique) {
    if ((Test-Path -LiteralPath $p -PathType Leaf) -and [IO.File]::ReadAllText($p) -match '(?m)^\s*-\s[^:\r\n]+:\s*<') { $ine += "  $(($p -replace '\\', '/')) (vzorovy profil so zastupnymi <…>)" }
}
Write-Output "Ine nedoplnene: $($ine.Count)"
$ine | ForEach-Object { Write-Output $_ }
if ($repo -and (Test-Path -LiteralPath (Join-Path $repo 'tests/kontrola.ps1'))) {
    Write-Output "Kontrola repa: v repe je $(((Join-Path $repo 'tests/kontrola.ps1') -replace '\\', '/')); spusti ju (pwsh -NoProfile -File <ta cesta>) a vysledok povedz."
}
if ($script:Chyby -gt 0) { Write-Output "Vysledok: CHYBY $($script:Chyby)"; exit 1 }
Write-Output 'Vysledok: OK'
exit 0
