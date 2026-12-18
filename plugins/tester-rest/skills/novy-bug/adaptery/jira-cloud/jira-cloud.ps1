<#
  Adaptér jira-cloud: bug tracker Jira Cloud (REST). Spúšťa sa cez pwsh 7.
  Popis a komentáre sa čítajú a píšu cez REST v2 ako wiki markup (pravidlá sú v format-wiki.md vedľa skriptu).
  Hľadanie a metadáta polí idú cez v3, lebo v2 ani v3 už nemajú starý endpoint /search (vracia 410);
  použitý je nový POST /rest/api/3/search/jql.

  POUŽITIE
     pwsh -File jira-cloud.ps1 najdi <text> [-Projekt <KĽÚČ>] [-Komponent <názov>] [-Dni <n>] [-Limit <n>]
     pwsh -File jira-cloud.ps1 najdi -Jql "<vlastný dotaz JQL>" [-Limit <n>]
         zoznam kandidátov na duplicitu: kľúč, stav, typ, priorita, zmenené, názov. Nič nezapisuje.
     pwsh -File jira-cloud.ps1 precitaj <ID> [<ID> ...] [-Komentare] [-BezKodu]
         tiket: polia, väzby, počet komentárov (posledný skrátene) a popis; -Komentare vypíše všetky komentáre,
         -BezKodu nahradí bloky {code}/{noformat} počtom riadkov. Riadok "zmenené:" je hodnota pre -Ocakavane.
     pwsh -File jira-cloud.ps1 polia <projekt> <typ>
         povinné polia pri zakladaní tiketu daného typu a ich povolené hodnoty (zo živej Jiry).
     pwsh -File jira-cloud.ps1 zapis <ID alebo novy> <súbor> [prepínače]
         zápis po súhlase testera. Bez -Potvrdene sa len skontroluje text a ukáže plán (NANEČISTO, na server nejde nič).
         S -Potvrdene: záloha pôvodného stavu, zápis, spätné načítanie a porovnanie. Nezhoda = exit 3 s hláškou.
           zapis SHOP-12 popis.txt -Potvrdene [-Ocakavane <zmenené>] [-Nazov <názov>]   súbor = nový popis
           zapis SHOP-12 komentar.txt -Komentar -Potvrdene                               súbor = nový komentár
           zapis novy popis.txt -Projekt SHOP -Nazov <názov> -Komponenty A,B [-Typ Bug] [-Priorita <meno>]
                                [-Label <štítok>[,<štítok>]] [-Parent <KĽÚČ>] [-PoliaJson polia.json] -Potvrdene   nový tiket
         -PoliaJson: súbor UTF-8 s objektom polí v tvare Jira REST v2 (voliteľne obalený v {"fields": {...}}), napríklad
         {"versions": [{"name": "1.4.0"}], "customfield_10040": {"value": "test"}}. Slúži na povinné polia projektu, ktoré
         adaptér nepozná (akcia polia ich vypíše); Jira ich pri založení vyžaduje. Pole zadané aj prepínačom je chyba (exit 1).
         Čiarkou oddelený zoznam v -Komponenty a -Label sa rozdelí aj pri spustení cez pwsh -File (tam by ostal jedným textom).
         Súbor je UTF-8, wiki markup. -Ocakavane: ak sa tiket od posledného čítania zmenil, nezapíše sa nič.
     pwsh -File jira-cloud.ps1 -Kontrola
         bez sieťového volania overí nastavenie; potom jedno čítacie volanie (prihlásenie). Hodnoty nevypíše.

  NASTAVENIE (premenné prostredia, nastavuje tester vo svojom termináli)
     JIRA_SITE          adresa Jira (napríklad https://<firma>.atlassian.net); musí byť https, http len pre localhost a 127.0.0.1
     JIRA_EMAIL         e-mail účtu, ku ktorému patrí API token
     JIRA_API_TOKEN     token; bez neho sa použije uložená session (Get-AdresarDat 'jira-cloud' / session.txt)
  Token ani session sa nikdy nevypisujú; všetko na výstupe a na disku prejde cez Skry-Tajomstva.
  Jira Cloud chce prihlásenie Basic (e-mail:token); Bearer by vrátil 403.

  ZÁLOHY: pred každým zápisom do existujúceho tiketu sa uložia polia tiketu do Get-AdresarDat 'jira-zalohy'
  ako <KĽÚČ>_<rrrrMMdd_HHmmss>.json. Zálohy prešli cez Skry-Tajomstva, takže hodnoty podobné tajomstvu sú v nich ****.

  Kódy ukončenia: 0 v poriadku, 1 chýba vstup alebo nastavenie (aj text, ktorý by Jira rozbila: nič sa nezapíše),
  2 prihlásenie odmietnuté (HTTP 401 alebo 403; nikdy "tiket neexistuje"), 3 nástroj nedostupný alebo dotaz zlyhal
  (aj tiket neexistuje, tiket sa od čítania zmenil, spätné načítanie sa líši od súboru), 4 akcia nie je implementovaná.
#>
param(
    [Parameter(Position = 0)][string]$Akcia,
    [Parameter(Position = 1, ValueFromRemainingArguments = $true)][string[]]$Zvysok,
    [string]$Projekt,
    [string]$Typ = 'Bug',
    [string]$Komponent,
    [int]$Dni = 0,
    [int]$Limit = 25,
    [string]$Jql,
    [string]$Nazov,
    [string[]]$Komponenty,
    [string]$Priorita,
    [string[]]$Label,
    [string]$PoliaJson,
    [string]$Parent,
    [string]$Ocakavane,
    [switch]$Komentare,
    [switch]$BezKodu,
    [switch]$Komentar,
    [switch]$Potvrdene,
    [switch]$Kontrola
)
$ErrorActionPreference = 'Stop'
# pwsh -File neparsuje čiarku v hodnote ako pole (-Komponenty A,B príde ako jeden text "A,B"): rozdel ju sám.
$Komponenty = @(@($Komponenty) | ForEach-Object { "$_" -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
$Label = @(@($Label) | ForEach-Object { "$_" -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
try { [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new() } catch { }

$Nastroj = 'jira-cloud'
$PremenneNastavenia = @('JIRA_SITE', 'JIRA_EMAIL')
$PremennaTokenu = 'JIRA_API_TOKEN'
$PovoleneAkcie = @('najdi', 'precitaj', 'polia', 'zapis')

# Dátový adresár aplikácie. Kópia tejto funkcie je v každom skripte, ktorý ukladá dáta
# (skilly sa inštalujú po jednom); telo musí ostať identické, tests/kontrola.ps1 to porovnáva.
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

function Koniec([int]$Kod, [string]$Sprava) {
    [Console]::Error.WriteLine((Skry-Tajomstva $Sprava))
    exit $Kod
}

function Write-Vystup([string]$Text) { Write-Output (Skry-Tajomstva $Text) }

# Adresa nástroja: https, bez mena a hesla; http len na vlastnom počítači. Inak by token alebo cookie šli sieťou nešifrovane.
function Test-Adresa([string]$Adresa) {
    $u = $null
    if (-not [uri]::TryCreate($Adresa, [UriKind]::Absolute, [ref]$u) -or $u.UserInfo) { return $false }
    $u.Scheme -ceq 'https' -or ($u.Scheme -ceq 'http' -and $u.Host -in 'localhost', '127.0.0.1')
}

# Token z premennej, inak uložená session. Hodnota sa nikdy nevypisuje.
function Get-Token {
    $t = [Environment]::GetEnvironmentVariable($PremennaTokenu)
    if ($t) { return $t }
    $subor = Join-Path (Get-AdresarDat $Nastroj) 'session.txt'
    if (Test-Path -LiteralPath $subor) { return (Get-Content -LiteralPath $subor -Raw -Encoding utf8).Trim() }
    $null
}

# ---- nastavenie ----
$chybajuce = @($PremenneNastavenia | Where-Object { -not [Environment]::GetEnvironmentVariable($_) })
$script:Token = Get-Token
$script:Tajne = @($script:Token)
if (-not $script:Token) { $chybajuce += "$PremennaTokenu (alebo uložená session)" }
if ($chybajuce.Count -gt 0) {
    Koniec 1 "Chýba nastavenie adaptéra ${Nastroj}: $($chybajuce -join ', '). Nastav premenné vo svojom termináli; hodnoty do chatu nepíš."
}
$Zaklad = ([Environment]::GetEnvironmentVariable($PremenneNastavenia[0])).TrimEnd('/')
if (-not (Test-Adresa $Zaklad)) { Koniec 1 "$($PremenneNastavenia[0]): adresa musí byť https:// (http:// len pre localhost a 127.0.0.1) a bez mena a hesla. Oprav premennú vo svojom termináli." }
$Email = [Environment]::GetEnvironmentVariable($PremenneNastavenia[1])
# Jira Cloud: Basic s e-mailom a tokenom. Hodnota hlavičky sa nikdy nevypisuje (Skry-Tajomstva ju maskuje).
$script:Basic = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("${Email}:$($script:Token)"))
$script:Tajne += $script:Basic

$script:MaDateKind = (Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')

# Čas z Jiry ako text (pwsh bez -DateKind vráti DateTime).
function Get-Cas($V) { if ($V -is [datetime]) { $V.ToString('yyyy-MM-ddTHH:mm:ss.fffzzz') } else { [string]$V } }

function Skrat([string]$Text, [int]$Max) {
    if ($Text -and $Text.Length -gt $Max) { return $Text.Substring(0, $Max) + " …[orezané $($Text.Length - $Max) znakov]" }
    $Text
}

# Jedno volanie Jiry. 401 a 403 = prihlásenie odmietnuté (exit 2), iná chyba = exit 3.
# -Nenajdene: pri HTTP 404 vráti $null a rozhodne volajúci (inak je 404 chyba, exit 3).
function Invoke-Nastroj([string]$Cesta, [string]$Metoda = 'GET', $Telo = $null, [switch]$Nenajdene) {
    $hlavicky = @{ Authorization = "Basic $($script:Basic)"; Accept = 'application/json' }
    try {
        $p = @{ Uri = "$Zaklad$Cesta"; Method = $Metoda; Headers = $hlavicky; TimeoutSec = 30 }
        if ($null -ne $Telo) {
            $p.ContentType = 'application/json; charset=utf-8'
            $p.Body = [Text.Encoding]::UTF8.GetBytes(($Telo | ConvertTo-Json -Depth 20 -Compress))
        }
        $odp = Invoke-WebRequest @p
        if (-not $odp.Content) { return $null }
        # Dátumy ostávajú textom: inak by ich ConvertFrom-Json zmenil na DateTime a -Ocakavane by sa nezhodlo.
        if ($script:MaDateKind) { return ($odp.Content | ConvertFrom-Json -DateKind String) }
        $odp.Content | ConvertFrom-Json
    }
    catch {
        $kod = $null
        if ($_.Exception.Response) { $kod = [int]$_.Exception.Response.StatusCode }
        if ($kod -in 401, 403) { Koniec 2 "Prihlásenie odmietnuté (HTTP $kod) pre $Nastroj. Over $PremennaTokenu a $($PremenneNastavenia[1]) vo svojom termináli." }
        if ($kod -eq 404 -and $Nenajdene) { return $null }
        $detail = if ($_.ErrorDetails.Message) { ' ' + (Skrat ($_.ErrorDetails.Message -replace '\s+', ' ') 400) } else { '' }
        if ($kod -eq 400 -and $_.ErrorDetails.Message) {
            # Jira vráti {"errors":{"<pole>":"<text>"}}: vypíš, ktoré pole odmietla
            $podrobnosti = $null
            try {
                $j = $_.ErrorDetails.Message | ConvertFrom-Json
                $podrobnosti = @(@($j.errors.PSObject.Properties) | ForEach-Object { "$($_.Name): $($_.Value)" }) + @(@($j.errorMessages) | Where-Object { $_ })
            } catch { }
            if ($podrobnosti) { Koniec 3 "Jira odmietla požiadavku (HTTP 400, $Metoda $Cesta). Pole: $($podrobnosti -join '; ')" }
        }
        if ($kod) { Koniec 3 "Volanie $Nastroj zlyhalo (HTTP $kod, $Metoda $Cesta):$detail" }
        Koniec 3 "Volanie $Nastroj zlyhalo, server nie je dostupný ($Metoda $Cesta): $($_.Exception.Message)"
    }
}

if ($Kontrola) {
    [void](Invoke-Nastroj '/rest/api/2/myself')
    Write-Vystup "Nastavenie adaptéra $Nastroj je úplné ($(@($PremenneNastavenia) + $PremennaTokenu -join ', ')) a prihlásenie funguje."
    exit 0
}

# ---- pomocné ----
$utf8 = [Text.UTF8Encoding]::new($false)
$vzorKluc = '^[A-Za-z][A-Za-z0-9_]*-\d+$'
$vzorProjekt = '^[A-Za-z][A-Za-z0-9_]*$'

function Test-Kluc([string]$Kluc) {
    if ($Kluc -notmatch $vzorKluc) { Koniec 1 "'$Kluc' nie je kľúč tiketu (tvar PROJEKT-123)." }
}

function Get-TextSuboru([string]$Subor) {
    if (-not $Subor) { Koniec 1 'Chýba súbor s textom (UTF-8, wiki markup).' }
    if (-not (Test-Path -LiteralPath $Subor -PathType Leaf)) { Koniec 1 "Súbor '$Subor' neexistuje." }
    [IO.File]::ReadAllText((Resolve-Path -LiteralPath $Subor).ProviderPath, $utf8)
}

# Polia pre nový tiket zo súboru UTF-8 (-PoliaJson): objekt polí v tvare Jira REST v2, voliteľne obalený v "fields".
function Get-PoliaZoSuboru([string]$Subor) {
    if (-not (Test-Path -LiteralPath $Subor -PathType Leaf)) { Koniec 1 "Súbor -PoliaJson '$Subor' neexistuje." }
    try { $o = [IO.File]::ReadAllText((Resolve-Path -LiteralPath $Subor).ProviderPath, $utf8) | ConvertFrom-Json -AsHashtable }
    catch { Koniec 1 "Súbor -PoliaJson '$Subor' nie je platný JSON: $($_.Exception.Message)" }
    if ($o -isnot [System.Collections.IDictionary]) { Koniec 1 "Súbor -PoliaJson '$Subor' musí obsahovať objekt polí, napríklad {""versions"": [{""name"": ""1.4.0""}]}." }
    if ($o.Count -eq 1 -and $o.Contains('fields') -and $o['fields'] -is [System.Collections.IDictionary]) { $o = $o['fields'] }
    if ($o.Count -eq 0) { Koniec 1 "Súbor -PoliaJson '$Subor' neobsahuje žiadne pole." }
    $o
}

function Get-Nazvy($Pole) { @(@($Pole) | Where-Object { $_ } | ForEach-Object { $_.name }) }

function Get-Tiket([string]$Kluc, [string]$Polia, [switch]$Nenajdene) {
    Invoke-Nastroj "/rest/api/2/issue/${Kluc}?fields=$Polia" -Nenajdene:$Nenajdene
}

# Uloží polia tiketu pred zápisom. Cesta ide do výstupu, aby tester vedel, kde záloha je.
function Save-Zalohu([string]$Kluc, $Polia) {
    $subor = Join-Path (Get-AdresarDat 'jira-zalohy') ("{0}_{1}.json" -f $Kluc, (Get-Date -Format 'yyyyMMdd_HHmmss'))
    [IO.File]::WriteAllText($subor, (Skry-Tajomstva ($Polia | ConvertTo-Json -Depth 20)), $utf8)
    $subor
}

function Normuj([string]$T) { ((($T -replace "`r", '') -split "`n" | ForEach-Object { $_.TrimEnd() }) -join "`n").Trim() }

# Najprv zlý text, potom sieť. Každé pravidlo je tu preto, lebo Jira text pri zápise ticho rozbije
# a spätné načítanie cez v2 to často neukáže (vráti pôvodný wiki text). Podrobnosti: format-wiki.md.
function Test-Text([string]$T, [string]$Co, [string]$PrefixProjektu) {
    if (-not $T -or -not $T.Trim()) { Koniec 1 "$Co je prázdny. Nič som nezapísal (prázdny popis by zmazal celý popis tiketu)." }
    $znacka = '(?<!\{)\{(noformat|code)(:[^}]*)?\}(?!\})'
    $riadky = ($T -replace "`r", '') -split "`n"; $blok = $false; $zle = @(); $makra = @()
    for ($i = 0; $i -lt $riadky.Count; $i++) {
        $r = $riadky[$i]
        if (-not $blok -and ($r -replace '\{noformat\}.*?\{noformat\}', '') -match '\{\{(code|noformat|quote|panel|color|anchor)(?=[:}])') { $makra += "  riadok $($i + 1): $r" }
        if ($r -match $znacka) {
            if (([regex]::Matches($r, $znacka)).Count % 2) { $blok = -not $blok }
            continue
        }
        if (-not $blok -and $i -gt 0 -and $r -match '^h[1-6]\.\s' -and $riadky[$i - 1].Trim()) { $zle += "  riadok $($i + 1): $r" }
    }
    if ($makra) { Koniec 1 "$Co má v {{…}} názov makra (code, noformat, quote, panel, color, anchor): Jira z neho urobí makro a rozbije text. Píš hodnotu ako v údajoch, napríklad {{`"code`": 0}}. Nič som nezapísal:`n$($makra -join "`n")" }
    if ($zle) { Koniec 1 "$Co má nadpis bez prázdneho riadku nad sebou: Jira by ho prilepila k predošlému bloku. Nič som nezapísal:`n$($zle -join "`n")" }
    if ($PrefixProjektu) {
        # Holý kľúč tiketu Jira Cloud zobrazí ako kartu s celým názvom cudzieho tiketu. Odkaz má byť len pod číslom.
        $bezOdkazov = $T -replace '\{noformat\}[\s\S]*?\{noformat\}', '' -replace '\{\{[^}]*\}\}', '' -replace '\[[^\]|]*\|[^\]]*\]', ''
        $hole = [regex]::Matches($bezOdkazov, "(?<![\w/-])$([regex]::Escape($PrefixProjektu))-\d+(?!\d)") | ForEach-Object Value | Select-Object -Unique
        if ($hole) { Koniec 1 "$Co má holý kľúč tiketu ($($hole -join ', ')): Jira z neho urobí kartu s celým názvom. Píš [KĽÚČ|$Zaklad/browse/KĽÚČ]. Nič som nezapísal." }
    }
}

# Porovná zapísaný text so spätne načítaným; nezhoda = exit 3 (zápis už prebehol, záloha je na disku).
function Test-Zhodu([string]$Co, [string]$Subor, [string]$Nacitany, [string]$Zaloha) {
    $a = (Normuj $Subor) -split "`n"; $b = (Normuj $Nacitany) -split "`n"
    if (($a -join "`n") -eq ($b -join "`n")) { Write-Vystup "$Co sedí so súborom (spätné načítanie je rovnaké)."; return }
    $i = 0
    while ($i -lt [Math]::Min($a.Count, $b.Count) -and $a[$i] -eq $b[$i]) { $i++ }
    $kde = if ($Zaloha) { " Pôvodný stav je v zálohe $Zaloha." } else { '' }
    Koniec 3 ("Po zápise sa $Co líši od súboru od riadku $($i + 1) (Jira mohla len prepísať markup, napríklad {code} na {noformat}); tiket je už zapísaný.$kde`n  súbor: $(Skrat $(if ($i -lt $a.Count) { $a[$i] }) 200)`n  Jira : $(Skrat $(if ($i -lt $b.Count) { $b[$i] }) 200)")
}

# ---- AKCIE ----
if (-not $Akcia) {
    Koniec 1 "Chýba akcia. Povolené: $($PovoleneAkcie -join ', '). Použitie je v hlavičke skriptu."
}
# Contains porovnáva znak po znaku; -notin by pustil ZAPIS aj text s neviditeľným znakom, teda okolo pravidiel povolení
if (-not $PovoleneAkcie.Contains($Akcia)) {
    Koniec 1 "Neznáma akcia '$Akcia' adaptéra $Nastroj. Povolené: $($PovoleneAkcie -join ', ')."
}
$arg = @($Zvysok | Where-Object { $null -ne $_ -and $_ -ne '' })

switch ($Akcia) {
    'najdi' {
        if ($Projekt -and $Projekt -notmatch $vzorProjekt) { Koniec 1 "-Projekt '$Projekt' nie je kľúč projektu (písmená, čísla, podčiarkovník)." }
        $esc = { param($t) ($t -replace '\\', '\\' -replace '"', '\"') }
        if ($Jql) { $dotaz = $Jql }
        else {
            if ($arg.Count -eq 0) { Koniec 1 'Chýba text na hľadanie: najdi <text> (alebo -Jql "<dotaz>").' }
            $casti = @()
            if ($Projekt) { $casti += "project = $Projekt" }
            $casti += 'text ~ "' + (& $esc ($arg -join ' ')) + '"'
            if ($Komponent) { $casti += 'component = "' + (& $esc $Komponent) + '"' }
            if ($Dni -gt 0) { $casti += "created >= -${Dni}d" }
            $dotaz = ($casti -join ' AND ') + ' ORDER BY updated DESC'
        }
        $telo = @{ jql = $dotaz; maxResults = $Limit; fields = @('summary', 'status', 'issuetype', 'priority', 'components', 'updated') }
        $r = Invoke-Nastroj '/rest/api/3/search/jql' 'POST' $telo
        $nalez = @($r.issues | Where-Object { $_ })
        if ($nalez.Count -eq 0) { Write-Vystup 'Žiadny kandidát. Do popisu napíš, že si hľadal, a podľa čoho.'; break }
        Write-Vystup "Kandidátov: $($nalez.Count)$(if ($r.isLast -eq $false) { ' (je ich viac, zúž dotaz)' })"
        foreach ($i in $nalez) {
            $f = $i.fields
            $kedy = if ($f.updated) { (Get-Cas $f.updated).Substring(0, 10) } else { '-' }
            $komp = if ($f.components) { (Get-Nazvy $f.components) -join ',' } else { '-' }
            Write-Vystup ("{0}  [{1}]  {2}, {3}, zmenené {4}, komponent: {5}  {6}" -f $i.key, $f.status.name, $f.issuetype.name, $f.priority.name, $kedy, $komp, (Skrat $f.summary 300))
        }
        Write-Vystup "Popisy kandidátov: precitaj <ID> (komentáre len na vyžiadanie, -Komentare)."
    }

    'precitaj' {
        if ($arg.Count -eq 0) { Koniec 1 'Chýba ID tiketu: precitaj <ID> [<ID> ...].' }
        foreach ($k in $arg) { Test-Kluc $k }
        $polia = 'summary,status,resolution,issuetype,priority,components,description,issuelinks,comment,updated'
        $nenajdene = @()
        foreach ($k in $arg) {
            $i = Get-Tiket $k $polia -Nenajdene
            if (-not $i) { $nenajdene += $k; Write-Vystup "===== $k  nenájdený (HTTP 404: neexistuje alebo k nemu nemáš prístup)"; continue }
            $f = $i.fields
            $rozl = if ($f.resolution) { " / $($f.resolution.name)" } else { '' }
            $komp = if ($f.components) { (Get-Nazvy $f.components) -join ',' } else { '-' }
            Write-Vystup "===== $k  [$($f.status.name)$rozl]  $($f.issuetype.name), $($f.priority.name), komponent: $komp"
            Write-Vystup "Názov: $(Skrat $f.summary 300)"
            Write-Vystup "zmenené: $(Get-Cas $f.updated)"
            $vazby = foreach ($l in @($f.issuelinks)) {
                if (-not $l) { continue }
                if ($l.outwardIssue) { "$($l.type.outward) $($l.outwardIssue.key)" } else { "$($l.type.inward) $($l.inwardIssue.key)" }
            }
            if ($vazby) { Write-Vystup "Väzby: $($vazby -join '; ')" }
            $kom = @($f.comment.comments | Where-Object { $_ })
            if ($Komentare -and $kom.Count) {
                Write-Vystup "Komentárov: $($kom.Count)"
                foreach ($c in $kom) { Write-Vystup "--- komentár $($c.id) ($($c.created))`n$($c.body)" }
            }
            elseif ($kom.Count) {
                $posl = $kom[-1]
                $zac = Skrat (([string]$posl.body -replace '\s+', ' ').Trim()) 300
                Write-Vystup "Komentárov: $($kom.Count), posledný $($posl.created): $zac"
            }
            else { Write-Vystup 'Komentárov: 0' }
            $popis = [string]$f.description
            if ($BezKodu) {
                $popis = [regex]::Replace($popis, '(?s)\{(code|noformat)[^}]*\}(.*?)\{\1\}', {
                    param($m) "{$($m.Groups[1].Value): $(($m.Groups[2].Value -split "`n").Count) riadkov vynechaných}" })
            }
            Write-Vystup ''
            Write-Vystup $popis
            Write-Vystup ''
        }
        if ($nenajdene.Count) { Koniec 3 "Nenájdené tikety: $($nenajdene -join ', ')." }
    }

    'polia' {
        if ($arg.Count -lt 2) { Koniec 1 'Použitie: polia <projekt> <typ> (napríklad polia SHOP Bug).' }
        $proj = $arg[0]; $typ = $arg[1]
        if ($proj -notmatch $vzorProjekt) { Koniec 1 "'$proj' nie je kľúč projektu." }
        $typy = Invoke-Nastroj "/rest/api/3/issue/createmeta/$proj/issuetypes"
        $zoznam = @(@($typy.issueTypes) + @($typy.values) | Where-Object { $_ })
        $t = $zoznam | Where-Object { $_.name -eq $typ } | Select-Object -First 1
        if (-not $t) { Koniec 1 "Typ '$typ' sa v projekte $proj nenašiel. Dostupné typy: $((Get-Nazvy $zoznam) -join ', ')." }
        $meta = Invoke-Nastroj "/rest/api/3/issue/createmeta/$proj/issuetypes/$($t.id)?maxResults=200"
        $polia = @(@($meta.fields) + @($meta.values) | Where-Object { $_ })
        $povinne = @($polia | Where-Object { $_.required })
        Write-Vystup "Povinné polia pri zakladaní ($proj, $($t.name)):"
        foreach ($p in $povinne) {
            $hodnoty = @(@($p.allowedValues) | Where-Object { $_ } | ForEach-Object { if ($_.name) { $_.name } elseif ($_.value) { $_.value } else { $_.key } })
            $h = if ($hodnoty.Count) { '  hodnoty: ' + (($hodnoty | Select-Object -First 30) -join ', ') + $(if ($hodnoty.Count -gt 30) { " …(+$($hodnoty.Count - 30))" }) } else { '' }
            Write-Vystup "  $($p.fieldId) = $($p.name)$h"
        }
        $volitelne = @($polia | Where-Object { -not $_.required } | ForEach-Object { $_.fieldId })
        if ($volitelne) { Write-Vystup "Voliteľné polia: $($volitelne -join ', ')" }
    }

    'zapis' {
        $novy = $arg.Count -ge 1 -and $arg[0] -in 'novy', 'nový', 'new'
        $subor = if ($arg.Count -ge 2) { $arg[1] } else { $null }
        $kluc = $null
        if (-not $novy) {
            if ($arg.Count -lt 1) { Koniec 1 'Použitie: zapis <ID alebo novy> <súbor> [-Potvrdene].' }
            $kluc = $arg[0]; Test-Kluc $kluc
        }
        $text = Get-TextSuboru $subor
        $prefix = if ($novy) { $Projekt } else { $kluc.Substring(0, $kluc.LastIndexOf('-')) }
        $co = if ($Komentar) { 'Komentár' } else { 'Popis' }
        Test-Text $text $co $prefix

        if ($novy) {
            if ($Komentar) { Koniec 1 'Komentár sa píše do existujúceho tiketu, nie do nového.' }
            if (-not $Projekt -or -not $Nazov -or -not $Komponenty) { Koniec 1 'Nový tiket potrebuje -Projekt, -Nazov a -Komponenty (zisti povinné polia akciou polia).' }
            if ($Projekt -notmatch $vzorProjekt) { Koniec 1 "-Projekt '$Projekt' nie je kľúč projektu." }
            $dalsiePolia = @{}
            if ($PoliaJson) { $dalsiePolia = Get-PoliaZoSuboru $PoliaJson }
        }
        if (-not $Potvrdene) {
            $ciel = if ($novy) { "založenie nového tiketu v $Projekt ($Typ, $Nazov$(if ($dalsiePolia.Count) { '; ďalšie polia z -PoliaJson: ' + (@($dalsiePolia.Keys | Sort-Object) -join ', ') }))" } elseif ($Komentar) { "nový komentár v $kluc" } else { "nový popis tiketu $kluc" }
            Write-Vystup "NANEČISTO: text je v poriadku, nič sa nezapísalo. Plánované: $ciel ($($text.Length) znakov)."
            Write-Vystup 'Po súhlase testera spusti ten istý príkaz s -Potvrdene.'
            break
        }

        if ($novy) {
            $pole = @{ project = @{ key = $Projekt }; issuetype = @{ name = $Typ }; summary = $Nazov; description = $text
                       components = @($Komponenty | ForEach-Object { @{ name = $_ } }) }
            if ($Priorita) { $pole.priority = @{ name = $Priorita } }
            if ($Label) { $pole.labels = @($Label) }
            if ($Parent) { Test-Kluc $Parent; $pole.parent = @{ key = $Parent } }
            foreach ($k in $dalsiePolia.Keys) {
                if ($pole.ContainsKey($k)) { Koniec 1 "Pole '$k' je v -PoliaJson aj medzi prepínačmi adaptéra (project, issuetype, summary, description, components, priority, labels, parent). Nechaj ho len na jednom mieste." }
                $pole[$k] = $dalsiePolia[$k]
            }
            $v = Invoke-Nastroj '/rest/api/2/issue' 'POST' @{ fields = $pole }
            $kluc = $v.key
            Write-Vystup "Založené: $kluc  $Zaklad/browse/$kluc (nový tiket nemal čo zálohovať)."
            $po = Get-Tiket $kluc 'summary,description'
            if ($po.fields.summary -ne $Nazov) { Koniec 3 "Po založení sa názov líši od zadaného: '$(Skrat $po.fields.summary 200)'. Tiket $kluc je založený." }
            Test-Zhodu 'popis' $text ([string]$po.fields.description) $null
            break
        }

        # existujúci tiket: záloha -> zápis -> spätné načítanie -> porovnanie
        $pred = Get-Tiket $kluc 'summary,description,assignee,components,priority,labels,status,comment,updated'
        $zaloha = Save-Zalohu $kluc $pred.fields
        Write-Vystup "Záloha pred zápisom: $zaloha (zmenené $(Get-Cas $pred.fields.updated))."
        if ($Ocakavane -and (Get-Cas $pred.fields.updated) -ne $Ocakavane) {
            Koniec 3 "Tiket $kluc sa od posledného čítania zmenil (čakal som $Ocakavane, je $(Get-Cas $pred.fields.updated)). Nič som nezapísal; prečítaj ho znova."
        }
        if ($Komentar) {
            $k = Invoke-Nastroj "/rest/api/2/issue/$kluc/comment" 'POST' @{ body = $text }
            Write-Vystup "Komentár $($k.id) pridaný do $kluc."
            $po = Invoke-Nastroj "/rest/api/2/issue/$kluc/comment/$($k.id)"
            Test-Zhodu 'komentár' $text ([string]$po.body) $zaloha
            break
        }
        $pole = @{ description = $text }
        if ($Nazov) { $pole.summary = $Nazov }
        if ($Komponenty) { $pole.components = @($Komponenty | ForEach-Object { @{ name = $_ } }) }
        if ($Priorita) { $pole.priority = @{ name = $Priorita } }
        if ($Label) { $pole.labels = @($Label) }
        [void](Invoke-Nastroj "/rest/api/2/issue/$kluc" 'PUT' @{ fields = $pole })
        $po = Get-Tiket $kluc 'summary,description,components,priority,labels,updated'
        if ($Nazov -and $po.fields.summary -ne $Nazov) { Koniec 3 "Názov sa nezapísal: '$(Skrat $po.fields.summary 200)'. Pôvodný stav je v zálohe $zaloha." }
        Write-Vystup "Zapísané do $kluc, zmenené $(Get-Cas $po.fields.updated)."
        Test-Zhodu 'popis' $text ([string]$po.fields.description) $zaloha
        Write-Vystup 'Ešte raz o minútu over v Jire, že sa zmena nepohla (iný používateľ mohol mať tiket otvorený v editore).'
    }

    default { Koniec 4 "Akcia '$Akcia' adaptéra $Nastroj nie je implementovaná." }
}
exit 0
