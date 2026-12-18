<#
  Adaptér <nastroj> (kostra). Spúšťa sa cez pwsh 7.
  Kostra je spustiteľná: overí nastavenie a pri akcii povie, že ešte nie je implementovaná (exit 4).
  Tím dopíše prihlásenie (Invoke-Nastroj) a akcie (časť AKCIE); rozhranie navonok nemení.

  POUŽITIE podľa druhu adaptéra ($Druh)
     logy     pwsh -File <nastroj>.ps1 <identifikátor> [-Od <hodiny alebo čas>] [-Do <hodiny alebo čas>]  # druh: logy
     tracker  pwsh -File <nastroj>.ps1 najdi <text> | precitaj <ID> | polia <projekt> <typ>  # druh: tracker
              pwsh -File <nastroj>.ps1 zapis <ID alebo nový> <súbor> [-Ocakavane <zmenené>] [-Potvrdene]  # druh: tracker
                (bez -Potvrdene len nanečisto: skontroluje text a ukáže plán, na server nejde nič)  # druh: tracker
     ci       pwsh -File <nastroj>.ps1 zoznam | pipeline <ID> | log <job> -Server <host> -Projekt <cesta projektu>  # druh: ci
              (host a cesta projektu idú z profilu projektu, sekcia CI a repozitár, nie z premennej ani z hádania)  # druh: ci
     všetky   pwsh -File <nastroj>.ps1 -Kontrola        (overí nastavenie bez siete; hodnoty nevypíše)
  Riadky a parametre so značkou druhu kopiruj.ps1 vynechá, ak patria inému druhu.  # druh: zdroj

  NASTAVENIE (premenné prostredia, nastavuje tester vo svojom termináli)
     <NASTROJ>_URL      základná adresa nástroja
                        musí byť https, http len pre localhost a 127.0.0.1  # druh: logy
                        musí byť https, http len pre localhost a 127.0.0.1  # druh: tracker
                        -Server sa musí zhodovať s týmto hostom, inak sa token nikam nepošle  # druh: ci
     <NASTROJ>_TOKEN    token; bez neho sa použije uložená session (Get-AdresarDat '<nastroj>' / session.txt)
  Token ani session sa nikdy nevypisujú; všetko na výstupe a na disku prejde cez Skry-Tajomstva.

  Kódy ukončenia: 0 v poriadku, 1 chýba vstup alebo nastavenie, 2 prihlásenie odmietnuté (len HTTP 401 a 403),
  3 nástroj nedostupný alebo dotaz zlyhal (aj 404 pri čítaní konkrétneho záznamu: tiket, job, pipeline neexistuje),
  4 akcia nie je implementovaná.
  Zápis (tracker: zapis) len po súhlase testera: záloha pôvodného stavu, zápis, spätné načítanie a porovnanie.  # druh: tracker
  Časy v odpovediach nástroja nekonvertuj: Invoke-RestMethod aj ConvertFrom-Json ich prevedú na DateTime v čase počítača
  a porovnanie so zálohou alebo s hodnotou z predošlého čítania nesedí. Čítaj cez Invoke-WebRequest a
  ConvertFrom-Json -DateKind String (pwsh 7.5+); v staršom pwsh 7 preveď DateTime späť na text s posunom zóny.
#>
param(
    [Parameter(Position = 0)][string]$Akcia,
    [Parameter(Position = 1, ValueFromRemainingArguments = $true)][string[]]$Zvysok,
    [string]$Od = '1',  # druh: logy
    [string]$Do = '0',  # druh: logy
    [string]$Ocakavane,  # druh: tracker
    [switch]$Potvrdene,  # druh: tracker
    [string]$Server,  # druh: ci
    [string]$Projekt,  # druh: ci
    [switch]$Kontrola
)
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new() } catch { }

$Nastroj = '<nastroj>'
$Druh = '<druh>'
$PremenneNastavenia = @('<NASTROJ>_URL')
$PremennaTokenu = '<NASTROJ>_TOKEN'
$PremennaHostu = '<NASTROJ>_URL'  # druh: ci
$Akcie = @{ logy = @(); tracker = @('najdi', 'precitaj', 'polia', 'zapis'); ci = @('zoznam', 'pipeline', 'log') }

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
if (-not $Server) { Koniec 1 'Chýba -Server (host z profilu, sekcia CI a repozitár). Nehádaj ho a neber ho z premennej.' }  # druh: ci
if (-not $Projekt) { Koniec 1 'Chýba -Projekt (cesta projektu z profilu, sekcia CI a repozitár). Nehádaj ju.' }  # druh: ci
$Server = ($Server -replace '^https?://', '').TrimEnd('/')  # druh: ci
if ($Server -notmatch '^[A-Za-z0-9.-]+(:\d+)?\z') { Koniec 1 "-Server má byť len host (napríklad ci.firma.test), nie '$Server'." }  # druh: ci
$chybajuce = @($PremenneNastavenia | Where-Object { -not [Environment]::GetEnvironmentVariable($_) })
$script:Token = Get-Token
$script:Tajne = @($script:Token)   # presné hodnoty, ktoré Skry-Tajomstva zamaskuje kdekoľvek
if (-not $script:Token) { $chybajuce += "$PremennaTokenu (alebo uložená session)" }
$hostTestera = "$([Environment]::GetEnvironmentVariable($PremennaHostu))".Trim() -replace '^https?://', '' -replace '/.*\z', ''  # druh: ci
if (-not $hostTestera -and -not $chybajuce.Contains($PremennaHostu)) { $chybajuce += $PremennaHostu }  # druh: ci
if ($chybajuce.Count -gt 0) {
    Koniec 1 "Chýba nastavenie adaptéra ${Nastroj}: $($chybajuce -join ', '). Nastav premenné vo svojom termináli; hodnoty do chatu nepíš."
}
$Zaklad = ([Environment]::GetEnvironmentVariable($PremenneNastavenia[0])).TrimEnd('/')  # druh: logy
$Zaklad = ([Environment]::GetEnvironmentVariable($PremenneNastavenia[0])).TrimEnd('/')  # druh: tracker
# -Server je z profilu v repe; token smie ísť len na host, ktorý si tester nastavil sám  # druh: ci
if (-not $Server.Equals($hostTestera, [StringComparison]::OrdinalIgnoreCase)) { Koniec 1 "-Server '$Server' sa nezhoduje s hostom v premennej $PremennaHostu ('$hostTestera'). Token nikam neposielam. Over host v profile projektu." }  # druh: ci
$Zaklad = "https://$Server"  # druh: ci
if (-not (Test-Adresa $Zaklad)) { Koniec 1 "Adresa nástroja $Nastroj musí byť https:// (http:// len pre localhost a 127.0.0.1) a bez mena a hesla. Oprav premennú vo svojom termináli." }

# Jedno volanie nástroja. DOPLNÍ TÍM: spôsob prihlásenia podľa nástroja (hlavička, cookie, iný tvar tokenu).
# Pri vlastnej hlavičke Cookie pridaj -MaximumRedirection 0: cookie by pri presmerovaní odišla aj na iný host.
function Invoke-Nastroj([string]$Cesta, [string]$Metoda = 'GET', $Telo = $null) {
    $hlavicky = @{ Authorization = "Bearer $($script:Token)" }
    try {
        if ($null -ne $Telo) {
            return Invoke-RestMethod -Uri "$Zaklad$Cesta" -Method $Metoda -Headers $hlavicky -TimeoutSec 30 -ContentType 'application/json' -Body ($Telo | ConvertTo-Json -Depth 20)
        }
        Invoke-RestMethod -Uri "$Zaklad$Cesta" -Method $Metoda -Headers $hlavicky -TimeoutSec 30
    }
    catch {
        $kod = $null
        if ($_.Exception.Response) { $kod = [int]$_.Exception.Response.StatusCode }
        if ($kod -in 401, 403) { Koniec 2 "Prihlásenie do $Nastroj odmietnuté (HTTP $kod). Over $PremennaTokenu vo svojom termináli." }
        # 404 pri čítaní konkrétneho záznamu je exit 3 (záznam neexistuje alebo k nemu nie je prístup), nikdy 2
        if ($kod -eq 404) { Koniec 3 "Záznam v $Nastroj sa nenašiel (HTTP 404): $Cesta" }
        Koniec 3 "Volanie $Nastroj zlyhalo: $($_.Exception.Message)"
    }
}

if ($Kontrola) {
    # DOPLNÍ TÍM: keď je prihlásenie dopísané, sem patrí jedno čítacie volanie (napríklad prihlásený používateľ).
    Write-Vystup "Nastavenie adaptéra $Nastroj je úplné ($(@($PremenneNastavenia) + $PremennaTokenu -join ', ')). Čítacie volanie ešte nie je dopísané."
    exit 0
}

# ---- AKCIE ----
if (-not $Akcia) {
    Koniec 1 "Chýba akcia. Použitie je v hlavičke skriptu ($Druh)."
}
$povolene = $Akcie[$Druh]
# Contains porovnáva znak po znaku; -notin by pustil ZAPIS aj text s neviditeľným znakom, teda okolo pravidiel povolení
if ($povolene.Count -gt 0 -and -not $povolene.Contains($Akcia)) {
    Koniec 1 "Neznáma akcia '$Akcia' adaptéra $Nastroj. Povolené: $($povolene -join ', ')."
}
# DOPLNÍ TÍM: každá akcia volá Invoke-Nastroj a výsledok vypíše cez Write-Vystup, krátko a bez tajomstiev.
Koniec 4 "Akcia '$Akcia' adaptéra $Nastroj nie je implementovaná (kostra). Dopíš ju podľa rozhrania v hlavičke skriptu."
