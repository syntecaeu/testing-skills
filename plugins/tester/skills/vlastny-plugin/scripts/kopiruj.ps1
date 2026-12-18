# Skopíruje skilly tohto pluginu do nového pluginu tímu a založí podľa šablón vrstvu frameworku, adaptéry a skúšky.
# Použitie: pwsh -NoProfile -File kopiruj.ps1 -Ciel <priečinok> -Meno <meno-pluginu> -Technologia <text>
#           [-Framework <názov>] [-Logy <nástroj>] [-Tracker <nástroj>] [-Ci <nástroj>]
#   -Ciel        priečinok nového pluginu; nesmie existovať alebo musí byť prázdny a nesmie byť vo vnútri tohto pluginu
#   -Meno        meno pluginu tímu (malé písmená, číslice, pomlčky), napríklad tester-grpc
#   -Technologia čo tím testuje, ide do popisu v plugin.json
#   -Framework   založí frameworky/<framework>.md v padnuty-test a novy-test (pasce ostanú <…>) a odkaz naň v ich SKILL.md,
#                ak SKILL.md ešte nemá všeobecnú vetu **Vrstva frameworku:**
#   -Logy, -Tracker, -Ci  založia kostru adaptéra adaptery/<nástroj>/<nástroj>.ps1 v najdi-logy, novy-bug a v novom skille ci-stav;
#                hodnota je len meno nástroja (písmená, číslice, medzera, . _ + -, najviac tri slová), nie popis prístupu
#                („cez“, „pomocou“, „via“ …); nástroj s pevnými menami premenných (Jira, GitLab, Loki/Grafana, $PevneMena)
#                dostane v kostre tie mená, iný vzor <NASTROJ>_URL a <NASTROJ>_TOKEN
# Čo robí: skopíruje všetky skilly okrem vlastny-plugin a ostatné priečinky pluginu (hooks/), plugin.json vytvorí zo vzoru
# (meno, verzia 0.1.0, bez author), odkazy /<zdroj>:<skill> prepíše na /<meno>:<skill> a pod každú značku vrstvy technológie
# vloží viditeľnú zástupnú hodnotu. Skúšky: cieľ <repo>/plugins/<meno> v repe s tests/skusky/ -> tests/skusky/<meno>/<skill>.md
# (existujúca skúška zdroja z tests/skusky/<zdroj>/ sa prevezme), inak <cieľ>/skusky/<skill>.md; vzorový profil pre skúšky
# vedľa nich v profily/<meno>.md. Mimo cieľa a priečinka skúšok nič nezapisuje; marketplace.json len navrhne.
# Exit: 0 OK, 1 chýba alebo je zlý parameter, 2 cieľ nie je prázdny alebo je vo vnútri zdroja.
param(
    [string]$Ciel,
    [string]$Meno,
    [string]$Technologia,
    [string]$Framework,
    [string]$Logy,
    [string]$Tracker,
    [string]$Ci
)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new()

function Stop-Chybou([int]$Kod, [string]$Sprava) { [Console]::Error.WriteLine($Sprava); exit $Kod }

# meno do cesty: bez diakritiky, malé písmená, iné znaky -> pomlčka
function ConvertTo-Slug([string]$Text) {
    $n = $Text.Normalize([Text.NormalizationForm]::FormD)
    $bez = -join ($n.ToCharArray() | Where-Object { [Globalization.CharUnicodeInfo]::GetUnicodeCategory($_) -ne 'NonSpacingMark' })
    (($bez.ToLowerInvariant() -replace '[^a-z0-9]+', '-').Trim('-'))
}
function Read-Text([string]$Cesta) { [IO.File]::ReadAllText($Cesta) }
function Write-Text([string]$Cesta, [string]$Text) {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Cesta) | Out-Null
    [IO.File]::WriteAllText($Cesta, $Text, [Text.UTF8Encoding]::new($false))
}
# Text šablóny po riadok KONIEC ŠABLÓNY (ukážka pod ním sa do cieľa neprenáša).
function Get-Sablona([string]$Subor) {
    $t = Read-Text (Join-Path $assets $Subor)
    $i = $t.IndexOf('<!-- KONIEC ŠABLÓNY')
    if ($i -ge 0) { $t = $t.Substring(0, $i) }
    $t.TrimEnd() + "`n"
}
function Get-Rel([string]$Od, [string]$Cesta) { [IO.Path]::GetRelativePath($Od, $Cesta) -replace '\\', '/' }

# ---- vstup ----
if (-not $Ciel -or -not $Meno -or -not $Technologia) { Stop-Chybou 1 'Chyba parameter: -Ciel, -Meno aj -Technologia su povinne.' }
if ($Meno -notmatch '^[a-z0-9]+(-[a-z0-9]+)*$') { Stop-Chybou 1 "Meno pluginu '$Meno' nie je platne: len male pismena, cislice a pomlcky (napriklad tester-grpc)." }
$skillDir = Split-Path -Parent $PSScriptRoot
$assets = Join-Path $skillDir 'assets'
$zdrojSkilly = Split-Path -Parent $skillDir
$zdroj = Split-Path -Parent $zdrojSkilly
$zdrojMeno = (Get-Content -LiteralPath (Join-Path $zdroj '.claude-plugin/plugin.json') -Raw -Encoding utf8 | ConvertFrom-Json).name
if ($Meno -eq $zdrojMeno) { Stop-Chybou 1 "Meno '$Meno' ma uz zdrojovy plugin; zvol ine." }
$ciel = [IO.Path]::GetFullPath($Ciel).TrimEnd('\', '/')
$vZdroji = Get-Rel $zdroj $ciel
if ($vZdroji -eq '.' -or ($vZdroji -notmatch '^\.\.(/|$)' -and -not [IO.Path]::IsPathRooted($vZdroji))) {
    Stop-Chybou 2 "Ciel $ciel je vo vnutri zdrojoveho pluginu $zdroj. Zvol priecinok mimo neho; nic som nezapisal."
}
if ((Test-Path -LiteralPath $ciel) -and @(Get-ChildItem -LiteralPath $ciel -Force).Count -gt 0) {
    Stop-Chybou 2 "Ciel nie je prazdny: $ciel. Nic som neprepisal; zvol novy priecinok alebo ho vyprazdni."
}
# Nástroje, pre ktoré pluginy z repa používajú pevné mená premenných prostredia (kľúč = meno priečinka adaptéra alebo jeho začiatok).
# Kostra adaptéra dostane tieto mená; ostatné nástroje vzor <NASTROJ>_URL a <NASTROJ>_TOKEN.
$PevneMena = [ordered]@{
    'jira'    = @{ Nastavenie = @(@{ Meno = 'JIRA_SITE'; Popis = 'adresa Jira (napríklad https://<firma>.atlassian.net)' }, @{ Meno = 'JIRA_EMAIL'; Popis = 'e-mail účtu, ku ktorému patrí API token' }); Token = 'JIRA_API_TOKEN' }
    # GitLab: host a projekt idú parametrami -Server a -Projekt z profilu; GITLAB_HOST hovorí, na ktorý host smie ísť token
    'gitlab'  = @{ Nastavenie = @(); Token = 'GITLAB_TOKEN'; Host = 'GITLAB_HOST' }
    'glab'    = @{ Nastavenie = @(); Token = 'GITLAB_TOKEN'; Host = 'GITLAB_HOST' }
    'loki'    = @{ Nastavenie = @(@{ Meno = 'GRAFANA_URL'; Popis = 'adresa Grafany' }, @{ Meno = 'GRAFANA_LOKI_UID'; Popis = 'UID datasource Loki v Grafane' }); Token = 'GRAFANA_TOKEN' }
    'grafana' = @{ Nastavenie = @(@{ Meno = 'GRAFANA_URL'; Popis = 'adresa Grafany' }, @{ Meno = 'GRAFANA_LOKI_UID'; Popis = 'UID datasource Loki v Grafane' }); Token = 'GRAFANA_TOKEN' }
}
$fwSlug = if ($Framework) { ConvertTo-Slug $Framework } else { '' }
$adaptery = [ordered]@{}
foreach ($d in @(@('najdi-logy', $Logy, 'logy'), @('novy-bug', $Tracker, 'tracker'), @('ci-stav', $Ci, 'ci'))) {
    if ($d[1]) {
        # z mena je priečinok a skript adaptéra: len meno nástroja, nie popis prístupu („Loki (cez Grafanu)“)
        $slova = @($d[1] -split '\s+' | Where-Object { $_ })
        $popisPristupu = @($slova | Where-Object { $_ -match '^(?i)(cez|pomocou|pristupujeme|pristupuje|pristup|prístup|prístupom|via|through|using|over)$' })
        if ($d[1] -notmatch '^[\p{L}\p{N}][\p{L}\p{N} ._+-]*$' -or $popisPristupu.Count -gt 0 -or $slova.Count -gt 3) {
            Stop-Chybou 1 "Nastroj '$($d[1])': daj len meno nastroja (z neho vznikne priecinok a skript adaptera), bez zatvoriek a popisu pristupu (cez, pomocou ...), najviac tri slova, napriklad Loki alebo Jira Cloud."
        }
        $sl = ConvertTo-Slug $d[1]
        if (-not $sl) { Stop-Chybou 1 "Nastroj '$($d[1])' nema pouzitelne meno." }
        $adaptery[$d[0]] = @{ Slug = $sl; Druh = $d[2]; Nazov = $d[1] }
    }
}
if ($Framework -and -not $fwSlug) { Stop-Chybou 1 "Framework '$Framework' nema pouzitelne meno." }

# priečinok skúšok (cieľ v repe so skúškami, alebo v priečinku pluginu)
$rodic = Split-Path -Parent $ciel
$repo = $null
if ((Split-Path -Leaf $rodic) -eq 'plugins' -and (Test-Path -LiteralPath (Join-Path (Split-Path -Parent $rodic) 'tests/skusky') -PathType Container)) {
    $repo = Split-Path -Parent $rodic
    $skuskyDir = Join-Path $repo "tests/skusky/$Meno"
    $profilyDir = Join-Path $repo 'tests/skusky/profily'
    $zdrojSkusky = Join-Path $repo "tests/skusky/$zdrojMeno"
    if ((Test-Path -LiteralPath $skuskyDir) -and @(Get-ChildItem -LiteralPath $skuskyDir -Force).Count -gt 0) {
        Stop-Chybou 2 "Priecinok skusok nie je prazdny: $skuskyDir. Nic som neprepisal."
    }
}
else {
    $skuskyDir = Join-Path $ciel 'skusky'
    $profilyDir = Join-Path $skuskyDir 'profily'
    $zdrojSkusky = $null
}

# ---- kopírovanie ----
New-Item -ItemType Directory -Force -Path (Join-Path $ciel 'skills') | Out-Null
foreach ($p in (Get-ChildItem -LiteralPath $zdroj -Force)) {
    if ($p.Name -in '.claude-plugin', 'skills', '.git') { continue }
    Copy-Item -LiteralPath $p.FullName -Destination $ciel -Recurse -Force
}
foreach ($s in (Get-ChildItem -LiteralPath $zdrojSkilly -Directory)) {
    if ($s.Name -eq (Split-Path -Leaf $skillDir)) { continue }
    Copy-Item -LiteralPath $s.FullName -Destination (Join-Path $ciel 'skills') -Recurse -Force
}
# prázdne priečinky (zvyšky na disku zdroja, git ich nenesie) sa do cieľa neprenášajú
foreach ($d in (Get-ChildItem -LiteralPath $ciel -Recurse -Directory -Force | Sort-Object { $_.FullName.Length } -Descending)) {
    if (@(Get-ChildItem -LiteralPath $d.FullName -Force).Count -eq 0) { Remove-Item -LiteralPath $d.FullName -Force }
}

# plugin.json zo vzoru
$popis = "Skilly pre AI agenta v testovaní: $Technologia"
$doplnky = @(@($Framework) + @($adaptery.Values | ForEach-Object { $_.Nazov }) | Where-Object { $_ })
if ($doplnky.Count -gt 0) { $popis += " ($($doplnky -join ', '))" }
$pj = Get-Content -LiteralPath (Join-Path $assets 'plugin-vzor.json') -Raw -Encoding utf8 | ConvertFrom-Json
$pj.name = $Meno
$pj.version = '0.1.0'
$pj.description = "$popis."
if ($pj.PSObject.Properties['author']) { $pj.PSObject.Properties.Remove('author') }
Write-Text (Join-Path $ciel '.claude-plugin/plugin.json') (($pj | ConvertTo-Json -Depth 10) + "`n")

# nový skill ci-stav z kostry
if ($adaptery.Contains('ci-stav')) {
    $t = (Get-Sablona 'skill-kostra.md').Replace('{{skill}}', 'ci-stav').Replace('{{nastroj}}', $adaptery['ci-stav'].Slug).
        Replace('{{plugin}}', $Meno).Replace('{{profil}}', 'CI a repozitár')
    Write-Text (Join-Path $ciel 'skills/ci-stav/SKILL.md') $t
}

# vrstva frameworku
$fwSubory = @()
if ($Framework) {
    foreach ($sk in 'padnuty-test', 'novy-test') {
        $skDir = Join-Path $ciel "skills/$sk"
        if (-not (Test-Path -LiteralPath $skDir)) { continue }
        $cesta = Join-Path $skDir "frameworky/$fwSlug.md"
        Write-Text $cesta ((Get-Sablona 'vrstva-frameworku.md').Replace('{{framework}}', $Framework).Replace('{{skill}}', $sk))
        $fwSubory += "$sk/frameworky/$fwSlug.md"
        $skill = Join-Path $skDir 'SKILL.md'
        $t = Read-Text $skill
        # skill, ktorý už má všeobecnú vetu o vrstve frameworku (frameworky/<framework>.md), druhú nedostane
        if ($t -match '(?m)^\*\*Vrstva frameworku:\*\*') { continue }
        $nl = if ($t.Contains("`r`n")) { "`r`n" } else { "`n" }
        $veta = "**Vrstva frameworku:** keď profil v sekcii ``Testy`` uvádza $Framework, načítaj ``frameworky/$fwSlug.md`` (pasce frameworku, ktoré tím zažil)."
        $m = [regex]::Match($t, '(?m)^\*\*Potrebuje z profilu:\*\*[^\r\n]*')
        if ($m.Success) { $t = $t.Insert($m.Index + $m.Length, $nl + $nl + $veta) }
        else {
            $h = [regex]::Match($t, '(?m)^## ')
            $t = if ($h.Success) { $t.Insert($h.Index, $veta + $nl + $nl) } else { $t + $nl + $veta + $nl }
        }
        Write-Text $skill $t
    }
}

# odkazy na skilly zdroja a zástupné hodnoty pri značkách
$vzorOdkazu = '(?<![\w/-])/' + [regex]::Escape($zdrojMeno) + ':(?=[a-z])'
$zastupna = '**Vrstva technológie, doplní tím:** <…>'
$znacky = [Collections.Generic.List[string]]::new()
foreach ($f in (Get-ChildItem -LiteralPath $ciel -Recurse -File | Where-Object Extension -in '.md', '.ps1', '.json', '.txt')) {
    $povodny = Read-Text $f.FullName
    $nl = if ($povodny.Contains("`r`n")) { "`r`n" } else { "`n" }
    $text = [regex]::Replace($povodny, $vzorOdkazu, "/${Meno}:")
    if ($f.Extension -eq '.md') {
        $riadky = $text -split '\r?\n'
        $novy = [Collections.Generic.List[string]]::new()
        foreach ($r in $riadky) {
            $novy.Add($r)
            if ($r -match '^([ \t]*)<!-- vrstva technológie: (.*?) -->[ \t]*$') {
                $novy.Add($Matches[1] + $zastupna)
                $znacky.Add("  $(Get-Rel (Join-Path $ciel 'skills') $f.FullName):$($novy.Count) | $($Matches[2])")
            }
        }
        $text = $novy -join $nl
    }
    if ($text -cne $povodny) {
        $bom = [IO.File]::ReadAllBytes($f.FullName)
        $sBom = $bom.Length -ge 3 -and $bom[0] -eq 0xEF -and $bom[1] -eq 0xBB -and $bom[2] -eq 0xBF
        [IO.File]::WriteAllText($f.FullName, $text, [Text.UTF8Encoding]::new($sBom))
    }
}

# kostry adaptérov
$adSubory = @()
foreach ($sk in $adaptery.Keys) {
    $a = $adaptery[$sk]
    $cesta = Join-Path $ciel "skills/$sk/adaptery/$($a.Slug)/$($a.Slug).ps1"
    $t = Read-Text (Join-Path $assets 'adapter-kostra.ps1')
    # nástroj s pevnými menami premenných (zoznam pluginov z repa): tie, nie vymyslené <NASTROJ>_URL/_TOKEN
    $pevne = $null
    foreach ($k in $PevneMena.Keys) { if ($a.Slug -eq $k -or $a.Slug.StartsWith("$k-")) { $pevne = $PevneMena[$k]; break } }
    if ($pevne) {
        $popis = ($pevne.Nastavenie | ForEach-Object { '     {0,-18} {1}' -f $_.Meno, $_.Popis }) -join "`n"
        if (-not $popis) { $popis = '     {0,-18} host GitLabu, ku ktorému patrí token (host a projekt volania idú parametrami -Server a -Projekt z profilu)' -f $pevne.Host }
        $t = $t.Replace('     <NASTROJ>_URL      základná adresa nástroja', $popis).
            Replace('     <NASTROJ>_TOKEN    token;', ('     {0,-18} token;' -f $pevne.Token)).
            Replace("`$PremenneNastavenia = @('<NASTROJ>_URL')", ("`$PremenneNastavenia = @(" + (($pevne.Nastavenie | ForEach-Object { "'$($_.Meno)'" }) -join ', ') + ')')).
            Replace("`$PremennaTokenu = '<NASTROJ>_TOKEN'", "`$PremennaTokenu = '$($pevne.Token)'")
        if ($pevne.Host) { $t = $t.Replace("`$PremennaHostu = '<NASTROJ>_URL'", "`$PremennaHostu = '$($pevne.Host)'") }
    }
    $t = $t.Replace('<nastroj>', $a.Slug).Replace('<NASTROJ>', ($a.Slug.ToUpperInvariant() -replace '-', '_')).Replace('<druh>', $a.Druh)
    # parametre a riadky použitia podľa druhu: riadok so značkou "# druh: <x>" ostane len v adaptéri druhu <x>, bez značky
    $vzorDruhu = '\s*#\s*druh:\s*([\w-]+)\s*$'
    $t = (@($t -split '\r?\n' | Where-Object {
                $m = [regex]::Match($_, $vzorDruhu)
                -not $m.Success -or $m.Groups[1].Value -eq $a.Druh
            } | ForEach-Object { $_ -replace $vzorDruhu, '' })) -join "`n"
    Write-Text $cesta $t
    $adSubory += "$sk/adaptery/$($a.Slug)/$($a.Slug).ps1"
}

# skúšky pre každý skill a vzorový profil
$skilly = @(Get-ChildItem -LiteralPath (Join-Path $ciel 'skills') -Directory | ForEach-Object Name | Sort-Object)
$prevzate = @()
foreach ($sk in $skilly) {
    $cesta = Join-Path $skuskyDir "$sk.md"
    $zdrojovaSkuska = if ($zdrojSkusky) { Join-Path $zdrojSkusky "$sk.md" } else { $null }
    if ($zdrojovaSkuska -and (Test-Path -LiteralPath $zdrojovaSkuska -PathType Leaf)) {
        Write-Text $cesta ([regex]::Replace((Read-Text $zdrojovaSkuska), $vzorOdkazu, "/${Meno}:"))
        $prevzate += $sk
    }
    else { Write-Text $cesta ((Get-Sablona 'skuska-vzor.md').Replace('{{skill}}', $sk).Replace('{{plugin}}', $Meno)) }
}
$profil = Join-Path $profilyDir "$Meno.md"
$profilSprava = $profil
if (Test-Path -LiteralPath $profil) { $profilSprava = "$profil (uz existoval, nemenil som ho)" }
else { Write-Text $profil (Get-Sablona 'profil-vzor.md') }

# ---- výstup ----
Write-Output "Ciel: $($ciel -replace '\\', '/')"
Write-Output "Plugin: $Meno, verzia 0.1.0 (zo zdroja $zdrojMeno; odkazy /${zdrojMeno}:<skill> prepisane na /${Meno}:<skill>)"
Write-Output "Skilly: $($skilly -join ', ')"
if (Test-Path -LiteralPath (Join-Path $ciel 'hooks')) {
    Write-Output "Hooky: hooks/ skopirovane. Ak tim nainstaluje tento plugin spolu so zdrojovym '$zdrojMeno', bezia hooky dvakrat; v projekte zapni len jeden z nich."
}
Write-Output "Znacky vrstvy technologie: $($znacky.Count) (pod kazdou je zastupna hodnota; riadok = cislo riadku zastupnej hodnoty)"
$znacky | ForEach-Object { Write-Output $_ }
if ($fwSubory) { Write-Output "Vrstva frameworku (pasce <…>): $($fwSubory -join ', ')" }
foreach ($x in $adSubory) { Write-Output "Adapter (kostra, akcie neimplementovane): $x" }
if ($adaptery.Contains('ci-stav')) { Write-Output 'Novy skill z kostry (cely na doplnenie; Claude ho nacita ako skutocny skill, kym ho tim nedoplni, nepouzivat): ci-stav/SKILL.md' }
Write-Output "Skusky: $($skuskyDir -replace '\\', '/') ($($skilly.Count) suborov$(if ($prevzate) { "; prevzate zo zdroja: $($prevzate -join ', ')" }))"
Write-Output "Profil pre skusky: $($profilSprava -replace '\\', '/')"
$mp = Join-Path (Split-Path -Parent $rodic) '.claude-plugin/marketplace.json'
if ((Split-Path -Leaf $rodic) -eq 'plugins' -and (Test-Path -LiteralPath $mp)) {
    $zaznam = [ordered]@{ name = $Meno; source = "./plugins/$Meno"; description = $pj.description } | ConvertTo-Json -Compress
    Write-Output "Marketplace: $($mp -replace '\\', '/') - navrh zaznamu do plugins (zapis az po suhlase): $zaznam"
}
