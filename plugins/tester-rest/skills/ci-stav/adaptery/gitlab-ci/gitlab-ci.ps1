<#
  Adaptér gitlab-ci nad CLI glab. Spúšťa sa cez pwsh 7. Len čítanie: zápis (znova spustiť pipeline, zrušiť, zlúčiť,
  komentovať) nie je akcia adaptéra, robí ho skill po výslovnom súhlase testera priamo príkazom glab.

  POUŽITIE (-Server a -Projekt sú povinné pri každej akcii a pri -Kontrola; berú sa zo sekcie profilu `CI a repozitár`)
     pwsh -File gitlab-ci.ps1 zoznam   -Server <host> -Projekt <skupina/projekt> [-Autor <meno alebo @me>] [-Pocet <n>]
     pwsh -File gitlab-ci.ps1 pipeline <ID> -Server <host> -Projekt <skupina/projekt>
     pwsh -File gitlab-ci.ps1 pipeline -Mr <iid> -Server <host> -Projekt <skupina/projekt>
     pwsh -File gitlab-ci.ps1 pipeline -Vetva <vetva> -Server <host> -Projekt <skupina/projekt>
     pwsh -File gitlab-ci.ps1 log <job> [-Riadkov <n>] -Server <host> -Projekt <skupina/projekt>
     pwsh -File gitlab-ci.ps1 -Kontrola -Server <host> -Projekt <skupina/projekt>   (jedno čítacie volanie: prihlásený používateľ)
  Akcie: zoznam = otvorené merge requesty projektu; pipeline = stav pipeline (podľa ID, MR alebo vetvy) a jej joby;
  log = koniec logu jobu (predvolene posledných 200 riadkov, -Riadkov mení počet).

  PRIHLÁSENIE: glab číta token z premennej sám (GITLAB_TOKEN, GITLAB_ACCESS_TOKEN alebo OAUTH_TOKEN; tester ho nastaví vo
  svojom termináli); bez neho použije uložené prihlásenie glab (glab auth login), ktoré je viazané na host.
  K tokenu v premennej patrí GITLAB_HOST: host, na ktorý ho tester smie poslať. -Server (z profilu v repe) sa s ním musí
  zhodovať, inak exit 1 a glab sa nezavolá. Cudzí profil tak nepošle token na iný server.
  Token sa nikdy nevypisuje; všetko na výstupe prejde cez Skry-Tajomstva.

  Kódy ukončenia: 0 v poriadku, 1 chýba vstup alebo nastavenie (parameter, token alebo prihlásenie glab),
  2 prihlásenie odmietnuté (HTTP 401 a 403), 3 nástroj nedostupný alebo dotaz zlyhal (aj chýbajúci glab a 404:
  pipeline, job alebo projekt neexistuje), 4 akcia nie je implementovaná.
#>
param(
    [Parameter(Position = 0)][string]$Akcia,
    [Parameter(Position = 1, ValueFromRemainingArguments = $true)][string[]]$Zvysok,
    [string]$Server,
    [string]$Projekt,
    [string]$Autor,
    [int]$Pocet = 10,
    [string]$Mr,
    [string]$Vetva,
    [int]$Riadkov = 200,
    [switch]$Kontrola
)
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new() } catch { }

$Nastroj = 'gitlab-ci'
$Druh = 'ci'
$PremennaTokenu = 'GITLAB_TOKEN'
$PremenneTokenov = @('GITLAB_TOKEN', 'GITLAB_ACCESS_TOKEN', 'OAUTH_TOKEN')   # všetky, z ktorých glab berie token
$Akcie = @{ ci = @('zoznam', 'pipeline', 'log') }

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

# Token len z premennej (glab ho číta sám); tu slúži na maskovanie výstupu a na kontrolu hostu. Hodnota sa nikdy nevypisuje.
$nastavene = @($PremenneTokenov | Where-Object { [Environment]::GetEnvironmentVariable($_) })
$script:Tajne = @($nastavene | ForEach-Object { [Environment]::GetEnvironmentVariable($_) })

# ---- vstup ----
if (-not $Kontrola) {
    if (-not $Akcia) { Koniec 1 "Chýba akcia. Povolené: $($Akcie[$Druh] -join ', '). Použitie je v hlavičke skriptu." }
    # Contains porovnáva znak po znaku; -notin by pustil inú veľkosť písmen aj text s neviditeľným znakom
    if (-not $Akcie[$Druh].Contains($Akcia)) {
        Koniec 1 "Neznáma akcia '$Akcia' adaptéra $Nastroj (len čítanie). Povolené: $($Akcie[$Druh] -join ', '). Zápis robí skill príkazom glab po súhlase testera."
    }
}
if (-not $Server) { Koniec 1 'Chýba -Server (host GitLabu z profilu, sekcia CI a repozitár). Nehádaj ho.' }
if (-not $Projekt) { Koniec 1 'Chýba -Projekt (cesta projektu skupina/projekt z profilu, sekcia CI a repozitár). Nehádaj ju.' }
$Server = ($Server -replace '^https?://', '').TrimEnd('/')
if ($Server -notmatch '^[A-Za-z0-9.-]+(:\d+)?\z') { Koniec 1 "-Server má byť len host (napríklad gitlab.firma.test), nie '$Server'." }
$Projekt = $Projekt.Trim('/')
if ($Projekt -notmatch '^[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)+\z') { Koniec 1 "-Projekt má byť cesta v tvare skupina/projekt, nie '$Projekt'." }
if ($Autor -and $Autor -notmatch '^(@me|[A-Za-z0-9._-]+)$') { Koniec 1 "-Autor má byť meno používateľa alebo @me, nie '$Autor'." }
if ($Pocet -lt 1 -or $Pocet -gt 100) { Koniec 1 '-Pocet je číslo od 1 do 100.' }
if ($Riadkov -lt 1 -or $Riadkov -gt 5000) { Koniec 1 '-Riadkov je číslo od 1 do 5000.' }
if ($Mr -and $Mr -notmatch '^\d+$') { Koniec 1 '-Mr je číslo (iid merge requestu).' }
if ($Vetva -and $Vetva -notmatch '^[A-Za-z0-9._/-]+$') { Koniec 1 "-Vetva obsahuje nepovolené znaky: '$Vetva'." }
$Id = $null
if ($Akcia -in 'pipeline', 'log' -and -not $Kontrola) {
    $Id = @($Zvysok)[0]
    if ($Id -and $Id -notmatch '^\d+$') { Koniec 1 "ID má byť číslo, nie '$Id'." }
    if ($Akcia -eq 'log' -and -not $Id) { Koniec 1 'Chýba ID jobu: log <job>.' }
    if ($Akcia -eq 'pipeline' -and -not ($Id -or $Mr -or $Vetva)) { Koniec 1 'Chýba ID pipeline, -Mr alebo -Vetva.' }
}

# Token z premennej pošle glab na ktorýkoľvek host, preto smie ísť len na host, ktorý si nastavil tester (nie profil v repe).
if ($nastavene) {
    $hostTestera = ("$env:GITLAB_HOST".Trim() -replace '^https?://', '').TrimEnd('/')
    if (-not $hostTestera) {
        Koniec 1 "V premennej $($nastavene -join ', ') je token, ale GITLAB_HOST chýba. Nastav GITLAB_HOST vo svojom termináli na host GitLabu, ku ktorému token patrí."
    }
    if (-not $Server.Equals($hostTestera, [StringComparison]::OrdinalIgnoreCase)) {
        Koniec 1 "-Server '$Server' sa nezhoduje s GITLAB_HOST '$hostTestera'. Token nikam neposielam. Over host v profile projektu; ak je správny, nastav GITLAB_HOST a k nemu patriaci token vo svojom termináli."
    }
}

# ---- glab ----
if (-not (Get-Command glab -CommandType Application -ErrorAction SilentlyContinue)) {
    Koniec 3 'Príkaz glab nie je dostupný (nie je v PATH). Tester si ho nainštaluje (https://gitlab.com/gitlab-org/cli) a prihlási vo svojom termináli.'
}
$env:GITLAB_HOST = $Server
$Repo = "https://$Server/$Projekt"

# Jedno volanie glab. Vráti výstup (text) a kód; chyby podľa kódu a textu rieši volajúci cez Over-Odpoved.
function Invoke-Glab([string[]]$Argumenty) {
    $stare = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { $v = & glab @Argumenty 2>&1; $kod = $LASTEXITCODE } finally { $ErrorActionPreference = $stare }
    [pscustomobject]@{ Kod = $kod; Text = (@($v | ForEach-Object { "$_" }) -join "`n") }
}

function Over-Odpoved($Odpoved) {
    if ($Odpoved.Kod -eq 0) { return }
    $t = $Odpoved.Text
    # HTTP stav je za dvojbodkou alebo pri slove HTTP; číslo 401 alebo 403 v ceste (ID jobu) stav nie je
    if ($t -match '(?i):\s*40[13]\b|\bHTTP\s*40[13]\b|Unauthorized|Forbidden') {
        Koniec 2 "Prihlásenie do GitLabu odmietnuté. Over $PremennaTokenu alebo glab auth login vo svojom termináli a spusti -Kontrola. Hodnotu do chatu nepíš."
    }
    if ($t -match '(?i)\b404\b|not found') { Koniec 3 "Záznam sa nenašiel (404): over ID, projekt a host. $((Skry-Tajomstva $t).Trim())" }
    Koniec 3 "Volanie glab zlyhalo (kód $($Odpoved.Kod)): $((Skry-Tajomstva $t).Trim())"
}

# Bez tokenu musí glab mať uložené prihlásenie na tomto hoste, inak nemá zmysel volať ďalej.
if (-not $nastavene) {
    $a = Invoke-Glab @('auth', 'status', '--hostname', $Server)
    if ($a.Kod -ne 0) {
        Koniec 1 "Chýba prihlásenie: nastav $PremennaTokenu a GITLAB_HOST vo svojom termináli alebo sa prihlás príkazom glab auth login --hostname $Server. Hodnotu do chatu nepíš."
    }
}

if ($Kontrola) {
    $o = Invoke-Glab @('api', '--hostname', $Server, '--method', 'GET', 'user')
    Over-Odpoved $o
    Write-Vystup "Prihlásenie do $Server funguje (glab api user prešlo). Nastavenie adaptéra $Nastroj je v poriadku."
    exit 0
}

# ---- AKCIE (len čítanie) ----
switch ($Akcia) {
    'zoznam' {
        $arg = @('mr', 'list', '-R', $Repo, '-P', "$Pocet")
        if ($Autor) { $arg += "--author=$Autor" }
        $o = Invoke-Glab $arg
        Over-Odpoved $o
        Write-Vystup $o.Text
    }
    'pipeline' {
        if ($Id -or $Mr) {
            $arg = @('ci', 'get', '-R', $Repo, '-F', 'json')
            $arg += if ($Id) { @('-p', $Id) } else { @('--merge-request', $Mr) }
            $o = Invoke-Glab $arg
            Over-Odpoved $o
            $p = $null
            try { $p = $o.Text | ConvertFrom-Json -ErrorAction Stop } catch { }
            if ($p -and $p.id) {
                Write-Vystup "Pipeline $($p.id): $($p.status) (vetva $($p.ref))"
                foreach ($j in @($p.jobs)) { if ($j) { Write-Vystup "  job $($j.id) $($j.stage) $($j.name) $($j.status)" } }
            }
            else { Write-Vystup $o.Text }
        }
        else {
            $o = Invoke-Glab @('ci', 'list', '-R', $Repo, '--ref', $Vetva, '-P', '3')
            Over-Odpoved $o
            Write-Vystup $o.Text
        }
    }
    'log' {
        # glab ci trace čaká na koniec jobu (na jobe skipped alebo manual visí navždy); trace cez API sa vráti hneď
        $cesta = 'projects/' + [uri]::EscapeDataString($Projekt) + "/jobs/$Id/trace"
        $o = Invoke-Glab @('api', '--hostname', $Server, '--method', 'GET', $cesta)
        Over-Odpoved $o
        # maskuje sa celý log naraz: privátny kľúč na viac riadkov by sa po odrezaní začiatku už nespoznal
        $riadky = @((Skry-Tajomstva $o.Text) -split "\r?\n")
        $z = $riadky.Count
        $ostane = if ($z -gt $Riadkov) { $riadky[($z - $Riadkov)..($z - 1)] } else { $riadky }
        Write-Vystup "Log jobu $Id (posledných $(@($ostane).Count) z $z riadkov; viac cez -Riadkov)"
        Write-Vystup (@($ostane) -join "`n")
    }
}
exit 0
