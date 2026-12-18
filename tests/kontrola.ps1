# Statická kontrola repa.
# Použitie: pwsh -File tests/kontrola.ps1 [-Koren <cesta>] [-Zoznam <cesta>] [-Tvary <cesta>] [-Vynimky <cesta>]
#   -Zoznam   zoznam zakázaných reťazcov mimo repa (predvolene SKILLY_ZAKAZANE alebo <dátový adresár>/skilly/zakazane.txt)
#   -Tvary    zoznam tvarov, ktoré do repa nepatria (predvolene <dátový adresár>/skilly/zakazane-tvary.txt; keď tam nie je, kontrola
#             tvarov sa preskočí a oznámi to, súbor zadaný parametrom však existovať musí)
#   -Vynimky  dočasný zoznam výnimok (len keď je zadaný; bez neho kontrola nemá žiadne výnimky)
# Exit 0 = všetko OK.
param(
    [string]$Koren = (Split-Path -Parent $PSScriptRoot),
    [string]$Zoznam,
    [string]$Tvary,
    [string]$Vynimky
)
. "$PSScriptRoot/pomoc.ps1"

# Kópia z plugins/tester-rest/skills/najdi-logy/adaptery/loki/loki.ps1; telo musí ostať identické (kontrola nižšie to porovnáva).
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

if (-not $Zoznam) {
    # prázdny podadresár = samotný adresár skilly (zoznam leží v <dátový adresár>/skilly/zakazane.txt)
    $Zoznam = if ($env:SKILLY_ZAKAZANE) { $env:SKILLY_ZAKAZANE }
              else { Join-Path (Get-AdresarDat '') 'zakazane.txt' }
}
$TvaryZadane = [bool]$Tvary
if (-not $Tvary) { $Tvary = Join-Path (Get-AdresarDat '') 'zakazane-tvary.txt' }
$Koren = (Resolve-Path -LiteralPath $Koren).Path

# Hodnoty zo zoznamu zakázaných reťazcov sa nesmú objaviť v žiadnom riadku výstupu (ani v mene súboru
# v hlásení). Preto sa Write-Host nahrádza funkciou, ktorá všetky riadky (OK, CHYBA, VÝNIMKA) maskuje.
$script:ZakazaneVzory = @(if (Test-Path -LiteralPath $Zoznam) {
    Get-Content -LiteralPath $Zoznam -Encoding utf8 | ForEach-Object { $_.Trim() } | Where-Object { $_ } | Sort-Object { $_.Length } -Descending
})
function Write-Host {
    param([Parameter(ValueFromRemainingArguments = $true)][object[]]$Text)
    $t = ($Text | ForEach-Object { "$_" }) -join ' '
    foreach ($v in $script:ZakazaneVzory) { $t = [regex]::Replace($t, [regex]::Escape($v), '****', 'IgnoreCase') }
    Microsoft.PowerShell.Utility\Write-Host $t
}
# skilly, ktoré nečítajú profil projektu (nemajú riadok „Potrebuje z profilu“)
$BezProfilu = @('zbal-session', 'zaved-projekt', 'vlastny-plugin')
# názov písaný po častiach, aby ho kontrola nehlásila sama na sebe
$ZakazanaPremenna = 'LOCAL' + 'APPDATA'

function Get-RelCesta([string]$Cesta) {
    [IO.Path]::GetRelativePath($Koren, $Cesta) -replace '\\', '/'
}
# Z kontroly zakázaných reťazcov a tvarov sa vynecháva len git a pracovný priečinok.
function Test-Vynechane([string]$Rel) {
    return ($Rel -like '.git/*' -or $Rel -like '.superpowers/*')
}
# Len súbory, ktoré by išli do repa: sledované a nové neignorované (git ls-files). Súbory, ktoré git
# ignoruje (lokálne nastavenia, osobné poznámky), sa nekontrolujú. Mimo gitu sa berie celý strom.
function Get-SuboryRepa {
    $zoznam = $null
    if (Test-Path -LiteralPath (Join-Path $Koren '.git')) {
        $kodovanie = [Console]::OutputEncoding
        [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new()   # mená súborov s diakritikou
        try { $vystup = & git -C $Koren ls-files -z --cached --others --exclude-standard 2>$null }
        finally { [Console]::OutputEncoding = $kodovanie }
        if ($LASTEXITCODE -eq 0) {
            $zoznam = @(($vystup -join '') -split "`0" | Where-Object { $_ } | Sort-Object -Unique |
                ForEach-Object { Join-Path $Koren $_ } | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } |
                ForEach-Object { Get-Item -LiteralPath $_ -Force })
        }
    }
    if ($null -eq $zoznam) { $zoznam = Get-ChildItem -LiteralPath $Koren -Recurse -File -Force }
    $zoznam | Where-Object { -not (Test-Vynechane (Get-RelCesta $_.FullName)) }
}
# Štrukturálne kontroly (skripty, odkazy, tvary) vynechávajú docs/: tam návrhy tvary a cesty len menujú.
function Get-SuboryStruktury {
    Get-SuboryRepa | Where-Object { (Get-RelCesta $_.FullName) -notlike 'docs/*' }
}

# Dočasné výnimky (len z -Vynimky): riadok `cesta` alebo `cesta | kontrola` (kontrola = zakazane | tvary | odkazy | premenne), `#` je komentár.
$vynimkyZoznam = @()
if ($Vynimky -and (Test-Path -LiteralPath $Vynimky)) {
    $vynimkyZoznam = @(Get-Content -LiteralPath $Vynimky -Encoding utf8 | ForEach-Object { $_.Trim() } |
        Where-Object { $_ -and -not $_.StartsWith('#') } | ForEach-Object {
            $casti = $_ -split '\|', 2
            [pscustomobject]@{ Cesta = $casti[0].Trim(); Kontrola = $(if ($casti.Count -gt 1) { $casti[1].Trim() } else { '' }) }
        })
}
function Test-Vyniatok([string]$Kontrola, [string]$Rel) {
    foreach ($v in $vynimkyZoznam) {
        if ($v.Cesta -ieq $Rel -and (-not $v.Kontrola -or $v.Kontrola -eq $Kontrola)) { return $true }
    }
    $false
}
# Overenie s možnou výnimkou: výnimka zmení CHYBU na hlásenie VÝNIMKA.
function Over([string]$Kontrola, [string]$Rel, [bool]$Ok, [string]$Popis, [string]$Skutocne = 'chyba') {
    if ($Ok) { Assert-Rovna 'v poriadku' 'v poriadku' $Popis }
    elseif (Test-Vyniatok $Kontrola $Rel) { Write-Host "VÝNIMKA ($Kontrola, $Rel): $Popis" }
    else { Assert-Rovna 'v poriadku' $Skutocne $Popis }
}

function Get-Frontmatter([string]$Cesta) {
    $riadky = @(Get-Content -LiteralPath $Cesta -Encoding utf8)
    if ($riadky.Count -lt 3 -or $riadky[0].Trim() -ne '---') { return $null }
    $koniec = -1
    for ($i = 1; $i -lt $riadky.Count; $i++) { if ($riadky[$i].Trim() -eq '---') { $koniec = $i; break } }
    if ($koniec -lt 2) { return $null }
    $h = @{}; $kluc = $null
    foreach ($r in $riadky[1..($koniec - 1)]) {
        if ($r -match '^([A-Za-z_-]+):\s*(.*)$') { $kluc = $Matches[1]; $h[$kluc] = $Matches[2].Trim() }
        elseif ($kluc -and $r -match '^\s+\S') { $h[$kluc] = ($h[$kluc] + ' ' + $r.Trim()).Trim() }
    }
    # blokový skalár (> alebo |): samotný indikátor nie je obsah
    foreach ($k in @($h.Keys)) {
        if ($h[$k] -match '^[>|][+-]?$') { $h[$k] = '' }
        elseif ($h[$k] -match '^[>|][+-]?\s+(.*)$') { $h[$k] = $Matches[1] }
    }
    $h
}
function Get-Nadpisy2([string]$Cesta) {
    Get-Content -LiteralPath $Cesta -Encoding utf8 | Where-Object { $_ -match '^## ' } | ForEach-Object { $_.Substring(3).Trim() }
}
# Text bez blokov kódu (``` aj ~~~). Používa ho kontrola odkazov v dokumentoch aj kontrola obrázkov.
function Get-TextBezKodu([string]$Cesta) {
    $riadky = @(Get-Content -LiteralPath $Cesta -Encoding utf8)
    $v = New-Object System.Collections.Generic.List[string]
    $vBloku = $false
    foreach ($r in $riadky) {
        if ($r -match '^\s*(```|~~~)') { $vBloku = -not $vBloku; continue }
        if (-not $vBloku) { $v.Add($r) }
    }
    $v
}

# Pluginy = priečinky v plugins/, skilly = plugins/<plugin>/skills/<skill>.
$AdresarPluginov = Join-Path $Koren 'plugins'
$Pluginy = @(Get-ChildItem -LiteralPath $AdresarPluginov -Directory -ErrorAction SilentlyContinue)
$Skilly = @(foreach ($p in $Pluginy) {
    Get-ChildItem -LiteralPath (Join-Path $p.FullName 'skills') -Directory -ErrorAction SilentlyContinue |
        ForEach-Object { [pscustomobject]@{ Plugin = $p.Name; Name = $_.Name; FullName = $_.FullName } }
})
function Get-Sablona([string]$Plugin) { Join-Path $AdresarPluginov "$Plugin/skills/zaved-projekt/assets/profil-sablona.md" }

Spust-Testy @(
    { Assert-Rovna $true ($Skilly.Count -gt 0) 'plugins/*/skills obsahuje aspoň jeden skill' },

    { # plugin.json a marketplace.json
        $mpCesta = Join-Path $Koren '.claude-plugin/marketplace.json'
        $mp = $null
        if (-not (Test-Path -LiteralPath $mpCesta)) { Assert-Rovna 'súbor existuje' 'chýba' '.claude-plugin/marketplace.json' }
        else {
            try { $mp = Get-Content -LiteralPath $mpCesta -Raw -Encoding utf8 | ConvertFrom-Json -ErrorAction Stop }
            catch { Assert-Rovna 'platný JSON' 'neplatný' '.claude-plugin/marketplace.json' }
        }
        if ($mp) {
            Assert-Rovna $true (-not [string]::IsNullOrWhiteSpace($mp.name)) 'marketplace.json: name je neprázdny'
            Assert-Rovna $true (-not [string]::IsNullOrWhiteSpace($mp.owner.name)) 'marketplace.json: owner.name je neprázdny'
        }
        $vMarketplace = @(if ($mp) { @($mp.plugins) } else { @() })
        foreach ($p in $Pluginy) {
            $pj = Join-Path $p.FullName '.claude-plugin/plugin.json'
            if (-not (Test-Path -LiteralPath $pj)) { Assert-Rovna 'plugin.json existuje' 'chýba' "plugin $($p.Name): plugins/$($p.Name)/.claude-plugin/plugin.json"; continue }
            $j = $null
            try { $j = Get-Content -LiteralPath $pj -Raw -Encoding utf8 | ConvertFrom-Json -ErrorAction Stop }
            catch { Assert-Rovna 'platný JSON' 'neplatný' "plugin $($p.Name): plugin.json" ; continue }
            Assert-Rovna $p.Name $j.name "plugin $($p.Name): name v plugin.json = názov priečinka"
            $zaznam = @($vMarketplace | Where-Object { $_.name -eq $p.Name })
            Assert-Rovna $true ($zaznam.Count -eq 1) "plugin $($p.Name) je v marketplace.json práve raz"
            if ($zaznam.Count -eq 1) { Assert-Rovna "./plugins/$($p.Name)" $zaznam[0].source "plugin $($p.Name): source v marketplace.json" }
        }
        foreach ($z in $vMarketplace) {
            Assert-Rovna $true (Test-Path -LiteralPath (Join-Path $AdresarPluginov "$($z.name)/.claude-plugin/plugin.json")) "marketplace.json: plugin $($z.name) má priečinok s plugin.json"
        }
    },

    { # frontmatter
        foreach ($s in $Skilly) {
            $f = Join-Path $s.FullName 'SKILL.md'
            $id = "$($s.Plugin)/$($s.Name)"
            if (-not (Test-Path -LiteralPath $f)) { Assert-Rovna 'SKILL.md existuje' 'chýba' "skill $id"; continue }
            $h = Get-Frontmatter $f
            if (-not $h) { Assert-Rovna 'frontmatter' 'chýba' "skill $id"; continue }
            Assert-Rovna $s.Name $h['name'] "skill $id`: name = názov priečinka"
            Assert-Rovna $true (-not [string]::IsNullOrWhiteSpace($h['description'])) "skill $id`: description je neprázdny"
            Assert-Rovna $false ("$($h['description'])" -match ': ') "skill $id`: description neobsahuje ': ' (rozbil by YAML hlavičku)"
        }
    },

    { # šablóna profilu v každom plugine
        foreach ($p in $Pluginy) {
            $rel = "plugins/$($p.Name)/skills/zaved-projekt/assets/profil-sablona.md"
            Assert-Rovna $true (Test-Path -LiteralPath (Get-Sablona $p.Name)) "šablóna profilu $rel existuje"
        }
    },

    { # Potrebuje z profilu: sekcie sú v šablóne toho istého pluginu
        foreach ($s in $Skilly) {
            if ($BezProfilu -contains $s.Name) { continue }
            $sablona = Get-Sablona $s.Plugin
            $sekcie = if (Test-Path -LiteralPath $sablona) { @(Get-Nadpisy2 $sablona) } else { @() }
            $f = Join-Path $s.FullName 'SKILL.md'
            if (-not (Test-Path -LiteralPath $f)) { continue }
            $id = "$($s.Plugin)/$($s.Name)"
            $r = Get-Content -LiteralPath $f -Encoding utf8 | Where-Object { $_ -match '\*\*Potrebuje z profilu:\*\*' } | Select-Object -First 1
            if (-not $r) { Assert-Rovna 'riadok Potrebuje z profilu' 'chýba' "skill $id"; continue }
            $nazvy = ($r -replace '^.*\*\*Potrebuje z profilu:\*\*', '') -split ',' | ForEach-Object { $_.Trim().TrimEnd('.').Trim() } | Where-Object { $_ }
            foreach ($z in $nazvy) {
                Assert-Rovna $true ($sekcie -contains $z) "skill $id`: sekcia '$z' je v šablóne profilu"
            }
        }
    },

    { # skúšobné profily: sekcie šablóny pluginu tester v rovnakom poradí (profily s -bez- v mene sú zámerne neúplné)
        $priecinok = Join-Path $Koren 'tests/skusky/profily'
        $profily = @(Get-ChildItem -LiteralPath $priecinok -Filter '*.md' -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -notlike '*-bez-*' })
        $sablona = Get-Sablona 'tester'
        if ($profily.Count -eq 0) { Assert-Rovna $true $true 'skúšobné profily: žiadny úplný profil na kontrolu'; return }
        if (-not (Test-Path -LiteralPath $sablona)) { Assert-Rovna 'šablóna pluginu tester existuje' 'chýba' 'skúšobné profily sa nedajú porovnať so šablónou'; return }
        $ocakavane = (Get-Nadpisy2 $sablona) -join ' | '
        foreach ($p in $profily) {
            Assert-Rovna $ocakavane ((Get-Nadpisy2 $p.FullName) -join ' | ') "skúšobný profil $($p.Name) má sekcie šablóny v rovnakom poradí"
        }
    },

    { # odkazy v SKILL.md a .ps1 pluginov: ostávajú v plugins/<plugin>/ a ukazujú na existujúcu cestu
        $nahradnaTrieda = '[^\s`)\]"'',;*<>{}|]'
        $vzorOdkazu = "(?:<base>|\`$PSScriptRoot)?[/\\]?(?:\.\.[/\\])+$nahradnaTrieda*|<base>/$nahradnaTrieda+"
        $cieleOdkazov = @(Get-SuboryStruktury | Where-Object {
            $rel = Get-RelCesta $_.FullName
            $rel -like 'plugins/*/*' -and ($_.Name -eq 'SKILL.md' -or $_.Extension -eq '.ps1')
        })
        foreach ($f in $cieleOdkazov) {
            $rel = Get-RelCesta $f.FullName
            $plugin = $rel.Split('/')[1]
            $korenPluginu = Join-Path $AdresarPluginov $plugin
            $skill = if ($rel -match '^plugins/[^/]+/skills/([^/]+)/') { Join-Path $AdresarPluginov "$plugin/skills/$($Matches[1])" } else { $f.DirectoryName }
            $zaklad = if ($f.Name -eq 'SKILL.md') { $skill } else { $f.DirectoryName }
            $text = Get-Content -LiteralPath $f.FullName -Raw -Encoding utf8
            $odkazy = [regex]::Matches($text, $vzorOdkazu) | ForEach-Object { $_.Value.TrimEnd('.', ':') } | Sort-Object -Unique
            foreach ($o in $odkazy) {
                if ($o.StartsWith('<base>')) { $kde = $skill; $zvysok = $o.Substring(6) }
                elseif ($o.StartsWith('$PSScriptRoot')) { $kde = $f.DirectoryName; $zvysok = $o.Substring(13) }
                else { $kde = $zaklad; $zvysok = $o }
                $plna = [IO.Path]::GetFullPath((Join-Path $kde $zvysok.TrimStart('/', '\')))
                $vRamci = -not ([IO.Path]::GetRelativePath($korenPluginu, $plna) -match '^\.\.([/\\]|$)')
                Over 'odkazy' $rel $vRamci "odkaz mimo pluginu $plugin`: $rel -> $o"
                if ($vRamci) { Over 'odkazy' $rel (Test-Path -LiteralPath $plna) "odkaz na neexistujúcu cestu: $rel -> $o" }
            }
        }
        # relatívne cesty bez predpony v SKILL.md (adaptery/, assets/, frameworky/, scripts/) vzhľadom na priečinok skillu
        foreach ($s in $Skilly) {
            $f = Join-Path $s.FullName 'SKILL.md'
            if (-not (Test-Path -LiteralPath $f)) { continue }
            $rel = Get-RelCesta $f
            $text = Get-Content -LiteralPath $f -Raw -Encoding utf8
            $cesty = [regex]::Matches($text, '(?<![\w./<>-])(?:adaptery|assets|frameworky|scripts)/[^\s`)\]"'',;*<>{}|]+') |
                ForEach-Object { $_.Value.TrimEnd('.', ':') } | Sort-Object -Unique
            foreach ($c in $cesty) {
                Over 'odkazy' $rel (Test-Path -LiteralPath (Join-Path $s.FullName $c)) "skill $($s.Plugin)/$($s.Name): cesta $c existuje"
            }
        }
    },

    { # odkazy v dokumentoch: *.md v koreni repa a priklady/*/README.md; súbor aj kotva musia existovať
        $dokumenty = @(Get-SuboryStruktury | Where-Object {
            $rel = Get-RelCesta $_.FullName
            $_.Extension -eq '.md' -and ($rel -notlike '*/*' -or $rel -like 'priklady/*/README.md')
        })
        # kotvy nadpisov podľa pravidiel GitHubu; duplicitné nadpisy dostanú -1, -2
        function Get-KotvaGitHub([string]$Nadpis) {
            $k = $Nadpis.ToLowerInvariant().Replace('`', '')
            $k = [regex]::Replace($k, '[^\p{L}\p{N} _-]', '')
            $k.Replace(' ', '-')
        }
        $kotvyCache = @{}
        function Get-KotvyDokumentu([string]$Cesta) {
            if ($kotvyCache.ContainsKey($Cesta)) { return $kotvyCache[$Cesta] }
            $videne = @{}; $kotvy = New-Object System.Collections.Generic.HashSet[string]
            foreach ($r in (Get-TextBezKodu $Cesta)) {
                if ($r -match '^ {0,3}#{1,6}\s+(.+?)\s*#*\s*$') {
                    $z = Get-KotvaGitHub $Matches[1]
                    if ($videne.ContainsKey($z)) { $videne[$z]++; [void]$kotvy.Add("$z-$($videne[$z])") }
                    else { $videne[$z] = 0; [void]$kotvy.Add($z) }
                }
            }
            $kotvyCache[$Cesta] = $kotvy
            $kotvy
        }
        foreach ($f in $dokumenty) {
            $rel = Get-RelCesta $f.FullName
            $text = (Get-TextBezKodu $f.FullName) -join "`n"
            $text = [regex]::Replace($text, '`[^`\n]+`', 'x')   # úryvok kódu sa nekontroluje, ale text odkazu ostane
            foreach ($m in [regex]::Matches($text, '\]\(\s*<?([^)\s>]+)>?(?:\s+"[^"]*")?\s*\)')) {
                $cil = $m.Groups[1].Value
                if ($cil -match '^(?:[a-zA-Z][a-zA-Z0-9+.-]*:|//)') { continue }   # http(s), mailto a iné schémy
                $cesta, $kotva = ($cil -split '#', 2) + @($null) | Select-Object -First 2
                $cestaDekod = [uri]::UnescapeDataString($cesta)
                if ($cestaDekod) {
                    $plna = [IO.Path]::GetFullPath((Join-Path $f.DirectoryName $cestaDekod))
                    $existuje = Test-Path -LiteralPath $plna
                    Over 'odkazy' $rel $existuje "odkaz na neexistujúci súbor: $rel -> $cil"
                    if (-not $existuje) { continue }
                } else { $plna = $f.FullName }
                if ($kotva -and $plna -like '*.md' -and (Test-Path -LiteralPath $plna -PathType Leaf)) {
                    $hladana = [uri]::UnescapeDataString($kotva).ToLowerInvariant()
                    Over 'odkazy' $rel ((Get-KotvyDokumentu $plna).Contains($hladana)) "odkaz na neexistujúcu kotvu: $rel -> $($cesta)#$kotva"
                }
            }
        }
        # cvičné projekty v priklady/ sú obyčajné súbory: bez vlastného .claude/ a .git/
        $priklady = Join-Path $Koren 'priklady'
        if (Test-Path -LiteralPath $priklady) {
            foreach ($p in Get-ChildItem -LiteralPath $priklady -Directory) {
                foreach ($zakazany in '.claude', '.git') {
                    $cesta = Join-Path $p.FullName $zakazany
                    $rel = Get-RelCesta $cesta
                    Over 'odkazy' $rel (-not (Test-Path -LiteralPath $cesta)) "cvičný projekt obsahuje $zakazany`: $rel"
                }
            }
        }
    },

    { # obrázky: každý obrazky/*.svg je odkázaný z md v koreni repa, má <title> a nič nenačítava (skript, rastrový obrázok, adresa mimo repa)
        $obrazky = @(Get-SuboryRepa | Where-Object { (Get-RelCesta $_.FullName) -like 'obrazky/*.svg' })
        if ($obrazky.Count -gt 0) {
            # text všetkých md z koreňa repa bez blokov kódu; odkaz v bloku kódu sa neráta
            $textMd = (@(Get-SuboryRepa | Where-Object { $_.Extension -eq '.md' -and (Get-RelCesta $_.FullName) -notlike '*/*' }) |
                ForEach-Object { (Get-TextBezKodu $_.FullName) -join "`n" }) -join "`n"
            foreach ($o in $obrazky) {
                $rel = Get-RelCesta $o.FullName
                $obsah = [string](Get-Content -LiteralPath $o.FullName -Raw -Encoding utf8)   # prázdny súbor = prázdny text
                $odkazany = $textMd.Contains("]($rel")
                Assert-Rovna $true $odkazany "obrázok $rel je odkázaný z md v koreni repa"
                Assert-Rovna $true ($obsah -match '<title[\s>]') "obrázok $rel má <title>"
                Assert-Rovna $false ($obsah -match '<script[\s>/]') "obrázok $rel neobsahuje <script>"
                Assert-Rovna $false ($obsah -match '<image[\s>/]') "obrázok $rel neobsahuje <image>"
                # deklarácia menného priestoru (xmlns="…", xmlns:xlink="…") adresu obsahuje, ale nič nenačítava
                $bezXmlns = [regex]::Replace($obsah, '\bxmlns(?::[\w.-]+)?\s*=\s*("[^"]*"|''[^'']*'')', '')
                # vonkajší odkaz: adresa so schémou, url() mimo #…, href mimo #…
                $von = $bezXmlns -match '://' -or $bezXmlns -match 'url\((?!\s*["'']?#)' -or $bezXmlns -match '\bhref\s*=(?!\s*["'']?#)'
                Assert-Rovna $false $von "obrázok $rel neodkazuje mimo repa"
            }
        }
    },

    { # kópie spoločných skriptov sú zhodné: najdi-profil.ps1 naprieč pluginmi (hash súboru)
        $kopie = @(Get-SuboryStruktury | Where-Object { $_.Name -eq 'najdi-profil.ps1' -and (Get-RelCesta $_.FullName) -like 'plugins/*' })
        $hashe = @($kopie | ForEach-Object { [pscustomobject]@{ Rel = Get-RelCesta $_.FullName; Hash = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash } })
        $rozne = @($hashe.Hash | Sort-Object -Unique).Count
        $vypis = ($hashe | ForEach-Object { "$($_.Rel) [$($_.Hash.Substring(0, 8))]" }) -join '; '
        Assert-Rovna $true ($rozne -le 1) "kópie najdi-profil.ps1 sú zhodné ($($hashe.Count) súborov; rozdiel medzi: $vypis)"
    },

    { # kópie medzi pluginmi tester a tester-rest sú zhodné: zbal-session (SKILL.md, scripts/*) a hooks/*; chýbajúca kópia je chyba
        $dvojica = @('tester', 'tester-rest')
        if (@($Pluginy | Where-Object { $_.Name -in $dvojica }).Count -lt 2) { return }   # nie je s čím porovnávať (napr. strom bez oboch pluginov)
        $strazene = 'skills/zbal-session/SKILL.md', 'skills/zbal-session/scripts/*', 'hooks/*'
        $rel = @(foreach ($f in Get-SuboryStruktury) {
            $r = Get-RelCesta $f.FullName
            foreach ($p in $dvojica) {
                if ($r -like "plugins/$p/*") {
                    $v = $r.Substring("plugins/$p/".Length)
                    if ($strazene | Where-Object { $v -like $_ }) { $v }
                }
            }
        }) | Sort-Object -Unique
        Assert-Rovna $true ($rel.Count -gt 0) 'kópie zbal-session a hooks: v pluginoch tester a tester-rest je čo porovnať'
        foreach ($v in $rel) {
            $hashe = @(foreach ($p in $dvojica) {
                $cesta = Join-Path $Koren "plugins/$p/$v"
                [pscustomobject]@{
                    Rel  = "plugins/$p/$v"
                    Hash = $(if (Test-Path -LiteralPath $cesta -PathType Leaf) { (Get-FileHash -LiteralPath $cesta -Algorithm SHA256).Hash.Substring(0, 8) } else { 'chýba' })
                }
            })
            $rozne = @($hashe.Hash | Sort-Object -Unique).Count
            $vypis = ($hashe | ForEach-Object { "$($_.Rel) [$($_.Hash)]" }) -join '; '
            Assert-Rovna $true ($rozne -le 1) "kópie $v sú zhodné ($($hashe.Count) súborov; rozdiel medzi: $vypis)"
        }
    },

    { # .ps1: parsovanie, dátový adresár systému len vo funkcii Get-AdresarDat, zhodné telo spoločných funkcií
        $ps1 = @(Get-SuboryStruktury | Where-Object Extension -eq '.ps1')
        $spolocne = 'Get-AdresarDat', 'Skry-Tajomstva'
        $tela = @{}; foreach ($s in $spolocne) { $tela[$s] = @{} }
        foreach ($p in $ps1) {
            $rel = Get-RelCesta $p.FullName
            $chyby = $null; $tokeny = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($p.FullName, [ref]$tokeny, [ref]$chyby)
            Assert-Rovna 0 $chyby.Count "$rel sa dá sparsovať"
            if ($chyby.Count -gt 0) { continue }
            $funkcie = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)
            foreach ($s in $spolocne) {
                $x = $funkcie | Where-Object Name -eq $s | Select-Object -First 1
                if ($x) { $tela[$s][$rel] = ($x.Extent.Text -replace '\s+', ' ').Trim() }
            }
            $fn = $funkcie | Where-Object Name -eq 'Get-AdresarDat' | Select-Object -First 1
            $text = Get-Content -LiteralPath $p.FullName -Raw -Encoding utf8
            $zle = 0
            foreach ($m in [regex]::Matches($text, $ZakazanaPremenna, 'IgnoreCase')) {
                $vnutri = $fn -and $m.Index -ge $fn.Extent.StartOffset -and $m.Index -lt $fn.Extent.EndOffset
                if (-not $vnutri) { $zle++ }
            }
            Assert-Rovna 0 $zle "$rel nepoužíva dátový adresár systému mimo funkcie Get-AdresarDat"
        }
        foreach ($s in $spolocne) {
            $rozne = @($tela[$s].Values | Sort-Object -Unique -CaseSensitive).Count
            $vypis = ($tela[$s].Keys | Sort-Object) -join ', '
            Assert-Rovna $true ($rozne -le 1) "telo $s je vo všetkých skriptoch zhodné ($($tela[$s].Count) skriptov: $vypis)"
        }
    },

    { # premenné prostredia v .ps1 pluginov: len pevný zoznam mien a systémové premenné (šablóny vlastny-plugin/assets nie)
        $povolene = @('JIRA_SITE', 'JIRA_EMAIL', 'JIRA_API_TOKEN', 'GITLAB_TOKEN', 'GITLAB_ACCESS_TOKEN', 'OAUTH_TOKEN', 'GITLAB_HOST', 'GRAFANA_URL', 'GRAFANA_LOKI_UID',
            'GRAFANA_TOKEN', 'GRAFANA_SESSION', 'TEST_PROFIL', 'ZAPISY_DIR', 'SKILLY_KONFIG', 'SKILLY_DATA_DIR',
            # systémové premenné a premenné, ktoré nastavuje Claude Code (meno dátového adresára po častiach, kontrola nižšie ho inak hlási)
            ('LOCAL' + 'APPDATA'), 'XDG_DATA_HOME', 'HOME', 'TEMP', 'TMP', 'CLAUDE_CONFIG_DIR', 'CLAUDE_PLUGIN_ROOT', 'CLAUDE_CODE_SESSION_ID')
        $ps1 = @(Get-SuboryStruktury | Where-Object { $_.Extension -eq '.ps1' -and (Get-RelCesta $_.FullName) -like 'plugins/*' -and
                (Get-RelCesta $_.FullName) -notlike 'plugins/*/skills/vlastny-plugin/assets/*' })
        foreach ($p in $ps1) {
            $rel = Get-RelCesta $p.FullName
            $text = Get-Content -LiteralPath $p.FullName -Raw -Encoding utf8
            # priame čítanie ($env:X, GetEnvironmentVariable('X')) aj mená v reťazcoch, ktoré sa čítajú nepriamo (napr. $PremennaTokenu = 'X_TOKEN')
            $mena = @([regex]::Matches($text, '\$env:([A-Za-z_][A-Za-z0-9_]*)') | ForEach-Object { $_.Groups[1].Value }) +
                @([regex]::Matches($text, 'GetEnvironmentVariable\(\s*[''"]([A-Za-z_][A-Za-z0-9_]*)[''"]') | ForEach-Object { $_.Groups[1].Value }) +
                @([regex]::Matches($text, '[''"]([A-Z][A-Z0-9]*(?:_[A-Z0-9]+)*_(?:URL|TOKEN|HOST|SITE|EMAIL|SESSION|UID|KEY))[''"]') | ForEach-Object { $_.Groups[1].Value })
            $cudzie = @($mena | Sort-Object -Unique | Where-Object { $_ -notin $povolene })
            Over 'premenne' $rel ($cudzie.Count -eq 0) "$rel číta len premenné prostredia z pevného zoznamu" "mimo zoznamu: $($cudzie -join ', ')"
        }
    },

    { # tvary, ktoré do repa nepatria: len plugins/ a tests/skusky/, bez rozlišovania veľkosti písmen; samotný zoznam sa preskakuje
        if (-not (Test-Path -LiteralPath $Tvary)) {
            if ($TvaryZadane) { Assert-Rovna 'zoznam tvarov existuje' 'chýba' "zoznam tvarov zadaný cez -Tvary ($Tvary)" }
            else { Write-Host "PRESKOČENÉ tvary, ktoré do repa nepatria: zoznam $Tvary neexistuje (má ho len správca repa, nie je to chyba)" }
            return
        }
        $zoznamTvarov = @(Get-Content -LiteralPath $Tvary -Encoding utf8)   # hodnoty sa nevypisujú, len číslo riadku
        Assert-Rovna $true (@($zoznamTvarov | Where-Object { $_.Trim() -and -not $_.Trim().StartsWith('#') }).Count -gt 0) 'zoznam tvarov obsahuje aspoň jeden tvar'
        $sam = (Resolve-Path -LiteralPath $Tvary).Path
        $hit = 0
        foreach ($f in Get-SuboryStruktury) {
            $rel = Get-RelCesta $f.FullName
            if (-not ($rel -like 'plugins/*' -or $rel -like 'tests/skusky/*')) { continue }
            if ($f.FullName -eq $sam) { continue }
            $text = try { [IO.File]::ReadAllText($f.FullName) } catch { '' }
            $text = $text -replace '\\', '/'
            for ($i = 0; $i -lt $zoznamTvarov.Count; $i++) {
                $t = $zoznamTvarov[$i].Trim()
                if (-not $t -or $t.StartsWith('#')) { continue }
                if ($text.IndexOf($t, [StringComparison]::OrdinalIgnoreCase) -ge 0) {
                    if (Test-Vyniatok 'tvary' $rel) { Write-Host "VÝNIMKA (tvary, $rel): zoznam tvarov riadok $($i + 1)" }
                    else { Assert-Rovna 'bez tvaru zo zoznamu' "zoznam tvarov riadok $($i + 1)" "tvar, ktorý do repa nepatrí: $rel"; $hit++ }
                }
            }
        }
        Assert-Rovna 0 $hit 'plugins/ a tests/skusky/ neobsahujú tvary, ktoré do repa nepatria'
    },

    { # zakázané reťazce vo všetkých súboroch repa (aj docs/); hodnoty sa nikdy nevypisujú, len súbor a číslo riadku zoznamu
        if (-not (Test-Path -LiteralPath $Zoznam)) { Assert-Rovna 'zoznam existuje' 'chýba' 'zoznam zakázaných reťazcov (chýbajúci zoznam je chyba)'; return }
        $vzory = @(Get-Content -LiteralPath $Zoznam -Encoding utf8)
        $neprazdne = @($vzory | Where-Object { $_.Trim() }).Count
        Assert-Rovna $true ($neprazdne -gt 0) 'zoznam zakázaných reťazcov obsahuje aspoň jeden neprázdny reťazec (prázdny zoznam je chyba)'
        $hit = 0
        foreach ($f in Get-SuboryRepa) {
            $rel = Get-RelCesta $f.FullName
            $text = try { [IO.File]::ReadAllText($f.FullName) } catch { '' }
            for ($i = 0; $i -lt $vzory.Count; $i++) {
                $v = $vzory[$i].Trim()
                if (-not $v) { continue }
                if ($text.IndexOf($v, [StringComparison]::OrdinalIgnoreCase) -ge 0 -or $rel.IndexOf($v, [StringComparison]::OrdinalIgnoreCase) -ge 0) {
                    # zakázaný reťazec môže byť aj v mene súboru, preto sa v hlásení maskuje
                    $zobraz = $rel
                    foreach ($m in $vzory) { if ($m.Trim()) { $zobraz = [regex]::Replace($zobraz, [regex]::Escape($m.Trim()), '****', 'IgnoreCase') } }
                    if (Test-Vyniatok 'zakazane' $rel) { Write-Host "VÝNIMKA (zakazane, $zobraz): zoznam riadok $($i + 1)" }
                    else { Assert-Rovna 'bez zakázaného reťazca' "zoznam riadok $($i + 1)" "zakázané reťazce: $zobraz"; $hit++ }
                }
            }
        }
        Assert-Rovna 0 $hit 'repo neobsahuje zakázané reťazce'
    }
)
