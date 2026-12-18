<#
  Adaptér Loki: vytiahne logy z Loki cez Grafana datasource proxy.
  Spúšťa sa cez pwsh 7.

  POUŽITIE
     pwsh -File loki.ps1 <id>
     pwsh -File loki.ps1 <id> -Od 24 -Namespace <namespace>
     pwsh -File loki.ps1 <id> -Od 6 -Do 3                  (okno now-6h .. now-3h)
     pwsh -File loki.ps1 <id> -Od "2026-11-17 14:00" -Do "2026-11-17 14:30"
     pwsh -File loki.ps1 -Kontrola                          (len overí prihlásenie)

  NASTAVENIE (premenné prostredia)
     GRAFANA_URL        základná adresa Grafany (povinné); musí byť https, http len pre localhost a 127.0.0.1
     GRAFANA_LOKI_UID   UID datasource Loki v Grafane (povinné)

  PRIHLÁSENIE (v tomto poradí)
     1) GRAFANA_TOKEN    service account token (Bearer)
     2) uložená session  (Get-AdresarDat 'loki' / grafana-session.txt)
     3) GRAFANA_SESSION  hodnota cookie grafana_session
     Session cookie zadáva používateľ vo svojom termináli (premenná GRAFANA_SESSION + `-Kontrola`);
     skript ju uloží, rotuje a zrotovanú hodnotu si drží sám. Agent ju nikdy nevidí a nepýta.
     Hodnoty tokenu ani cookie sa nikdy nevypisujú. Presmerovanie skript nenasleduje, aby cookie neodišla na iný host.

  VÝSTUP – súbor
     Predvolene <dátový adresár>/skilly/loki/logy/<id>-<čas>.log. -OutFile smie byť len v <dátový adresár>/skilly/loki
     (relatívna cesta platí odtiaľ) a existujúci súbor sa neprepíše (exit 1).

  VÝSTUP – úprava riadkov (v tomto poradí)
     1) maskovanie   Skry-Tajomstva (tokeny, JWT, heslá, cookie) a súvislé base64 bloky nad 300 znakov
     2) orezanie     z riadku ostane prvých -KeepChars a posledných -TailChars znakov;
                     neorezaná verzia sa NEUKLADÁ, úplný riadok ostáva len v Grafane.
                     -KeepChars 0 orezávanie vypne.

  Kódy ukončenia: 0 v poriadku, 1 chýba vstup alebo nastavenie, 2 prihlásenie odmietnuté,
  3 Grafana nedostupná alebo dotaz zlyhal.
#>
param(
    [Parameter(Position = 0)][string]$Id,
    [string]$Od = '1',            # hodiny dozadu (číslo) alebo dátum a čas
    [string]$Do = '0',            # koniec okna: hodiny dozadu alebo dátum a čas
    [string]$Namespace,
    [int]$Limit = 500,
    [int]$KeepChars = 2000,
    [int]$TailChars = 500,
    [int]$Show = 15,
    [string]$OutFile,
    [switch]$Kontrola
)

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

# Adresa nástroja: https, bez mena a hesla; http len na vlastnom počítači. Inak by token alebo cookie šli sieťou nešifrovane.
function Test-Adresa([string]$Adresa) {
    $u = $null
    if (-not [uri]::TryCreate($Adresa, [UriKind]::Absolute, [ref]$u) -or $u.UserInfo) { return $false }
    $u.Scheme -ceq 'https' -or ($u.Scheme -ceq 'http' -and $u.Host -in 'localhost', '127.0.0.1')
}

$script:Tajne = @($env:GRAFANA_TOKEN, "$env:GRAFANA_SESSION".Trim())
$base = "$env:GRAFANA_URL".TrimEnd('/')
$dsUid = "$env:GRAFANA_LOKI_UID"
$chybajuce = @()
if (-not $base) { $chybajuce += 'GRAFANA_URL' }
if (-not $dsUid) { $chybajuce += 'GRAFANA_LOKI_UID' }
if ($chybajuce) { Koniec 1 ("Chýba nastavenie: premenná $($chybajuce -join ', '). Nastav ju vo svojom termináli (adresa Grafany, UID datasource Loki).") }
if (-not (Test-Adresa $base)) { Koniec 1 'GRAFANA_URL: adresa musí byť https:// (http:// len pre localhost a 127.0.0.1) a bez mena a hesla. Oprav premennú vo svojom termináli.' }
if (-not $Kontrola -and -not $Id) { Koniec 1 'Chýba parameter -Id (identifikátor, podľa ktorého sa hľadá). Príklad: loki.ps1 <id> -Od 1 -Namespace <namespace>' }

$datAdresar = [IO.Path]::GetFullPath((Get-AdresarDat 'loki'))
$store = Join-Path $datAdresar 'grafana-session.txt'

# -OutFile: len súbor v dátovom adresári skriptu (po vyhodnotení ..), nie session a nie existujúci súbor
if ($OutFile) {
    $cesta = try { [IO.Path]::GetFullPath($OutFile, $datAdresar) } catch { '' }
    $porovnanie = if ($IsWindows) { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal }
    $vnutri = if ($cesta.StartsWith($datAdresar + [IO.Path]::DirectorySeparatorChar, $porovnanie)) { $cesta.Substring($datAdresar.Length + 1) } else { '' }
    if (-not $vnutri -or $vnutri.Contains(':') -or $cesta.Equals($store, [StringComparison]::OrdinalIgnoreCase)) {
        Koniec 1 "-OutFile smie byť len súbor v adresári $datAdresar (relatívna cesta platí odtiaľ). Bez -OutFile si skript meno zvolí sám."
    }
    if (Test-Path -LiteralPath $cesta) { Koniec 1 "-OutFile: $cesta už existuje a neprepíšem ho. Zvoľ iné meno." }
    $OutFile = $cesta
}

function Get-StoredSession {
    if (-not (Test-Path -LiteralPath $store)) { return $null }
    $v = "$(Get-Content -LiteralPath $store -Raw)".Trim()
    $script:Tajne += $v
    $v
}
# Zápis cez dočasný súbor: mimo Windows dostane práva 600 ešte prázdny, session teda nikdy nie je čitateľná pre iných.
function Set-StoredSession([string]$Hodnota) {
    $docasny = "$store.$([guid]::NewGuid().ToString('N'))"
    [IO.File]::WriteAllText($docasny, '')
    if (-not $IsWindows) { & chmod 600 $docasny }
    [IO.File]::WriteAllText($docasny, $Hodnota)
    Move-Item -LiteralPath $docasny -Destination $store -Force
}

function Invoke-Graf([string]$Uri, [hashtable]$Hlavicky, [string]$Metoda = 'GET') {
    try {
        $r = Invoke-WebRequest -Uri $Uri -Headers $Hlavicky -Method $Metoda -TimeoutSec 120 -MaximumRedirection 0 -ErrorAction Stop
        [pscustomobject]@{ Stav = [int]$r.StatusCode; Odpoved = $r; Chyba = $null }
    }
    catch {
        $stav = if ($_.Exception.Response) { [int]$_.Exception.Response.StatusCode } else { 0 }
        # hlavička Cookie by pri presmerovaní odišla aj na iný host, preto sa presmerovanie nenasleduje
        if ($stav -ge 300 -and $stav -lt 400) {
            $kam = $_.Exception.Response.Headers.Location
            Koniec 3 "Grafana odpovedala presmerovaním (HTTP $stav)$(if ($kam -and $kam.IsAbsoluteUri) { " na host $($kam.Host)" }). Nenasledujem ho, prihlásenie by odišlo inam. Nastav GRAFANA_URL na konečnú adresu Grafany."
        }
        [pscustomobject]@{ Stav = $stav; Odpoved = $null; Chyba = (Skry-Tajomstva $_.Exception.Message) }
    }
}

# Zrotovaná hodnota cookie z hlavičky Set-Cookie, inak $null.
function Get-NovaSession($Odpoved) {
    $nova = $null
    try { foreach ($h in @($Odpoved.Headers['Set-Cookie'])) { if ($h -and $h -match 'grafana_session=([^;]+)') { $nova = $Matches[1] } } } catch { }
    $script:Tajne += $nova
    $nova
}

# Grafana po intervale rotácie vráti 401, hoci session žije; klient má zavolať rotate.
function Invoke-Rotate([string]$Hodnota) {
    $r = Invoke-Graf "$base/api/user/auth-tokens/rotate" @{ Cookie = "grafana_session=$Hodnota" } 'POST'
    if ($r.Odpoved) { return (Get-NovaSession $r.Odpoved) }
    $null
}

# ---------------------------------------------------------------- prihlásenie
$hlavicky = @{}; $rezim = $null; $nedostupna = $null

if ($env:GRAFANA_TOKEN) {
    $hlavicky = @{ Authorization = "Bearer $env:GRAFANA_TOKEN" }
    $r = Invoke-Graf "$base/api/user" $hlavicky
    if ($r.Odpoved) { $rezim = 'service account token' }
    elseif ($r.Stav -eq 0) { $nedostupna = $r.Chyba }
}
else {
    $kandidati = @()
    $ulozena = Get-StoredSession
    if ($ulozena) { $kandidati += @{ v = $ulozena; zdroj = 'uložená session' } }
    if ($env:GRAFANA_SESSION -and $env:GRAFANA_SESSION.Trim() -ne $ulozena) { $kandidati += @{ v = $env:GRAFANA_SESSION.Trim(); zdroj = 'GRAFANA_SESSION' } }
    if ($kandidati.Count -eq 0) {
        Koniec 2 'Nie je sa čím prihlásiť: nastav GRAFANA_TOKEN alebo GRAFANA_SESSION (hodnotu cookie grafana_session zadá používateľ vo svojom termináli, nie v chate) a spusti loki.ps1 -Kontrola.'
    }
    foreach ($k in $kandidati) {
        $skus = @{ Cookie = "grafana_session=$($k.v)" }
        $r = Invoke-Graf "$base/api/user" $skus
        if (-not $r.Odpoved -and $r.Stav -eq 401) {
            $rot = Invoke-Rotate $k.v
            if ($rot) { $k.v = $rot; $skus = @{ Cookie = "grafana_session=$rot" }; $r = Invoke-Graf "$base/api/user" $skus }
        }
        if ($r.Odpoved) {
            $rezim = "session cookie ($($k.zdroj))"
            $nova = Get-NovaSession $r.Odpoved
            if ($nova) { $k.v = $nova; $skus = @{ Cookie = "grafana_session=$nova" } }
            if ($k.v -ne (Get-StoredSession)) { Set-StoredSession $k.v }
            $hlavicky = $skus
            break
        }
        if ($r.Stav -eq 0) { $nedostupna = $r.Chyba; break }
    }
}

if ($nedostupna) { Koniec 3 "Grafana na $base nie je dostupná: $nedostupna" }
if (-not $rezim) { Koniec 2 'Prihlásenie odmietnuté (GRAFANA_TOKEN/GRAFANA_SESSION). Požiadaj používateľa, nech vo svojom termináli obnoví GRAFANA_TOKEN, prípadne nastaví novú GRAFANA_SESSION a spustí loki.ps1 -Kontrola.' }

Write-Host "Grafana [$rezim]"
if ($Kontrola) { Write-Host 'Prihlásenie funguje.'; exit 0 }

# ---------------------------------------------------------------------- okno
function ConvertTo-Cas([string]$Hodnota, [string]$Nazov) {
    $h = 0.0
    if ([double]::TryParse($Hodnota, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$h)) { return (Get-Date).AddHours(-$h) }
    $d = [datetime]::MinValue
    if ([datetime]::TryParse($Hodnota, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AssumeLocal, [ref]$d)) { return $d }
    Koniec 1 "Parameter -$Nazov '$Hodnota' nie je ani počet hodín, ani dátum a čas."
}
$zaciatok = ConvertTo-Cas $Od 'Od'
$koniec = ConvertTo-Cas $Do 'Do'
if ($koniec -le $zaciatok) { Koniec 1 "Okno je prázdne: -Od ($Od) musí byť skôr než -Do ($Do)." }
$okno = "{0} .. {1}" -f $zaciatok.ToString('yyyy-MM-dd HH:mm:ss'), $koniec.ToString('yyyy-MM-dd HH:mm:ss')

# ---------------------------------------------------------------------- dotaz
$selektor = if ($Namespace) { '{namespace="' + ($Namespace -replace '(["\\])', '\$1') + '"}' } else { '{namespace=~".+"}' }
$idEsc = $Id -replace '(["\\])', '\$1'
$vyraz = "$selektor |= `"$idEsc`""
$url = "$base/api/datasources/proxy/uid/$dsUid/loki/api/v1/query_range" +
       "?query=$([uri]::EscapeDataString($vyraz))&start=$([uri]::EscapeDataString($zaciatok.ToUniversalTime().ToString('o')))" +
       "&end=$([uri]::EscapeDataString($koniec.ToUniversalTime().ToString('o')))&limit=$Limit&direction=backward"

$r = Invoke-Graf $url $hlavicky
if (-not $r.Odpoved) {
    if ($r.Stav -eq 401) { Koniec 2 'Prihlásenie odmietnuté (GRAFANA_TOKEN/GRAFANA_SESSION) pri dotaze do Loki.' }
    $tip = if ($r.Chyba -match '504|timeout|Gateway') { " Dotaz bol príliš široký: zúž -Namespace alebo okno (-Od/-Do). Teraz: $okno." } else { '' }
    Koniec 3 "Dotaz do Loki zlyhal (HTTP $($r.Stav)): $($r.Chyba).$tip"
}
$nova = Get-NovaSession $r.Odpoved
if ($nova -and -not $env:GRAFANA_TOKEN -and $nova -ne (Get-StoredSession)) { Set-StoredSession $nova }
$data = $r.Odpoved.Content | ConvertFrom-Json

$riadky = @()
foreach ($prud in $data.data.result) {
    $pod = foreach ($k in 'pod', 'container', 'app') { if ($prud.stream.$k) { $prud.stream.$k; break } }
    if (-not $pod) { $pod = '-' }
    foreach ($v in $prud.values) {
        $ms = [long]([long]$v[0] / 1000000)
        $riadky += [pscustomobject]@{ Cas = [DateTimeOffset]::FromUnixTimeMilliseconds($ms).ToLocalTime().ToString('HH:mm:ss.fff'); Pod = $pod; Log = $v[1] }
    }
}
if ($riadky.Count -eq 0) {
    Write-Host "Žiadne logy v okne $okno pre $Id. Skús širšie okno (-Od 24) alebo identifikátor, ktorý logy naozaj používajú (podľa profilu, napríklad trace-id z hlavičky odpovede, nie ID z tela)."
    exit 0
}

# ------------------------------------------------------------ úprava riadkov
$script:b64 = 0

# Súvislý beh base64 znakov nad 300 nie je text, ale dáta (certifikáty, podpisy, prílohy).
function Hide-Base64([string]$Riadok) {
    [regex]::Replace($Riadok, '[A-Za-z0-9+/]{300,}={0,2}', {
        param($m)
        $script:b64++
        $m.Value.Substring(0, 40) + "...[base64, $($m.Value.Length) znakov]"
    })
}

# Zaciatok aj koniec riadku zostane: pointa (exception message, koncové hlavičky) býva na konci.
function Compress-LongLine([string]$Riadok, [int]$Hlava, [int]$Chvost) {
    if ($Hlava -le 0) { return $Riadok }
    $rez = $Riadok.Length - $Hlava - $Chvost
    if ($rez -le 60) { return $Riadok }
    $Riadok.Substring(0, $Hlava) + " ... [orezaných $rez znakov, celé len v Grafane] ... " + $Riadok.Substring($Riadok.Length - $Chvost)
}

# Jeden záznam z Loki sa rozpadne na viac fyzických riadkov (vnorené \n), spracúva sa po nich.
$upravene = @(); $orezane = 0
foreach ($z in ($riadky | Sort-Object Cas | ForEach-Object { "{0}  {1}  {2}" -f $_.Cas, $_.Pod, $_.Log })) {
    # maskuje sa celý záznam naraz (privátny kľúč má viac riadkov), až potom sa delí
    $fyz = foreach ($l in ((Skry-Tajomstva $z) -split '\r?\n')) {
        $m = Hide-Base64 $l
        $c = Compress-LongLine $m $KeepChars $TailChars
        if ($c.Length -ne $m.Length) { $orezane++ }
        $c
    }
    $upravene += ($fyz -join "`n")
}

if ($OutFile) {
    New-Item -ItemType Directory -Path (Split-Path -Parent $OutFile) -Force | Out-Null
    # CreateNew: súbor, ktorý medzitým vznikol, sa neprepíše
    try { [IO.File]::Open($OutFile, [IO.FileMode]::CreateNew).Dispose() } catch { Koniec 1 "-OutFile: súbor $OutFile sa nedá vytvoriť: $($_.Exception.Message)" }
}
else {
    $dir = Join-Path (Get-AdresarDat 'loki') 'logy'
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $bezpecne = $Id -replace '[^A-Za-z0-9._-]', '_'
    $OutFile = Join-Path $dir ("$bezpecne-$(Get-Date -Format 'yyyyMMdd-HHmmss').log")
}

$hlavicka = @("id     : $(Skry-Tajomstva $Id)", "dotaz  : $(Skry-Tajomstva $vyraz)", "okno   : $okno", "riadkov: $($riadky.Count)")
$upravy = @()
if ($script:b64) { $upravy += "$($script:b64)x base64 blok skrátený" }
if ($orezane) { $upravy += "$orezane riadkov orezaných na $KeepChars+$TailChars znakov (celé riadky sa neukladajú, ostávajú len v Grafane)" }
if ($upravy) { $hlavicka += 'upravené: ' + ($upravy -join ', ') }
$hlavicka += ('-' * 100)
Set-Content -LiteralPath $OutFile -Value ($hlavicka + $upravene) -Encoding UTF8

Write-Host "Nájdených $($riadky.Count) riadkov."
Write-Host "Výpis: $OutFile"
if ($upravy) { Write-Host "Upravené: $($upravy -join ', ')" }
if ($Show -gt 0) {
    $n = [Math]::Min($Show, $upravene.Count)
    Write-Host "--- prvých $n riadkov ---"
    $upravene | Select-Object -First $n | ForEach-Object { if ($_.Length -gt 220) { $_.Substring(0, 220) + ' ...' } else { $_ } }
    if ($upravene.Count -gt $n) { Write-Host "... zvyšných $($upravene.Count - $n) riadkov je v súbore." }
}
