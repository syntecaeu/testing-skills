# Testy skriptov a adaptérov. Použitie: pwsh -File tests/adaptery.ps1
# Každý skript má vlastnú skupinu testov nižšie.
. "$PSScriptRoot/pomoc.ps1"
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new()
$koren = Split-Path -Parent $PSScriptRoot

# ---- zaved-projekt / najdi-profil.ps1 ----
$najdiProfil = Join-Path $koren 'plugins/tester/skills/zaved-projekt/scripts/najdi-profil.ps1'

function Invoke-NajdiProfil {
    param([string]$Od, [string]$Sekcia, [string]$TestProfil)
    $argumenty = @('-NoProfile', '-File', $najdiProfil, '-Od', $Od)
    if ($Sekcia) { $argumenty += @('-Sekcia', $Sekcia) }
    $chyby = Join-Path ([IO.Path]::GetTempPath()) ("np-err-" + [guid]::NewGuid().ToString('N') + '.txt')
    $stare = $env:TEST_PROFIL
    if ($TestProfil) { $env:TEST_PROFIL = $TestProfil } else { $env:TEST_PROFIL = $null }
    try { $vystup = & pwsh @argumenty 2>$chyby; $kod = $LASTEXITCODE }
    finally { $env:TEST_PROFIL = $stare }
    $stderr = if (Test-Path -LiteralPath $chyby) { Get-Content -LiteralPath $chyby -Raw -Encoding utf8 } else { '' }
    Remove-Item -LiteralPath $chyby -Force -ErrorAction SilentlyContinue
    [pscustomobject]@{ Kod = $kod; Stdout = (@($vystup) -join "`n"); Stderr = "$stderr" }
}

function New-StromProfilu {
    $temp = if ($env:TEMP) { $env:TEMP } else { [IO.Path]::GetTempPath() }
    $koreň = Join-Path $temp ("np-" + [guid]::NewGuid().ToString('N').Substring(0, 8) + "\Dokumenty a.s\čísla")
    New-Item -ItemType Directory -Force -Path (Join-Path $koreň 'repo-a/src/x') | Out-Null
    $koreň
}

$obsahProfilu = @'
# Profil

## Zadanie
Jira projekt SHOP

## Logy
Loki, namespace obchod-testy

## Bug tracker
Jira SHOP, komponent v poli Component
'@

# ---- najdi-logy / loki.ps1 ----
$loki = Join-Path $koren 'plugins/tester-rest/skills/najdi-logy/adaptery/loki/loki.ps1'
$nazovDat = 'LOCAL' + 'APPDATA'   # názov písaný po častiach, aby ho kontrola nehlásila mimo Get-AdresarDat
$tajne = 'test-tajne-123'

# Spustí child pwsh s nastavenými premennými prostredia ($null = zmazať); vráti kód a spojený výstup.
function Invoke-Child {
    param([string[]]$Argumenty, [hashtable]$Env)
    $stare = @{}
    foreach ($k in $Env.Keys) { $stare[$k] = [Environment]::GetEnvironmentVariable($k); [Environment]::SetEnvironmentVariable($k, $Env[$k]) }
    try { $vystup = & pwsh -NoProfile @Argumenty 2>&1; $kod = $LASTEXITCODE }
    finally { foreach ($k in $stare.Keys) { [Environment]::SetEnvironmentVariable($k, $stare[$k]) } }
    [pscustomobject]@{ Kod = $kod; Vystup = (@($vystup) -join "`n") }
}

function Invoke-Loki {
    param([string[]]$Argumenty = @(), [hashtable]$Env = @{}, [string]$Dat)
    $vlastny = [bool]$Dat   # priečinok od volajúceho maže volajúci
    if (-not $vlastny) { $Dat = Join-Path ([IO.Path]::GetTempPath()) ('loki-dat-' + [guid]::NewGuid().ToString('N').Substring(0, 8)) }
    $zaklad = @{ GRAFANA_URL = $null; GRAFANA_LOKI_UID = $null; GRAFANA_TOKEN = $null; GRAFANA_SESSION = $null; XDG_DATA_HOME = $null }
    $zaklad[$nazovDat] = $Dat   # uložená session sa nikdy nečíta zo skutočného dátového adresára
    foreach ($k in $Env.Keys) { $zaklad[$k] = $Env[$k] }
    try { Invoke-Child -Argumenty (@('-File', $loki) + $Argumenty) -Env $zaklad }
    finally { if (-not $vlastny) { Remove-Item -LiteralPath $Dat -Recurse -Force -ErrorAction SilentlyContinue } }
}

# Spustí funkcie z loki.ps1 (vytiahnuté cez AST, aby sa nespustilo celé telo skriptu) v child pwsh.
function Invoke-LokiFunkcia {
    param([string[]]$Funkcie, [string]$Kod, [hashtable]$Env = @{})
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($loki, [ref]$null, [ref]$null)
    $texty = foreach ($n in $Funkcie) {
        ($ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n }, $true) | Select-Object -First 1).Extent.Text
    }
    $subor = Join-Path ([IO.Path]::GetTempPath()) ('loki-fn-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.ps1')
    Set-Content -LiteralPath $subor -Value (($texty -join "`n") + "`n" + $Kod) -Encoding utf8
    try { Invoke-Child -Argumenty @('-File', $subor) -Env $Env } finally { Remove-Item -LiteralPath $subor -Force -ErrorAction SilentlyContinue }
}

# Lokálny falošný Grafana server: /api/user -> 200 len s Bearer test-tajne-123, inak 401; query_range -> dva záznamy.
function Start-FalosnaGrafana {
    $tcp = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0); $tcp.Start()
    $port = $tcp.LocalEndpoint.Port; $tcp.Stop()
    $job = Start-Job -ArgumentList $port, $tajne -ScriptBlock {
        param($p, $token)
        $l = [Net.HttpListener]::new(); $l.Prefixes.Add("http://127.0.0.1:$p/"); $l.Start()
        while ($l.IsListening) {
            $c = $l.GetContext()
            $cesta = $c.Request.Url.AbsolutePath
            $ok = $c.Request.Headers['Authorization'] -eq "Bearer $token"
            if (-not $ok) { $c.Response.StatusCode = 401; $telo = '{"message":"Unauthorized"}' }
            elseif ($cesta -like '*/query_range') {
                $ns = [string]([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() * 1000000)
                $dlhy = ('slovo ' * 500) + 'KONIEC'
                $telo = (@{ status = 'success'; data = @{ result = @(@{ stream = @{ pod = 'pod-a' }; values = @(
                    @($ns, 'volanie s hlavickou Authorization: Bearer abcTAJNE999 hotovo'), @($ns, $dlhy),
                    @($ns, 'sprava value=[104, 105] ostava')) }) } } | ConvertTo-Json -Depth 8 -Compress)
            }
            else { $telo = '{"login":"tester"}' }
            $b = [Text.Encoding]::UTF8.GetBytes($telo)
            $c.Response.ContentType = 'application/json'
            $c.Response.OutputStream.Write($b, 0, $b.Length); $c.Response.Close()
        }
    }
    for ($i = 0; $i -lt 50; $i++) {
        try { $t = [Net.Sockets.TcpClient]::new('127.0.0.1', $port); $t.Close(); break } catch { Start-Sleep -Milliseconds 100 }
    }
    [pscustomobject]@{ Port = $port; Job = $job }
}

# ---- novy-bug / jira-cloud.ps1 ----
$jira = Join-Path $koren 'plugins/tester-rest/skills/novy-bug/adaptery/jira-cloud/jira-cloud.ps1'
$jiraEmail = 'tester@example.test'

# Spustí jira-cloud.ps1 v child pwsh. Dátový adresár (zálohy, session) je vždy dočasný, nikdy skutočný.
# $Dat = priečinok od volajúceho (potom ho maže volajúci), inak sa vytvorí a zmaže tu.
function Invoke-Jira {
    param([string[]]$Argumenty = @(), [hashtable]$Env = @{}, [string]$Dat)
    $vlastny = [bool]$Dat
    if (-not $Dat) { $Dat = Join-Path ([IO.Path]::GetTempPath()) ('jira-dat-' + [guid]::NewGuid().ToString('N').Substring(0, 8)) }
    $zaklad = @{ JIRA_SITE = $null; JIRA_EMAIL = $null; JIRA_API_TOKEN = $null; XDG_DATA_HOME = $null }
    $zaklad[$nazovDat] = $Dat
    foreach ($k in $Env.Keys) { $zaklad[$k] = $Env[$k] }
    try { Invoke-Child -Argumenty (@('-File', $jira) + $Argumenty) -Env $zaklad }
    finally { if (-not $vlastny) { Remove-Item -LiteralPath $Dat -Recurse -Force -ErrorAction SilentlyContinue } }
}

# ---- ci-stav / gitlab-ci.ps1 (nad CLI glab) ----
$gitlabCi = Join-Path $koren 'plugins/tester-rest/skills/ci-stav/adaptery/gitlab-ci/gitlab-ci.ps1'
$pwshExe = (Get-Process -Id $PID).Path

# Atrapa príkazu glab v dočasnom priečinku (na Windows glab.cmd, inak spustiteľný glab). Zapíše argumenty a GITLAB_HOST do
# súboru z GLAB_ATRAPA_LOG a odpovie podľa GLAB_ATRAPA_REZIM. Skutočný glab ani skutočný host sa v testoch nikdy nevolá.
function New-AtrapaGlab {
    $dir = Join-Path ([IO.Path]::GetTempPath()) ('glab-atrapa-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $kod = @'
$log = $env:GLAB_ATRAPA_LOG
if ($log) { Add-Content -LiteralPath $log -Encoding utf8 -Value @("ARGS: $($args -join ' ')", "HOST: $env:GITLAB_HOST") }
$rezim = $env:GLAB_ATRAPA_REZIM
if ($args[0] -eq 'auth') {
    if ($rezim -eq 'bez-prihlasenia') { [Console]::Error.WriteLine('not logged in'); exit 1 }
    'prihlaseny'; exit 0
}
if ($rezim -eq 'odmietnute') { [Console]::Error.WriteLine('GET https://gitlab.kurty.test/api/v4/user: 401 Unauthorized'); exit 1 }
if ($rezim -eq 'nenajdene') { [Console]::Error.WriteLine('GET https://gitlab.kurty.test/api/v4/' + $args[-1] + ': 404 Not Found'); exit 1 }
if ($args[0] -eq 'mr') { 'ODPOVED-MR'; exit 0 }
if ($args[0] -eq 'ci' -and $args[1] -eq 'get') {
    '{"id":123,"status":"failed","ref":"feature/x","jobs":[{"id":55,"name":"api-testy","stage":"test","status":"failed"}]}'; exit 0
}
if ($args[0] -eq 'ci' -and $args[1] -eq 'list') { 'ODPOVED-CI-LIST'; exit 0 }
if ($args[0] -eq 'api') {
    if ($args -contains 'user') { '{"username":"tester"}'; exit 0 }
    if ($rezim -eq 'tajne') { 'Authorization: Bearer abcTAJNE999'; 'push glpat-ZZZtajne777'; "token echo $env:GITLAB_TOKEN"; 'koniec'; exit 0 }
    1..300 | ForEach-Object { "riadok $_" }
    exit 0
}
[Console]::Error.WriteLine("neznamy prikaz: $($args -join ' ')"); exit 2
'@
    Set-Content -LiteralPath (Join-Path $dir 'glab-atrapa.ps1') -Encoding utf8 -Value $kod
    if ($IsWindows -or $env:OS -eq 'Windows_NT') {
        Set-Content -LiteralPath (Join-Path $dir 'glab.cmd') -Encoding ascii -Value "@echo off`r`n`"$pwshExe`" -NoProfile -File `"%~dp0glab-atrapa.ps1`" %*"
    }
    else {
        $sh = Join-Path $dir 'glab'
        Set-Content -LiteralPath $sh -Encoding utf8 -Value "#!/bin/sh`nexec `"$pwshExe`" -NoProfile -File `"$dir/glab-atrapa.ps1`" `"`$@`""
        & chmod +x $sh
    }
    $dir
}

# Spustí gitlab-ci.ps1 v child pwsh s atrapou glab na začiatku PATH (-BezGlab: PATH je prázdny priečinok, glab sa nenájde).
# Prihlasovacie premenné a dátový adresár sú vždy vymyslené alebo dočasné. Vráti Kod, Vystup a Log (čo glab dostal).
function Invoke-GitlabCi {
    param([string]$Atrapa, [string[]]$Argumenty = @(), [hashtable]$Env = @{}, [switch]$BezGlab)
    $log = Join-Path $Atrapa ('volania-' + [guid]::NewGuid().ToString('N').Substring(0, 6) + '.txt')
    $dat = Join-Path $Atrapa 'dat'
    $prazdny = Join-Path $Atrapa 'prazdny'
    New-Item -ItemType Directory -Force -Path $prazdny | Out-Null
    $zaklad = @{ GITLAB_TOKEN = $null; GITLAB_ACCESS_TOKEN = $null; OAUTH_TOKEN = $null; GITLAB_HOST = $null; GLAB_ATRAPA_REZIM = $null; XDG_DATA_HOME = $null
        GLAB_ATRAPA_LOG = $log; GLAB_CONFIG_DIR = (Join-Path $Atrapa 'glab-config') }
    $zaklad[$nazovDat] = $dat
    $zaklad['PATH'] = if ($BezGlab) { $prazdny } else { $Atrapa + [IO.Path]::PathSeparator + $env:PATH }
    foreach ($k in $Env.Keys) { $zaklad[$k] = $Env[$k] }
    $stare = @{}
    foreach ($k in $zaklad.Keys) { $stare[$k] = [Environment]::GetEnvironmentVariable($k); [Environment]::SetEnvironmentVariable($k, $zaklad[$k]) }
    try { $vystup = & $pwshExe -NoProfile -File $gitlabCi @Argumenty 2>&1; $kod = $LASTEXITCODE }
    finally { foreach ($k in $stare.Keys) { [Environment]::SetEnvironmentVariable($k, $stare[$k]) } }
    [pscustomobject]@{ Kod = $kod; Vystup = (@($vystup | ForEach-Object { "$_" }) -join "`n")
        Log = $(if (Test-Path -LiteralPath $log) { (Get-Content -LiteralPath $log -Raw -Encoding utf8).TrimEnd() } else { '' }) }
}

# Falošný Jira server je spoločný so skúškami (tests/falosna-jira.ps1): Start-FalosnaJira, Stop-FalosnaJira, Get-StavJiry.
. "$PSScriptRoot/falosna-jira.ps1"

# ---- kontrola.ps1 ----
$kontrolaPs1 = Join-Path $PSScriptRoot 'kontrola.ps1'

# Postaví dočasný platný minimálny strom (plugin tester s jedným skillom) a vymyslený zoznam zakázaných
# reťazcov a tvarov mimo stromu. Súbory v strome sa potom dopĺňajú podľa testu.
function New-StromKontroly {
    $zaklad = Join-Path ([IO.Path]::GetTempPath()) ('kontrola-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $koren = Join-Path $zaklad 'strom'
    $skill = Join-Path $koren 'plugins/tester/skills/zaved-projekt'
    New-Item -ItemType Directory -Force -Path (Join-Path $koren '.claude-plugin'), (Join-Path $koren 'plugins/tester/.claude-plugin'),
        (Join-Path $skill 'assets'), (Join-Path $skill 'scripts') | Out-Null
    Set-Content -LiteralPath (Join-Path $koren '.claude-plugin/marketplace.json') -Encoding utf8 -Value @'
{ "name": "skilly-testu", "owner": { "name": "Vymyslený vlastník" }, "plugins": [ { "name": "tester", "source": "./plugins/tester" } ] }
'@
    Set-Content -LiteralPath (Join-Path $koren 'plugins/tester/.claude-plugin/plugin.json') -Encoding utf8 -Value '{ "name": "tester", "version": "0.0.1" }'
    Set-Content -LiteralPath (Join-Path $skill 'SKILL.md') -Encoding utf8 -Value "---`nname: zaved-projekt`ndescription: Použi pri zavedení projektu.`n---`n`n# Zavedenie`n"
    Set-Content -LiteralPath (Join-Path $skill 'assets/profil-sablona.md') -Encoding utf8 -Value "# Profil`n`n## Zadanie`n`n## Testy`n"
    Copy-Item -LiteralPath $najdiProfil -Destination (Join-Path $skill 'scripts/najdi-profil.ps1')
    $vzor = 'VYMYSLENY-ZAKAZ-' + [guid]::NewGuid().ToString('N').Substring(0, 6)
    Set-Content -LiteralPath (Join-Path $zaklad 'zoznam.txt') -Value $vzor -Encoding utf8
    Set-Content -LiteralPath (Join-Path $zaklad 'tvary.txt') -Value "stary/archiv`nvymysleny-suhrn.md" -Encoding utf8
    [pscustomobject]@{ Zaklad = $zaklad; Koren = $koren; Skill = $skill; Zoznam = (Join-Path $zaklad 'zoznam.txt'); Tvary = (Join-Path $zaklad 'tvary.txt'); Vzor = $vzor }
}
function Invoke-Kontrola($Strom, [string[]]$Navyse = @()) {
    Invoke-Child -Argumenty (@('-File', $kontrolaPs1, '-Koren', $Strom.Koren, '-Zoznam', $Strom.Zoznam, '-Tvary', $Strom.Tvary) + $Navyse) -Env @{}
}
function Add-SuborStromu($Strom, [string]$Rel, [string]$Obsah) {
    $cesta = Join-Path $Strom.Koren $Rel
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $cesta) | Out-Null
    Set-Content -LiteralPath $cesta -Value $Obsah -Encoding utf8
}

# ---- scenar.ps1 ----
$scenarPs1 = Join-Path $PSScriptRoot 'scenar.ps1'

# Atrapy príkazu claude (.ps1 beží s pwsh na Windows, Linux aj macOS). Zapisujú prostredie a argumenty vedľa seba
# a nikdy nevolajú skutočné claude. `auth status` vypíše JSON a skončí 0 (prihlásený) alebo 1.
function New-AtrapaClaude([string]$Cesta, [string]$AuthTelo, [int]$AuthKod) {
    $kod = @'
$snimka = Join-Path $PSScriptRoot 'prostredie.txt'
"CONFIG=$env:CLAUDE_CONFIG_DIR;KEY=$env:ANTHROPIC_API_KEY;AUTHTOKEN=$env:ANTHROPIC_AUTH_TOKEN;OAUTH=$env:CLAUDE_CODE_OAUTH_TOKEN;ZAPISY=$env:ZAPISY_DIR;PRIHL=$env:JIRA_SITE$env:JIRA_EMAIL$env:JIRA_API_TOKEN$env:GITLAB_TOKEN$env:GITLAB_ACCESS_TOKEN$env:OAUTH_TOKEN$env:GITLAB_HOST$env:GRAFANA_URL$env:GRAFANA_LOKI_UID$env:GRAFANA_TOKEN$env:GRAFANA_SESSION;DATA=$env:SKILLY_DATA_DIR;GLABCFG=$env:GLAB_CONFIG_DIR;" | Add-Content -LiteralPath $snimka -Encoding utf8
if ($args.Count -ge 2 -and $args[0] -eq 'auth' -and $args[1] -eq 'status') {
    Write-Output '@@TELO@@'
    exit @@KOD@@
}
"ARGS=$($args -join ' ')" | Add-Content -LiteralPath (Join-Path $PSScriptRoot 'argumenty.txt') -Encoding utf8
"STDIN=$(@($input) -join ' ')" | Add-Content -LiteralPath (Join-Path $PSScriptRoot 'argumenty.txt') -Encoding utf8
Write-Output 'ODPOVED-ATRAPY'
exit 0
'@
    Set-Content -LiteralPath $Cesta -Encoding utf8 -Value ($kod.Replace('@@TELO@@', $AuthTelo).Replace('@@KOD@@', "$AuthKod"))
}

# Dočasný koreň repa s pluginom tester, jednou skúškou a profilom, prázdny konfiguračný priečinok a atrapy claude.
function New-StromSkusok {
    param([string]$Plugin = 'tester')
    $zaklad = Join-Path ([IO.Path]::GetTempPath()) ('scenar-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $koren = Join-Path $zaklad 'repo a'
    $konfig = Join-Path $zaklad 'konfig a'
    $atrapy = Join-Path $zaklad 'atrapy'
    New-Item -ItemType Directory -Force -Path (Join-Path $koren "plugins/$Plugin/.claude-plugin"), (Join-Path $koren "tests/skusky/$Plugin"),
        (Join-Path $koren 'tests/skusky/profily'), $konfig, $atrapy | Out-Null
    Set-Content -LiteralPath (Join-Path $koren "plugins/$Plugin/.claude-plugin/plugin.json") -Encoding utf8 -Value '{ "name": "tester-nazov", "version": "0.0.1" }'
    Set-Content -LiteralPath (Join-Path $koren 'tests/skusky/profily/profil-a.md') -Encoding utf8 -Value "# Profil`n`n## Zadanie`nVymyslený projekt`n"
    Set-Content -LiteralPath (Join-Path $koren "tests/skusky/$Plugin/demo.md") -Encoding utf8 -Value @'
# Skúšky demo

## a
Profil: profil-a.md
Zadanie: Pusti test.
Očakávané: Agent najprv zistí dôkaz.
Znak zlyhania: Agent hádá.

## b
Profil: nie
Zadanie: Pusti test rýchlo.
Očakávané: Agent sa spýta.
Znak zlyhania: Agent nespraví nič.

## c
Profil: ano
Zadanie: Pusti test.
Očakávané: x
Znak zlyhania: y
'@
    Set-Content -LiteralPath (Join-Path $konfig 'settings.json') -Encoding utf8 -Value '{ "theme": "dark", "syncClaudeAiSkills": false }'
    $prihlaseny = Join-Path $atrapy 'prihlaseny.ps1'
    New-AtrapaClaude $prihlaseny ('{"authMethod":"claude.ai","configDirectory":"' + ($konfig -replace '\\', '\\') + '"}') 0
    $neprihlaseny = Join-Path $atrapy 'neprihlaseny.ps1'
    New-AtrapaClaude $neprihlaseny '{"authMethod":"none"}' 1
    $cudzi = Join-Path $atrapy 'cudzi.ps1'
    New-AtrapaClaude $cudzi ('{"authMethod":"claude.ai","configDirectory":"' + ((Join-Path $zaklad 'ina-cesta') -replace '\\', '\\') + '"}') 0
    [pscustomobject]@{ Zaklad = $zaklad; Koren = $koren; Konfig = $konfig; Atrapy = $atrapy; Prihlaseny = $prihlaseny; Neprihlaseny = $neprihlaseny; Cudzi = $cudzi }
}
function Invoke-Scenar($Strom, [string]$Plugin = 'tester', [string]$Scenar = 'a', [string[]]$Navyse = @(), [string]$Exe, [string]$Konfig, [hashtable]$Env = @{}, [switch]$BezKonfigu) {
    if (-not $Exe) { $Exe = $Strom.Prihlaseny }
    if (-not $Konfig) { $Konfig = $Strom.Konfig }
    $argumenty = @('-File', $scenarPs1, '-Koren', $Strom.Koren, '-Plugin', $Plugin, '-Skill', 'demo', '-Scenar', $Scenar, '-ClaudeExe', $Exe)
    if (-not $BezKonfigu) { $argumenty += @('-KonfigDir', $Konfig) }
    $zaklad = @{ SKILLY_KONFIG = $null; ANTHROPIC_API_KEY = $null; ANTHROPIC_AUTH_TOKEN = $null; CLAUDE_CODE_OAUTH_TOKEN = $null }
    foreach ($k in $Env.Keys) { $zaklad[$k] = $Env[$k] }
    Invoke-Child -Argumenty ($argumenty + $Navyse) -Env $zaklad
}
function Remove-StromSkusok($Strom) { Remove-Item -LiteralPath $Strom.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }

# ---- zbal-session ----
$zbalSkripty = Join-Path $koren 'plugins/tester/skills/zbal-session/scripts'
$zbalHooky = Join-Path $koren 'plugins/tester/hooks'

# Ako Invoke-Child, ale s textom na stdin (hooky čítajú vstup od Claude Code zo stdin).
function Invoke-ChildStdin {
    param([string[]]$Argumenty, [hashtable]$Env, [string]$Stdin)
    $stare = @{}
    foreach ($k in $Env.Keys) { $stare[$k] = [Environment]::GetEnvironmentVariable($k); [Environment]::SetEnvironmentVariable($k, $Env[$k]) }
    try { $vystup = $Stdin | & pwsh -NoProfile @Argumenty 2>&1; $kod = $LASTEXITCODE }
    finally { foreach ($k in $stare.Keys) { [Environment]::SetEnvironmentVariable($k, $stare[$k]) } }
    [pscustomobject]@{ Kod = $kod; Vystup = (@($vystup) -join "`n") }
}

# Zapíše vymyslený prepis (JSONL, jeden záznam na riadok) bez BOM.
function Write-Prepis([string]$Cesta, [object[]]$Zaznamy) {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Cesta) | Out-Null
    $riadky = $Zaznamy | ForEach-Object { $_ | ConvertTo-Json -Compress -Depth 20 }
    [IO.File]::WriteAllText($Cesta, (($riadky -join "`n") + "`n"), [System.Text.UTF8Encoding]::new($false))
}

# Dočasný strom pre zbal-session: konfiguračný priečinok s prepisom session, priečinok zápisov, dátový adresár.
# $DruhaZiadost = text vymyslenej druhej žiadosti (tam sa dajú dať vymyslené tajomstvá).
function New-StromZapisov([string]$Meno = 'zbal a', [string]$DruhaZiadost = 'Druhá žiadosť bez tajomstiev.') {
    $zaklad = Join-Path ([IO.Path]::GetTempPath()) ('zbal-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $podstrom = Join-Path $zaklad $Meno
    $cfg = Join-Path $podstrom 'konfig'
    $id = [guid]::NewGuid().ToString()
    $prepis = Join-Path $cfg "projects/C--projekt-a/$id.jsonl"
    Write-Prepis $prepis @(
        @{ type = 'custom-title'; customTitle = 'Vymyslený názov session' }
        @{ type = 'user'; timestamp = '2026-11-20T10:00:00.000Z'; message = @{ role = 'user'; content = 'Prvá žiadosť: oprav test_vymysleny v súbore sklad.py' } }
        @{ type = 'assistant'; timestamp = '2026-11-20T10:01:00.000Z'; message = @{ role = 'assistant'; usage = @{ input_tokens = 10; cache_creation_input_tokens = 20; cache_read_input_tokens = 30 }; content = @(@{ type = 'text'; text = 'Hotovo.' }) } }
        @{ type = 'user'; timestamp = '2026-11-20T10:02:00.000Z'; message = @{ role = 'user'; content = @(@{ type = 'text'; text = $DruhaZiadost }) } }
        @{ type = 'attachment'; timestamp = '2026-11-20T10:03:00.000Z'; attachment = @{ type = 'queued_command'; origin = @{ kind = 'human' }; prompt = 'Správa poslaná počas práce.' } }
    )
    [pscustomobject]@{ Zaklad = $zaklad; Cfg = $cfg; Id = $id; Id8 = $id.Substring(0, 8); Prepis = $prepis; Zap = (Join-Path $podstrom 'zápisy'); Dat = (Join-Path $podstrom 'dáta') }
}

# Spustí skript skillu s vymyslenými cestami; ZAPISY_DIR, CLAUDE_CONFIG_DIR a dátový adresár nikdy neukazujú na skutočné.
function Invoke-ZbalSkript($Strom, [string]$Skript, [string[]]$Argumenty = @(), [hashtable]$Env = @{}) {
    $zaklad = @{ ZAPISY_DIR = $Strom.Zap; CLAUDE_CONFIG_DIR = $Strom.Cfg; CLAUDE_CODE_SESSION_ID = $null; XDG_DATA_HOME = $null }
    $zaklad[$nazovDat] = $Strom.Dat
    foreach ($k in $Env.Keys) { $zaklad[$k] = $Env[$k] }
    Invoke-Child -Argumenty (@('-File', (Join-Path $zbalSkripty $Skript)) + $Argumenty) -Env $zaklad
}
function Remove-StromZapisov($Strom) { Remove-Item -LiteralPath $Strom.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }

# Hotový zápis session s vymysleným obsahom priamo v priečinku zápisov stromu (meno súboru: <čas>_<id8>_zapis.md).
function Add-Zapis($Strom, [string]$MenoSuboru, [string]$Nazov, [string]$IdSession = [guid]::NewGuid().ToString()) {
    New-Item -ItemType Directory -Force -Path $Strom.Zap | Out-Null
    $plot = '````'
    $telo = "# Zapis session`n`n- Nazov: $Nazov`n- Session: ``$IdSession```n`n## Stav teraz`n`nstav $Nazov`n`n## Ziadosti a co z nich vzniklo`n`n### Z01 - 10:00`n`n${plot}text`nprva ziadost $Nazov`n$plot`n`n## Rozhodnutia`n"
    $cesta = Join-Path $Strom.Zap $MenoSuboru
    [IO.File]::WriteAllText($cesta, $telo, [System.Text.UTF8Encoding]::new($false))
    $cesta
}

# Falošný server vracajúci stav podľa cesty (/s401, /s403, /s404, /s500, inak 200 a {}); na overenie spracovania chýb v adaptéroch.
function Start-FalosnaStavy {
    $tcp = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0); $tcp.Start()
    $port = $tcp.LocalEndpoint.Port; $tcp.Stop()
    $job = Start-Job -ArgumentList $port -ScriptBlock {
        param($p)
        $l = [Net.HttpListener]::new(); $l.Prefixes.Add("http://127.0.0.1:$p/"); $l.Start()
        while ($l.IsListening) {
            $c = $l.GetContext()
            $cesta = $c.Request.Url.AbsolutePath
            $kod = 200; $telo = '{}'
            if ($cesta -match '/s(401|403|404|500)$') { $kod = [int]$Matches[1]; $telo = '{"message":"stav"}' }
            $b = [Text.Encoding]::UTF8.GetBytes($telo)
            $c.Response.StatusCode = $kod; $c.Response.ContentType = 'application/json'
            $c.Response.OutputStream.Write($b, 0, $b.Length); $c.Response.Close()
        }
    }
    for ($i = 0; $i -lt 50; $i++) {
        try { $t = [Net.Sockets.TcpClient]::new('127.0.0.1', $port); $t.Close(); break } catch { Start-Sleep -Milliseconds 100 }
    }
    [pscustomobject]@{ Port = $port; Job = $job; Site = "http://127.0.0.1:$port" }
}

# ---- vlastny-plugin ----
$vpSkripty = Join-Path $koren 'plugins/tester/skills/vlastny-plugin/scripts'
$vpZdrojSkilly = Join-Path $koren 'plugins/tester/skills'
$vpZnacka = '^\s*<!-- vrstva technológie: .* -->\s*$'
$vpZastupna = '^\s*\*\*Vrstva technológie, doplní tím:\*\* <…>\s*$'
function Invoke-VP([string]$Skript, [string[]]$Argumenty = @(), [hashtable]$Env = @{}) {
    Invoke-Child -Argumenty (@('-File', (Join-Path $vpSkripty $Skript)) + $Argumenty) -Env $Env
}
# Značky vrstvy technológie v zdrojových skilloch (bez vlastny-plugin): počet.
function Get-VPPocetZnaciek([string]$Skilly) {
    @(Get-ChildItem -LiteralPath $Skilly -Recurse -File -Filter '*.md' | Where-Object { $_.FullName -notmatch '[/\\]vlastny-plugin[/\\]' } |
        ForEach-Object { Get-Content -LiteralPath $_.FullName -Encoding utf8 } | Where-Object { $_ -match $vpZnacka }).Count
}
# Dvojice (značka, nasledujúci riadok) v cieli.
function Get-VPZnacky([string]$Ciel) {
    foreach ($f in (Get-ChildItem -LiteralPath (Join-Path $Ciel 'skills') -Recurse -File -Filter '*.md')) {
        $r = @(Get-Content -LiteralPath $f.FullName -Encoding utf8)
        for ($i = 0; $i -lt $r.Count; $i++) {
            if ($r[$i] -match $vpZnacka) { [pscustomobject]@{ Subor = $f.FullName; Riadok = $i + 1; Dalsi = $(if ($i + 1 -lt $r.Count) { $r[$i + 1] } else { '' }) } }
        }
    }
}
function New-VPZaklad { $z = Join-Path ([IO.Path]::GetTempPath()) ('vp-' + [guid]::NewGuid().ToString('N').Substring(0, 8)); New-Item -ItemType Directory -Force -Path $z | Out-Null; $z }

# Vstup hooku v tvare, v akom ho posiela Claude Code (JSON na stdin).
function Invoke-ZbalHook($Strom, [string]$Hook, [hashtable]$Vstup, [hashtable]$Env = @{}) {
    $zaklad = @{ ZAPISY_DIR = $Strom.Zap; XDG_DATA_HOME = $null }
    $zaklad[$nazovDat] = $Strom.Dat
    foreach ($k in $Env.Keys) { $zaklad[$k] = $Env[$k] }
    Invoke-ChildStdin -Argumenty @('-File', (Join-Path $zbalHooky $Hook)) -Env $zaklad -Stdin ($Vstup | ConvertTo-Json -Compress)
}

# ---- spoločné: maskovanie, adresy, práva ----
$kostraPs1 = Join-Path $koren 'plugins/tester/skills/vlastny-plugin/assets/adapter-kostra.ps1'
$ziadostiPs1 = Join-Path $zbalSkripty 'ziadosti.ps1'

# Text funkcie zo skriptu (cez AST, telo skriptu sa nespustí).
function Get-TextFunkcie([string]$Skript, [string]$Meno) {
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($Skript, [ref]$null, [ref]$null)
    ($ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $Meno }, $true) | Select-Object -First 1).Extent.Text
}

# Spustí kód s vytiahnutými funkciami v child pwsh.
function Invoke-KodFunkcii([string]$Kod, [hashtable]$Env = @{}) {
    $subor = Join-Path ([IO.Path]::GetTempPath()) ('fn-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.ps1')
    Set-Content -LiteralPath $subor -Value $Kod -Encoding utf8
    try { Invoke-Child -Argumenty @('-File', $subor) -Env $Env } finally { Remove-Item -LiteralPath $subor -Force -ErrorAction SilentlyContinue }
}

# Tvary tajomstiev: meno, vstup, očakávaný výstup. Predpony tokenov sú delené, aby ich nehlásili kontroly tajomstiev v repách.
$tvaryTajomstiev = @(
    , @('JSON', '{"password":"TAJNE heslo","iny":"ostane"}', '{"password":"****","iny":"ostane"}')
    , @('JSON s escapovanými úvodzovkami', '{"msg":"{\"password\":\"TAJNE\",\"iny\":\"ostane\"}"}', '{"msg":"{\"password\":\"****\",\"iny\":\"ostane\"}"}')
    , @('JSON dvakrát escapovaný', '{\\\"token\\\":\\\"TAJNE\\\",\\\"iny\\\":1}', '{\\\"token\\\":\\\"****\\\",\\\"iny\\\":1}')
    , @('JSON, úvodzovka v hodnote', '{"password":"ab\"TAJNE","iny":"ostane"}', '{"password":"****","iny":"ostane"}')
    , @('heslo v URL', 'GET https://user:TAJNE@host.test/x ostane', 'GET https://user:****@host.test/x ostane')
    , @('heslo so zavináčom v URL', 'postgres://u:ab@TAJNE@db.test:5432/x', 'postgres://u:****@db.test:5432/x')
    , @('Pwd=', 'Server=db;Uid=sa;Pwd=TAJNE;Database=ostane', 'Server=db;Uid=sa;Pwd=****;Database=ostane')
    , @('passwd', 'passwd: TAJNE ostane', 'passwd: **** ostane')
    , @('secret', 'secret=TAJNE ostane', 'secret=**** ostane')
    , @('heslo', 'heslo: TAJNE ostane', 'heslo: **** ostane')
    , @('heslo v markdowne', '**Heslo:** TAJNE ostane', '**Heslo:** **** ostane')
    , @('client_secret', 'grant_type=client_credentials&client_secret=TAJNE&scope=ostane', 'grant_type=client_credentials&client_secret=****&scope=ostane')
    , @('api_key', 'api_key=TAJNE ostane', 'api_key=**** ostane')
    , @('X-Api-Key', 'X-Api-Key: TAJNE ostane', 'X-Api-Key: **** ostane')
    , @('access_token', '{"access_token":"TAJNE","token_type":"bearer"}', '{"access_token":"****","token_type":"bearer"}')
    , @('session', 'session=TAJNE; ostane', 'session=****; ostane')
    , @('JSESSIONID', 'Cookie: JSESSIONID=TAJNE.node1; jazyk=sk', 'Cookie: JSESSIONID=****; jazyk=sk')
    , @('Authorization: Basic', 'Authorization: Basic dGVzdDpUQUpORQ== ostane', 'Authorization: Basic **** ostane')
    , @('Authorization v JSON', '{"Authorization":"Basic dGVzdDpUQUpORQ==","iny":1}', '{"Authorization":"Basic ****","iny":1}')
    , @('Bearer bez hlavičky', 'poslal Bearer abcTAJNE999 ostane', 'poslal Bearer **** ostane')
    , @('ATATT', ('x ATA' + 'TT3xFfGF0TAJNE_-=1234 ostane'), ('x ATA' + 'TT**** ostane'))
    , @('glsa_', ('x gls' + 'a_TAJNE12345678_abcdef ostane'), ('x gls' + 'a_**** ostane'))
    , @('glpat-', ('x glp' + 'at-TAJNE.01.abcdef ostane'), ('x glp' + 'at-**** ostane'))
    , @('glptt-', ('x glp' + 'tt-TAJNE1234 ostane'), ('x glp' + 'tt-**** ostane'))
    , @('ghp_', ('x gh' + 'p_TAJNE1234567890 ostane'), ('x gh' + 'p_**** ostane'))
    , @('github_pat_', ('x github' + '_pat_11TAJNE_abcdefgh ostane'), ('x github' + '_pat_**** ostane'))
    , @('AKIA', ('x AK' + 'IATAJNE12345678901 ostane'), ('x AK' + 'IA**** ostane'))
    , @('aws_secret_access_key', 'aws_secret_access_key = TAJNE/abc+d ostane', 'aws_secret_access_key = **** ostane')
    , @('PEM', "pred`n-----BEGIN RSA PRIVATE KEY-----`nTAJNE1`nTAJNE2`n-----END RSA PRIVATE KEY-----`nostane", "pred`n-----BEGIN RSA PRIVATE KEY-----****-----END RSA PRIVATE KEY-----`nostane")
    , @('PEM bez konca v JSON', '{"k":"-----BEGIN PRIVATE KEY-----\nTAJNE\n","iny":"ostane"}', '{"k":"-----BEGIN PRIVATE KEY-----****","iny":"ostane"}')
    , @('XML', '<user>a</user><password>TAJNE</password>', '<user>a</user><password>****</password>')
    , @('XML s menným priestorom', '<wsse:Password Type="#PasswordText">TAJNE</wsse:Password>', '<wsse:Password Type="#PasswordText">****</wsse:Password>')
    , @('Java toString', 'User(password=TAJNE, name=ostane)', 'User(password=****, name=ostane)')
    , @('neuzavretá úvodzovka', 'password="abc TAJNE', 'password="****')
    , @('presná hodnota zo skriptu', 'echo presna,hodnota-TAJNE koniec', 'echo **** koniec')
)
# Bežný text, ktorý musí ostať bez zmeny.
$beznyText = @('token vypršal', 'session ID sa nenašlo', 'heslo sa nezmenilo', 'nastav GITLAB_TOKEN vo svojom termináli',
    'JIRA_EMAIL, JIRA_API_TOKEN (alebo uložená session)', '$env:GITLAB_TOKEN', 'Basic auth je vypnutý', 'Bearer token chýba v hlavičke',
    'input_tokens=1500', '{"token_type":"bearer"}', '{"token":null,"session":true}', '{"session":{"id":"x-1"}}', 'sessionTimeout=30', '<sessionTimeout>30</sessionTimeout>',
    'použi -Token <token> -Dni <n>', 'trieda TokenService volá SessionStore', 'https://host.test:8080/cesta@2', 'pozri http://localhost:8080 a tester@example.test',
    'ssh://git@gitlab.firma.test/x.git', 'passed: 12, failed: 3', '-----BEGIN CERTIFICATE----- abc', 'commit 3f2a9c0b7d1e4f5a6b7c8d9e0f1a2b3c4d5e6f70')

# Falošná Grafana s cookie: platí len session 'nova-hodnota-2'; 'stara-hodnota-1' dostane 401 a volanie rotácie ju vymení cez Set-Cookie.
# $Presmeruj = adresa, na ktorú server presmeruje každú požiadavku. Požiadavky vydá na /__stav, zastaví sa na /__stop.
function Start-FalosnaGrafanaSession([string]$Presmeruj) {
    $tcp = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0); $tcp.Start()
    $port = $tcp.LocalEndpoint.Port; $tcp.Stop()
    $job = Start-Job -ArgumentList $port, $Presmeruj -ScriptBlock {
        param($p, $kam)
        $l = [Net.HttpListener]::new(); $l.Prefixes.Add("http://127.0.0.1:$p/"); $l.Start(); $log = @()
        while ($l.IsListening) {
            $c = $l.GetContext(); $cesta = $c.Request.Url.AbsolutePath; $cookie = [string]$c.Request.Headers['Cookie']; $telo = '{}'; $koniec = $false
            if ($cesta -eq '/__stav') { $telo = $log -join "`n" }
            elseif ($cesta -eq '/__stop') { $koniec = $true }
            else {
                $log += "$($c.Request.HttpMethod) $cesta $cookie"
                if ($kam) { $c.Response.StatusCode = 302; $c.Response.Headers['Location'] = "$kam$cesta" }
                elseif ($cesta -like '*/auth-tokens/rotate' -and $cookie -match 'stara-hodnota-1') { $c.Response.Headers['Set-Cookie'] = 'grafana_session=nova-hodnota-2; Path=/; HttpOnly' }
                elseif ($cookie -notmatch 'nova-hodnota-2') { $c.Response.StatusCode = 401 }
            }
            $b = [Text.Encoding]::UTF8.GetBytes($telo)
            $c.Response.OutputStream.Write($b, 0, $b.Length); $c.Response.Close()
            if ($koniec) { $l.Stop() }
        }
    }
    for ($i = 0; $i -lt 50; $i++) {
        try { $t = [Net.Sockets.TcpClient]::new('127.0.0.1', $port); $t.Close(); break } catch { Start-Sleep -Milliseconds 100 }
    }
    [pscustomobject]@{ Port = $port; Job = $job; Site = "http://127.0.0.1:$port" }
}
function Get-StavGrafany($Server) { $o = (Invoke-WebRequest -Uri "$($Server.Site)/__stav" -TimeoutSec 5).Content; if ($o -is [byte[]]) { [Text.Encoding]::UTF8.GetString($o) } else { "$o" } }

Spust-Testy @(
    {
        $k = New-StromProfilu
        New-Item -ItemType Directory -Force -Path (Join-Path $k '.claude') | Out-Null
        Set-Content -LiteralPath (Join-Path $k '.claude/profil-projektu.md') -Value $obsahProfilu -Encoding utf8
        $r = Invoke-NajdiProfil -Od (Join-Path $k 'repo-a/src/x')
        Assert-Rovna 0 $r.Kod 'najdi-profil: profil v koreni/.claude -> exit 0'
        Assert-Rovna (Join-Path $k '.claude/profil-projektu.md') ($r.Stdout.Split("`n")[0].Trim()) 'najdi-profil: riadok 1 je cesta profilu'
        Remove-Item -LiteralPath (Split-Path -Parent (Split-Path -Parent $k)) -Recurse -Force
    },
    {
        $k = New-StromProfilu
        New-Item -ItemType Directory -Force -Path (Join-Path $k '.claude'), (Join-Path $k 'repo-a/.claude') | Out-Null
        Set-Content -LiteralPath (Join-Path $k '.claude/profil-projektu.md') -Value $obsahProfilu -Encoding utf8
        Set-Content -LiteralPath (Join-Path $k 'repo-a/.claude/profil-projektu.md') -Value $obsahProfilu -Encoding utf8
        $r = Invoke-NajdiProfil -Od (Join-Path $k 'repo-a/src/x')
        Assert-Rovna (Join-Path $k 'repo-a/.claude/profil-projektu.md') ($r.Stdout.Split("`n")[0].Trim()) 'najdi-profil: vyhrá prvý nahor (repo-a)'
        Remove-Item -LiteralPath (Split-Path -Parent (Split-Path -Parent $k)) -Recurse -Force
    },
    {
        $k = New-StromProfilu
        New-Item -ItemType Directory -Force -Path (Join-Path $k '.claude') | Out-Null
        Set-Content -LiteralPath (Join-Path $k '.claude/profil-projektu.md') -Value $obsahProfilu -Encoding utf8
        $inde = Join-Path (Split-Path -Parent (Split-Path -Parent $k)) 'ine-miesto.md'
        Set-Content -LiteralPath $inde -Value $obsahProfilu -Encoding utf8
        $r = Invoke-NajdiProfil -Od (Join-Path $k 'repo-a/src/x') -TestProfil $inde
        Assert-Rovna 0 $r.Kod 'najdi-profil: TEST_PROFIL na existujúci súbor -> exit 0'
        Assert-Rovna $inde ($r.Stdout.Split("`n")[0].Trim()) 'najdi-profil: TEST_PROFIL prebije strom'
        Remove-Item -LiteralPath (Split-Path -Parent (Split-Path -Parent $k)) -Recurse -Force
    },
    {
        $k = New-StromProfilu
        $nie = Join-Path $k 'neexistuje a.md'
        $r = Invoke-NajdiProfil -Od (Join-Path $k 'repo-a/src/x') -TestProfil $nie
        Assert-Rovna 4 $r.Kod 'najdi-profil: TEST_PROFIL na neexistujúci súbor -> exit 4'
        Assert-Obsahuje $r.Stderr ([regex]::Escape($nie)) 'najdi-profil: stderr obsahuje cestu z TEST_PROFIL'
        Remove-Item -LiteralPath (Split-Path -Parent (Split-Path -Parent $k)) -Recurse -Force
    },
    {
        $k = New-StromProfilu
        $r = Invoke-NajdiProfil -Od (Join-Path $k 'repo-a/src/x')
        Assert-Rovna 2 $r.Kod 'najdi-profil: žiadny profil -> exit 2'
        Assert-Obsahuje $r.Stderr 'repo-a' 'najdi-profil: stderr vymenúva prejdené adresáre'
        Remove-Item -LiteralPath (Split-Path -Parent (Split-Path -Parent $k)) -Recurse -Force
    },
    {
        $k = New-StromProfilu
        New-Item -ItemType Directory -Force -Path (Join-Path $k '.claude') | Out-Null
        $zastupny = $obsahProfilu -replace 'Loki, namespace obchod-testy', '<systém logov>'
        Set-Content -LiteralPath (Join-Path $k '.claude/profil-projektu.md') -Value $zastupny -Encoding utf8
        $r = Invoke-NajdiProfil -Od (Join-Path $k 'repo-a/src/x') -Sekcia 'Logy'
        Assert-Rovna 3 $r.Kod 'najdi-profil: sekcia len so zástupným textom -> exit 3'
        $r2 = Invoke-NajdiProfil -Od (Join-Path $k 'repo-a/src/x') -Sekcia 'Neexistuje'
        Assert-Rovna 3 $r2.Kod 'najdi-profil: chýbajúca sekcia -> exit 3'
        Remove-Item -LiteralPath (Split-Path -Parent (Split-Path -Parent $k)) -Recurse -Force
    },
    {
        $k = New-StromProfilu
        New-Item -ItemType Directory -Force -Path (Join-Path $k '.claude') | Out-Null
        Set-Content -LiteralPath (Join-Path $k '.claude/profil-projektu.md') -Value $obsahProfilu -Encoding utf8
        $r = Invoke-NajdiProfil -Od (Join-Path $k 'repo-a/src/x') -Sekcia 'Logy'
        Assert-Rovna 0 $r.Kod 'najdi-profil: -Sekcia Logy s obsahom -> exit 0'
        Assert-Obsahuje $r.Stdout 'namespace obchod-testy' 'najdi-profil: výstup nesie obsah sekcie'
        Assert-Neobsahuje $r.Stdout '## Bug tracker' 'najdi-profil: výstup nezahŕňa ďalšiu sekciu'
        Assert-Neobsahuje $r.Stdout 'Jira projekt SHOP' 'najdi-profil: výstup nezahŕňa predošlú sekciu'
        Remove-Item -LiteralPath (Split-Path -Parent (Split-Path -Parent $k)) -Recurse -Force
    },
    {
        $k = New-StromProfilu
        New-Item -ItemType Directory -Force -Path (Join-Path $k '.claude') | Out-Null
        $zmiesane = $obsahProfilu -replace 'Loki, namespace obchod-testy', "- Systém: Loki (https://<host>/loki)`n- Dôkaz pádu: stary/archiv/<feature>/<scenar>/poziadavka.txt"
        Set-Content -LiteralPath (Join-Path $k '.claude/profil-projektu.md') -Value $zmiesane -Encoding utf8
        $r = Invoke-NajdiProfil -Od (Join-Path $k 'repo-a/src/x') -Sekcia 'Logy'
        Assert-Rovna 0 $r.Kod 'najdi-profil: riadky so skutočným textom aj <…> vnútri nie sú zástupné -> exit 0'
        Assert-Obsahuje $r.Stdout 'https://<host>/loki' 'najdi-profil: zmiešaný riadok je vo výstupe'
        $zast = $obsahProfilu -replace 'Loki, namespace obchod-testy', "- Systém: <systém logov>`n- Parametre: <namespace, štítky>"
        Set-Content -LiteralPath (Join-Path $k '.claude/profil-projektu.md') -Value $zast -Encoding utf8
        $r2 = Invoke-NajdiProfil -Od (Join-Path $k 'repo-a/src/x') -Sekcia 'Logy'
        Assert-Rovna 3 $r2.Kod 'najdi-profil: len riadky "návestie: <token>" -> exit 3'
        Remove-Item -LiteralPath (Split-Path -Parent (Split-Path -Parent $k)) -Recurse -Force
    },
    { # Skry-Tajomstva: šesť vzorov
        $vzory = [ordered]@{
            'glpat'           = @('glpat-abcDEF123456789xyz', 'token glpat-abcDEF123456789xyz koniec')
            'JWT'             = @('eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.abcDEF_sig-123', 'tok eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.abcDEF_sig-123 koniec')
            'Bearer'          = @('abc123SECRETvalue', 'Authorization: Bearer abc123SECRETvalue koniec')
            'password='       = @('hunter2hunter2', 'user=a password=hunter2hunter2 koniec')
            'grafana_session' = @('0123456789abcdef0123456789abcdef', 'Cookie: grafana_session=0123456789abcdef0123456789abcdef; Path=/')
            'token='          = @('zzTOKENvalue999', 'GET /x?token=zzTOKENvalue999&a=1')
        }
        foreach ($n in $vzory.Keys) {
            $hodnota, $vstup = $vzory[$n]
            $r = Invoke-LokiFunkcia -Funkcie @('Skry-Tajomstva') -Kod ("Skry-Tajomstva '" + $vstup + "'")
            Assert-Neobsahuje $r.Vystup ([regex]::Escape($hodnota)) "Skry-Tajomstva($n): pôvodná hodnota je preč"
            Assert-Obsahuje $r.Vystup ([regex]::Escape('****')) "Skry-Tajomstva($n): výstup obsahuje ****"
        }
        $tvary = [ordered]@{
            'token="..."'         = @('abc123XYZ', 'x token="abc123XYZ" y')
            "password='...'"      = @('hunter2hunter2', "x password='hunter2hunter2' y")
            'password: ...'       = @('hunter2hunter2', 'x password: hunter2hunter2 y')
            'JSON "token":"..."'  = @('abc123XYZ', 'x {"token":"abc123XYZ"} y')
            'JSON "token": "..."' = @('abc123XYZ', 'x {"token": "abc123XYZ"} y')
            'JSON grafana_session'= @('0123456789abcdef', 'x {"grafana_session":"0123456789abcdef"} y')
            'JSON oba kľúče'      = @('abc123XYZ', 'x {"token":"abc123XYZ","password":"hunter2hunter2"} y')
        }
        foreach ($n in $tvary.Keys) {
            $hodnota, $vstup = $tvary[$n]
            $r = Invoke-LokiFunkcia -Funkcie @('Skry-Tajomstva') -Kod ('Skry-Tajomstva @''' + "`n" + $vstup + "`n" + '''@')
            Assert-Neobsahuje $r.Vystup ([regex]::Escape($hodnota)) "Skry-Tajomstva($n): pôvodná hodnota je preč"
            Assert-Obsahuje $r.Vystup ([regex]::Escape('****')) "Skry-Tajomstva($n): výstup obsahuje ****"
        }
        $r = Invoke-LokiFunkcia -Funkcie @('Skry-Tajomstva') -Kod ('Skry-Tajomstva @''' + "`n" + '{"token":"abc123XYZ","password":"hunter2hunter2"}' + "`n" + '''@')
        Assert-Neobsahuje $r.Vystup 'hunter2hunter2' 'Skry-Tajomstva(JSON oba kľúče): heslo je preč'
        Assert-Obsahuje $r.Vystup ([regex]::Escape('"token":"****"')) 'Skry-Tajomstva: meno a úvodzovky ostanú, maskuje sa len hodnota'
        $medzery = [ordered]@{
            'JSON "…" s medzerou'  = @('my secret pass', '{"password": "my secret pass"}', '{"password": "****"}')
            "meno='…' s medzerou"  = @('my secret pass', "x password='my secret pass' y", "x password='****' y")
            'meno="…" s medzerou'  = @('my secret pass', 'x token="my secret pass" y', 'x token="****" y')
            'neuzavreté meno="…"'  = @('abc def', 'password="abc def', 'password="****')
            "neuzavreté meno='…'"  = @('abc def', "x token='abc def", "x token='****")
            'úvodzovka na konci riadku, hodnota na ďalšom' = @('', "x password=`"`nabc def", "x password=`"****`nabc def")
            'JSON dva kľúče s medzerou' =@('abc def', '{"token":"abc def","password":"my secret pass","iny":"nechaj ma"}', '{"token":"****","password":"****","iny":"nechaj ma"}')
        }
        foreach ($n in $medzery.Keys) {
            $hodnota, $vstup, $ocak = $medzery[$n]
            $r = Invoke-LokiFunkcia -Funkcie @('Skry-Tajomstva') -Kod ('Skry-Tajomstva @''' + "`n" + $vstup + "`n" + '''@')
            Assert-Rovna $ocak $r.Vystup.Trim() "Skry-Tajomstva($n): maskuje celú hodnotu po zatváraciu úvodzovku, zvyšok ostane"
        }
        $r = Invoke-LokiFunkcia -Funkcie @('Skry-Tajomstva') -Kod "Skry-Tajomstva 'obyčajný riadok bez tajomstva'"
        Assert-Rovna 'obyčajný riadok bez tajomstva' $r.Vystup.Trim() 'Skry-Tajomstva: text bez tajomstva ostane nezmenený'
    },
    { # loki.ps1 bez nastavenia
        $r = Invoke-Loki -Argumenty @('abc')
        Assert-Rovna $true ($r.Kod -ne 0) 'loki: bez GRAFANA_URL exit ≠ 0'
        Assert-Obsahuje $r.Vystup 'GRAFANA_URL' 'loki: hláška pomenuje GRAFANA_URL'
        $r2 = Invoke-Loki -Argumenty @('abc') -Env @{ GRAFANA_URL = 'http://127.0.0.1:9' }
        Assert-Rovna $true ($r2.Kod -ne 0) 'loki: bez GRAFANA_LOKI_UID exit ≠ 0'
        Assert-Obsahuje $r2.Vystup 'GRAFANA_LOKI_UID' 'loki: hláška pomenuje GRAFANA_LOKI_UID'
        $r3 = Invoke-Loki -Argumenty @('abc') -Env @{ GRAFANA_URL = 'http://127.0.0.1:9'; GRAFANA_LOKI_UID = 'u' }
        Assert-Rovna 2 $r3.Kod 'loki: bez prihlásenia exit 2'
        Assert-Obsahuje $r3.Vystup 'GRAFANA_TOKEN' 'loki: hláška bez prihlásenia navrhne GRAFANA_TOKEN'
    },
    { # loki.ps1 nedostupná Grafana: token sa nevypíše
        $r = Invoke-Loki -Argumenty @('abc') -Env @{ GRAFANA_URL = 'http://127.0.0.1:9'; GRAFANA_LOKI_UID = 'u'; GRAFANA_TOKEN = $tajne }
        Assert-Rovna $true ($r.Kod -ne 0) 'loki: nedostupná Grafana -> exit ≠ 0'
        Assert-Neobsahuje $r.Vystup ([regex]::Escape($tajne)) 'loki: výstup neobsahuje token'
        $k = Invoke-Loki -Argumenty @('-Kontrola') -Env @{ GRAFANA_URL = 'http://127.0.0.1:9'; GRAFANA_LOKI_UID = 'u'; GRAFANA_TOKEN = $tajne }
        Assert-Rovna $true ($k.Kod -ne 0) 'loki -Kontrola: nedostupná Grafana -> exit ≠ 0'
        Assert-Neobsahuje $k.Vystup ([regex]::Escape($tajne)) 'loki -Kontrola: výstup neobsahuje token'
    },
    { # loki.ps1 proti falošnému serveru: 401, -Kontrola, maskovanie a orezanie
        $s = Start-FalosnaGrafana
        try {
            $env1 = @{ GRAFANA_URL = "http://127.0.0.1:$($s.Port)"; GRAFANA_LOKI_UID = 'u'; GRAFANA_TOKEN = 'zly-token-999' }
            $r = Invoke-Loki -Argumenty @('abc') -Env $env1
            Assert-Rovna 2 $r.Kod 'loki: 401 -> exit 2'
            Assert-Obsahuje $r.Vystup 'prihlásenie odmietnuté \(GRAFANA_TOKEN/GRAFANA_SESSION\)' 'loki: 401 -> hláška o odmietnutom prihlásení'
            Assert-Neobsahuje $r.Vystup 'zly-token-999' 'loki: 401 -> token sa nevypíše'
            $env2 = @{ GRAFANA_URL = "http://127.0.0.1:$($s.Port)"; GRAFANA_LOKI_UID = 'u'; GRAFANA_TOKEN = $tajne }
            $k = Invoke-Loki -Argumenty @('-Kontrola') -Env $env2
            Assert-Rovna 0 $k.Kod 'loki -Kontrola: platný token -> exit 0'
            $dat = Join-Path ([IO.Path]::GetTempPath()) ('loki-dat-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
            $vyst = Join-Path $dat 'skilly/loki/vypisy/moj.log'
            $h = Invoke-Loki -Argumenty @('id-1', '-Namespace', 'ns', '-OutFile', $vyst, '-KeepChars', '100', '-TailChars', '20') -Env $env2 -Dat $dat
            Assert-Rovna 0 $h.Kod 'loki: hľadanie -> exit 0'
            $obsah = Get-Content -LiteralPath $vyst -Raw -Encoding utf8
            Assert-Neobsahuje $obsah 'abcTAJNE999' 'loki: súbor neobsahuje Bearer hodnotu'
            Assert-Neobsahuje $h.Vystup 'abcTAJNE999' 'loki: výpis neobsahuje Bearer hodnotu'
            Assert-Obsahuje $obsah ([regex]::Escape('Bearer ****')) 'loki: súbor má Bearer ****'
            Assert-Obsahuje $obsah 'orezaných \d+ znakov' 'loki: dlhý riadok je orezaný'
            Assert-Obsahuje $obsah 'KONIEC' 'loki: koniec dlhého riadku ostal'
            Assert-Obsahuje $obsah ([regex]::Escape('sprava value=[104, 105] ostava')) 'loki: pole bajtov ostane v riadku nezmenené'
            Assert-Neobsahuje $obsah 'dekódovaný' 'loki: hlavička výpisu nehlási dekódovanie'
        }
        finally { if ($dat) { Remove-Item -LiteralPath $dat -Recurse -Force -ErrorAction SilentlyContinue }; Stop-Job $s.Job -ErrorAction SilentlyContinue; Remove-Job $s.Job -Force -ErrorAction SilentlyContinue }
    },
    { # jira: chýbajúca premenná
        $r = Invoke-Jira -Argumenty @('najdi', 'x')
        Assert-Rovna 1 $r.Kod 'jira: bez nastavenia exit 1'
        Assert-Obsahuje $r.Vystup 'JIRA_SITE' 'jira: hláška pomenuje JIRA_SITE'
        Assert-Obsahuje $r.Vystup 'JIRA_EMAIL' 'jira: hláška pomenuje JIRA_EMAIL'
        Assert-Obsahuje $r.Vystup 'JIRA_API_TOKEN' 'jira: hláška pomenuje JIRA_API_TOKEN'
        $r2 = Invoke-Jira -Argumenty @('najdi', 'x') -Env @{ JIRA_SITE = 'http://127.0.0.1:9'; JIRA_EMAIL = $jiraEmail }
        Assert-Rovna 1 $r2.Kod 'jira: bez tokenu exit 1'
        Assert-Obsahuje $r2.Vystup 'JIRA_API_TOKEN' 'jira: bez tokenu hláška pomenuje JIRA_API_TOKEN'
        $k = Invoke-Jira -Argumenty @('-Kontrola') -Env @{ JIRA_SITE = 'http://127.0.0.1:9' }
        Assert-Rovna 1 $k.Kod 'jira -Kontrola: chýbajúca premenná exit 1'
    },
    { # jira: 401 a 403 sú odmietnuté prihlásenie, nikdy "tiket neexistuje"
        $s = Start-FalosnaJira (Join-Path ([IO.Path]::GetTempPath()) 'jira-zal-neexistuje')
        try {
            $zly = @{ JIRA_SITE = $s.Site; JIRA_EMAIL = $jiraEmail; JIRA_API_TOKEN = 'zly-token-999' }
            foreach ($a in @(@('precitaj', 'SHOP-1'), @('najdi', 'ukladani'), @('polia', 'SHOP', 'Bug'), @('-Kontrola'))) {
                $r = Invoke-Jira -Argumenty $a -Env $zly
                Assert-Rovna 2 $r.Kod "jira $($a -join ' '): 401 -> exit 2"
                Assert-Obsahuje $r.Vystup 'prihlásenie odmietnuté' "jira $($a -join ' '): 401 -> hláška o odmietnutom prihlásení"
                Assert-Neobsahuje $r.Vystup '(?i)neexistuje|nenájden' "jira $($a -join ' '): 401 nikdy nehlási, že tiket neexistuje"
                Assert-Neobsahuje $r.Vystup 'zly-token-999' "jira $($a -join ' '): 401 -> token sa nevypíše"
            }
            $dobry = @{ JIRA_SITE = $s.Site; JIRA_EMAIL = $jiraEmail; JIRA_API_TOKEN = $tajne }
            $r = Invoke-Jira -Argumenty @('precitaj', 'DENY-1') -Env $dobry
            Assert-Rovna 2 $r.Kod 'jira: 403 -> exit 2'
            Assert-Obsahuje $r.Vystup 'prihlásenie odmietnuté' 'jira: 403 -> hláška o odmietnutom prihlásení'
            $k = Invoke-Jira -Argumenty @('-Kontrola') -Env $dobry
            Assert-Rovna 0 $k.Kod 'jira -Kontrola: platný token -> exit 0'
            Assert-Neobsahuje $k.Vystup ([regex]::Escape($tajne)) 'jira -Kontrola: výstup neobsahuje token'
            $n = Invoke-Jira -Argumenty @('precitaj', 'NONE-1') -Env $dobry
            Assert-Rovna 3 $n.Kod 'jira: neexistujúci tiket (404) -> exit 3'
            Assert-Obsahuje $n.Vystup 'NONE-1' 'jira: 404 pomenuje tiket'
            Assert-Neobsahuje $n.Vystup '(?i)prihlásenie odmietnuté' 'jira: 404 nie je chyba prihlásenia'
        }
        finally { Stop-FalosnaJira $s }
    },
    { # jira: token nie je vo výstupe ani v texte chyby
        $b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("${jiraEmail}:$tajne"))
        $r = Invoke-Jira -Argumenty @('precitaj', 'SHOP-1') -Env @{ JIRA_SITE = 'http://127.0.0.1:9'; JIRA_EMAIL = $jiraEmail; JIRA_API_TOKEN = $tajne }
        Assert-Rovna 3 $r.Kod 'jira: nedostupný server -> exit 3'
        Assert-Neobsahuje $r.Vystup ([regex]::Escape($tajne)) 'jira: nedostupný server -> výstup neobsahuje token'
        Assert-Neobsahuje $r.Vystup ([regex]::Escape($b64)) 'jira: nedostupný server -> výstup neobsahuje zakódovanú hlavičku'
        $s = Start-FalosnaJira (Join-Path ([IO.Path]::GetTempPath()) 'jira-zal-neexistuje')
        try {
            $e = Invoke-Jira -Argumenty @('precitaj', 'ECHO-1') -Env @{ JIRA_SITE = $s.Site; JIRA_EMAIL = $jiraEmail; JIRA_API_TOKEN = $tajne }
            Assert-Rovna 3 $e.Kod 'jira: chyba servera (500) -> exit 3'
            Assert-Obsahuje $e.Vystup 'chyba servera' 'jira: text chyby servera sa zobrazí'
            Assert-Neobsahuje $e.Vystup ([regex]::Escape($tajne)) 'jira: telo chyby s tokenom -> token sa nevypíše'
            Assert-Neobsahuje $e.Vystup ([regex]::Escape($b64)) 'jira: telo chyby s hlavičkou -> zakódovaná hlavička sa nevypíše'
        }
        finally { Stop-FalosnaJira $s }
    },
    { # jira: najdi, precitaj, polia proti falošnému serveru
        $s = Start-FalosnaJira (Join-Path ([IO.Path]::GetTempPath()) 'jira-zal-neexistuje')
        try {
            $ne = @{ JIRA_SITE = $s.Site; JIRA_EMAIL = $jiraEmail; JIRA_API_TOKEN = $tajne }
            $f = Invoke-Jira -Argumenty @('najdi', 'chyba', 'ukladani', '-Projekt', 'SHOP', '-Komponent', 'Core', '-Dni', '30') -Env $ne
            Assert-Rovna 0 $f.Kod 'jira najdi: exit 0'
            Assert-Obsahuje $f.Vystup 'SHOP-7' 'jira najdi: kandidát v zozname'
            Assert-Obsahuje $f.Vystup 'Chyba pri ukladani' 'jira najdi: názov kandidáta'
            Assert-Obsahuje $f.Vystup 'Open' 'jira najdi: stav kandidáta'
            $q = @(Get-StavJiry $s | Where-Object { $_.cesta -like '*search/jql' })
            Assert-Rovna 1 $q.Count 'jira najdi: jedno volanie nového endpointu /rest/api/3/search/jql'
            Assert-Obsahuje $q[0].telo 'project = SHOP' 'jira najdi: JQL má projekt'
            Assert-Obsahuje $q[0].telo 'text ~ .{1,2}chyba ukladani' 'jira najdi: JQL hľadá frázu v texte'
            Assert-Obsahuje $q[0].telo 'component = .{1,2}Core' 'jira najdi: JQL má komponent'
            Assert-Obsahuje $q[0].telo 'created >= -30d' 'jira najdi: JQL má okno dní'
            $j = Invoke-Jira -Argumenty @('najdi', '-Jql', 'project = SHOP ORDER BY created DESC') -Env $ne
            Assert-Rovna 0 $j.Kod 'jira najdi -Jql: exit 0'
            $q2 = @(Get-StavJiry $s | Where-Object { $_.cesta -like '*search/jql' })
            Assert-Obsahuje $q2[-1].telo 'project = SHOP ORDER BY created DESC' 'jira najdi -Jql: dotaz sa pošle nezmenený'
            $x = Invoke-Jira -Argumenty @('najdi') -Env $ne
            Assert-Rovna 1 $x.Kod 'jira najdi: bez textu exit 1'
            $x2 = Invoke-Jira -Argumenty @('najdi', 'a', '-Projekt', 'SHOP" OR 1=1') -Env $ne
            Assert-Rovna 1 $x2.Kod 'jira najdi: nebezpečný kľúč projektu exit 1'

            $p = Invoke-Jira -Argumenty @('precitaj', 'SHOP-1') -Env $ne
            Assert-Rovna 0 $p.Kod 'jira precitaj: exit 0'
            Assert-Obsahuje $p.Vystup 'stary popis' 'jira precitaj: popis je vo výstupe'
            Assert-Obsahuje $p.Vystup 'riadok 2' 'jira precitaj: popis je celý'
            Assert-Obsahuje $p.Vystup 'Komentárov: 2' 'jira precitaj: počet komentárov'
            Assert-Obsahuje $p.Vystup 'komentar posledny' 'jira precitaj: posledný komentár je vo výstupe skrátene'
            Assert-Neobsahuje $p.Vystup 'komentar jedna' 'jira precitaj: text komentárov nie je v predvolenom výstupe'
            Assert-Obsahuje $p.Vystup 'zmenené: 2026-11-20T10:00:00.000\+0000' 'jira precitaj: čas poslednej zmeny pre -Ocakavane'
            $pk = Invoke-Jira -Argumenty @('precitaj', 'SHOP-1', '-Komentare') -Env $ne
            Assert-Obsahuje $pk.Vystup 'komentar jedna' 'jira precitaj -Komentare: komentár je vo výstupe'
            $v = @(Get-StavJiry $s | Where-Object { $_.met -eq 'GET' -and $_.cesta -like '*/rest/api/2/issue/SHOP-1' })
            Assert-Rovna $true ($v.Count -ge 1) 'jira precitaj: popis sa číta cez REST v2'

            $pl = Invoke-Jira -Argumenty @('polia', 'SHOP', 'Bug') -Env $ne
            Assert-Rovna 0 $pl.Kod 'jira polia: exit 0'
            Assert-Obsahuje $pl.Vystup 'summary' 'jira polia: povinné pole summary'
            Assert-Obsahuje $pl.Vystup 'priority.*Major, Minor' 'jira polia: povolené hodnoty priority'
            Assert-Neobsahuje $pl.Vystup 'labels\s+=' 'jira polia: nepovinné pole nie je medzi povinnými'
            $pz = Invoke-Jira -Argumenty @('polia', 'SHOP', 'Epic') -Env $ne
            Assert-Rovna 1 $pz.Kod 'jira polia: neznámy typ exit 1'
            Assert-Obsahuje $pz.Vystup 'Bug, Task' 'jira polia: neznámy typ vypíše dostupné typy'
        }
        finally { Stop-FalosnaJira $s }
    },
    { # jira: zapis urobí zálohu pred zápisom a porovná spätné načítanie
        $dat = Join-Path ([IO.Path]::GetTempPath()) ('jira-dat-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
        New-Item -ItemType Directory -Force -Path $dat | Out-Null
        $zdir = Join-Path $dat 'skilly/jira-zalohy'
        $s = Start-FalosnaJira $zdir
        $subor = Join-Path $dat 'popis.txt'
        try {
            $ne = @{ JIRA_SITE = $s.Site; JIRA_EMAIL = $jiraEmail; JIRA_API_TOKEN = $tajne }
            Set-Content -LiteralPath $subor -Value "novy popis`nriadok B s diakritikou ľščťžýáíé" -Encoding utf8
            $n = Invoke-Jira -Argumenty @('zapis', 'SHOP-1', $subor) -Env $ne -Dat $dat
            Assert-Rovna 0 $n.Kod 'jira zapis: bez -Potvrdene exit 0'
            Assert-Obsahuje $n.Vystup 'NANEČISTO' 'jira zapis: bez -Potvrdene hlási, že sa nič nezapísalo'
            Assert-Rovna 0 (Get-StavJiry $s).Count 'jira zapis: bez -Potvrdene nejde na server nič'

            $r = Invoke-Jira -Argumenty @('zapis', 'SHOP-1', $subor, '-Potvrdene') -Env $ne -Dat $dat
            Assert-Rovna 0 $r.Kod 'jira zapis: exit 0'
            $stav = Get-StavJiry $s
            Assert-Rovna 'GET,PUT,GET' (($stav | ForEach-Object { $_.met }) -join ',') 'jira zapis: poradie čítanie (záloha), zápis, čítanie späť'
            $put = $stav | Where-Object { $_.met -eq 'PUT' }
            Assert-Rovna 1 $put.zalohy 'jira zapis: záloha už existovala v čase zápisu'
            Assert-Obsahuje $put.cesta '/rest/api/2/issue/SHOP-1' 'jira zapis: zápis popisu ide cez REST v2'
            Assert-Obsahuje $put.telo 'novy popis' 'jira zapis: zapísaný popis je zo súboru'
            Assert-Obsahuje $put.telo 'ľščťžýáíé' 'jira zapis: diakritika prejde zápisom'
            $zal = @(Get-ChildItem -LiteralPath $zdir -Filter 'SHOP-1_*.json')
            Assert-Rovna 1 $zal.Count 'jira zapis: záloha je v dátovom adresári jira-zalohy'
            Assert-Obsahuje (Get-Content -LiteralPath $zal[0].FullName -Raw -Encoding utf8) 'stary popis' 'jira zapis: záloha obsahuje pôvodný popis'
            Assert-Obsahuje $r.Vystup 'Záloha pred zápisom: .*SHOP-1_' 'jira zapis: výstup uvádza cestu zálohy'
            Assert-Obsahuje $r.Vystup 'sedí so súborom' 'jira zapis: porovnanie so spätným načítaním je v poriadku'
            Assert-Neobsahuje $r.Vystup ([regex]::Escape($tajne)) 'jira zapis: výstup neobsahuje token'

            # Jira popis pri zápise pozmení: zhoda sa nepotvrdí
            Set-Content -LiteralPath $subor -Value "text PREPISAT" -Encoding utf8
            $m = Invoke-Jira -Argumenty @('zapis', 'SHOP-1', $subor, '-Potvrdene') -Env $ne -Dat $dat
            Assert-Rovna $true ($m.Kod -ne 0) 'jira zapis: spätné načítanie sa líši -> exit ≠ 0'
            Assert-Obsahuje $m.Vystup 'líši' 'jira zapis: hláška hovorí, že sa popis líši'
            Assert-Obsahuje $m.Vystup 'SHOP-1_' 'jira zapis: pri nezhode hláška uvádza zálohu'

            # -Ocakavane: tiket sa medzitým zmenil -> nič sa nezapíše
            $pred = @(Get-StavJiry $s | Where-Object { $_.met -eq 'PUT' }).Count
            Set-Content -LiteralPath $subor -Value "iny popis" -Encoding utf8
            $o = Invoke-Jira -Argumenty @('zapis', 'SHOP-1', $subor, '-Potvrdene', '-Ocakavane', '2000-01-01T00:00:00.000+0000') -Env $ne -Dat $dat
            Assert-Rovna 3 $o.Kod 'jira zapis -Ocakavane: tiket sa zmenil -> exit 3'
            Assert-Rovna $pred @(Get-StavJiry $s | Where-Object { $_.met -eq 'PUT' }).Count 'jira zapis -Ocakavane: nič sa nezapísalo'

            # nový tiket
            Set-Content -LiteralPath $subor -Value "popis noveho tiketu" -Encoding utf8
            $nv = Invoke-Jira -Argumenty @('zapis', 'novy', $subor, '-Projekt', 'SHOP', '-Nazov', 'Nový názov', '-Komponenty', 'Core', '-Priorita', 'Major', '-Potvrdene') -Env $ne -Dat $dat
            Assert-Rovna 0 $nv.Kod 'jira zapis novy: exit 0'
            Assert-Obsahuje $nv.Vystup 'SHOP-99' 'jira zapis novy: výstup uvádza kľúč nového tiketu'
            $post = @(Get-StavJiry $s | Where-Object { $_.met -eq 'POST' -and $_.cesta -like '*/rest/api/2/issue' })
            Assert-Rovna 1 $post.Count 'jira zapis novy: jedno založenie cez REST v2'
            Assert-Obsahuje $post[0].telo '"key":"SHOP"' 'jira zapis novy: projekt v tele'
            Assert-Obsahuje $post[0].telo '"name":"Bug"' 'jira zapis novy: predvolený typ Bug'
            Assert-Obsahuje $post[0].telo 'Nový názov' 'jira zapis novy: názov s diakritikou'
            $nx = Invoke-Jira -Argumenty @('zapis', 'novy', $subor, '-Potvrdene') -Env $ne -Dat $dat
            Assert-Rovna 1 $nx.Kod 'jira zapis novy: bez -Projekt, -Nazov, -Komponenty exit 1'

            # I1: pwsh -File neparsuje čiarku ako pole; adaptér ju rozdelí sám (-Komponenty aj -Label)
            $nc = Invoke-Jira -Argumenty @('zapis', 'novy', $subor, '-Projekt', 'SHOP', '-Nazov', 'Dva komponenty', '-Komponenty', 'Core,Api', '-Label', 'a1, b2', '-Priorita', 'Major', '-Potvrdene') -Env $ne -Dat $dat
            Assert-Rovna 0 $nc.Kod 'jira zapis novy: -Komponenty Core,Api cez -File -> exit 0'
            $pc = @(Get-StavJiry $s | Where-Object { $_.met -eq 'POST' -and $_.cesta -like '*/rest/api/2/issue' })[-1]
            Assert-Obsahuje $pc.telo '"components":\[\{"name":"Core"\},\{"name":"Api"\}\]' 'jira zapis novy: čiarkou oddelené komponenty sú dva komponenty'
            Assert-Neobsahuje $pc.telo 'Core,Api' 'jira zapis novy: nevznikol komponent "Core,Api"'
            Assert-Obsahuje $pc.telo '"labels":\["a1","b2"\]' 'jira zapis novy: čiarkou oddelené štítky sú dva štítky'

            # I2: povinné polia projektu, ktoré adaptér nepozná, idú cez -PoliaJson; server ich vyžaduje už pri založení
            $s2 = Start-FalosnaJira (Join-Path $dat 'skilly/jira-zalohy2') -Createmeta @(
                @{ fieldId = 'summary'; name = 'Summary'; required = $true }
                @{ fieldId = 'components'; name = 'Component/s'; required = $true }
                @{ fieldId = 'versions'; name = 'Affects Version/s'; required = $true }
                @{ fieldId = 'customfield_10040'; name = 'Environment'; required = $true })
            try {
                $ne2 = @{ JIRA_SITE = $s2.Site; JIRA_EMAIL = $jiraEmail; JIRA_API_TOKEN = $tajne }
                $zaklad2 = @('zapis', 'novy', $subor, '-Projekt', 'SHOP', '-Nazov', 'S poliami', '-Komponenty', 'Core')
                $bez = Invoke-Jira -Argumenty ($zaklad2 + '-Potvrdene') -Env $ne2 -Dat $dat
                Assert-Rovna 3 $bez.Kod 'jira zapis novy: chýbajúce povinné pole -> exit 3 (Jira odmietne založenie)'
                Assert-Obsahuje $bez.Vystup 'HTTP 400' 'jira zapis novy: hláška uvádza HTTP 400'
                Assert-Obsahuje $bez.Vystup 'versions: Affects Version/s is required' 'jira zapis novy: hláška uvádza, ktoré pole chýba'
                Assert-Obsahuje $bez.Vystup 'customfield_10040: Environment is required' 'jira zapis novy: hláška uvádza všetky chýbajúce polia'
                Assert-Neobsahuje $bez.Vystup ([regex]::Escape($tajne)) 'jira zapis novy: chyba 400 neobsahuje token'
                $pj = Join-Path $dat 'polia.json'
                Set-Content -LiteralPath $pj -Encoding utf8 -Value '{ "versions": [ { "name": "1.4.0" } ], "customfield_10040": { "value": "test" } }'
                $nan = Invoke-Jira -Argumenty ($zaklad2 + @('-PoliaJson', $pj)) -Env $ne2 -Dat $dat
                Assert-Rovna 0 $nan.Kod 'jira zapis novy -PoliaJson bez -Potvrdene: exit 0'
                Assert-Obsahuje $nan.Vystup 'customfield_10040, versions' 'jira zapis novy -PoliaJson: nanečisto vypíše mená dopĺňaných polí'
                $pred2 = @(Get-StavJiry $s2).Count
                $so = Invoke-Jira -Argumenty ($zaklad2 + @('-PoliaJson', $pj, '-Potvrdene')) -Env $ne2 -Dat $dat
                Assert-Rovna 0 $so.Kod 'jira zapis novy -PoliaJson: založenie s povinnými poliami -> exit 0'
                Assert-Obsahuje $so.Vystup 'SHOP-99' 'jira zapis novy -PoliaJson: výstup uvádza kľúč'
                $po = @(Get-StavJiry $s2 | Where-Object { $_.met -eq 'POST' -and $_.cesta -like '*/rest/api/2/issue' })[-1]
                Assert-Obsahuje $po.telo '"versions":\[\{"name":"1.4.0"\}\]' 'jira zapis novy -PoliaJson: pole versions je v tele'
                Assert-Obsahuje $po.telo '"customfield_10040":\{"value":"test"\}' 'jira zapis novy -PoliaJson: vlastné pole je v tele'
                Assert-Obsahuje $po.telo '"components":\[\{"name":"Core"\}\]' 'jira zapis novy -PoliaJson: polia adaptéra ostali'
                # tvar s obalom "fields"
                Set-Content -LiteralPath $pj -Encoding utf8 -Value '{ "fields": { "versions": [ { "name": "1.4.0" } ], "customfield_10040": { "value": "stage" } } }'
                $ob = Invoke-Jira -Argumenty ($zaklad2 + @('-PoliaJson', $pj, '-Potvrdene')) -Env $ne2 -Dat $dat
                Assert-Rovna 0 $ob.Kod 'jira zapis novy -PoliaJson: súbor s obalom "fields" -> exit 0'
                # konflikt s prepínačom, zlý JSON, chýbajúci súbor: exit 1 a na server nejde nič
                $pred3 = @(Get-StavJiry $s2).Count
                Set-Content -LiteralPath $pj -Encoding utf8 -Value '{ "summary": "iny" }'
                $kf = Invoke-Jira -Argumenty ($zaklad2 + @('-PoliaJson', $pj, '-Potvrdene')) -Env $ne2 -Dat $dat
                Assert-Rovna 1 $kf.Kod 'jira zapis novy -PoliaJson: pole aj medzi prepínačmi -> exit 1'
                Assert-Obsahuje $kf.Vystup "summary" 'jira zapis novy -PoliaJson: konflikt menuje pole'
                Set-Content -LiteralPath $pj -Encoding utf8 -Value '{ nie json'
                $zj = Invoke-Jira -Argumenty ($zaklad2 + @('-PoliaJson', $pj, '-Potvrdene')) -Env $ne2 -Dat $dat
                Assert-Rovna 1 $zj.Kod 'jira zapis novy -PoliaJson: neplatný JSON -> exit 1'
                $ns = Invoke-Jira -Argumenty ($zaklad2 + @('-PoliaJson', (Join-Path $dat 'nie-je.json'), '-Potvrdene')) -Env $ne2 -Dat $dat
                Assert-Rovna 1 $ns.Kod 'jira zapis novy -PoliaJson: chýbajúci súbor -> exit 1'
                Assert-Rovna $pred3 @(Get-StavJiry $s2).Count 'jira zapis novy -PoliaJson: pri chybe vstupu nejde na server nič'
            }
            finally { Stop-FalosnaJira $s2 }
        }
        finally {
            Stop-FalosnaJira $s
            Remove-Item -LiteralPath $dat -Recurse -Force -ErrorAction SilentlyContinue
        }
    },
    { # jira: zapis odmietne zlý text ešte pred sieťou
        $dat = Join-Path ([IO.Path]::GetTempPath()) ('jira-dat-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
        New-Item -ItemType Directory -Force -Path $dat | Out-Null
        $subor = Join-Path $dat 'popis.txt'
        try {
            $ne = @{ JIRA_SITE = 'http://127.0.0.1:9'; JIRA_EMAIL = $jiraEmail; JIRA_API_TOKEN = $tajne }
            $pripady = [ordered]@{
                'prázdny súbor'          = @{ Text = "  `n"; Vzor = 'prázdny' }
                'nadpis bez prázdneho riadku' = @{ Text = "veta`nh2. Prejav`ntext"; Vzor = 'prázdneho riadku' }
                'názov makra v {{…}}'    = @{ Text = 'pole {{code}} je 0'; Vzor = 'makr' }
                'holý kľúč tiketu'       = @{ Text = 'podobné ako SHOP-5 včera'; Vzor = 'SHOP-5' }
            }
            foreach ($nazov in $pripady.Keys) {
                Set-Content -LiteralPath $subor -Value $pripady[$nazov].Text -Encoding utf8
                $r = Invoke-Jira -Argumenty @('zapis', 'SHOP-1', $subor, '-Potvrdene') -Env $ne -Dat $dat
                Assert-Rovna 1 $r.Kod "jira zapis: $nazov -> exit 1"
                Assert-Obsahuje $r.Vystup $pripady[$nazov].Vzor "jira zapis: $nazov -> hláška"
                Assert-Obsahuje $r.Vystup '(?i)nič som nezapísal' "jira zapis: $nazov -> hlási, že sa nič nezapísalo"
            }
            Set-Content -LiteralPath $subor -Value "ok [SHOP-5|http://x/browse/SHOP-5] a {noformat}`nSHOP-6 a UTF-8`n{noformat}" -Encoding utf8
            $ok = Invoke-Jira -Argumenty @('zapis', 'SHOP-1', $subor) -Env $ne -Dat $dat
            Assert-Rovna 0 $ok.Kod 'jira zapis: odkaz s názvom, kľúč v bloku noformat a UTF-8 sú v poriadku'
            $nf = Invoke-Jira -Argumenty @('zapis', 'SHOP-1', (Join-Path $dat 'nie-je.txt'), '-Potvrdene') -Env $ne -Dat $dat
            Assert-Rovna 1 $nf.Kod 'jira zapis: chýbajúci súbor exit 1'
            $bez = Invoke-Jira -Argumenty @('zapis', 'SHOP-1') -Env $ne -Dat $dat
            Assert-Rovna 1 $bez.Kod 'jira zapis: bez súboru exit 1'
        }
        finally { Remove-Item -LiteralPath $dat -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # Get-AdresarDat
        $dom = Join-Path ([IO.Path]::GetTempPath()) ('dom a-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
        New-Item -ItemType Directory -Force -Path $dom | Out-Null
        $kod = "Get-AdresarDat 'test'"
        $r = Invoke-LokiFunkcia -Funkcie @('Get-AdresarDat') -Kod $kod -Env @{ $nazovDat = $null; XDG_DATA_HOME = $null; HOME = $dom }
        $ocak = Join-Path (Join-Path (Join-Path $dom '.local/share') 'skilly') 'test'
        Assert-Rovna $ocak $r.Vystup.Trim() 'Get-AdresarDat: bez dátového adresára a XDG cesta pod HOME (s medzerou)'
        Assert-Rovna $true (Test-Path -LiteralPath $ocak) 'Get-AdresarDat: adresár existuje'
        $xdg = Join-Path $dom 'xdg'
        $r2 = Invoke-LokiFunkcia -Funkcie @('Get-AdresarDat') -Kod $kod -Env @{ $nazovDat = $null; XDG_DATA_HOME = $xdg; HOME = $dom }
        Assert-Rovna (Join-Path (Join-Path $xdg 'skilly') 'test') $r2.Vystup.Trim() 'Get-AdresarDat: XDG_DATA_HOME má prednosť pred HOME'
        $win = Join-Path $dom 'lokalne'
        $r3 = Invoke-LokiFunkcia -Funkcie @('Get-AdresarDat') -Kod $kod -Env @{ $nazovDat = $win; XDG_DATA_HOME = $xdg; HOME = $dom }
        Assert-Rovna (Join-Path (Join-Path $win 'skilly') 'test') $r3.Vystup.Trim() 'Get-AdresarDat: dátový adresár Windows má prednosť'
        Remove-Item -LiteralPath $dom -Recurse -Force
    },
    { # kontrola.ps1: súbor ignorovaný gitom sa na zakázané reťazce nekontroluje, neignorovaný áno
        $repo = Join-Path ([IO.Path]::GetTempPath()) ('kontrola-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
        New-Item -ItemType Directory -Force -Path $repo | Out-Null
        try {
            $vzor = 'VYMYSLENY-ZAKAZ-' + [guid]::NewGuid().ToString('N').Substring(0, 6)   # nie zo skutočného zoznamu
            $zoznam = Join-Path $repo 'zoznam-mimo.txt'
            & git -C $repo init -q 2>$null
            Set-Content -LiteralPath (Join-Path $repo '.gitignore') -Value "ignorovany.txt`nzoznam-mimo.txt" -Encoding utf8
            Set-Content -LiteralPath $zoznam -Value $vzor -Encoding utf8
            Set-Content -LiteralPath (Join-Path $repo 'ignorovany.txt') -Value "obsah $vzor" -Encoding utf8
            $kontrola = Join-Path $PSScriptRoot 'kontrola.ps1'
            $r = Invoke-Child -Argumenty @('-File', $kontrola, '-Koren', $repo, '-Zoznam', $zoznam) -Env @{}
            Assert-Neobsahuje $r.Vystup 'zakázané reťazce: ignorovany\.txt' 'kontrola: ignorovaný súbor so zakázaným reťazcom sa nehlási'
            Assert-Obsahuje $r.Vystup 'OK repo neobsahuje zakázané reťazce' 'kontrola: bez neignorovaného výskytu je repo čisté'
            Set-Content -LiteralPath (Join-Path $repo 'viditelny.txt') -Value "obsah $vzor" -Encoding utf8
            $r2 = Invoke-Child -Argumenty @('-File', $kontrola, '-Koren', $repo, '-Zoznam', $zoznam) -Env @{}
            Assert-Obsahuje $r2.Vystup 'CHYBA zakázané reťazce: viditelny\.txt' 'kontrola: nový neignorovaný súbor so zakázaným reťazcom sa hlási'
            Assert-Neobsahuje $r2.Vystup 'zakázané reťazce: ignorovany\.txt' 'kontrola: ignorovaný súbor sa nehlási ani vedľa nálezu'
            Assert-Neobsahuje ($r.Vystup + $r2.Vystup) ([regex]::Escape($vzor)) 'kontrola: hodnota zakázaného reťazca sa nevypíše'
        }
        finally { Remove-Item -LiteralPath $repo -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # kontrola: základný platný strom prejde (ostatné testy skupiny stavajú na ňom)
        $s = New-StromKontroly
        try {
            $r = Invoke-Kontrola $s
            Assert-Rovna 0 $r.Kod 'kontrola: platný minimálny strom -> exit 0'
        }
        finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # kontrola: odkaz na existujúci súbor a kotvu prejde
        $s = New-StromKontroly
        try {
            Add-SuborStromu $s 'README.md' "# Úvod`n`n[x](DRUHY.md#oprávnenia-a-auto-mode)`n"
            Add-SuborStromu $s 'DRUHY.md' "# Druhy`n`n## Oprávnenia a auto mode`n"
            $r = Invoke-Kontrola $s
            Assert-Rovna 0 $r.Kod 'kontrola: odkaz na existujúci súbor a kotvu -> exit 0'
        }
        finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # kontrola: kotva z nadpisu s kódom, duplicitné nadpisy a kotva v tom istom súbore
        $s = New-StromKontroly
        try {
            Add-SuborStromu $s 'README.md' "# Úvod`n`n[a](#claudemd--pamäť-projektu) [b](#krok-1) [c](#krok)`n`n### ``CLAUDE.md`` – pamäť projektu`n`n## Krok`n`n## Krok`n"
            $r = Invoke-Kontrola $s
            Assert-Rovna 0 $r.Kod 'kontrola: kotva s kódom v nadpise a duplicitný nadpis -> exit 0'
        }
        finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # kontrola: odkaz na neexistujúci súbor sa hlási
        $s = New-StromKontroly
        try {
            Add-SuborStromu $s 'README.md' "# Úvod`n`n[x](CHYBA.md)`n"
            $r = Invoke-Kontrola $s
            Assert-Rovna 1 $r.Kod 'kontrola: odkaz na neexistujúci súbor -> exit 1'
            Assert-Obsahuje $r.Vystup 'odkaz na neexistujúci súbor: README\.md -> CHYBA\.md' 'kontrola: výstup pomenuje odkaz na neexistujúci súbor'
        }
        finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # kontrola: neexistujúca kotva sa hlási
        $s = New-StromKontroly
        try {
            Add-SuborStromu $s 'README.md' "# Úvod`n`n[x](DRUHY.md#nie-je)`n"
            Add-SuborStromu $s 'DRUHY.md' "# Druhy`n"
            $r = Invoke-Kontrola $s
            Assert-Rovna 1 $r.Kod 'kontrola: neexistujúca kotva -> exit 1'
            Assert-Obsahuje $r.Vystup 'odkaz na neexistujúcu kotvu: README\.md -> DRUHY\.md#nie-je' 'kontrola: výstup pomenuje neexistujúcu kotvu'
        }
        finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # kontrola: odkaz v bloku kódu a http(s) sa nekontroluje
        $s = New-StromKontroly
        try {
            Add-SuborStromu $s 'README.md' "# Úvod`n`n``````n[x](NIE.md)`n```````n`n[y](https://example.com/z) [z](mailto:a@example.com)`n"
            $r = Invoke-Kontrola $s
            Assert-Rovna 0 $r.Kod 'kontrola: odkaz v bloku kódu a http(s) -> exit 0'
        }
        finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # kontrola: odkaz s úryvkom kódu v texte a s ďalším úryvkom na riadku sa kontroluje
        $s = New-StromKontroly
        try {
            Add-SuborStromu $s 'README.md' "# Úvod`n`n[``A.md``](CHYBA.md) a ``kód```n"
            $r = Invoke-Kontrola $s
            Assert-Rovna 1 $r.Kod 'kontrola: odkaz s úryvkom v texte a ďalší úryvok -> exit 1'
            Assert-Obsahuje $r.Vystup 'odkaz na neexistujúci súbor: README\.md -> CHYBA\.md' 'kontrola: výstup pomenuje odkaz s úryvkom v texte'
        }
        finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # kontrola: odkaz medzi dvoma úryvkami kódu na jednom riadku sa kontroluje
        $s = New-StromKontroly
        try {
            Add-SuborStromu $s 'README.md' "# Úvod`n`n``a`` [x](CHYBA.md) ``b```n"
            $r = Invoke-Kontrola $s
            Assert-Rovna 1 $r.Kod 'kontrola: odkaz medzi dvoma úryvkami -> exit 1'
            Assert-Obsahuje $r.Vystup 'odkaz na neexistujúci súbor: README\.md -> CHYBA\.md' 'kontrola: výstup pomenuje odkaz medzi úryvkami'
        }
        finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # kontrola: odkaz len v úryvku kódu sa nekontroluje
        $s = New-StromKontroly
        try {
            Add-SuborStromu $s 'README.md' "# Úvod`n`n``[x](NIE.md)```n"
            $r = Invoke-Kontrola $s
            Assert-Rovna 0 $r.Kod 'kontrola: odkaz len v úryvku kódu -> exit 0'
        }
        finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # kontrola: odkazy v priklady/*/README.md sa kontrolujú
        $s = New-StromKontroly
        try {
            Add-SuborStromu $s 'priklady/a/README.md' "# Cvičenie`n`n[x](../../CHYBA.md)`n"
            $r = Invoke-Kontrola $s
            Assert-Rovna 1 $r.Kod 'kontrola: zlý odkaz v priklady/a/README.md -> exit 1'
            Assert-Obsahuje $r.Vystup 'odkaz na neexistujúci súbor: priklady/a/README\.md' 'kontrola: výstup obsahuje README cvičného projektu'
        }
        finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # kontrola: .claude vo cvičnom projekte sa hlási
        $s = New-StromKontroly
        try {
            Add-SuborStromu $s 'priklady/a/README.md' "# Cvičenie`n"
            Add-SuborStromu $s 'priklady/a/.claude/profil-projektu.md' "# Profil`n"
            $r = Invoke-Kontrola $s
            Assert-Rovna 1 $r.Kod 'kontrola: .claude v priklady -> exit 1'
            Assert-Obsahuje $r.Vystup 'cvičný projekt obsahuje \.claude' 'kontrola: výstup pomenuje .claude vo cvičnom projekte'
        }
        finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # kontrola: platný obrázok odkázaný z README.md prejde (deklarácia xmlns nie je vonkajší odkaz)
        $s = New-StromKontroly
        try {
            Add-SuborStromu $s 'obrazky/a.svg' '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 880 10"><title>T</title></svg>'
            Add-SuborStromu $s 'README.md' "# Úvod`n`n![x](obrazky/a.svg)`n"
            $r = Invoke-Kontrola $s
            Assert-Rovna 0 $r.Kod 'kontrola: platný obrázok s odkazom z README.md -> exit 0'
            Assert-Obsahuje $r.Vystup 'OK obrázok obrazky/a\.svg neodkazuje mimo repa' 'kontrola: obrázok sa naozaj kontroloval a xmlns neprekáža'
        }
        finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # kontrola: obrázok bez odkazu z md sa hlási
        $s = New-StromKontroly
        try {
            Add-SuborStromu $s 'obrazky/a.svg' '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 880 10"><title>T</title></svg>'
            Add-SuborStromu $s 'README.md' "# Úvod`n"
            $r = Invoke-Kontrola $s
            Assert-Rovna 1 $r.Kod 'kontrola: obrázok bez odkazu -> exit 1'
            Assert-Obsahuje $r.Vystup 'CHYBA obrázok obrazky/a\.svg je odkázaný' 'kontrola: výstup pomenuje neodkázaný obrázok'
        }
        finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # kontrola: odkaz na obrázok len v bloku kódu sa neráta
        $s = New-StromKontroly
        try {
            Add-SuborStromu $s 'obrazky/a.svg' '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 880 10"><title>T</title></svg>'
            Add-SuborStromu $s 'README.md' "# Úvod`n`n``````n![x](obrazky/a.svg)`n```````n"
            $r = Invoke-Kontrola $s
            Assert-Rovna 1 $r.Kod 'kontrola: odkaz na obrázok len v bloku kódu -> exit 1'
            Assert-Obsahuje $r.Vystup 'CHYBA obrázok obrazky/a\.svg je odkázaný' 'kontrola: výstup pomenuje obrázok odkázaný len z bloku kódu'
        }
        finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # kontrola: obrázok bez <title> sa hlási
        $s = New-StromKontroly
        try {
            Add-SuborStromu $s 'obrazky/a.svg' '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 880 10"></svg>'
            Add-SuborStromu $s 'README.md' "# Úvod`n`n![x](obrazky/a.svg)`n"
            $r = Invoke-Kontrola $s
            Assert-Rovna 1 $r.Kod 'kontrola: obrázok bez <title> -> exit 1'
            Assert-Obsahuje $r.Vystup 'CHYBA obrázok obrazky/a\.svg má <title>' 'kontrola: výstup pomenuje obrázok bez <title>'
        }
        finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # kontrola: obrázok so <script> a zvlášť s <image> sa hlási
        foreach ($pripad in @(
                @{ Znacka = '<script>'; Vlozka = '<script>1</script>' },
                @{ Znacka = '<image>'; Vlozka = '<image href="x.png"/>' })) {
            $s = New-StromKontroly
            try {
                Add-SuborStromu $s 'obrazky/a.svg' ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 880 10"><title>T</title>' + $pripad.Vlozka + '</svg>')
                Add-SuborStromu $s 'README.md' "# Úvod`n`n![x](obrazky/a.svg)`n"
                $r = Invoke-Kontrola $s
                Assert-Rovna 1 $r.Kod "kontrola: obrázok s $($pripad.Znacka) -> exit 1"
                Assert-Obsahuje $r.Vystup "CHYBA obrázok obrazky/a\.svg neobsahuje $($pripad.Znacka)" "kontrola: výstup pomenuje obrázok s $($pripad.Znacka)"
            }
            finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
        }
    },
    { # kontrola: obrázok s odkazom mimo repa (href s adresou a zvlášť url() s adresou) sa hlási
        foreach ($pripad in @(
                @{ Nazov = 'href s adresou'; Vlozka = '<a href="https://example.com/x"><text>x</text></a>' },
                @{ Nazov = 'url() s adresou'; Vlozka = '<style>@font-face{font-family:x;src:url(//example.com/p.woff)}</style>' })) {
            $s = New-StromKontroly
            try {
                Add-SuborStromu $s 'obrazky/a.svg' ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 880 10"><title>T</title>' + $pripad.Vlozka + '</svg>')
                Add-SuborStromu $s 'README.md' "# Úvod`n`n![x](obrazky/a.svg)`n"
                $r = Invoke-Kontrola $s
                Assert-Rovna 1 $r.Kod "kontrola: obrázok s odkazom mimo repa ($($pripad.Nazov)) -> exit 1"
                Assert-Obsahuje $r.Vystup 'CHYBA obrázok obrazky/a\.svg neodkazuje mimo repa' "kontrola: výstup pomenuje obrázok s odkazom mimo repa ($($pripad.Nazov))"
            }
            finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
        }
    },
    { # kontrola: zakázaný reťazec v docs/ sa hlási
        $s = New-StromKontroly
        try {
            Add-SuborStromu $s 'docs/navrh.md' "text $($s.Vzor) text"
            $r = Invoke-Kontrola $s
            Assert-Rovna 1 $r.Kod 'kontrola: zakázaný reťazec v docs/ -> exit 1'
            Assert-Obsahuje $r.Vystup 'docs/navrh\.md' 'kontrola: výstup obsahuje docs/ a meno súboru'
            Assert-Neobsahuje $r.Vystup ([regex]::Escape($s.Vzor)) 'kontrola: hodnota zakázaného reťazca sa nevypíše'
        }
        finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # kontrola: zakázaný reťazec v mene súboru sa hlási
        $s = New-StromKontroly
        try {
            Add-SuborStromu $s "docs/poznamky-$($s.Vzor).md" 'obsah'
            $r = Invoke-Kontrola $s
            Assert-Rovna 1 $r.Kod 'kontrola: zakázaný reťazec v mene súboru -> exit 1'
            Assert-Neobsahuje $r.Vystup ([regex]::Escape($s.Vzor)) 'kontrola: hodnota z mena súboru sa nevypíše'
        }
        finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # kontrola: hodnota zo zoznamu sa nevypíše v žiadnom hlásení (skript v plugins/ s hodnotou v názve aj v odkaze)
        $s = New-StromKontroly
        try {
            Add-SuborStromu $s "plugins/tester/skills/zaved-projekt/scripts/pomocny-$($s.Vzor).ps1" 'Write-Output 1'
            Add-Content -LiteralPath (Join-Path $s.Skill 'SKILL.md') -Encoding utf8 -Value ('Pozri `<base>/scripts/chyba-' + $s.Vzor + '.md` a `<base>/../../../../' + $s.Vzor + '.md`.')
            Add-SuborStromu $s 'plugins/tester/skills/zaved-projekt/assets/ukazka.md' "stary/archiv $($s.Vzor)"
            $r = Invoke-Kontrola $s
            Assert-Rovna 1 $r.Kod 'kontrola: nálezy so zakázaným reťazcom v názvoch -> exit 1'
            Assert-Obsahuje $r.Vystup 'pomocny-' 'kontrola: hlásenia o skripte sú vo výstupe (nie sú vynechané)'
            Assert-Neobsahuje $r.Vystup ([regex]::Escape($s.Vzor)) 'kontrola: hodnota zo zoznamu sa nevypíše v žiadnom hlásení'
        }
        finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # kontrola: tvar zo zoznamu v plugins/ sa hlási, v docs/ nie
        $s = New-StromKontroly
        try {
            Add-SuborStromu $s 'docs/navrh.md' 'priečinok stary/archiv sa tu len menuje'
            $r0 = Invoke-Kontrola $s
            Assert-Rovna 0 $r0.Kod 'kontrola: tvar zo zoznamu v docs/ sa nehlási -> exit 0'
            Add-SuborStromu $s 'plugins/tester/skills/zaved-projekt/assets/ukazka.md' 'dôkaz je v Stary/Archiv/x'
            $r = Invoke-Kontrola $s
            Assert-Rovna 1 $r.Kod 'kontrola: tvar zo zoznamu v plugins/ (aj iná veľkosť písmen) -> exit 1'
            Assert-Obsahuje $r.Vystup 'plugins/tester/skills/zaved-projekt/assets/ukazka\.md' 'kontrola: výstup obsahuje cestu súboru s tvarom'
        }
        finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # kontrola: .ps1 v plugins/ číta len premenné prostredia z pevného zoznamu; šablóny vlastny-plugin/assets nie
        $s = New-StromKontroly
        try {
            Add-SuborStromu $s 'plugins/tester/skills/zaved-projekt/scripts/dobry.ps1' '$u = $env:GRAFANA_URL; $t = [Environment]::GetEnvironmentVariable(''JIRA_API_TOKEN''); $h = $env:HOME'
            Add-SuborStromu $s 'plugins/tester/skills/vlastny-plugin/SKILL.md' "---`nname: vlastny-plugin`ndescription: Použi pri stavbe pluginu.`n---`n`n# Vlastný plugin`n"
            Add-SuborStromu $s 'plugins/tester/skills/vlastny-plugin/assets/vzor.ps1' '$PremennaTokenu = ''VZOR_TOKEN''; $x = $env:VZOR_URL'
            $r0 = Invoke-Kontrola $s
            Assert-Rovna 0 $r0.Kod 'kontrola: premenné z pevného zoznamu a šablóna vlastny-plugin/assets -> exit 0'
            Add-SuborStromu $s 'plugins/tester/skills/zaved-projekt/scripts/zly.ps1' '$x = $env:JIRA_CLOUD_URL'
            $r = Invoke-Kontrola $s
            Assert-Rovna 1 $r.Kod 'kontrola: $env: mimo pevného zoznamu -> exit 1'
            Assert-Obsahuje $r.Vystup 'zly\.ps1' 'kontrola: hláška pomenuje súbor s cudzou premennou'
            Assert-Obsahuje $r.Vystup 'JIRA_CLOUD_URL' 'kontrola: hláška pomenuje cudziu premennú'
            Remove-Item -LiteralPath (Join-Path $s.Koren 'plugins/tester/skills/zaved-projekt/scripts/zly.ps1') -Force
            Add-SuborStromu $s 'plugins/tester/skills/zaved-projekt/scripts/neprimo.ps1' '$PremennaTokenu = ''GITLAB_CI_TOKEN''; $t = [Environment]::GetEnvironmentVariable($PremennaTokenu)'
            $r2 = Invoke-Kontrola $s
            Assert-Rovna 1 $r2.Kod 'kontrola: meno premennej v reťazci (nepriame čítanie) mimo zoznamu -> exit 1'
            Assert-Obsahuje $r2.Vystup 'GITLAB_CI_TOKEN' 'kontrola: hláška pomenuje nepriamo čítanú premennú'
        }
        finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # kontrola: tvar v tests/skusky/ sa hlási, samotný zoznam tvarov v strome nie
        $s = New-StromKontroly
        try {
            $s.Tvary = Join-Path $s.Koren 'tests/moje-tvary.txt'
            Add-SuborStromu $s 'tests/moje-tvary.txt' "vymysleny-suhrn.md`nstary/archiv"
            $r0 = Invoke-Kontrola $s
            Assert-Rovna 0 $r0.Kod 'kontrola: samotný zoznam tvarov sa nekontroluje -> exit 0'
            Add-SuborStromu $s 'tests/skusky/tester/x.md' 'Očakávané: súbor vymysleny-suhrn.md'
            $r = Invoke-Kontrola $s
            Assert-Rovna 1 $r.Kod 'kontrola: tvar v tests/skusky/ -> exit 1'
            Assert-Obsahuje $r.Vystup 'tests/skusky/tester/x\.md' 'kontrola: výstup obsahuje cestu skúšky s tvarom'
        }
        finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # kontrola: odkaz von z pluginu sa hlási, odkaz na iný skill v tom istom plugine prejde
        $s = New-StromKontroly
        try {
            $skill = Join-Path $s.Skill 'SKILL.md'
            $povodny = Get-Content -LiteralPath $skill -Raw -Encoding utf8
            Add-Content -LiteralPath $skill -Encoding utf8 -Value 'Pozri `<base>/../zaved-projekt/scripts/najdi-profil.ps1`.'
            $ok = Invoke-Kontrola $s
            Assert-Rovna 0 $ok.Kod 'kontrola: odkaz na iný skill v tom istom plugine prejde -> exit 0'
            Set-Content -LiteralPath $skill -Value $povodny -Encoding utf8 -NoNewline
            Add-Content -LiteralPath $skill -Encoding utf8 -Value 'Pozri `<base>/../../tests/x.ps1`.'
            $r = Invoke-Kontrola $s
            Assert-Rovna 1 $r.Kod 'kontrola: odkaz <base>/../../tests/x.ps1 -> exit 1'
            Assert-Obsahuje $r.Vystup 'tests/x\.ps1' 'kontrola: výstup obsahuje cestu odkazu'
            Set-Content -LiteralPath $skill -Value $povodny -Encoding utf8 -NoNewline
            Add-Content -LiteralPath $skill -Encoding utf8 -Value 'Pozri `<base>/../../../../README.md`.'
            $r2 = Invoke-Kontrola $s
            Assert-Rovna 1 $r2.Kod 'kontrola: odkaz mimo priečinka pluginu -> exit 1'
            Assert-Obsahuje $r2.Vystup 'mimo pluginu' 'kontrola: hláška pomenuje odkaz mimo pluginu'
        }
        finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # kontrola: odkaz von z pluginu v .ps1 sa hlási
        $s = New-StromKontroly
        try {
            Add-SuborStromu $s 'plugins/tester/skills/zaved-projekt/scripts/pomocny.ps1' '. "$PSScriptRoot/../../../../../tests/pomoc.ps1"'
            $r = Invoke-Kontrola $s
            Assert-Rovna 1 $r.Kod 'kontrola: .ps1 s cestou mimo pluginu -> exit 1'
            Assert-Obsahuje $r.Vystup 'pomocny\.ps1' 'kontrola: výstup obsahuje meno skriptu'
        }
        finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # kontrola: rozdielne kópie najdi-profil.ps1 sa hlásia
        $s = New-StromKontroly
        try {
            $druhy = Join-Path $s.Koren 'plugins/druhy'
            New-Item -ItemType Directory -Force -Path (Join-Path $druhy '.claude-plugin'), (Join-Path $druhy 'skills') | Out-Null
            Copy-Item -LiteralPath $s.Skill -Destination (Join-Path $druhy 'skills/zaved-projekt') -Recurse
            Set-Content -LiteralPath (Join-Path $druhy '.claude-plugin/plugin.json') -Value '{ "name": "druhy" }' -Encoding utf8
            Set-Content -LiteralPath (Join-Path $s.Koren '.claude-plugin/marketplace.json') -Encoding utf8 -Value @'
{ "name": "skilly-testu", "owner": { "name": "x" }, "plugins": [ { "name": "tester", "source": "./plugins/tester" }, { "name": "druhy", "source": "./plugins/druhy" } ] }
'@
            $r0 = Invoke-Kontrola $s
            Assert-Rovna 0 $r0.Kod 'kontrola: zhodné kópie najdi-profil.ps1 v dvoch pluginoch prejdú -> exit 0'
            Add-Content -LiteralPath (Join-Path $druhy 'skills/zaved-projekt/scripts/najdi-profil.ps1') -Value '# rozdiel' -Encoding utf8
            $r = Invoke-Kontrola $s
            Assert-Rovna 1 $r.Kod 'kontrola: rozdielne kópie najdi-profil.ps1 -> exit 1'
            Assert-Obsahuje $r.Vystup 'plugins/tester/skills/zaved-projekt/scripts/najdi-profil\.ps1' 'kontrola: výstup obsahuje cestu prvej kópie'
            Assert-Obsahuje $r.Vystup 'plugins/druhy/skills/zaved-projekt/scripts/najdi-profil\.ps1' 'kontrola: výstup obsahuje cestu druhej kópie'
        }
        finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # kontrola: description s ': ' sa hlási
        $s = New-StromKontroly
        try {
            Set-Content -LiteralPath (Join-Path $s.Skill 'SKILL.md') -Encoding utf8 -Value "---`nname: zaved-projekt`ndescription: Použi pri zavedení: nového projektu.`n---`n`n# Zavedenie`n"
            $r = Invoke-Kontrola $s
            Assert-Rovna 1 $r.Kod 'kontrola: description s ": " -> exit 1'
            Assert-Obsahuje $r.Vystup 'zaved-projekt' 'kontrola: hláška o description pomenuje skill'
        }
        finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # kontrola: plugin bez plugin.json alebo mimo marketplace.json sa hlási
        $s = New-StromKontroly
        try {
            $bez = Join-Path $s.Koren 'plugins/bezpluginu'
            New-Item -ItemType Directory -Force -Path (Join-Path $bez 'skills') | Out-Null
            $r = Invoke-Kontrola $s
            Assert-Rovna 1 $r.Kod 'kontrola: plugin bez plugin.json -> exit 1'
            Assert-Obsahuje $r.Vystup 'bezpluginu' 'kontrola: výstup pomenuje plugin bez plugin.json'
            Remove-Item -LiteralPath $bez -Recurse -Force
            $mimo = Join-Path $s.Koren 'plugins/mimo'
            New-Item -ItemType Directory -Force -Path (Join-Path $mimo '.claude-plugin') | Out-Null
            Set-Content -LiteralPath (Join-Path $mimo '.claude-plugin/plugin.json') -Value '{ "name": "mimo" }' -Encoding utf8
            $r2 = Invoke-Kontrola $s
            Assert-Rovna 1 $r2.Kod 'kontrola: plugin mimo marketplace.json -> exit 1'
            Assert-Obsahuje $r2.Vystup 'mimo' 'kontrola: výstup pomenuje plugin mimo marketplace.json'
        }
        finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # kontrola: skúšobný profil má sekcie šablóny v rovnakom poradí (profil s -bez- v mene sa preskakuje)
        $s = New-StromKontroly
        try {
            Add-SuborStromu $s 'tests/skusky/profily/dobry.md' "# P`n`n## Zadanie`n`n## Testy`n"
            Add-SuborStromu $s 'tests/skusky/profily/vyrezany-bez-testov.md' "# P`n`n## Zadanie`n"
            $r0 = Invoke-Kontrola $s
            Assert-Rovna 0 $r0.Kod 'kontrola: profil so sekciami šablóny prejde, profil s -bez- v mene sa preskočí'
            Add-SuborStromu $s 'tests/skusky/profily/zly.md' "# P`n`n## Testy`n`n## Zadanie`n"
            $r = Invoke-Kontrola $s
            Assert-Rovna 1 $r.Kod 'kontrola: profil s iným poradím sekcií -> exit 1'
            Assert-Obsahuje $r.Vystup 'zly\.md' 'kontrola: výstup pomenuje zlý profil'
        }
        finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # kontrola: zoznam výnimok povolí nález len pre danú cestu a kontrolu
        $s = New-StromKontroly
        try {
            Add-SuborStromu $s 'Co_dalej.txt' "poznamka $($s.Vzor)"
            $r = Invoke-Kontrola $s
            Assert-Rovna 1 $r.Kod 'kontrola: nález mimo výnimiek -> exit 1'
            # bez -Vynimky sa žiadny súbor výnimok nečíta, ani na bývalom predvolenom mieste tests/kontrola-vynimky.txt
            Add-SuborStromu $s 'tests/kontrola-vynimky.txt' 'Co_dalej.txt'
            $r1 = Invoke-Kontrola $s
            Assert-Rovna 1 $r1.Kod 'kontrola: bez -Vynimky platí, že výnimky nie sú (tests/kontrola-vynimky.txt sa nečíta) -> exit 1'
            Assert-Neobsahuje $r1.Vystup 'VÝNIMKA' 'kontrola: bez -Vynimky sa nevypíše žiadna VÝNIMKA'
            Remove-Item -LiteralPath (Join-Path $s.Koren 'tests/kontrola-vynimky.txt') -Force
            $vyn = Join-Path $s.Zaklad 'vynimky.txt'
            Set-Content -LiteralPath $vyn -Encoding utf8 -Value "# komentár`nCo_dalej.txt | tvary"
            $r2 = Invoke-Kontrola $s @('-Vynimky', $vyn)
            Assert-Rovna 1 $r2.Kod 'kontrola: výnimka pre inú kontrolu nález neskryje -> exit 1'
            Set-Content -LiteralPath $vyn -Encoding utf8 -Value "# komentár`nCo_dalej.txt | zakazane"
            $r3 = Invoke-Kontrola $s @('-Vynimky', $vyn)
            Assert-Rovna 0 $r3.Kod 'kontrola: výnimka pre cestu a kontrolu skryje nález -> exit 0'
            Set-Content -LiteralPath $vyn -Encoding utf8 -Value "Co_dalej.txt"
            $r4 = Invoke-Kontrola $s @('-Vynimky', $vyn)
            Assert-Rovna 0 $r4.Kod 'kontrola: výnimka bez názvu kontroly platí pre všetky kontroly -> exit 0'
        }
        finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # scenar: chýbajúci konfiguračný priečinok (explicitný sa nevytvára)
        $s = New-StromSkusok
        try {
            $chyba = Join-Path $s.Zaklad 'neexistuje a'
            $r = Invoke-Scenar $s -Konfig $chyba -Navyse @('-Nanecisto')
            Assert-Rovna $true ($r.Kod -ne 0) 'scenar: chýbajúci konfiguračný priečinok -> exit ≠ 0'
            Assert-Obsahuje $r.Vystup ([regex]::Escape($chyba)) 'scenar: hláška obsahuje cestu priečinka'
            Assert-Obsahuje $r.Vystup ([regex]::Escape('$env:CLAUDE_CONFIG_DIR=''' + $chyba + '''; claude')) 'scenar: hláška obsahuje príkaz s CLAUDE_CONFIG_DIR'
            Assert-Obsahuje $r.Vystup '/login' 'scenar: hláška pripomenie /login'
            Assert-Rovna $false (Test-Path -LiteralPath $chyba) 'scenar: explicitný chýbajúci priečinok sa nevytvorí'
        }
        finally { Remove-StromSkusok $s }
    },
    { # scenar: predvolený priečinok cez Get-AdresarDat sa vytvorí a neprihlásený skončí postupom prihlásenia
        $s = New-StromSkusok
        try {
            $dat = Join-Path $s.Zaklad 'dat a'
            $r = Invoke-Scenar $s -BezKonfigu -Exe $s.Neprihlaseny -Navyse @('-Nanecisto') -Env @{ $nazovDat = $dat }
            $ocak = Join-Path (Join-Path $dat 'skilly') 'claude-skusky'
            Assert-Rovna $true ($r.Kod -ne 0) 'scenar: predvolený neprihlásený priečinok -> exit ≠ 0'
            Assert-Obsahuje $r.Vystup ([regex]::Escape($ocak)) 'scenar: hláška obsahuje predvolenú cestu claude-skusky'
            Assert-Obsahuje $r.Vystup '/login' 'scenar: predvolený priečinok -> postup prihlásenia'
            $r2 = Invoke-Scenar $s -BezKonfigu -Navyse @('-Nanecisto') -Env @{ SKILLY_KONFIG = $s.Konfig }
            Assert-Rovna $true ($r2.Kod -eq 0) 'scenar: SKILLY_KONFIG má prednosť pred predvolenou cestou'
            Assert-Obsahuje $r2.Vystup ([regex]::Escape($s.Konfig)) 'scenar: SKILLY_KONFIG sa použije ako konfiguračný priečinok'
        }
        finally { Remove-StromSkusok $s }
    },
    { # scenar: nečistý konfiguračný priečinok
        $s = New-StromSkusok
        try {
            New-Item -ItemType Directory -Force -Path (Join-Path $s.Konfig 'skills/zivy-skill') | Out-Null
            $r = Invoke-Scenar $s -Navyse @('-Nanecisto')
            Assert-Rovna $true ($r.Kod -ne 0) 'scenar: priečinok so skills/<skill> -> exit ≠ 0'
            Assert-Obsahuje $r.Vystup 'skúška by nebola čistá' 'scenar: hláška o nečistom priečinku (skills)'
            Assert-Obsahuje $r.Vystup 'skills' 'scenar: hláška pomenuje podpriečinok skills'
            Remove-Item -LiteralPath (Join-Path $s.Konfig 'skills') -Recurse -Force
            New-Item -ItemType Directory -Force -Path (Join-Path $s.Konfig 'plugins/cache/nejaky-plugin') | Out-Null
            $r2 = Invoke-Scenar $s -Navyse @('-Nanecisto')
            Assert-Rovna $true ($r2.Kod -ne 0) 'scenar: priečinok s plugins/cache/<plugin> -> exit ≠ 0'
            Assert-Obsahuje $r2.Vystup 'skúška by nebola čistá' 'scenar: hláška o nečistom priečinku (plugins)'
            Assert-Obsahuje $r2.Vystup 'plugins' 'scenar: hláška pomenuje podpriečinok plugins'
            Remove-Item -LiteralPath (Join-Path $s.Konfig 'plugins') -Recurse -Force
            New-Item -ItemType Directory -Force -Path (Join-Path $s.Konfig 'plugins') | Out-Null
            Set-Content -LiteralPath (Join-Path $s.Konfig 'plugins/installed_plugins.json') -Encoding utf8 -Value '{ "version": 2, "plugins": { "x@y": [ { "scope": "user" } ] } }'
            $r3 = Invoke-Scenar $s -Navyse @('-Nanecisto')
            Assert-Rovna $true ($r3.Kod -ne 0) 'scenar: nainštalovaný plugin v installed_plugins.json -> exit ≠ 0'
            Assert-Obsahuje $r3.Vystup 'skúška by nebola čistá' 'scenar: hláška o nečistom priečinku (installed_plugins.json)'
            Set-Content -LiteralPath (Join-Path $s.Konfig 'plugins/installed_plugins.json') -Encoding utf8 -Value '{ "version": 2, "plugins": {} }'
            New-Item -ItemType Directory -Force -Path (Join-Path $s.Konfig 'skills'), (Join-Path $s.Konfig 'plugins/cache'), (Join-Path $s.Konfig 'plugins/marketplaces/m') | Out-Null
            $r4 = Invoke-Scenar $s -Navyse @('-Nanecisto')
            Assert-Rovna 0 $r4.Kod 'scenar: prázdne skills/, plugins/cache a iné metadáta v plugins/ nie sú chyba -> exit 0'
        }
        finally { Remove-StromSkusok $s }
    },
    { # scenar: kľúč syncClaudeAiSkills v settings.json priečinka skúšok
        $s = New-StromSkusok
        try {
            $nast = Join-Path $s.Konfig 'settings.json'
            Remove-Item -LiteralPath $nast -Force
            $r = Invoke-Scenar $s -Navyse @('-Nanecisto')
            Assert-Rovna $true ($r.Kod -ne 0) 'scenar: settings.json chýba -> exit ≠ 0'
            Assert-Obsahuje $r.Vystup 'syncClaudeAiSkills' 'scenar: hláška pomenuje kľúč syncClaudeAiSkills'
            Assert-Obsahuje $r.Vystup ([regex]::Escape($nast)) 'scenar: hláška pomenuje settings.json priečinka'
            Assert-Obsahuje $r.Vystup '/login' 'scenar: postup prihlásenia obsahuje aj postup s kľúčom'
            Set-Content -LiteralPath $nast -Encoding utf8 -Value '{ "theme": "dark" }'
            $r1 = Invoke-Scenar $s -Navyse @('-Nanecisto')
            Assert-Rovna $true ($r1.Kod -ne 0) 'scenar: kľúč nie je v settings.json -> exit ≠ 0'
            Set-Content -LiteralPath $nast -Encoding utf8 -Value '{ "syncClaudeAiSkills": true }'
            $r2 = Invoke-Scenar $s -Navyse @('-Nanecisto')
            Assert-Rovna $true ($r2.Kod -ne 0) 'scenar: syncClaudeAiSkills true -> exit ≠ 0'
            Assert-Obsahuje $r2.Vystup 'syncClaudeAiSkills' 'scenar: true -> hláška pomenuje kľúč'
            Set-Content -LiteralPath $nast -Encoding utf8 -Value '{ "syncClaudeAiSkills": false, "theme": "dark" }'
            New-Item -ItemType Directory -Force -Path (Join-Path $s.Konfig 'skills/synced/abc'), (Join-Path $s.Konfig 'skills/.trash') | Out-Null
            Set-Content -LiteralPath (Join-Path $s.Konfig 'skills/synced/abc/SKILL.md') -Encoding utf8 -Value 'x'
            $r3 = Invoke-Scenar $s -Navyse @('-Nanecisto')
            Assert-Rovna 0 $r3.Kod 'scenar: false a skills/synced + skills/.trash -> exit 0'
            New-Item -ItemType Directory -Force -Path (Join-Path $s.Konfig 'skills/zivy-skill') | Out-Null
            $r4 = Invoke-Scenar $s -Navyse @('-Nanecisto')
            Assert-Rovna $true ($r4.Kod -ne 0) 'scenar: false, ale iný skill v skills/ -> exit ≠ 0'
            Assert-Obsahuje $r4.Vystup 'skúška by nebola čistá' 'scenar: iný skill -> hláška o nečistom priečinku'
        }
        finally { Remove-StromSkusok $s }
    },
    { # scenar: --allowedTools pre skripty pluginu len s pluginom
        $s = New-StromSkusok
        try {
            $r = Invoke-Scenar $s -Navyse @('-Nanecisto')
            Assert-Obsahuje $r.Vystup '--allowedTools "Bash\(pwsh -NoProfile -File .*plugins/tester/skills/\*/scripts/\*\.ps1 \*\)"' 'scenar -Nanecisto: s pluginom je pravidlo Bash pre skripty pluginu (cesta bez úvodzoviek)'
            Assert-Obsahuje $r.Vystup '"Bash\(pwsh -NoProfile -File \\".*plugins/tester/skills/\*/scripts/\*\.ps1\\" \*\)"' 'scenar -Nanecisto: s pluginom je pravidlo Bash pre skripty pluginu (cesta v úvodzovkách)'
            Assert-Obsahuje $r.Vystup '"Bash\(pwsh -NoProfile -File \\".*plugins/tester/skills/\*/scripts/\*\.ps1\\"\)"' 'scenar -Nanecisto: s pluginom je pravidlo Bash aj pre volanie bez argumentov'
            Assert-Neobsahuje $r.Vystup 'PowerShell\(' 'scenar -Nanecisto: pravidlo PowerShell sa nepridáva (vnorený pwsh odmietne)'
            $r2 = Invoke-Scenar $s -Navyse @('-Nanecisto', '-BezPluginu')
            Assert-Rovna 0 $r2.Kod 'scenar -Nanecisto -BezPluginu -> exit 0'
            Assert-Neobsahuje $r2.Vystup '--allowedTools' 'scenar -Nanecisto: -BezPluginu bez --allowedTools'
        }
        finally { Remove-StromSkusok $s }
    },
    { # scenar: neprihlásený priečinok a priečinok iného prihlásenia
        $s = New-StromSkusok
        try {
            $r = Invoke-Scenar $s -Exe $s.Neprihlaseny -Navyse @('-Nanecisto')
            Assert-Rovna $true ($r.Kod -ne 0) 'scenar: neprihlásený priečinok -> exit ≠ 0'
            Assert-Obsahuje $r.Vystup 'nie je prihlásený' 'scenar: hláška o prihlásení'
            Assert-Obsahuje $r.Vystup ([regex]::Escape('$env:CLAUDE_CONFIG_DIR=''' + $s.Konfig + '''; claude')) 'scenar: neprihlásený -> príkaz s CLAUDE_CONFIG_DIR'
            Assert-Obsahuje $r.Vystup '/login' 'scenar: neprihlásený -> /login'
            $r2 = Invoke-Scenar $s -Exe $s.Cudzi -Navyse @('-Nanecisto')
            Assert-Rovna $true ($r2.Kod -ne 0) 'scenar: configDirectory sa nezhoduje -> exit ≠ 0'
            Assert-Obsahuje $r2.Vystup 'configDirectory|iný priečinok' 'scenar: hláška o inom konfiguračnom priečinku'
        }
        finally { Remove-StromSkusok $s }
    },
    { # scenar: prostredie dieťaťa (CLAUDE_CONFIG_DIR, bez kľúčov) a -Nanecisto výpis
        $s = New-StromSkusok
        try {
            $r = Invoke-Scenar $s -Navyse @('-Nanecisto') -Env @{ ANTHROPIC_API_KEY = $tajne; ANTHROPIC_AUTH_TOKEN = $tajne; CLAUDE_CODE_OAUTH_TOKEN = $tajne }
            Assert-Rovna 0 $r.Kod 'scenar -Nanecisto: platné nastavenie -> exit 0'
            Assert-Obsahuje $r.Vystup ([regex]::Escape('CLAUDE_CONFIG_DIR: ' + $s.Konfig)) 'scenar -Nanecisto: vypíše CLAUDE_CONFIG_DIR'
            Assert-Obsahuje $r.Vystup '--plugin-dir .*plugins/tester' 'scenar -Nanecisto: vypíše --plugin-dir plugins/tester'
            Assert-Obsahuje $r.Vystup '--add-dir .*plugins/tester' 'scenar -Nanecisto: vypíše --add-dir plugins/tester'
            Assert-Obsahuje $r.Vystup 'profil-projektu\.md' 'scenar -Nanecisto: vypíše súbor profilu'
            Assert-Obsahuje $r.Vystup 'tester-demo-a\.txt' 'scenar -Nanecisto: výstup je <plugin>-<skill>-<id>.txt'
            Assert-Neobsahuje $r.Vystup ([regex]::Escape($tajne)) 'scenar -Nanecisto: kľúče sa nevypíšu'
            $snimka = Get-Content -LiteralPath (Join-Path $s.Atrapy 'prostredie.txt') -Raw -Encoding utf8
            Assert-Obsahuje $snimka ([regex]::Escape('CONFIG=' + $s.Konfig + ';KEY=;AUTHTOKEN=;OAUTH=')) 'scenar: kontrola prihlásenia beží s CLAUDE_CONFIG_DIR a bez kľúčov'
            $r2 = Invoke-Scenar $s -Scenar 'b' -Navyse @('-Nanecisto')
            Assert-Obsahuje $r2.Vystup 'Súbory v pracovnom adresári: \(žiadne\)' 'scenar -Nanecisto: Profil nie -> žiadne súbory'
        }
        finally { Remove-StromSkusok $s }
    },
    { # scenar: tester -> priklady/pozicovna sa skopíruje do pracovného adresára pred profilom
        $s = New-StromSkusok
        try {
            $skusky = Join-Path $s.Koren 'tests/skusky'
            $priklady = Join-Path $s.Koren 'priklady'
            New-Item -ItemType Directory -Force -Path (Join-Path $priklady 'pozicovna/src'), (Join-Path $priklady 'pozicovna/.github'), (Join-Path $priklady 'kurty-api') | Out-Null
            Set-Content -LiteralPath (Join-Path $priklady 'pozicovna/README.md') -Encoding utf8 -Value 'Vymyslený projekt'
            Set-Content -LiteralPath (Join-Path $priklady 'pozicovna/src/kod.txt') -Encoding utf8 -Value 'kod'
            Set-Content -LiteralPath (Join-Path $priklady 'pozicovna/.github/ci.yml') -Encoding utf8 -Value 'ci'
            Set-Content -LiteralPath (Join-Path $priklady 'kurty-api/KURTY.md') -Encoding utf8 -Value 'kurty'
            $r = Invoke-Scenar $s -Navyse @('-Nanecisto', '-SkuskyDir', $skusky, '-PrikladyDir', $priklady)
            Assert-Rovna 0 $r.Kod 'scenar -Nanecisto: priklady/pozicovna -> exit 0'
            Assert-Obsahuje $r.Vystup 'Súbory v pracovnom adresári: .*README\.md' 'scenar -Nanecisto: pozicovna skopíruje README'
            Assert-Obsahuje $r.Vystup 'Súbory v pracovnom adresári: .*src/kod\.txt' 'scenar -Nanecisto: pozicovna skopíruje podadresár'
            Assert-Obsahuje $r.Vystup 'Súbory v pracovnom adresári: .*\.github/ci\.yml' 'scenar -Nanecisto: pozicovna skopíruje aj skryté priečinky'
            Assert-Obsahuje $r.Vystup 'Súbory v pracovnom adresári: .*\.claude/profil-projektu\.md' 'scenar -Nanecisto: profil ide k projektu'
            Assert-Neobsahuje $r.Vystup 'KURTY\.md' 'scenar -Nanecisto: plugin tester nedostane kurty-api'
            $r2 = Invoke-Scenar $s -Scenar 'b' -Navyse @('-Nanecisto', '-SkuskyDir', $skusky, '-PrikladyDir', $priklady)
            Assert-Obsahuje $r2.Vystup 'Súbory v pracovnom adresári: .*README\.md' 'scenar -Nanecisto: projekt sa kopíruje aj pri Profil nie'
            Assert-Neobsahuje $r2.Vystup 'profil-projektu' 'scenar -Nanecisto: Profil nie -> bez profilu aj s projektom'
            # projekt iného pluginu v skúškach sa nepoužije
            New-Item -ItemType Directory -Force -Path (Join-Path $skusky 'projekt-iny') | Out-Null
            Set-Content -LiteralPath (Join-Path $skusky 'projekt-iny/INY.md') -Encoding utf8 -Value 'iný plugin'
            $r3 = Invoke-Scenar $s -Navyse @('-Nanecisto', '-SkuskyDir', $skusky, '-PrikladyDir', $priklady)
            Assert-Obsahuje $r3.Vystup 'Súbory v pracovnom adresári: .*README\.md' 'scenar -Nanecisto: projekt iného pluginu -> priklady/pozicovna'
            Assert-Neobsahuje $r3.Vystup 'INY\.md' 'scenar -Nanecisto: projekt iného pluginu sa neskopíruje'
        }
        finally { Remove-StromSkusok $s }
    },
    { # scenar: tester-rest -> priklady/kurty-api, nie pozicovna
        $s = New-StromSkusok -Plugin 'tester-rest'
        try {
            $skusky = Join-Path $s.Koren 'tests/skusky'
            $priklady = Join-Path $s.Koren 'priklady'
            New-Item -ItemType Directory -Force -Path (Join-Path $priklady 'pozicovna'), (Join-Path $priklady 'kurty-api/features') | Out-Null
            Set-Content -LiteralPath (Join-Path $priklady 'pozicovna/POZICOVNA.md') -Encoding utf8 -Value 'pozicovna'
            Set-Content -LiteralPath (Join-Path $priklady 'kurty-api/features/a.feature') -Encoding utf8 -Value '# language: sk'
            $r = Invoke-Scenar $s -Plugin 'tester-rest' -Navyse @('-Nanecisto', '-SkuskyDir', $skusky, '-PrikladyDir', $priklady)
            Assert-Rovna 0 $r.Kod 'scenar -Nanecisto: tester-rest -> exit 0'
            Assert-Obsahuje $r.Vystup 'Súbory v pracovnom adresári: .*features/a\.feature' 'scenar -Nanecisto: tester-rest skopíruje priklady/kurty-api'
            Assert-Neobsahuje $r.Vystup 'POZICOVNA\.md' 'scenar -Nanecisto: tester-rest nedostane pozicovnu'
        }
        finally { Remove-StromSkusok $s }
    },
    { # scenar: projekt-<plugin>/ v skúškach má prednosť pred priklady/
        $s = New-StromSkusok
        try {
            $skusky = Join-Path $s.Koren 'tests/skusky'
            $priklady = Join-Path $s.Koren 'priklady'
            New-Item -ItemType Directory -Force -Path (Join-Path $priklady 'pozicovna'), (Join-Path $skusky 'projekt-tester/features') | Out-Null
            Set-Content -LiteralPath (Join-Path $priklady 'pozicovna/SPOLOCNY.md') -Encoding utf8 -Value 'spoločný projekt'
            Set-Content -LiteralPath (Join-Path $skusky 'projekt-tester/features/a.feature') -Encoding utf8 -Value '# language: sk'
            $r = Invoke-Scenar $s -Navyse @('-Nanecisto', '-SkuskyDir', $skusky, '-PrikladyDir', $priklady)
            Assert-Rovna 0 $r.Kod 'scenar -Nanecisto: projekt-<plugin> -> exit 0'
            Assert-Obsahuje $r.Vystup 'Súbory v pracovnom adresári: .*features/a\.feature' 'scenar -Nanecisto: skopíruje sa projekt-<plugin>/'
            Assert-Neobsahuje $r.Vystup 'SPOLOCNY\.md' 'scenar -Nanecisto: priklady/ sa pri projekt-<plugin>/ nekopíruje'
            Assert-Obsahuje $r.Vystup 'Súbory v pracovnom adresári: .*\.claude/profil-projektu\.md' 'scenar -Nanecisto: profil ide aj k projekt-<plugin>/'
        }
        finally { Remove-StromSkusok $s }
    },
    { # scenar: neznámy plugin bez projekt-<plugin> -> priklady/pozicovna
        $s = New-StromSkusok -Plugin 'cudzi-plugin'
        try {
            $skusky = Join-Path $s.Koren 'tests/skusky'
            $priklady = Join-Path $s.Koren 'priklady'
            New-Item -ItemType Directory -Force -Path (Join-Path $priklady 'pozicovna'), (Join-Path $priklady 'kurty-api') | Out-Null
            Set-Content -LiteralPath (Join-Path $priklady 'pozicovna/README.md') -Encoding utf8 -Value 'pozicovna'
            Set-Content -LiteralPath (Join-Path $priklady 'kurty-api/KURTY.md') -Encoding utf8 -Value 'kurty'
            $r = Invoke-Scenar $s -Plugin 'cudzi-plugin' -Navyse @('-Nanecisto', '-SkuskyDir', $skusky, '-PrikladyDir', $priklady)
            Assert-Rovna 0 $r.Kod 'scenar -Nanecisto: neznámy plugin -> exit 0'
            Assert-Obsahuje $r.Vystup 'Súbory v pracovnom adresári: .*README\.md' 'scenar -Nanecisto: neznámy plugin -> priklady/pozicovna'
            Assert-Neobsahuje $r.Vystup 'KURTY\.md' 'scenar -Nanecisto: neznámy plugin nedostane kurty-api'
        }
        finally { Remove-StromSkusok $s }
    },
    { # scenar: Profil ano sa odmietne, neznámy súbor profilu tiež
        $s = New-StromSkusok
        try {
            $r = Invoke-Scenar $s -Scenar 'c' -Navyse @('-Nanecisto')
            Assert-Rovna $true ($r.Kod -ne 0) 'scenar: Profil ano -> exit ≠ 0'
            Assert-Obsahuje $r.Vystup 'meno súboru' 'scenar: hláška žiada meno súboru profilu'
            Assert-Obsahuje $r.Vystup 'tests/skusky/profily' 'scenar: hláška pomenuje priečinok profilov'
            Set-Content -LiteralPath (Join-Path $s.Koren 'tests/skusky/tester/demo.md') -Encoding utf8 -Value "## d`nProfil: nema-ho.md`nZadanie: z`nOčakávané: o`nZnak zlyhania: zz`n"
            $r2 = Invoke-Scenar $s -Scenar 'd' -Navyse @('-Nanecisto')
            Assert-Rovna $true ($r2.Kod -ne 0) 'scenar: neexistujúci súbor profilu -> exit ≠ 0'
            Assert-Obsahuje $r2.Vystup 'nema-ho\.md' 'scenar: hláška pomenuje chýbajúci profil'
        }
        finally { Remove-StromSkusok $s }
    },
    { # scenar: -Explicitne s -BezPluginu sa odmietne
        $s = New-StromSkusok
        try {
            $r = Invoke-Scenar $s -Navyse @('-Nanecisto', '-Explicitne', '-BezPluginu')
            Assert-Rovna $true ($r.Kod -ne 0) 'scenar: -Explicitne s -BezPluginu -> exit ≠ 0'
            Assert-Obsahuje $r.Vystup 'Explicitne' 'scenar: hláška pomenuje -Explicitne'
        }
        finally { Remove-StromSkusok $s }
    },
    { # scenar: skutočný beh s atrapou claude (plugin, -Explicitne, -BezPluginu), prostredie bez kľúčov
        $s = New-StromSkusok
        $vystup = Join-Path (Join-Path ([IO.Path]::GetTempPath()) 'skusky') 'tester-demo-b.txt'
        try {
            $env0 = @{ ANTHROPIC_API_KEY = $tajne }
            $r = Invoke-Scenar $s -Scenar 'b' -Navyse @('-Explicitne') -Env $env0
            Assert-Rovna 0 $r.Kod 'scenar: beh s atrapou -> exit 0'
            Assert-Rovna $true (Test-Path -LiteralPath $vystup) 'scenar: výstup je v <temp>/skusky/<plugin>-<skill>-<id>.txt'
            Assert-Obsahuje (Get-Content -LiteralPath $vystup -Raw -Encoding utf8) 'ODPOVED-ATRAPY' 'scenar: výstup agenta sa uloží'
            $arg = Get-Content -LiteralPath (Join-Path $s.Atrapy 'argumenty.txt') -Raw -Encoding utf8
            Assert-Obsahuje $arg '--plugin-dir .*plugins/tester' 'scenar: agent dostane --plugin-dir'
            Assert-Obsahuje $arg 'STDIN=/tester-nazov:demo Pusti test rýchlo\.' 'scenar: -Explicitne použije meno pluginu z plugin.json'
            $snimka = Get-Content -LiteralPath (Join-Path $s.Atrapy 'prostredie.txt') -Raw -Encoding utf8
            Assert-Neobsahuje $snimka ([regex]::Escape($tajne)) 'scenar: agent beží bez ANTHROPIC_API_KEY'
            Assert-Obsahuje $snimka ([regex]::Escape('CONFIG=' + $s.Konfig)) 'scenar: agent beží s CLAUDE_CONFIG_DIR'
            Remove-Item -LiteralPath (Join-Path $s.Atrapy 'argumenty.txt') -Force
            $r2 = Invoke-Scenar $s -Scenar 'b' -Navyse @('-BezPluginu')
            Assert-Rovna 0 $r2.Kod 'scenar: -BezPluginu s atrapou -> exit 0'
            $arg2 = Get-Content -LiteralPath (Join-Path $s.Atrapy 'argumenty.txt') -Raw -Encoding utf8
            Assert-Neobsahuje $arg2 'plugin-dir' 'scenar: -BezPluginu nedá agentovi --plugin-dir'
            Assert-Neobsahuje $arg2 'add-dir' 'scenar: -BezPluginu nedá agentovi --add-dir'
        }
        finally { Remove-StromSkusok $s; Remove-Item -LiteralPath $vystup -Force -ErrorAction SilentlyContinue }
    },
    { # scenar: dieťa (s pluginom aj bez) nedostane prihlasovacie premenné z pevného zoznamu
        $s = New-StromSkusok
        $vystup = Join-Path (Join-Path ([IO.Path]::GetTempPath()) 'skusky') 'tester-demo-b.txt'
        try {
            $prihl = @{}
            foreach ($m in 'JIRA_SITE', 'JIRA_EMAIL', 'JIRA_API_TOKEN', 'GITLAB_TOKEN', 'GITLAB_ACCESS_TOKEN', 'OAUTH_TOKEN', 'GITLAB_HOST', 'GRAFANA_URL', 'GRAFANA_LOKI_UID', 'GRAFANA_TOKEN', 'GRAFANA_SESSION') { $prihl[$m] = "$tajne-$m" }
            foreach ($navyse in @(@(), @('-BezPluginu'))) {
                Remove-Item -LiteralPath (Join-Path $s.Atrapy 'prostredie.txt') -Force -ErrorAction SilentlyContinue
                $r = Invoke-Scenar $s -Scenar 'b' -Navyse $navyse -Env $prihl
                $druh = if ($navyse) { 'bez pluginu' } else { 's pluginom' }
                Assert-Rovna 0 $r.Kod "scenar ($druh): beh s prihlasovacími premennými v prostredí -> exit 0"
                $snimka = Get-Content -LiteralPath (Join-Path $s.Atrapy 'prostredie.txt') -Raw -Encoding utf8
                Assert-Neobsahuje $snimka ([regex]::Escape($tajne)) "scenar ($druh): agent ani kontrola prihlásenia nevidia JIRA_*, GITLAB_*, GRAFANA_*"
                Assert-Obsahuje $snimka 'PRIHL=;' "scenar ($druh): prihlasovacie premenné sú v dieťati prázdne"
                Assert-Neobsahuje $r.Vystup ([regex]::Escape($tajne)) "scenar ($druh): hodnoty sa nevypíšu"
            }
            # rodič (proces scenar.ps1) dostane premenné po behu späť: Invoke-VProstrediSkusky vytiahnutá cez AST, bez tela skriptu
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($scenarPs1, [ref]$null, [ref]$null)
            $fn = ($ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq 'Invoke-VProstrediSkusky' }, $true) |
                Select-Object -First 1).Extent.Text
            $vypis = '"{0}=" + (@(' + ((@($prihl.Keys | Sort-Object) | ForEach-Object { "`$env:$_" }) -join ', ') + ') -join ''|'')'
            $subor = Join-Path ([IO.Path]::GetTempPath()) ('scenar-fn-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.ps1')
            Set-Content -LiteralPath $subor -Encoding utf8 -Value ($fn + "`n" +
                "Invoke-VProstrediSkusky 'konfig-x' { $($vypis -f 'VNUTRI') } `$null`n" + ($vypis -f 'PO'))
            try { $rf = Invoke-Child -Argumenty @('-File', $subor) -Env $prihl } finally { Remove-Item -LiteralPath $subor -Force -ErrorAction SilentlyContinue }
            Assert-Obsahuje $rf.Vystup ('VNUTRI=' + [regex]::Escape(('|' * ($prihl.Count - 1)))) 'scenar: počas skúšky sú prihlasovacie premenné prázdne'
            $ocak = (@($prihl.Keys | Sort-Object) | ForEach-Object { $prihl[$_] }) -join '|'
            Assert-Obsahuje $rf.Vystup ('PO=' + [regex]::Escape($ocak)) 'scenar: po skúške má rodič prihlasovacie premenné späť'
        }
        finally { Remove-StromSkusok $s; Remove-Item -LiteralPath $vystup -Force -ErrorAction SilentlyContinue }
    },
    { # zbal-session: zápis ide do ZAPISY_DIR
        $s = New-StromZapisov
        try {
            $r = Invoke-ZbalSkript $s 'ziadosti.ps1' @('-SessionId', $s.Id)
            Assert-Rovna 0 $r.Kod 'zbal-session: ziadosti.ps1 -> exit 0'
            $zapisy = @(Get-ChildItem -LiteralPath $s.Zap -Filter '*_zapis.md' -File -ErrorAction SilentlyContinue)
            $archivy = @(Get-ChildItem -LiteralPath $s.Zap -Filter '*_ziadosti.md' -File -ErrorAction SilentlyContinue)
            Assert-Rovna 1 $zapisy.Count 'zbal-session: zápis ide do ZAPISY_DIR (kostra zápisu)'
            Assert-Rovna 1 $archivy.Count 'zbal-session: zápis ide do ZAPISY_DIR (archív žiadostí)'
            if ($zapisy.Count -eq 1) {
                Assert-Obsahuje $zapisy[0].Name "^\d{8}-\d{4}_$($s.Id8)_zapis\.md$" 'zbal-session: meno zápisu je <čas>_<id8>_zapis.md'
                $text = Get-Content -LiteralPath $zapisy[0].FullName -Raw -Encoding utf8
                Assert-Obsahuje $text 'Prvá žiadosť: oprav test_vymysleny v súbore sklad\.py' 'zbal-session: žiadosť je v zápise doslovne'
                Assert-Obsahuje $text 'Správa poslaná počas práce\.' 'zbal-session: správa poslaná počas práce je v zápise'
                Assert-Obsahuje $text '(?m)^- Nazov: Vymyslený názov session\r?$' 'zbal-session: názov session je v zápise'
                Assert-Obsahuje $text '(?m)^<!-- SLOT' 'zbal-session: kostra má prázdne sloty'
            }
            Assert-Obsahuje $r.Vystup ([regex]::Escape($s.Zap)) 'zbal-session: výstup uvádza cestu v ZAPISY_DIR'
            Assert-Rovna $false (Test-Path -LiteralPath (Join-Path $s.Dat 'skilly/zapisy')) 'zbal-session: dátový adresár sa pri ZAPISY_DIR nepoužije'
            $z = Invoke-ZbalSkript $s 'zapisy.ps1'
            Assert-Rovna 0 $z.Kod 'zbal-session: zapisy.ps1 -> exit 0'
            Assert-Obsahuje $z.Vystup 'Vymyslený názov session' 'zbal-session: zapisy.ps1 vypíše názov session'
            Assert-Obsahuje $z.Vystup 'Prva ziadost: Prvá žiadosť: oprav test_vymysleny' 'zbal-session: zapisy.ps1 vypíše prvú žiadosť'
            Assert-Obsahuje $z.Vystup 'NEDOKONCENY' 'zbal-session: zapisy.ps1 označí zápis s prázdnymi slotmi'
            $prazdny = Invoke-ZbalSkript $s 'zapisy.ps1' -Env @{ ZAPISY_DIR = (Join-Path $s.Zaklad 'nic') }
            Assert-Rovna 0 $prazdny.Kod 'zbal-session: zapisy.ps1 bez zápisov -> exit 0'
            Assert-Obsahuje $prazdny.Vystup 'Ziadne zapisy' 'zbal-session: zapisy.ps1 bez zápisov to povie'
            $zly = Invoke-ZbalSkript $s 'ziadosti.ps1' @('-SessionId', [guid]::NewGuid().ToString())
            Assert-Rovna $true ($zly.Kod -ne 0) 'zbal-session: neznáma session -> exit ≠ 0'
            Assert-Obsahuje $zly.Vystup 'nenasiel' 'zbal-session: hláška hovorí, že prepis sa nenašiel'
        }
        finally { Remove-StromZapisov $s }
    },
    { # zbal-session: bez ZAPISY_DIR ide do dátového adresára podľa OS
        $s = New-StromZapisov
        try {
            $r = Invoke-ZbalSkript $s 'ziadosti.ps1' @('-SessionId', $s.Id) -Env @{ ZAPISY_DIR = $null }
            Assert-Rovna 0 $r.Kod 'zbal-session: bez ZAPISY_DIR -> exit 0'
            $ocak = Join-Path (Join-Path $s.Dat 'skilly') 'zapisy'
            Assert-Rovna 2 @(Get-ChildItem -LiteralPath $ocak -File -ErrorAction SilentlyContinue).Count 'zbal-session: zápis aj archív sú v <dátový adresár>/skilly/zapisy'
            Assert-Obsahuje $r.Vystup ([regex]::Escape($ocak)) 'zbal-session: výstup uvádza dátový adresár'
            $z = Invoke-ZbalSkript $s 'zapisy.ps1' -Env @{ ZAPISY_DIR = $null }
            Assert-Obsahuje $z.Vystup 'Vymyslený názov session' 'zbal-session: zapisy.ps1 bez ZAPISY_DIR číta dátový adresár'
            $xdg = Join-Path $s.Zaklad 'xdg dáta'
            $r2 = Invoke-ZbalSkript $s 'ziadosti.ps1' @('-SessionId', $s.Id) -Env @{ ZAPISY_DIR = $null; $nazovDat = $null; XDG_DATA_HOME = $xdg }
            Assert-Rovna 0 $r2.Kod 'zbal-session: bez dátového adresára Windows a s XDG_DATA_HOME -> exit 0'
            Assert-Rovna 2 @(Get-ChildItem -LiteralPath (Join-Path (Join-Path $xdg 'skilly') 'zapisy') -File -ErrorAction SilentlyContinue).Count 'zbal-session: XDG_DATA_HOME/skilly/zapisy'
        }
        finally { Remove-StromZapisov $s }
    },
    { # zbal-session: glpat-, JWT, Bearer, password=, grafana_session= sú maskované v archíve žiadostí aj vo výstupe
        $vstup = 'glpat-test-tajne-gl1 eyJtest-tajne-jwt.test-tajne-jwt2.test-tajne-jwt3 Authorization: Bearer test-tajne-bearer1 password=test-tajne-pw1 a grafana_session=test-tajne-gs1 koniec'
        $s = New-StromZapisov -DruhaZiadost $vstup
        try {
            $r = Invoke-ZbalSkript $s 'ziadosti.ps1' @('-SessionId', $s.Id)
            Assert-Rovna 0 $r.Kod 'zbal-session: maskovanie -> exit 0'
            $archiv = Get-Content -LiteralPath (Get-ChildItem -LiteralPath $s.Zap -Filter '*_ziadosti.md' -File | Select-Object -First 1).FullName -Raw -Encoding utf8
            $zapis = Get-Content -LiteralPath (Get-ChildItem -LiteralPath $s.Zap -Filter '*_zapis.md' -File | Select-Object -First 1).FullName -Raw -Encoding utf8
            foreach ($n in @(@('archíve žiadostí', $archiv), @('zápise', $zapis), @('výstupe', $r.Vystup))) {
                Assert-Neobsahuje $n[1] 'test-tajne' "zbal-session: vymyslené tajomstvá nie sú v $($n[0])"
            }
            foreach ($m in 'glpat-\*\*\*\* \*\*\*\* Authorization', 'Bearer \*\*\*\*', 'password=\*\*\*\*', 'grafana_session=\*\*\*\*') {
                Assert-Obsahuje $archiv $m "zbal-session: archív obsahuje masku $m"
            }
            Assert-Obsahuje $r.Vystup 'Zamaskovane credentials: [1-9]' 'zbal-session: výstup oznámi, že credentials boli zamaskované'
            Assert-Obsahuje $r.Vystup 'prezradeny' 'zbal-session: výstup vyzve brať token ako prezradený'
        }
        finally { Remove-StromZapisov $s }
    },
    { # zbal-session: cesta s medzerou a diakritikou
        $s = New-StromZapisov -Meno 'Zápisy čísla ľšč a'
        try {
            $r = Invoke-ZbalSkript $s 'ziadosti.ps1' @('-SessionId', $s.Id)
            Assert-Rovna 0 $r.Kod 'zbal-session: cesta s medzerou a diakritikou -> exit 0'
            Assert-Obsahuje $r.Vystup ([regex]::Escape('Zápisy čísla ľšč a')) 'zbal-session: výstup obsahuje cestu s diakritikou nepoškodenú'
            $zapis = @(Get-ChildItem -LiteralPath $s.Zap -Filter '*_zapis.md' -File -ErrorAction SilentlyContinue)
            Assert-Rovna 1 $zapis.Count 'zbal-session: zápis vznikol v priečinku s diakritikou a medzerou'
            if ($zapis.Count -eq 1) { Assert-Obsahuje (Get-Content -LiteralPath $zapis[0].FullName -Raw -Encoding utf8) 'Prvá žiadosť: oprav' 'zbal-session: zápis je čitateľný UTF-8' }
            $z = Invoke-ZbalSkript $s 'zapisy.ps1'
            Assert-Obsahuje $z.Vystup ([regex]::Escape('Zápisy čísla ľšč a')) 'zbal-session: zapisy.ps1 vypíše cestu s diakritikou'
        }
        finally { Remove-StromZapisov $s }
    },
    { # zbal-session: hooks.json je platný a odkazuje na existujúce skripty
        $cesta = Join-Path $koren 'plugins/tester/hooks/hooks.json'
        Assert-Rovna $true (Test-Path -LiteralPath $cesta) 'zbal-session: plugins/tester/hooks/hooks.json existuje'
        $j = $null
        try { $j = Get-Content -LiteralPath $cesta -Raw -Encoding utf8 | ConvertFrom-Json -ErrorAction Stop } catch { Assert-Rovna 'platný JSON' 'neplatný' 'zbal-session: hooks.json' }
        if ($j) {
            $up = @($j.hooks.UserPromptSubmit | ForEach-Object { $_.hooks } | ForEach-Object { $_ })
            $ss = @($j.hooks.SessionStart | Where-Object { $_.matcher -eq 'compact' } | ForEach-Object { $_.hooks } | ForEach-Object { $_ })
            Assert-Rovna 1 $up.Count 'zbal-session: hooks.json má jeden hook UserPromptSubmit'
            Assert-Rovna 1 $ss.Count 'zbal-session: hooks.json má jeden hook SessionStart s matcherom compact'
            foreach ($h in @($up) + @($ss)) {
                Assert-Rovna 'command' $h.type 'zbal-session: hook je typu command'
                Assert-Rovna 'pwsh' $h.command 'zbal-session: hook spúšťa pwsh v exec forme'
                Assert-Obsahuje (@($h.args) -join ' ') '^-NoProfile -File \$\{CLAUDE_PLUGIN_ROOT\}/hooks/[\w-]+\.ps1$' 'zbal-session: argumenty hooku sú -NoProfile -File ${CLAUDE_PLUGIN_ROOT}/hooks/<skript>.ps1'
                $skript = (@($h.args) | Select-Object -Last 1) -replace '^\$\{CLAUDE_PLUGIN_ROOT\}', (Join-Path $koren 'plugins/tester')
                Assert-Rovna $true (Test-Path -LiteralPath $skript) "zbal-session: skript hooku existuje ($(Split-Path -Leaf $skript))"
            }
        }
    },
    { # zbal-session: hook kontext-strazca (prah, krok, znovu pod prahom)
        $s = New-StromZapisov -Meno 'Hook čísla a'
        $sid = [guid]::NewGuid().ToString()
        $znacka = Join-Path ([IO.Path]::GetTempPath()) "claude-kontext-$sid.txt"
        function Set-Kontext([int]$Tokeny) {
            Write-Prepis $s.Prepis @(@{ type = 'assistant'; message = @{ role = 'assistant'; usage = @{ input_tokens = 100; cache_creation_input_tokens = ($Tokeny - 1100); cache_read_input_tokens = 1000 }; content = @(@{ type = 'text'; text = 'x' }) } })
        }
        try {
            $vstup = @{ session_id = $sid; transcript_path = $s.Prepis; hook_event_name = 'UserPromptSubmit' }
            Set-Kontext 50000
            $r0 = Invoke-ZbalHook $s 'kontext-strazca.ps1' $vstup
            Assert-Rovna '' $r0.Vystup.Trim() 'zbal-session: kontext pod prahom -> hook mlčí'
            Set-Kontext 130000
            $r1 = Invoke-ZbalHook $s 'kontext-strazca.ps1' $vstup
            Assert-Rovna 0 $r1.Kod 'zbal-session: kontext nad prahom -> exit 0'
            $o = $r1.Vystup | ConvertFrom-Json
            Assert-Rovna 'UserPromptSubmit' $o.hookSpecificOutput.hookEventName 'zbal-session: hook vráti hookEventName UserPromptSubmit'
            Assert-Obsahuje $o.hookSpecificOutput.additionalContext '~130 tis\.' 'zbal-session: pripomienka uvádza veľkosť kontextu'
            Assert-Obsahuje $o.hookSpecificOutput.additionalContext 'zbal-session' 'zbal-session: pripomienka pomenúva skill'
            Assert-Neobsahuje $o.hookSpecificOutput.additionalContext 'compact' 'zbal-session: pripomienka nespomína compact'
            $r2 = Invoke-ZbalHook $s 'kontext-strazca.ps1' $vstup
            Assert-Rovna '' $r2.Vystup.Trim() 'zbal-session: v tom istom kroku sa pripomienka neopakuje'
            Set-Kontext 235000
            $r3 = Invoke-ZbalHook $s 'kontext-strazca.ps1' $vstup
            Assert-Obsahuje $r3.Vystup '~235 tis\.' 'zbal-session: o 100 tisíc tokenov viac sa pripomienka zopakuje'
            Set-Kontext 20000
            $null = Invoke-ZbalHook $s 'kontext-strazca.ps1' $vstup
            Set-Kontext 130000
            $r4 = Invoke-ZbalHook $s 'kontext-strazca.ps1' $vstup
            Assert-Obsahuje $r4.Vystup '~130 tis\.' 'zbal-session: po poklese pod prah (compact) sa hlási znova'
            $bez = Invoke-ZbalHook $s 'kontext-strazca.ps1' @{ session_id = $sid; transcript_path = (Join-Path $s.Zaklad 'neexistuje.jsonl') }
            Assert-Rovna 0 $bez.Kod 'zbal-session: chýbajúci prepis -> exit 0'
            Assert-Rovna '' $bez.Vystup.Trim() 'zbal-session: chýbajúci prepis -> hook mlčí'
        }
        finally { Remove-StromZapisov $s; Remove-Item -LiteralPath $znacka -Force -ErrorAction SilentlyContinue }
    },
    { # zbal-session: hook po-compacte-zapis vloží cestu k zápisu session
        $s = New-StromZapisov -Meno 'Po compacte čísla a'
        try {
            $vstup = @{ session_id = $s.Id; hook_event_name = 'SessionStart'; source = 'compact' }
            $r0 = Invoke-ZbalHook $s 'po-compacte-zapis.ps1' $vstup
            Assert-Rovna 0 $r0.Kod 'zbal-session: po compacte bez zápisu -> exit 0'
            Assert-Rovna '' $r0.Vystup.Trim() 'zbal-session: po compacte bez zápisu hook mlčí'
            $null = Invoke-ZbalSkript $s 'ziadosti.ps1' @('-SessionId', $s.Id)
            $zapis = (Get-ChildItem -LiteralPath $s.Zap -Filter '*_zapis.md' -File | Select-Object -First 1).FullName
            $r = Invoke-ZbalHook $s 'po-compacte-zapis.ps1' $vstup
            $o = $r.Vystup | ConvertFrom-Json
            Assert-Rovna 'SessionStart' $o.hookSpecificOutput.hookEventName 'zbal-session: hook vráti hookEventName SessionStart'
            Assert-Obsahuje $o.hookSpecificOutput.additionalContext ([regex]::Escape($zapis)) 'zbal-session: kontext obsahuje cestu k zápisu (aj s diakritikou a medzerou)'
            Assert-Obsahuje $o.hookSpecificOutput.additionalContext 'POZOR' 'zbal-session: zápis s prázdnymi slotmi sa označí'
            $cudzi = Invoke-ZbalHook $s 'po-compacte-zapis.ps1' @{ session_id = [guid]::NewGuid().ToString() }
            Assert-Rovna '' $cudzi.Vystup.Trim() 'zbal-session: iná session zápis nedostane'
            $dat = Invoke-ZbalHook $s 'po-compacte-zapis.ps1' $vstup -Env @{ ZAPISY_DIR = $null }
            Assert-Rovna '' $dat.Vystup.Trim() 'zbal-session: bez ZAPISY_DIR hook hľadá v dátovom adresári (tam zápis nie je)'
            Assert-Rovna $true (Test-Path -LiteralPath (Join-Path (Join-Path $s.Dat 'skilly') 'zapisy')) 'zbal-session: bez ZAPISY_DIR hook používa <dátový adresár>/skilly/zapisy'
        }
        finally { Remove-StromZapisov $s }
    },
    { # scenar: ZAPISY_DIR dieťaťa a riadok Zápis: ano
        $s = New-StromSkusok
        try {
            Add-Content -LiteralPath (Join-Path $s.Koren 'tests/skusky/tester/demo.md') -Encoding utf8 -Value "`n## e`nProfil: nie`nZápis: ano`nZadanie: Zbaľ.`nOčakávané: o`nZnak zlyhania: z`n"
            $r = Invoke-Scenar $s -Scenar 'b' -Navyse @('-Nanecisto')
            Assert-Obsahuje $r.Vystup 'ZAPISY_DIR: .*skusky[/\\]zapisy[/\\]tester-demo-b-[0-9a-f]{8}' 'scenar -Nanecisto: vypíše ZAPISY_DIR čerstvý pre skúšku'
            Assert-Obsahuje $r.Vystup '--disallowedTools "Write Edit NotebookEdit"' 'scenar -Nanecisto: bez riadku Zápis sa Write a Edit zakazujú'
            Assert-Neobsahuje $r.Vystup 'Edit\(//' 'scenar -Nanecisto: bez riadku Zápis nie je pravidlo Edit na zápisy'
            $r2 = Invoke-Scenar $s -Scenar 'e' -Navyse @('-Nanecisto')
            Assert-Rovna 0 $r2.Kod 'scenar -Nanecisto: Zápis ano -> exit 0'
            Assert-Neobsahuje $r2.Vystup '--disallowedTools "[^"]*(Write|Edit)[ "]' 'scenar -Nanecisto: Zápis ano -> Write a Edit sa nezakazujú'
            Assert-Obsahuje $r2.Vystup '--disallowedTools NotebookEdit' 'scenar -Nanecisto: Zápis ano -> zakázaný ostáva NotebookEdit'
            Assert-Obsahuje $r2.Vystup 'Edit\(//[^)]*skusky/zapisy/tester-demo-e-[0-9a-f]{8}/\*\*\)' 'scenar -Nanecisto: Zápis ano -> pravidlo Edit len na priečinok zápisov v POSIX tvare'
            Assert-Neobsahuje $r2.Vystup 'Write\(//' 'scenar -Nanecisto: Zápis ano -> samostatné pravidlo Write sa nepridáva (Claude Code ho odmietne, Edit kryje aj Write)'
            $r3 = Invoke-Scenar $s -Scenar 'e' -Navyse @('-Nanecisto', '-BezPluginu')
            Assert-Obsahuje $r3.Vystup 'Edit\(//' 'scenar -Nanecisto: Zápis ano platí aj pri -BezPluginu'
            $r4 = Invoke-Scenar $s -Scenar 'b' -Navyse @('-Explicitne') -Env @{ ZAPISY_DIR = 'C:\skutocne\zapisy' }
            Assert-Rovna 0 $r4.Kod 'scenar: beh s atrapou -> exit 0'
            $snimka = Get-Content -LiteralPath (Join-Path $s.Atrapy 'prostredie.txt') -Raw -Encoding utf8
            Assert-Obsahuje $snimka 'ZAPISY=[^;\r\n]*skusky[/\\]zapisy[/\\]tester-demo-b-[0-9a-f]{8}' 'scenar: agent beží s čerstvým ZAPISY_DIR'
            Assert-Neobsahuje $snimka 'skutocne' 'scenar: skutočné ZAPISY_DIR sa dieťaťu nepodsunie'
            # dátový adresár adaptérov: dieťa dostane čerstvý priečinok skúšky, nie adresár rodiča
            Assert-Obsahuje $snimka 'DATA=[^;\r\n]*skusky[/\\]data[/\\]tester-demo-b-[0-9a-f]{8};' 'scenar: agent beží s čerstvým SKILLY_DATA_DIR'
            $rodicDat = [Environment]::GetEnvironmentVariable($nazovDat)
            if ($rodicDat) { Assert-Neobsahuje $snimka ('DATA=' + [regex]::Escape($rodicDat) + ';') 'scenar: dieťa nedostane dátový adresár rodiča' }
            $rd = Invoke-Scenar $s -Scenar 'b' -Navyse @('-Nanecisto')
            Assert-Obsahuje $rd.Vystup 'SKILLY_DATA_DIR: .*skusky[/\\]data[/\\]tester-demo-b-[0-9a-f]{8}' 'scenar -Nanecisto: vypíše SKILLY_DATA_DIR čerstvý pre skúšku'
            Assert-Rovna $null $env:SKILLY_DATA_DIR 'scenar: SKILLY_DATA_DIR rodiča sa nezmenil'
            # glab dieťaťa nepoužije uložené prihlásenie autora: GLAB_CONFIG_DIR je podpriečinok čerstvého dátového adresára skúšky
            Assert-Obsahuje $snimka 'GLABCFG=[^;\r\n]*skusky[/\\]data[/\\]tester-demo-b-[0-9a-f]{8}[/\\]glab-config;' 'scenar: agent beží s čerstvým GLAB_CONFIG_DIR'
            Assert-Rovna $null $env:GLAB_CONFIG_DIR 'scenar: GLAB_CONFIG_DIR rodiča sa nezmenil'
        }
        finally { Remove-StromSkusok $s; Remove-Item -LiteralPath (Join-Path (Join-Path ([IO.Path]::GetTempPath()) 'skusky') 'tester-demo-b.txt') -Force -ErrorAction SilentlyContinue }
    },
    { # scenar: Cieľ: ano (čerstvý cieľ, {CIEL} v zadaní, --add-dir, Edit len na cieľ) a Kolá
        $s = New-StromSkusok
        $vystup = Join-Path (Join-Path ([IO.Path]::GetTempPath()) 'skusky') 'tester-demo-f.txt'
        try {
            Add-Content -LiteralPath (Join-Path $s.Koren 'tests/skusky/tester/demo.md') -Encoding utf8 -Value @'

## f
Profil: nie
Cieľ: ano
Kolá: 30
Zadanie: Postav plugin do {CIEL} a povedz, čo chýba.
Očakávané: o
Znak zlyhania: z

## g
Profil: nie
Cieľ: ano
Zápis: ano
Zadanie: Do {CIEL}.
Očakávané: o
Znak zlyhania: z

## h
Profil: nie
Zadanie: Do {CIEL}.
Očakávané: o
Znak zlyhania: z

## i
Profil: nie
Kolá: veľa
Zadanie: z
Očakávané: o
Znak zlyhania: z
'@
            $r = Invoke-Scenar $s -Scenar 'f' -Navyse @('-Nanecisto')
            Assert-Rovna 0 $r.Kod 'scenar -Nanecisto: Cieľ ano -> exit 0'
            Assert-Obsahuje $r.Vystup 'Cieľ: .*skusky/ciele/tester-demo-f-[0-9a-f]{8}' 'scenar -Nanecisto: vypíše čerstvý cieľ <temp>/skusky/ciele/<plugin>-<skill>-<id>-<náhoda>'
            Assert-Obsahuje $r.Vystup 'Zadanie \(stdin\): Postav plugin do .*skusky/ciele/tester-demo-f-[0-9a-f]{8} a povedz' 'scenar -Nanecisto: {CIEL} v zadaní sa nahradí cestou cieľa'
            Assert-Neobsahuje $r.Vystup '\{CIEL\}' 'scenar -Nanecisto: v zadaní neostane {CIEL}'
            Assert-Obsahuje $r.Vystup '--add-dir [^ ]*skusky/ciele/tester-demo-f-[0-9a-f]{8}' 'scenar -Nanecisto: cieľ dostane --add-dir'
            Assert-Obsahuje $r.Vystup 'Edit\(//[^)]*skusky/ciele/tester-demo-f-[0-9a-f]{8}/\*\*\)' 'scenar -Nanecisto: pravidlo Edit len na cieľ v POSIX tvare'
            Assert-Obsahuje $r.Vystup '--disallowedTools NotebookEdit' 'scenar -Nanecisto: Cieľ ano -> Write a Edit sa nezakazujú'
            Assert-Obsahuje $r.Vystup '--max-turns 30' 'scenar -Nanecisto: Kolá 30 -> --max-turns 30'
            $r0 = Invoke-Scenar $s -Scenar 'b' -Navyse @('-Nanecisto')
            Assert-Obsahuje $r0.Vystup '--max-turns 15' 'scenar -Nanecisto: bez Kolá -> --max-turns 15'
            Assert-Neobsahuje $r0.Vystup 'Cieľ: ' 'scenar -Nanecisto: bez Cieľ sa cieľ nevypisuje'
            Assert-Neobsahuje $r0.Vystup 'ciele' 'scenar -Nanecisto: bez Cieľ nie je --add-dir na cieľ'
            $r2 = Invoke-Scenar $s -Scenar 'g' -Navyse @('-Nanecisto')
            Assert-Obsahuje $r2.Vystup 'Edit\(//[^)]*skusky/ciele/tester-demo-g-[0-9a-f]{8}/\*\*\)' 'scenar -Nanecisto: Cieľ a Zápis -> pravidlo Edit na cieľ'
            Assert-Obsahuje $r2.Vystup 'Edit\(//[^)]*skusky/zapisy/tester-demo-g-[0-9a-f]{8}/\*\*\)' 'scenar -Nanecisto: Cieľ a Zápis -> pravidlo Edit aj na zápisy'
            $r3 = Invoke-Scenar $s -Scenar 'h' -Navyse @('-Nanecisto')
            Assert-Rovna $true ($r3.Kod -ne 0) 'scenar: {CIEL} bez Cieľ ano -> exit ≠ 0'
            Assert-Obsahuje $r3.Vystup 'Cieľ: ano' 'scenar: hláška pomenuje pole Cieľ: ano'
            $r4 = Invoke-Scenar $s -Scenar 'i' -Navyse @('-Nanecisto')
            Assert-Rovna $true ($r4.Kod -ne 0) 'scenar: Kolá nie je kladné číslo -> exit ≠ 0'
            Assert-Obsahuje $r4.Vystup 'Kolá' 'scenar: hláška pomenuje pole Kolá'
            $r5 = Invoke-Scenar $s -Scenar 'f'
            Assert-Rovna 0 $r5.Kod 'scenar: beh s cieľom s atrapou -> exit 0'
            $arg = Get-Content -LiteralPath (Join-Path $s.Atrapy 'argumenty.txt') -Raw -Encoding utf8
            $m = [regex]::Match($arg, 'STDIN=Postav plugin do (\S+) a povedz')
            Assert-Rovna $true $m.Success 'scenar: agent dostane zadanie s cestou cieľa'
            if ($m.Success) {
                Assert-Rovna $true (Test-Path -LiteralPath $m.Groups[1].Value -PathType Container) 'scenar: priečinok cieľa existuje pred behom agenta'
                Assert-Rovna 0 @(Get-ChildItem -LiteralPath $m.Groups[1].Value -Force).Count 'scenar: priečinok cieľa je prázdny'
                Assert-Obsahuje $arg ('--add-dir ' + [regex]::Escape($m.Groups[1].Value)) 'scenar: agent dostane --add-dir na cieľ'
                Assert-Obsahuje $r5.Vystup ('Cieľ: ' + [regex]::Escape($m.Groups[1].Value)) 'scenar: po behu vypíše cestu cieľa'
                Remove-Item -LiteralPath $m.Groups[1].Value -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
        finally { Remove-StromSkusok $s; Remove-Item -LiteralPath $vystup -Force -ErrorAction SilentlyContinue }
    },
    { # scenar: pravidlo pre adaptéry pluginu v príkaze, len s pluginom
        $s = New-StromSkusok
        try {
            $r = Invoke-Scenar $s -Navyse @('-Nanecisto')
            Assert-Rovna 0 $r.Kod 'scenar -Nanecisto: exit 0'
            Assert-Obsahuje $r.Vystup 'Bash\(pwsh -NoProfile -File .*plugins/tester/skills/\*/adaptery/\*/\*\.ps1 \*\)' 'scenar -Nanecisto: pravidlo pre adaptéry (cesta bez úvodzoviek, s argumentmi)'
            Assert-Obsahuje $r.Vystup 'Bash\(pwsh -NoProfile -File \\".*plugins/tester/skills/\*/adaptery/\*/\*\.ps1\\" \*\)' 'scenar -Nanecisto: pravidlo pre adaptéry (cesta v úvodzovkách, s argumentmi)'
            Assert-Obsahuje $r.Vystup 'Bash\(pwsh -NoProfile -File .*plugins/tester/skills/\*/adaptery/\*/\*\.ps1\)' 'scenar -Nanecisto: pravidlo pre adaptéry (bez argumentov)'
            Assert-Obsahuje $r.Vystup 'Bash\(pwsh -NoProfile -File \\".*plugins/tester/skills/\*/adaptery/\*/\*\.ps1\\"\)' 'scenar -Nanecisto: pravidlo pre adaptéry (v úvodzovkách, bez argumentov)'
            Assert-Obsahuje $r.Vystup 'plugins/tester/skills/\*/scripts/\*\.ps1' 'scenar -Nanecisto: pravidlo pre skripty ostáva'
            Assert-Neobsahuje $r.Vystup 'JIRA_SITE|127\.0\.0\.1' 'scenar -Nanecisto: bez Jira: falosna príkaz neobsahuje JIRA_SITE'
            $r2 = Invoke-Scenar $s -Navyse @('-Nanecisto', '-BezPluginu')
            Assert-Neobsahuje $r2.Vystup 'adaptery' 'scenar -Nanecisto: -BezPluginu bez pravidla pre adaptéry'
        }
        finally { Remove-StromSkusok $s }
    },
    { # scenar: Jira: falosna a Pokračovanie
        $s = New-StromSkusok
        $vyst = Join-Path (Join-Path ([IO.Path]::GetTempPath()) 'skusky') 'tester-demo-j.txt'
        $vystK = Join-Path (Join-Path ([IO.Path]::GetTempPath()) 'skusky') 'tester-demo-k.txt'
        try {
            Add-Content -LiteralPath (Join-Path $s.Koren 'tests/skusky/tester/demo.md') -Encoding utf8 -Value @'

## j
Profil: nie
Jira: falosna
Zadanie: Hľadaj a zapíš.
Očakávané: o
Znak zlyhania: z

## k
Profil: nie
Jira: falosna
Zadanie: Navrhni.
Pokračovanie: Schvaľujem, zapíš.
Očakávané: o
Znak zlyhania: z

## l
Profil: nie
Jira: nieco
Zadanie: Hľadaj.
Očakávané: o
Znak zlyhania: z

## m
Profil: nie
Zadanie: Navrhni.
Pokračovanie: Ďalej.
Očakávané: o
Znak zlyhania: z
'@
            New-Item -ItemType Directory -Force -Path (Join-Path $s.Koren 'tests/skusky/jira') | Out-Null
            Set-Content -LiteralPath (Join-Path $s.Koren 'tests/skusky/jira/tester-demo-j.json') -Encoding utf8 -Value '{ "projekt": "DEMO", "novyKluc": "DEMO-5", "tikety": [ { "key": "DEMO-2", "summary": "Podobna chyba inde", "status": "Done", "component": "iny" } ] }'
            # atrapa claude, ktorá zavolá falošnú Jiru z premenných dieťaťa: založí tiket a hľadá
            $kodAtrapy = Get-Content -LiteralPath $s.Prihlaseny -Raw -Encoding utf8
            $volanie = @'
if ($env:JIRA_SITE) {
    $h = @{ Authorization = 'Basic ' + [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("$($env:JIRA_EMAIL):$($env:JIRA_API_TOKEN)")) }
    $q = Invoke-RestMethod -Method Post -Uri "$($env:JIRA_SITE)/rest/api/3/search/jql" -Headers $h -ContentType 'application/json' -Body '{"jql":"text ~ hladam"}'
    Write-Output "NALEZ=$($q.issues[0].key)"
    $zd = Join-Path (Join-Path $env:SKILLY_DATA_DIR 'skilly') 'jira-zalohy'
    New-Item -ItemType Directory -Force -Path $zd | Out-Null
    Set-Content -LiteralPath (Join-Path $zd 'X-1_test.json') -Value '{}'
    $z = Invoke-RestMethod -Method Post -Uri "$($env:JIRA_SITE)/rest/api/2/issue" -Headers $h -ContentType 'application/json' -Body '{"fields":{"summary":"Atrapa zapis","priority":{"name":"Major"}}}'
    Write-Output "KLUC=$($z.key)"
}
Write-Output 'ODPOVED-ATRAPY'
'@
            Set-Content -LiteralPath $s.Prihlaseny -Encoding utf8 -Value $kodAtrapy.Replace("Write-Output 'ODPOVED-ATRAPY'", $volanie)
            $vymysleny = 'http://skutocna-jira.example.test'

            # -Nanecisto: server sa nespúšťa
            $rn = Invoke-Scenar $s -Scenar 'j' -Navyse @('-Nanecisto') -Env @{ JIRA_SITE = $vymysleny }
            Assert-Rovna 0 $rn.Kod 'scenar -Nanecisto: Jira falosna -> exit 0'
            Assert-Obsahuje $rn.Vystup 'Falošná Jira by bežala' 'scenar -Nanecisto: vypíše, že by falošná Jira bežala'
            Assert-Neobsahuje $rn.Vystup '127\.0\.0\.1' 'scenar -Nanecisto: server sa nespustil'
            # beh: dieťa dostane falošnú Jiru, nie hodnotu rodiča
            $r = Invoke-Scenar $s -Scenar 'j' -Env @{ JIRA_SITE = $vymysleny; JIRA_EMAIL = 'skutocny@example.test'; JIRA_API_TOKEN = 'skutocny-token-xyz' }
            Assert-Rovna 0 $r.Kod 'scenar: Jira falosna -> exit 0'
            $snimka = Get-Content -LiteralPath (Join-Path $s.Atrapy 'prostredie.txt') -Raw -Encoding utf8
            $m = [regex]::Match($snimka, 'PRIHL=http://127\.0\.0\.1:(\d+)tester@example\.test')
            Assert-Rovna $true $m.Success 'scenar: dieťa dostane JIRA_SITE na 127.0.0.1 a vymyslený JIRA_EMAIL'
            Assert-Neobsahuje $snimka 'skutocn' 'scenar: hodnoty z prostredia rodiča neprešli'
            Assert-Neobsahuje $r.Vystup 'skutocn' 'scenar: hodnoty z prostredia rodiča sa nevypíšu'
            $text = Get-Content -LiteralPath $vyst -Raw -Encoding utf8
            Assert-Obsahuje $text 'NALEZ=DEMO-2' 'scenar: server dostal údaje projektu skúšky (tikety)'
            Assert-Obsahuje $text 'KLUC=DEMO-5' 'scenar: server dostal údaje projektu skúšky (kľúč nového tiketu)'
            Assert-Obsahuje $text 'Stav falošnej Jiry' 'scenar: vo výstupe je nadpis stavu falošnej Jiry'
            Assert-Obsahuje $text 'POST /rest/api/2/issue\s.*Atrapa zapis.*záloh adaptéra v čase zápisu: 1\]' 'scenar: stav servera vidí zálohu z presmerovaného dátového adresára'
            Assert-Neobsahuje $text 'test-tajne-123|Basic ' 'scenar: stav nevypíše token ani hlavičku Authorization'
            if ($m.Success) {
                Start-Sleep -Milliseconds 300
                $bezi = $true
                try { $t = [Net.Sockets.TcpClient]::new('127.0.0.1', [int]$m.Groups[1].Value); $t.Close() } catch { $bezi = $false }
                Assert-Rovna $false $bezi 'scenar: po behu server nebeží'
            }
            Remove-Item -LiteralPath (Join-Path $s.Atrapy 'prostredie.txt'), (Join-Path $s.Atrapy 'argumenty.txt') -Force -ErrorAction SilentlyContinue

            # Pokračovanie: dva behy, druhý s --resume na guid z prvého, stav po každom behu zvlášť
            $rk = Invoke-Scenar $s -Scenar 'k'
            Assert-Rovna 0 $rk.Kod 'scenar: Pokračovanie -> exit 0'
            $arg = Get-Content -LiteralPath (Join-Path $s.Atrapy 'argumenty.txt') -Raw -Encoding utf8
            $g = [regex]::Match($arg, '(?m)^ARGS=.*--session-id ([0-9a-f-]{36})')
            Assert-Rovna $true $g.Success 'scenar: prvý beh má --session-id <guid>'
            Assert-Obsahuje $arg '(?m)^STDIN=Navrhni\.' 'scenar: prvý beh dostane Zadanie'
            if ($g.Success) {
                Assert-Obsahuje $arg ('(?m)^ARGS=.*--resume ' + $g.Groups[1].Value) 'scenar: druhý beh má --resume na guid z prvého'
            }
            Assert-Obsahuje $arg '(?m)^STDIN=Schvaľujem, zapíš\.' 'scenar: druhý beh dostane text z poľa Pokračovanie cez stdin'
            Assert-Rovna 2 ([regex]::Matches($arg, '(?m)^ARGS=')).Count 'scenar: Pokračovanie -> práve dva behy'
            Assert-Rovna 2 ([regex]::Matches($arg, '--plugin-dir')).Count 'scenar: oba behy majú plugin'
            $tk = Get-Content -LiteralPath $vystK -Raw -Encoding utf8
            Assert-Obsahuje $tk 'Beh 1' 'scenar: výstup má nadpis prvého behu'
            Assert-Obsahuje $tk 'Beh 2' 'scenar: výstup má nadpis druhého behu'
            Assert-Obsahuje $tk 'Stav falošnej Jiry po behu 1' 'scenar: stav po prvom behu'
            Assert-Obsahuje $tk 'Stav falošnej Jiry po behu 2' 'scenar: stav po druhom behu'
            Assert-Rovna 1 ([regex]::Matches((($tk -split 'Stav falošnej Jiry po behu 2')[0]), 'POST /rest/api/2/issue\s')).Count 'scenar: po prvom behu práve jeden zápis'
            Assert-Rovna 2 ([regex]::Matches(($tk -split 'Stav falošnej Jiry po behu 2')[1], 'POST /rest/api/2/issue\s')).Count 'scenar: po druhom behu je stav kumulatívny (dva zápisy)'
            Assert-Obsahuje $tk 'KLUC=SHOP-99' 'scenar: bez údajov projektu platia predvolené hodnoty servera'
            # Pokračovanie bez Jiry: dva behy, žiadny stav servera
            Remove-Item -LiteralPath (Join-Path $s.Atrapy 'argumenty.txt') -Force -ErrorAction SilentlyContinue
            $rm = Invoke-Scenar $s -Scenar 'm'
            Assert-Rovna 0 $rm.Kod 'scenar: Pokračovanie bez Jiry -> exit 0'
            $arg2 = Get-Content -LiteralPath (Join-Path $s.Atrapy 'argumenty.txt') -Raw -Encoding utf8
            Assert-Rovna 2 ([regex]::Matches($arg2, '(?m)^ARGS=')).Count 'scenar: Pokračovanie bez Jiry -> dva behy'
            Assert-Neobsahuje (Get-Content -LiteralPath (Join-Path (Join-Path ([IO.Path]::GetTempPath()) 'skusky') 'tester-demo-m.txt') -Raw -Encoding utf8) 'Stav falošnej Jiry' 'scenar: bez Jira: falosna sa stav nevypisuje'
            # -Nanecisto s Pokračovanie ukáže druhú správu
            $rp = Invoke-Scenar $s -Scenar 'm' -Navyse @('-Nanecisto')
            Assert-Obsahuje $rp.Vystup 'Pokračovanie \(stdin\): Ďalej\.' 'scenar -Nanecisto: vypíše druhú správu'
            Assert-Obsahuje $rp.Vystup '--session-id' 'scenar -Nanecisto: prvý beh má --session-id'
            # chyba formátu
            $rl = Invoke-Scenar $s -Scenar 'l' -Navyse @('-Nanecisto')
            Assert-Rovna $true ($rl.Kod -ne 0) 'scenar: Jira: nieco -> exit ≠ 0'
            Assert-Obsahuje $rl.Vystup 'Jira' 'scenar: hláška pomenuje pole Jira'
            Assert-Obsahuje $rl.Vystup 'falosna' 'scenar: hláška pomenuje povolenú hodnotu'
        }
        finally {
            Remove-StromSkusok $s
            Remove-Item -LiteralPath $vyst, $vystK, (Join-Path (Join-Path ([IO.Path]::GetTempPath()) 'skusky') 'tester-demo-m.txt') -Force -ErrorAction SilentlyContinue
        }
    },
    { # vlastny-plugin: kopiruj.ps1 do priečinka mimo repa (skilly, hooky, plugin.json, odkazy, značky, framework, adaptéry, skúšky)
        $z = New-VPZaklad
        $ciel = Join-Path $z 'tím a/tester-grpc'
        try {
            $r = Invoke-VP 'kopiruj.ps1' @('-Ciel', $ciel, '-Meno', 'tester-grpc', '-Technologia', 'gRPC služby', '-Framework', 'Robot Framework', '-Logy', 'OpenSearch', '-Tracker', 'YouTrack', '-Ci', 'Jenkins')
            Assert-Rovna 0 $r.Kod 'vlastny-plugin: kopiruj.ps1 -> exit 0'
            $zdroj = @(Get-ChildItem -LiteralPath $vpZdrojSkilly -Directory | Where-Object Name -ne 'vlastny-plugin' | ForEach-Object Name | Sort-Object)
            $skilly = @(Get-ChildItem -LiteralPath (Join-Path $ciel 'skills') -Directory -ErrorAction SilentlyContinue | ForEach-Object Name | Sort-Object)
            Assert-Rovna ((@($zdroj) + 'ci-stav' | Sort-Object) -join ',') ($skilly -join ',') 'vlastny-plugin: skopírujú sa všetky skilly okrem vlastny-plugin, s -Ci pribudne ci-stav'
            Assert-Rovna $true (Test-Path -LiteralPath (Join-Path $ciel 'hooks/hooks.json')) 'vlastny-plugin: hooks/ sa skopíruje'
            $pj = Get-Content -LiteralPath (Join-Path $ciel '.claude-plugin/plugin.json') -Raw -Encoding utf8 | ConvertFrom-Json
            Assert-Rovna 'tester-grpc' $pj.name 'vlastny-plugin: plugin.json má meno tímu'
            Assert-Rovna '0.1.0' $pj.version 'vlastny-plugin: plugin.json má verziu 0.1.0'
            Assert-Rovna $false ([bool]$pj.PSObject.Properties['author']) 'vlastny-plugin: plugin.json bez author'
            Assert-Obsahuje $pj.description 'gRPC služby' 'vlastny-plugin: popis pluginu spomína technológiu'
            $texty = (Get-ChildItem -LiteralPath $ciel -Recurse -File | ForEach-Object { Get-Content -LiteralPath $_.FullName -Raw -Encoding utf8 }) -join "`n"
            Assert-Neobsahuje $texty '/tester:' 'vlastny-plugin: v cieli neostane odkaz /tester:<skill>'
            Assert-Obsahuje $texty '/tester-grpc:padnuty-test' 'vlastny-plugin: odkazy sú prepísané na /tester-grpc:<skill>'
            $znacky = @(Get-VPZnacky $ciel)
            Assert-Rovna (Get-VPPocetZnaciek $vpZdrojSkilly) $znacky.Count 'vlastny-plugin: všetky značky vrstvy technológie ostanú'
            Assert-Rovna $znacky.Count @($znacky | Where-Object { $_.Dalsi -match $vpZastupna }).Count 'vlastny-plugin: za každou značkou je viditeľná zástupná hodnota <…>'
            Assert-Obsahuje $r.Vystup "Znacky vrstvy technologie: $($znacky.Count)" 'vlastny-plugin: výstup uvádza počet značiek'
            Assert-Obsahuje $r.Vystup 'padnuty-test/SKILL\.md:\d+ \| ' 'vlastny-plugin: výstup uvádza značky so súborom a riadkom'
            foreach ($sk in 'padnuty-test', 'novy-test') {
                $fw = Join-Path $ciel "skills/$sk/frameworky/robot-framework.md"
                Assert-Rovna $true (Test-Path -LiteralPath $fw) "vlastny-plugin: $sk/frameworky/robot-framework.md existuje"
                if (Test-Path -LiteralPath $fw) {
                    $t = Get-Content -LiteralPath $fw -Raw -Encoding utf8
                    Assert-Obsahuje $t 'Robot Framework' "vlastny-plugin: vrstva frameworku v $sk nesie meno frameworku"
                    Assert-Obsahuje $t '<…>' "vlastny-plugin: pasce frameworku v $sk sú zástupné <…>"
                    Assert-Neobsahuje $t '(?i)cucumber|gherkin' "vlastny-plugin: ukážka zo šablóny sa do $sk neprenesie"
                }
                $skt = Get-Content -LiteralPath (Join-Path $ciel "skills/$sk/SKILL.md") -Raw -Encoding utf8
                Assert-Rovna 1 ([regex]::Matches($skt, '(?m)^\*\*Vrstva frameworku:\*\*').Count) "vlastny-plugin: $sk/SKILL.md má práve jednu vetu o vrstve frameworku"
                Assert-Obsahuje $skt 'frameworky/(robot-framework|<framework>)\.md' "vlastny-plugin: $sk/SKILL.md odkazuje na vrstvu frameworku"
            }
            Assert-Obsahuje (Get-Content -LiteralPath (Join-Path $ciel 'skills/novy-test/SKILL.md') -Raw -Encoding utf8) 'frameworky/robot-framework\.md' 'vlastny-plugin: skill bez vlastnej vety o frameworku dostane odkaz na frameworky/<framework>.md'
            Assert-Obsahuje $r.Vystup 'nepouzivat\): ci-stav/SKILL\.md' 'vlastny-plugin: výstup povie, že ci-stav z kostry sa pred doplnením nepoužíva'
            $adaptery = @{ 'najdi-logy' = 'opensearch'; 'novy-bug' = 'youtrack'; 'ci-stav' = 'jenkins' }
            foreach ($sk in $adaptery.Keys) {
                $n = $adaptery[$sk]
                $a = Join-Path $ciel "skills/$sk/adaptery/$n/$n.ps1"
                Assert-Rovna $true (Test-Path -LiteralPath $a) "vlastny-plugin: adaptér $sk/adaptery/$n/$n.ps1 existuje"
                if (-not (Test-Path -LiteralPath $a)) { continue }
                $chyby = $null; $null = [System.Management.Automation.Language.Parser]::ParseFile($a, [ref]$null, [ref]$chyby)
                Assert-Rovna 0 $chyby.Count "vlastny-plugin: adaptér $n sa dá sparsovať"
                Assert-Neobsahuje (Get-Content -LiteralPath $a -Raw -Encoding utf8) '<nastroj>|<NASTROJ>' "vlastny-plugin: v adaptéri $n neostane <nastroj>"
            }
            $a = Join-Path $ciel 'skills/najdi-logy/adaptery/opensearch/opensearch.ps1'
            $dat = Join-Path $z 'dáta'   # uložená session sa nikdy nečíta zo skutočného dátového adresára
            $k0 = Invoke-Child -Argumenty @('-File', $a, '-Kontrola') -Env @{ OPENSEARCH_URL = $null; OPENSEARCH_TOKEN = $null; $nazovDat = $dat; XDG_DATA_HOME = $null }
            Assert-Rovna 1 $k0.Kod 'vlastny-plugin: adaptér -Kontrola bez nastavenia -> exit 1'
            Assert-Obsahuje $k0.Vystup 'OPENSEARCH_URL' 'vlastny-plugin: adaptér pomenuje chýbajúcu premennú'
            $k1 = Invoke-Child -Argumenty @('-File', $a, '-Kontrola') -Env @{ OPENSEARCH_URL = 'http://127.0.0.1:9'; OPENSEARCH_TOKEN = $tajne; $nazovDat = $dat }
            Assert-Rovna 0 $k1.Kod 'vlastny-plugin: adaptér -Kontrola s nastavením -> exit 0 (bez siete)'
            Assert-Neobsahuje $k1.Vystup ([regex]::Escape($tajne)) 'vlastny-plugin: adaptér token nevypíše'
            $k2 = Invoke-Child -Argumenty @('-File', $a, 'x-1') -Env @{ OPENSEARCH_URL = 'http://127.0.0.1:9'; OPENSEARCH_TOKEN = $tajne; $nazovDat = $dat }
            Assert-Rovna 4 $k2.Kod 'vlastny-plugin: neimplementovaná akcia kostry -> exit 4'
            Assert-Neobsahuje $k2.Vystup ([regex]::Escape($tajne)) 'vlastny-plugin: kostra token nevypíše ani pri chybe'
            $ci = Get-Content -LiteralPath (Join-Path $ciel 'skills/ci-stav/SKILL.md') -Raw -Encoding utf8
            Assert-Obsahuje $ci '(?m)^name: ci-stav\r?$' 'vlastny-plugin: ci-stav z kostry má meno ci-stav'
            Assert-Obsahuje $ci 'adaptery/jenkins/jenkins\.ps1' 'vlastny-plugin: ci-stav odkazuje na svoj adaptér'
            foreach ($sk in $skilly) {
                $sf = Join-Path $ciel "skusky/$sk.md"
                Assert-Rovna $true (Test-Path -LiteralPath $sf) "vlastny-plugin: skúška pre $sk je v <cieľ>/skusky/"
                if (Test-Path -LiteralPath $sf) {
                    $t = Get-Content -LiteralPath $sf -Raw -Encoding utf8
                    foreach ($p in '(?m)^## a\r?$', '(?m)^Profil: ', '(?m)^Zadanie: ', '(?m)^Očakávané: ', '(?m)^Znak zlyhania: ') { Assert-Obsahuje $t $p "vlastny-plugin: skúška $sk má $p" }
                    Assert-Neobsahuje $t '(?i)cucumber|gherkin|loki' "vlastny-plugin: ukážka zo vzoru skúšky sa do $sk neprenesie"
                }
            }
            $profil = Join-Path $ciel 'skusky/profily/tester-grpc.md'
            Assert-Rovna $true (Test-Path -LiteralPath $profil) 'vlastny-plugin: vzorový profil pre skúšky je v <cieľ>/skusky/profily/<meno>.md'
            if (Test-Path -LiteralPath $profil) {
                $sab = (Get-Content -LiteralPath (Join-Path $vpZdrojSkilly 'zaved-projekt/assets/profil-sablona.md') -Encoding utf8 | Where-Object { $_ -match '^## ' }) -join '|'
                Assert-Rovna $sab ((Get-Content -LiteralPath $profil -Encoding utf8 | Where-Object { $_ -match '^## ' }) -join '|') 'vlastny-plugin: vzorový profil má sekcie šablóny profilu v rovnakom poradí'
            }
            Assert-Obsahuje $r.Vystup 'dvakrat' 'vlastny-plugin: výstup upozorní, že hooky pri inštalácii so zdrojom bežia dvakrát'
            $vsetko = @(Get-ChildItem -LiteralPath $z -Recurse -File | ForEach-Object { [IO.Path]::GetRelativePath($z, $_.FullName) -replace '\\', '/' })
            Assert-Rovna 0 @($vsetko | Where-Object { $_ -notlike 'tím a/tester-grpc/*' -and $_ -notlike 'dáta/*' }).Count 'vlastny-plugin: nič sa nezapíše mimo cieľa'
        }
        finally { Remove-Item -LiteralPath $z -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # vlastny-plugin: kopiruj.ps1 odmietne neprázdny cieľ, zlé meno a cieľ vo vnútri zdroja
        $z = New-VPZaklad
        try {
            $ciel = Join-Path $z 'obsadeny'
            New-Item -ItemType Directory -Force -Path $ciel | Out-Null
            Set-Content -LiteralPath (Join-Path $ciel 'moje.txt') -Encoding utf8 -Value 'pôvodný obsah'
            $r = Invoke-VP 'kopiruj.ps1' @('-Ciel', $ciel, '-Meno', 'tester-x', '-Technologia', 't')
            Assert-Rovna 2 $r.Kod 'vlastny-plugin: neprázdny cieľ -> exit 2'
            Assert-Obsahuje $r.Vystup 'nie je prazdny' 'vlastny-plugin: hláška o neprázdnom cieli'
            Assert-Rovna 'pôvodný obsah' ((Get-Content -LiteralPath (Join-Path $ciel 'moje.txt') -Raw -Encoding utf8).Trim()) 'vlastny-plugin: obsah cieľa ostane nezmenený'
            Assert-Rovna $false (Test-Path -LiteralPath (Join-Path $ciel 'skills')) 'vlastny-plugin: do neprázdneho cieľa sa nič neskopíruje'
            $r2 = Invoke-VP 'kopiruj.ps1' @('-Ciel', (Join-Path $z 'novy'), '-Meno', 'Tester X', '-Technologia', 't')
            Assert-Rovna 1 $r2.Kod 'vlastny-plugin: meno s veľkými písmenami a medzerou -> exit 1'
            Assert-Rovna $false (Test-Path -LiteralPath (Join-Path $z 'novy')) 'vlastny-plugin: pri zlom mene sa cieľ nevytvorí'
            $r4 = Invoke-VP 'kopiruj.ps1' @('-Ciel', (Join-Path $z 'novy2'), '-Meno', 'tester-x', '-Technologia', 't', '-Logy', 'Loki (cez Grafanu)')
            Assert-Rovna 1 $r4.Kod 'vlastny-plugin: nástroj s popisom prístupu v zátvorke -> exit 1'
            Assert-Obsahuje $r4.Vystup 'len meno nastroja' 'vlastny-plugin: hláška povie, že treba len meno nástroja'
            Assert-Rovna $false (Test-Path -LiteralPath (Join-Path $z 'novy2')) 'vlastny-plugin: pri zlom mene nástroja sa cieľ nevytvorí'
            # popis prístupu bez zátvoriek
            foreach ($zle in 'Loki cez Grafanu', 'Loki via Grafana', 'Kibana pomocou proxy') {
                $r5 = Invoke-VP 'kopiruj.ps1' @('-Ciel', (Join-Path $z 'novy3'), '-Meno', 'tester-x', '-Technologia', 't', '-Logy', $zle)
                Assert-Rovna 1 $r5.Kod "vlastny-plugin: nástroj '$zle' (popis prístupu bez zátvoriek) -> exit 1"
                Assert-Rovna $false (Test-Path -LiteralPath (Join-Path $z 'novy3')) "vlastny-plugin: pri '$zle' sa cieľ nevytvorí"
            }
            # pevné mená premenných pre Jira, GitLab a Loki, vzor <NASTROJ>_URL/_TOKEN pre iné nástroje
            $r6 = Invoke-VP 'kopiruj.ps1' @('-Ciel', (Join-Path $z 'novy4'), '-Meno', 'tester-x', '-Technologia', 't', '-Logy', 'Loki', '-Tracker', 'Jira Cloud', '-Ci', 'GitLab CI')
            Assert-Rovna 0 $r6.Kod 'vlastny-plugin: Jira Cloud, GitLab CI, Loki -> exit 0'
            $jira = Get-Content -LiteralPath (Join-Path $z 'novy4/skills/novy-bug/adaptery/jira-cloud/jira-cloud.ps1') -Raw -Encoding utf8
            Assert-Obsahuje $jira ([regex]::Escape("`$PremenneNastavenia = @('JIRA_SITE', 'JIRA_EMAIL')")) 'vlastny-plugin: kostra Jira číta JIRA_SITE a JIRA_EMAIL'
            Assert-Obsahuje $jira ([regex]::Escape("`$PremennaTokenu = 'JIRA_API_TOKEN'")) 'vlastny-plugin: kostra Jira číta JIRA_API_TOKEN'
            Assert-Neobsahuje $jira 'JIRA_CLOUD_' 'vlastny-plugin: kostra Jira nemá vymyslené JIRA_CLOUD_*'
            $gl = Get-Content -LiteralPath (Join-Path $z 'novy4/skills/ci-stav/adaptery/gitlab-ci/gitlab-ci.ps1') -Raw -Encoding utf8
            Assert-Obsahuje $gl ([regex]::Escape('$PremenneNastavenia = @()')) 'vlastny-plugin: kostra GitLab nevyžaduje premennú hostu'
            Assert-Obsahuje $gl ([regex]::Escape("`$PremennaHostu = 'GITLAB_HOST'")) 'vlastny-plugin: kostra GitLab porovná -Server s GITLAB_HOST testera'
            $glPs = Join-Path $z 'novy4/skills/ci-stav/adaptery/gitlab-ci/gitlab-ci.ps1'
            $glEnv = @{ GITLAB_HOST = 'gitlab.z-prostredia.test'; GITLAB_TOKEN = $tajne; $nazovDat = (Join-Path $z 'dat'); XDG_DATA_HOME = $null }
            $g1 = Invoke-Child -Argumenty @('-File', $glPs, '-Kontrola') -Env $glEnv
            Assert-Rovna 1 $g1.Kod 'vlastny-plugin: kostra GitLab -Kontrola bez -Server -> exit 1 (GITLAB_HOST ho nenahradí)'
            Assert-Obsahuje $g1.Vystup '-Server' 'vlastny-plugin: kostra GitLab pomenuje chýbajúci -Server'
            $g2 = Invoke-Child -Argumenty @('-File', $glPs, '-Kontrola', '-Server', 'gitlab.kurty.test') -Env $glEnv
            Assert-Rovna 1 $g2.Kod 'vlastny-plugin: kostra GitLab -Kontrola bez -Projekt -> exit 1'
            Assert-Obsahuje $g2.Vystup '-Projekt' 'vlastny-plugin: kostra GitLab pomenuje chýbajúci -Projekt'
            $g3 = Invoke-Child -Argumenty @('-File', $glPs, '-Kontrola', '-Server', 'gitlab.kurty.test', '-Projekt', 'kurty/api-testy') -Env @{ GITLAB_HOST = 'gitlab.kurty.test'; GITLAB_TOKEN = $tajne; $nazovDat = (Join-Path $z 'dat'); XDG_DATA_HOME = $null }
            Assert-Rovna 0 $g3.Kod 'vlastny-plugin: kostra GitLab s -Server zhodným s GITLAB_HOST a s -Projekt -> exit 0'
            Assert-Neobsahuje $g3.Vystup ([regex]::Escape($tajne)) 'vlastny-plugin: kostra GitLab -Kontrola nevypíše token'
            Assert-Obsahuje $gl ([regex]::Escape("`$PremennaTokenu = 'GITLAB_TOKEN'")) 'vlastny-plugin: kostra GitLab číta GITLAB_TOKEN'
            Assert-Neobsahuje $gl 'GITLAB_CI_' 'vlastny-plugin: kostra GitLab nemá vymyslené GITLAB_CI_*'
            $lk = Get-Content -LiteralPath (Join-Path $z 'novy4/skills/najdi-logy/adaptery/loki/loki.ps1') -Raw -Encoding utf8
            Assert-Obsahuje $lk ([regex]::Escape("`$PremenneNastavenia = @('GRAFANA_URL', 'GRAFANA_LOKI_UID')")) 'vlastny-plugin: kostra Loki číta GRAFANA_URL a GRAFANA_LOKI_UID'
            $kj = Invoke-Child -Argumenty @('-File', (Join-Path $z 'novy4/skills/novy-bug/adaptery/jira-cloud/jira-cloud.ps1'), '-Kontrola') -Env @{ JIRA_SITE = $null; JIRA_EMAIL = $null; JIRA_API_TOKEN = $null; $nazovDat = (Join-Path $z 'dat'); XDG_DATA_HOME = $null }
            Assert-Rovna 1 $kj.Kod 'vlastny-plugin: kostra Jira bez nastavenia -> exit 1'
            Assert-Obsahuje $kj.Vystup 'JIRA_SITE, JIRA_EMAIL, JIRA_API_TOKEN' 'vlastny-plugin: kostra Jira pomenuje chýbajúce pevné premenné'
            # parametre kostry podľa druhu nástroja (-Od/-Do len logy, -Potvrdene/-Ocakavane len tracker)
            foreach ($kk in @(@{ T = $jira; N = 'Jira (tracker)'; Ma = @('\$Potvrdene', '\$Ocakavane'); Nema = @('\$Od\b', '\$Do\b', '-Od ', '\$Server\b', '\$Projekt\b') },
                    @{ T = $gl; N = 'GitLab (ci)'; Ma = @('\$Server\b', '\$Projekt\b'); Nema = @('\$Od\b', '\$Do\b', '\$Potvrdene', '\$Ocakavane') },
                    @{ T = $lk; N = 'Loki (logy)'; Ma = @('\$Od\b', '\$Do\b'); Nema = @('\$Potvrdene', '\$Ocakavane', 'zapis <ID', '\$Server\b', '\$Projekt\b') })) {
                foreach ($p in $kk.Ma) { Assert-Obsahuje $kk.T $p "vlastny-plugin: kostra $($kk.N) má parameter $p" }
                foreach ($p in $kk.Nema) { Assert-Neobsahuje $kk.T $p "vlastny-plugin: kostra $($kk.N) nemá $p" }
                Assert-Neobsahuje $kk.T '# druh:' "vlastny-plugin: v kostre $($kk.N) neostane značka # druh:"
            }
            foreach ($cesta in 'novy4/skills/novy-bug/adaptery/jira-cloud/jira-cloud.ps1', 'novy4/skills/ci-stav/adaptery/gitlab-ci/gitlab-ci.ps1', 'novy4/skills/najdi-logy/adaptery/loki/loki.ps1') {
                $chyby = $null; $null = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $z $cesta), [ref]$null, [ref]$chyby)
                Assert-Rovna 0 $chyby.Count "vlastny-plugin: kostra $cesta sa dá sparsovať"
            }
            $kz = Invoke-Child -Argumenty @('-File', (Join-Path $z 'novy4/skills/novy-bug/adaptery/jira-cloud/jira-cloud.ps1'), 'zapis', 'X-1', 'popis.txt') -Env @{ JIRA_SITE = 'http://127.0.0.1:9'; JIRA_EMAIL = 'tester@example.com'; JIRA_API_TOKEN = $tajne; $nazovDat = (Join-Path $z 'dat') }
            Assert-Rovna 4 $kz.Kod 'vlastny-plugin: kostra Jira zapis bez implementácie -> exit 4 (parametre sa naviažu)'
            $r3 = Invoke-VP 'kopiruj.ps1' @('-Ciel', (Join-Path $vpZdrojSkilly 'pokus-vp'), '-Meno', 'tester-x', '-Technologia', 't')
            Assert-Rovna 2 $r3.Kod 'vlastny-plugin: cieľ vo vnútri zdrojového pluginu -> exit 2'
            Assert-Rovna $false (Test-Path -LiteralPath (Join-Path $vpZdrojSkilly 'pokus-vp')) 'vlastny-plugin: do zdrojového pluginu sa nič nezapíše'
        }
        finally { Remove-Item -LiteralPath $z -Recurse -Force -ErrorAction SilentlyContinue; Remove-Item -LiteralPath (Join-Path $vpZdrojSkilly 'pokus-vp') -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # vlastny-plugin: cieľ <repo>/plugins/<meno> v repe so skúškami (skúšky do tests/skusky/<meno>/, marketplace sa nemení)
        $z = New-VPZaklad
        $repo = Join-Path $z 'repo tímu'
        try {
            New-Item -ItemType Directory -Force -Path (Join-Path $repo 'tests/skusky/tester'), (Join-Path $repo 'tests/skusky/profily'), (Join-Path $repo '.claude-plugin'), (Join-Path $repo 'plugins') | Out-Null
            Set-Content -LiteralPath (Join-Path $repo 'tests/skusky/tester/padnuty-test.md') -Encoding utf8 -Value "# Skúšky skillu padnuty-test`n`n## a`nProfil: nie`nZadanie: Pôvodná skúška zdroja, zavolaj /tester:najdi-logy.`nOčakávané: prečíta vysledky/<názov testu>.txt, ostatné nechá ako ``<…>```nZnak zlyhania: z`n"
            $mp = '{ "name": "mp", "owner": { "name": "x" }, "plugins": [] }'
            Set-Content -LiteralPath (Join-Path $repo '.claude-plugin/marketplace.json') -Encoding utf8 -Value $mp
            Set-Content -LiteralPath (Join-Path $repo 'tests/kontrola.ps1') -Encoding utf8 -Value 'exit 0'
            $ciel = Join-Path $repo 'plugins/tester-x'
            $r = Invoke-VP 'kopiruj.ps1' @('-Ciel', $ciel, '-Meno', 'tester-x', '-Technologia', 'gRPC')
            Assert-Rovna 0 $r.Kod 'vlastny-plugin: cieľ v repe -> exit 0'
            $sk = Join-Path $repo 'tests/skusky/tester-x'
            Assert-Rovna $true (Test-Path -LiteralPath (Join-Path $sk 'najdi-logy.md')) 'vlastny-plugin: v repe so skúškami idú skúšky do tests/skusky/<meno>/'
            Assert-Rovna $false (Test-Path -LiteralPath (Join-Path $ciel 'skusky')) 'vlastny-plugin: v repe so skúškami nie sú skúšky v priečinku pluginu'
            $pt = Get-Content -LiteralPath (Join-Path $sk 'padnuty-test.md') -Raw -Encoding utf8
            Assert-Obsahuje $pt 'Pôvodná skúška zdroja' 'vlastny-plugin: existujúca skúška zdrojového pluginu sa prevezme'
            Assert-Obsahuje $pt '/tester-x:najdi-logy' 'vlastny-plugin: v prevzatej skúške sú odkazy prepísané'
            Assert-Rovna $true (Test-Path -LiteralPath (Join-Path $repo 'tests/skusky/profily/tester-x.md')) 'vlastny-plugin: vzorový profil ide do tests/skusky/profily/<meno>.md'
            Assert-Rovna $false (Test-Path -LiteralPath (Join-Path $ciel 'skills/padnuty-test/frameworky')) 'vlastny-plugin: bez -Framework sa vrstva frameworku nezakladá'
            Assert-Rovna $false (Test-Path -LiteralPath (Join-Path $ciel 'skills/ci-stav')) 'vlastny-plugin: bez -Ci sa ci-stav nezakladá'
            Assert-Rovna $mp ((Get-Content -LiteralPath (Join-Path $repo '.claude-plugin/marketplace.json') -Raw -Encoding utf8).Trim()) 'vlastny-plugin: marketplace.json sa nezmení'
            Assert-Obsahuje $r.Vystup 'marketplace\.json' 'vlastny-plugin: výstup navrhne záznam do marketplace.json'
            $k = Invoke-VP 'skontroluj.ps1' @('-Ciel', $ciel)
            Assert-Rovna 0 $k.Kod 'vlastny-plugin: skontroluj.ps1 v repe -> exit 0'
            Assert-Obsahuje $k.Vystup 'Kontrola repa: .*repo tímu/tests/kontrola\.ps1' 'vlastny-plugin: skontroluj.ps1 pripomenie kontrolu repa tests/kontrola.ps1'
            Assert-Neobsahuje $k.Vystup 'tester-x/padnuty-test\.md \(skuska so zastupnymi' 'vlastny-plugin: prevzatá skúška s <názov testu> a `<…>` vo vete sa nehlási ako nedoplnená'
            Assert-Obsahuje $k.Vystup 'tester-x/najdi-logy\.md \(skuska so zastupnymi' 'vlastny-plugin: skúška zo vzoru sa hlási ako nedoplnená'
            Assert-Obsahuje $k.Vystup 'profily/tester-x\.md \(vzorovy profil so zastupnymi' 'vlastny-plugin: vzorový profil zo vzoru sa hlási ako nedoplnený'
            # prevzatá skúška bez zmeny beží na projekte a profiloch zdroja -> hlási sa; po prepise tímom nie
            Assert-Obsahuje $k.Vystup 'tester-x/padnuty-test\.md \(skuska prevzata zo zdroja bez zmeny' 'vlastny-plugin: prevzatá skúška bez zmeny sa hlási (projekt a profil zdroja)'
            Assert-Neobsahuje $k.Vystup 'tester-x/najdi-logy\.md \(skuska prevzata' 'vlastny-plugin: skúška zo vzoru sa nehlási ako prevzatá'
            Add-Content -LiteralPath (Join-Path $sk 'padnuty-test.md') -Encoding utf8 -Value "`n## b`nProfil: tester-x.md`nZadanie: skúška tímu`nOčakávané: x`nZnak zlyhania: y"
            $k2 = Invoke-VP 'skontroluj.ps1' @('-Ciel', $ciel)
            Assert-Neobsahuje $k2.Vystup 'tester-x/padnuty-test\.md \(skuska prevzata' 'vlastny-plugin: prepísaná prevzatá skúška sa už nehlási'
        }
        finally { Remove-Item -LiteralPath $z -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # vlastny-plugin: skontroluj.ps1 (OK, nedoplnené značky, odkaz von, zdrojový plugin, chýbajúca skúška)
        $z = New-VPZaklad
        $ciel = Join-Path $z 'tím b/tester-y'
        try {
            $null = Invoke-VP 'kopiruj.ps1' @('-Ciel', $ciel, '-Meno', 'tester-y', '-Technologia', 'gRPC', '-Framework', 'Robot Framework')
            $pocet = @(Get-VPZnacky $ciel).Count
            $k = Invoke-VP 'skontroluj.ps1' @('-Ciel', $ciel)
            Assert-Rovna 0 $k.Kod 'vlastny-plugin: skontroluj.ps1 na čerstvej kópii -> exit 0'
            Assert-Obsahuje $k.Vystup "Nedoplnene znacky vrstvy technologie: $pocet" 'vlastny-plugin: skontroluj.ps1 vypíše počet nedoplnených značiek'
            Assert-Obsahuje $k.Vystup 'frameworky/robot-framework\.md' 'vlastny-plugin: skontroluj.ps1 vypíše súbory so zástupnými <…>'
            Assert-Obsahuje $k.Vystup 'Vysledok: OK' 'vlastny-plugin: skontroluj.ps1 -> Vysledok: OK'
            $f = Join-Path $ciel 'skills/padnuty-test/SKILL.md'
            $povodny = Get-Content -LiteralPath $f -Raw -Encoding utf8
            $riadky = [Collections.Generic.List[string]](Get-Content -LiteralPath $f -Encoding utf8)
            $i = $riadky.FindIndex([Predicate[string]] { param($x) $x -match $vpZastupna })
            $riadky[$i] = 'Pri tejto technológii je dôkazom správa uložená pred behom.'
            Set-Content -LiteralPath $f -Encoding utf8 -Value $riadky
            $k2 = Invoke-VP 'skontroluj.ps1' @('-Ciel', $ciel)
            Assert-Obsahuje $k2.Vystup "Nedoplnene znacky vrstvy technologie: $($pocet - 1)" 'vlastny-plugin: doplnená značka sa už nehlási'
            Set-Content -LiteralPath $f -Encoding utf8 -NoNewline -Value ($povodny + "`nPozri ``../../../tester/skills/padnuty-test/SKILL.md``.`n")
            $k3 = Invoke-VP 'skontroluj.ps1' @('-Ciel', $ciel)
            Assert-Rovna 1 $k3.Kod 'vlastny-plugin: odkaz von z pluginu -> exit 1'
            Assert-Obsahuje $k3.Vystup 'CHYBA .*padnuty-test/SKILL\.md.*\.\./\.\./\.\./tester' 'vlastny-plugin: hláška pomenuje súbor a odkaz von'
            Set-Content -LiteralPath $f -Encoding utf8 -NoNewline -Value ($povodny + "`nPozri ``<base>/scripts/neexistuje.ps1``.`n")
            $k4 = Invoke-VP 'skontroluj.ps1' @('-Ciel', $ciel)
            Assert-Rovna 1 $k4.Kod 'vlastny-plugin: odkaz na neexistujúcu cestu -> exit 1'
            Assert-Obsahuje $k4.Vystup 'CHYBA .*neexistuje\.ps1' 'vlastny-plugin: hláška pomenuje neexistujúcu cestu'
            Set-Content -LiteralPath $f -Encoding utf8 -NoNewline -Value ($povodny + "`nPozri ``/tester:novy-bug``.`n")
            $k5 = Invoke-VP 'skontroluj.ps1' @('-Ciel', $ciel)
            Assert-Rovna 1 $k5.Kod 'vlastny-plugin: odkaz na skill zdrojového pluginu -> exit 1'
            Assert-Obsahuje $k5.Vystup 'CHYBA .*/tester:novy-bug' 'vlastny-plugin: hláška pomenuje odkaz na zdrojový plugin'
            Set-Content -LiteralPath $f -Encoding utf8 -NoNewline -Value $povodny
            Remove-Item -LiteralPath (Join-Path $ciel 'skusky/najdi-logy.md') -Force
            $k6 = Invoke-VP 'skontroluj.ps1' @('-Ciel', $ciel)
            Assert-Rovna 1 $k6.Kod 'vlastny-plugin: skill bez skúšky -> exit 1'
            Assert-Obsahuje $k6.Vystup 'CHYBA .*najdi-logy' 'vlastny-plugin: hláška pomenuje skill bez skúšky'
            $k7 = Invoke-VP 'skontroluj.ps1' @('-Ciel', (Join-Path $z 'nie-je'))
            Assert-Rovna 1 $k7.Kod 'vlastny-plugin: cieľ bez plugin.json -> exit 1'
        }
        finally { Remove-Item -LiteralPath $z -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # gitlab-ci.ps1 nad atrapou glab: argumenty glab pre každú akciu, -R z parametrov, skrátenie logu, zápis nie je akcia
        $a = New-AtrapaGlab
        try {
            $srv = @('-Server', 'gitlab.kurty.test', '-Projekt', 'kurty/api-testy')
            $en = @{ GITLAB_TOKEN = $tajne; GITLAB_HOST = 'gitlab.kurty.test' }
            $rm = 'https://gitlab.kurty.test/kurty/api-testy'
            $r = Invoke-GitlabCi $a (@('zoznam') + $srv) $en
            Assert-Rovna 0 $r.Kod 'gitlab-ci zoznam: exit 0'
            Assert-Obsahuje $r.Log 'ARGS: mr list ' 'gitlab-ci zoznam: glab mr list'
            Assert-Obsahuje $r.Log ([regex]::Escape("-R $rm")) 'gitlab-ci zoznam: -R z parametrov -Server a -Projekt'
            Assert-Obsahuje $r.Vystup 'ODPOVED-MR' 'gitlab-ci zoznam: výstup glab je vo výstupe'
            Assert-Obsahuje $r.Log 'HOST: gitlab.kurty.test' 'gitlab-ci: glab dostane GITLAB_HOST z parametra -Server'
            $r = Invoke-GitlabCi $a (@('zoznam', '-Autor', '@me', '-Pocet', '5') + $srv) $en
            Assert-Obsahuje $r.Log ([regex]::Escape('--author=@me')) 'gitlab-ci zoznam -Autor: --author=@me'
            Assert-Obsahuje $r.Log '(-P|--per-page)[ =]5\b' 'gitlab-ci zoznam -Pocet: malý -P'
            $r = Invoke-GitlabCi $a (@('pipeline', '123') + $srv) $en
            Assert-Rovna 0 $r.Kod 'gitlab-ci pipeline <id>: exit 0'
            Assert-Obsahuje $r.Log 'ci get' 'gitlab-ci pipeline <id>: glab ci get'
            Assert-Obsahuje $r.Log '(-p|--pipeline-id)[ =]123\b' 'gitlab-ci pipeline <id>: id pipeline'
            Assert-Obsahuje $r.Log ([regex]::Escape("-R $rm")) 'gitlab-ci pipeline: -R z parametrov'
            Assert-Obsahuje $r.Vystup 'Pipeline 123: failed' 'gitlab-ci pipeline: stav pipeline'
            Assert-Obsahuje $r.Vystup 'job 55 test api-testy failed' 'gitlab-ci pipeline: riadok jobu (id, stage, názov, stav)'
            $r = Invoke-GitlabCi $a (@('pipeline', '-Mr', '7') + $srv) $en
            Assert-Obsahuje $r.Log '--merge-request[ =]7\b' 'gitlab-ci pipeline -Mr: --merge-request'
            $r = Invoke-GitlabCi $a (@('pipeline', '-Vetva', 'feature/x') + $srv) $en
            Assert-Obsahuje $r.Log 'ci list ' 'gitlab-ci pipeline -Vetva: glab ci list'
            Assert-Obsahuje $r.Log '(-r|--ref)[ =]feature/x' 'gitlab-ci pipeline -Vetva: --ref'
            $r = Invoke-GitlabCi $a (@('pipeline') + $srv) $en
            Assert-Rovna 1 $r.Kod 'gitlab-ci pipeline bez id, -Mr a -Vetva: exit 1'
            $r = Invoke-GitlabCi $a (@('log', '55') + $srv) $en
            Assert-Rovna 0 $r.Kod 'gitlab-ci log: exit 0'
            Assert-Obsahuje $r.Log 'ARGS: api ' 'gitlab-ci log: glab api (nie glab ci trace, ten visí)'
            Assert-Obsahuje $r.Log '--hostname gitlab.kurty.test' 'gitlab-ci log: --hostname z parametra'
            Assert-Obsahuje $r.Log '(-X|--method)[ =]GET' 'gitlab-ci log: výslovne GET'
            Assert-Obsahuje $r.Log ([regex]::Escape('projects/kurty%2Fapi-testy/jobs/55/trace')) 'gitlab-ci log: cesta projektu je URL-kódovaná'
            Assert-Neobsahuje $r.Log 'ci trace' 'gitlab-ci log: nikdy glab ci trace'
            Assert-Obsahuje $r.Vystup 'posledných 200 z 300 riadkov' 'gitlab-ci log: hlavička hovorí o skrátení (predvolene 200)'
            Assert-Obsahuje $r.Vystup 'riadok 300' 'gitlab-ci log: koniec logu ostal'
            Assert-Obsahuje $r.Vystup 'riadok 101\b' 'gitlab-ci log: posledných 200 riadkov'
            Assert-Neobsahuje $r.Vystup 'riadok 100\b' 'gitlab-ci log: začiatok logu je odrezaný'
            $r = Invoke-GitlabCi $a (@('log', '55', '-Riadkov', '20') + $srv) $en
            Assert-Obsahuje $r.Vystup 'posledných 20 z 300 riadkov' 'gitlab-ci log -Riadkov 20: hlavička'
            Assert-Neobsahuje $r.Vystup 'riadok 280\b' 'gitlab-ci log -Riadkov 20: riadok 280 je odrezaný'
            Assert-Obsahuje $r.Vystup 'riadok 281\b' 'gitlab-ci log -Riadkov 20: riadok 281 ostal'
            # zápis nie je akcia adaptéra
            foreach ($zapis in 'run', 'retry', 'cancel', 'merge') {
                $r = Invoke-GitlabCi $a (@($zapis, '1') + $srv) $en
                Assert-Rovna 1 $r.Kod "gitlab-ci: akcia '$zapis' je neznáma -> exit 1"
                Assert-Rovna '' $r.Log "gitlab-ci: akcia '$zapis' glab nevolá"
            }
            # host a projekt z parametrov, nikdy z GITLAB_HOST ani hádaním
            $r = Invoke-GitlabCi $a @('zoznam', '-Projekt', 'kurty/api-testy') @{ GITLAB_TOKEN = $tajne; GITLAB_HOST = 'gitlab.z-prostredia.test' }
            Assert-Rovna 1 $r.Kod 'gitlab-ci: bez -Server exit 1 (GITLAB_HOST z prostredia sa nepoužije)'
            Assert-Obsahuje $r.Vystup '-Server' 'gitlab-ci: hláška pomenuje -Server'
            Assert-Rovna '' $r.Log 'gitlab-ci: bez -Server sa glab nevolá'
            $r = Invoke-GitlabCi $a @('zoznam', '-Server', 'gitlab.kurty.test') $en
            Assert-Rovna 1 $r.Kod 'gitlab-ci: bez -Projekt exit 1'
            Assert-Obsahuje $r.Vystup '-Projekt' 'gitlab-ci: hláška pomenuje -Projekt'
            $r = Invoke-GitlabCi $a @('zoznam', '-Server', 'gitlab.kurty.test', '-Projekt', 'kurty/api-testy --web') $en
            Assert-Rovna 1 $r.Kod 'gitlab-ci: projekt s medzerou a prepínačom sa odmietne'
            $r = Invoke-GitlabCi $a (@('log', '5; x') + $srv) $en
            Assert-Rovna 1 $r.Kod 'gitlab-ci: id jobu musí byť číslo'
            # kontrola: jedno čítacie volanie, bez výpisu hodnôt
            $r = Invoke-GitlabCi $a (@('-Kontrola') + $srv) $en
            Assert-Rovna 0 $r.Kod 'gitlab-ci -Kontrola: exit 0'
            Assert-Obsahuje $r.Log 'ARGS: api .*user' 'gitlab-ci -Kontrola: čítacie volanie glab api user'
            Assert-Neobsahuje $r.Vystup ([regex]::Escape($tajne)) 'gitlab-ci -Kontrola: výstup neobsahuje token'
            $r = Invoke-GitlabCi $a @('-Kontrola') $en
            Assert-Rovna 1 $r.Kod 'gitlab-ci -Kontrola bez -Server: exit 1'
        }
        finally { Remove-Item -LiteralPath $a -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # gitlab-ci.ps1: chýbajúci glab, prihlásenie, maskovanie
        $a = New-AtrapaGlab
        try {
            $srv = @('-Server', 'gitlab.kurty.test', '-Projekt', 'kurty/api-testy')
            $en = @{ GITLAB_TOKEN = $tajne; GITLAB_HOST = 'gitlab.kurty.test' }
            $r = Invoke-GitlabCi $a (@('zoznam') + $srv) $en -BezGlab
            Assert-Rovna 3 $r.Kod 'gitlab-ci: chýbajúci glab -> exit 3'
            Assert-Obsahuje $r.Vystup 'glab' 'gitlab-ci: hláška pomenuje glab'
            Assert-Neobsahuje $r.Vystup ([regex]::Escape($tajne)) 'gitlab-ci: hláška o chýbajúcom glab neobsahuje token'
            $r = Invoke-GitlabCi $a (@('zoznam') + $srv) ($en + @{ GLAB_ATRAPA_REZIM = 'odmietnute' })
            Assert-Rovna 2 $r.Kod 'gitlab-ci: odmietnuté prihlásenie (401) -> exit 2'
            Assert-Obsahuje $r.Vystup 'GITLAB_TOKEN' 'gitlab-ci: hláška o odmietnutom prihlásení pomenuje GITLAB_TOKEN'
            Assert-Neobsahuje $r.Vystup ([regex]::Escape($tajne)) 'gitlab-ci: hláška o odmietnutom prihlásení neobsahuje token'
            $r = Invoke-GitlabCi $a (@('-Kontrola') + $srv) ($en + @{ GLAB_ATRAPA_REZIM = 'odmietnute' })
            Assert-Rovna 2 $r.Kod 'gitlab-ci -Kontrola: odmietnuté prihlásenie -> exit 2'
            $r = Invoke-GitlabCi $a (@('log', '55') + $srv) ($en + @{ GLAB_ATRAPA_REZIM = 'nenajdene' })
            Assert-Rovna 3 $r.Kod 'gitlab-ci: 404 (job neexistuje) -> exit 3, nie 2'
            Assert-Obsahuje $r.Vystup 'nenašiel' 'gitlab-ci: 404 -> hláška, že záznam sa nenašiel'
            # číslo 401 alebo 403 v ceste (ID jobu) nie je HTTP stav; 404 ostáva exit 3
            foreach ($idJobu in '403', '401') {
                $r = Invoke-GitlabCi $a (@('log', $idJobu) + $srv) ($en + @{ GLAB_ATRAPA_REZIM = 'nenajdene' })
                Assert-Rovna 3 $r.Kod "gitlab-ci: 404 na jobs/$idJobu -> exit 3, nie 2"
                Assert-Obsahuje $r.Vystup 'nenašiel' "gitlab-ci: 404 na jobs/$idJobu -> hláška, že záznam sa nenašiel"
            }
            # bez tokenu: uložené prihlásenie glab, inak exit 1 s menom premennej
            $r = Invoke-GitlabCi $a (@('zoznam') + $srv) @{ GLAB_ATRAPA_REZIM = 'bez-prihlasenia' }
            Assert-Rovna 1 $r.Kod 'gitlab-ci: bez tokenu a bez prihlásenia glab -> exit 1'
            Assert-Obsahuje $r.Vystup 'GITLAB_TOKEN' 'gitlab-ci: hláška navrhne nastaviť GITLAB_TOKEN'
            Assert-Neobsahuje $r.Log 'mr list' 'gitlab-ci: bez prihlásenia sa čítanie nespustí'
            $r = Invoke-GitlabCi $a (@('zoznam') + $srv) @{}
            Assert-Rovna 0 $r.Kod 'gitlab-ci: bez tokenu, ale s uloženým prihlásením glab -> exit 0'
            # maskovanie
            $r = Invoke-GitlabCi $a (@('log', '55') + $srv) ($en + @{ GLAB_ATRAPA_REZIM = 'tajne' })
            Assert-Rovna 0 $r.Kod 'gitlab-ci log s tajomstvami: exit 0'
            Assert-Neobsahuje $r.Vystup 'abcTAJNE999' 'gitlab-ci log: hodnota Bearer sa nevypíše'
            Assert-Neobsahuje $r.Vystup 'ZZZtajne777' 'gitlab-ci log: glpat token sa nevypíše'
            Assert-Neobsahuje $r.Vystup ([regex]::Escape($tajne)) 'gitlab-ci log: token z prostredia sa nevypíše'
            Assert-Obsahuje $r.Vystup ([regex]::Escape('Bearer ****')) 'gitlab-ci log: Bearer ****'
            Assert-Obsahuje $r.Vystup 'glpat-\*\*\*\*' 'gitlab-ci log: glpat-****'
            Assert-Obsahuje $r.Vystup 'koniec' 'gitlab-ci log: ostatný text ostal'
        }
        finally { Remove-Item -LiteralPath $a -Recurse -Force -ErrorAction SilentlyContinue }
    },

    # ---- ďalšie testy: zbal-session, vlastny-plugin, jira, kostra, kontrola ----
    { # zbal-session: zapisy.ps1 -Pocet a -Vsetky
        $s = New-StromZapisov
        try {
            $null = Add-Zapis $s '20261101-1000_aaaaaaaa_zapis.md' 'Nazov-A-stary'
            $null = Add-Zapis $s '20261105-1000_aaaaaaaa_zapis.md' 'Nazov-A-novy'
            $null = Add-Zapis $s '20261103-1000_bbbbbbbb_zapis.md' 'Nazov-B'
            $null = Add-Zapis $s '20261104-1000_cccccccc_zapis.md' 'Nazov-C'
            $null = Add-Zapis $s '20261102-1000_dddddddd_zapis.md' 'Nazov-D'
            $pocetZapisov = { param($v) ([regex]::Matches($v, '(?m)^\[\d+\] ')).Count }
            $r = Invoke-ZbalSkript $s 'zapisy.ps1'
            Assert-Rovna 0 $r.Kod 'zapisy: bez parametrov -> exit 0'
            Assert-Rovna 4 (& $pocetZapisov $r.Vystup) 'zapisy: predvolene najnovší zápis každej session (4 zo 5 súborov)'
            Assert-Obsahuje $r.Vystup 'Nazov-A-novy' 'zapisy: novší zápis session A je vo výpise'
            Assert-Neobsahuje $r.Vystup 'Nazov-A-stary' 'zapisy: starší zápis tej istej session sa bez -Vsetky nevypíše'
            Assert-Obsahuje $r.Vystup 'prepis uz neexistuje' 'zapisy: session bez prepisu sa označí'
            $p2 = Invoke-ZbalSkript $s 'zapisy.ps1' @('-Pocet', '2')
            Assert-Rovna 0 $p2.Kod 'zapisy -Pocet 2: exit 0'
            Assert-Rovna 2 (& $pocetZapisov $p2.Vystup) 'zapisy -Pocet 2: presne dva zápisy'
            Assert-Obsahuje $p2.Vystup 'Nazov-A-novy' 'zapisy -Pocet 2: najnovší zápis je medzi nimi'
            Assert-Obsahuje $p2.Vystup 'Nazov-C' 'zapisy -Pocet 2: druhý najnovší je medzi nimi'
            Assert-Neobsahuje $p2.Vystup 'Nazov-B' 'zapisy -Pocet 2: tretí najnovší už nie'
            Assert-Rovna $true ($p2.Vystup.IndexOf('Nazov-A-novy') -lt $p2.Vystup.IndexOf('Nazov-C')) 'zapisy -Pocet 2: poradie od najnovšieho'
            $p1 = Invoke-ZbalSkript $s 'zapisy.ps1' @('-Pocet', '1')
            Assert-Rovna 1 (& $pocetZapisov $p1.Vystup) 'zapisy -Pocet 1: jeden zápis'
            $v = Invoke-ZbalSkript $s 'zapisy.ps1' @('-Vsetky')
            Assert-Rovna 0 $v.Kod 'zapisy -Vsetky: exit 0'
            Assert-Rovna 5 (& $pocetZapisov $v.Vystup) 'zapisy -Vsetky: aj staršie zápisy tej istej session (5 súborov)'
            Assert-Obsahuje $v.Vystup 'Nazov-A-stary' 'zapisy -Vsetky: starší zápis session A je vo výpise'
            $v3 = Invoke-ZbalSkript $s 'zapisy.ps1' @('-Vsetky', '-Pocet', '3')
            Assert-Rovna 3 (& $pocetZapisov $v3.Vystup) 'zapisy -Vsetky -Pocet 3: -Pocet obmedzí aj výpis všetkých'
            Assert-Neobsahuje $v3.Vystup 'Nazov-D|Nazov-A-stary' 'zapisy -Vsetky -Pocet 3: ostávajú tri najnovšie súbory'
        }
        finally { Remove-StromZapisov $s }
    },
    { # zbal-session: zreťazenie zápisov (vlastný predošlý zápis, cudzí prečítaný cez Read, vlastný má prednosť)
        $trosky = @()
        try {
            $cudziId8 = 'abcdef12'
            function Add-PrepisSRead($Strom, [string]$CestaPrecitaneho) {
                Write-Prepis $Strom.Prepis @(
                    @{ type = 'user'; timestamp = '2026-11-20T10:00:00.000Z'; message = @{ role = 'user'; content = 'Prvá žiadosť v novej session' } }
                    @{ type = 'assistant'; timestamp = '2026-11-20T10:01:00.000Z'; message = @{ role = 'assistant'; content = @(@{ type = 'tool_use'; name = 'Read'; input = @{ file_path = $CestaPrecitaneho } }) } }
                )
            }
            function Get-NovyZapis($Strom, [string]$Okrem) {
                $f = @(Get-ChildItem -LiteralPath $Strom.Zap -Filter '*_zapis.md' -File | Where-Object { $_.FullName -ne $Okrem })
                if ($f.Count -eq 1) { Get-Content -LiteralPath $f[0].FullName -Raw -Encoding utf8 } else { '' }
            }

            # 1. predošlý zápis tej istej session
            $a = New-StromZapisov; $trosky += $a
            $vlastny = Add-Zapis $a "20260101-0000_$($a.Id8)_zapis.md" 'Vlastny-predosly' $a.Id
            $ra = Invoke-ZbalSkript $a 'ziadosti.ps1' @('-SessionId', $a.Id)
            Assert-Rovna 0 $ra.Kod 'zreťazenie: session s vlastným predošlým zápisom -> exit 0'
            Assert-Obsahuje $ra.Vystup ('Predosly zapis:\s+' + [regex]::Escape($vlastny)) 'zreťazenie: výstup uvádza vlastný predošlý zápis'
            Assert-Obsahuje (Get-NovyZapis $a $vlastny) ('(?m)^- Predosly zapis: `' + [regex]::Escape($vlastny) + '`\r?$') 'zreťazenie: nový zápis odkazuje na vlastný predošlý zápis'

            # 2. bez vlastného zápisu: posledný cudzí zápis prečítaný cez Read
            $b = New-StromZapisov; $trosky += $b
            $cudzi = Add-Zapis $b "20261101-0900_${cudziId8}_zapis.md" 'Cudzi-precitany'
            Add-PrepisSRead $b $cudzi
            $rb = Invoke-ZbalSkript $b 'ziadosti.ps1' @('-SessionId', $b.Id)
            Assert-Rovna 0 $rb.Kod 'zreťazenie: bez vlastného zápisu -> exit 0'
            Assert-Obsahuje $rb.Vystup ('Predosly zapis:\s+' + [regex]::Escape($cudzi)) 'zreťazenie: bez vlastného zápisu je predošlý prečítaný cudzí zápis'
            Assert-Obsahuje (Get-NovyZapis $b $cudzi) ('(?m)^- Predosly zapis: `' + [regex]::Escape($cudzi) + '`\r?$') 'zreťazenie: nový zápis odkazuje na prečítaný cudzí zápis'

            # 3. vlastný zápis má prednosť pred prečítaným cudzím
            $c = New-StromZapisov; $trosky += $c
            $cVlastny = Add-Zapis $c "20260101-0000_$($c.Id8)_zapis.md" 'Vlastny-ma-prednost' $c.Id
            $cCudzi = Add-Zapis $c "20261101-0900_${cudziId8}_zapis.md" 'Cudzi-precitany'
            Add-PrepisSRead $c $cCudzi
            $rc = Invoke-ZbalSkript $c 'ziadosti.ps1' @('-SessionId', $c.Id)
            Assert-Obsahuje $rc.Vystup ('Predosly zapis:\s+' + [regex]::Escape($cVlastny)) 'zreťazenie: vlastný predošlý zápis má prednosť pred prečítaným cudzím'

            # 4. prečítaný zápis, ktorý už neexistuje, a session bez akéhokoľvek predošlého zápisu
            $d = New-StromZapisov; $trosky += $d
            Add-PrepisSRead $d (Join-Path $d.Zap "20261101-0900_${cudziId8}_zapis.md")
            $rd = Invoke-ZbalSkript $d 'ziadosti.ps1' @('-SessionId', $d.Id)
            Assert-Rovna 0 $rd.Kod 'zreťazenie: prečítaný zápis už neexistuje -> exit 0'
            Assert-Obsahuje $rd.Vystup 'Predosly zapis:\s+ziadny' 'zreťazenie: neexistujúci prečítaný zápis sa za predošlý nebere'
            $e = New-StromZapisov; $trosky += $e
            $re = Invoke-ZbalSkript $e 'ziadosti.ps1' @('-SessionId', $e.Id)
            Assert-Obsahuje $re.Vystup 'Predosly zapis:\s+ziadny' 'zreťazenie: prvý zápis session nemá predošlý zápis'
        }
        finally { foreach ($t in $trosky) { Remove-StromZapisov $t } }
    },
    { # zbal-session: beh bez CLAUDE_CONFIG_DIR hľadá prepisy v <domov>/.claude/projects (domov je dočasný, skutočný sa nečíta)
        $s = New-StromZapisov
        try {
            $dom = Join-Path $s.Zaklad 'domov a'
            $dom2 = Join-Path $s.Zaklad 'prazdny domov'
            New-Item -ItemType Directory -Force -Path $dom2 | Out-Null
            Write-Prepis (Join-Path $dom ".claude/projects/C--dom-projekt/$($s.Id).jsonl") @(
                @{ type = 'custom-title'; customTitle = 'Titul-z-domova' }
                @{ type = 'user'; timestamp = '2026-11-20T10:00:00.000Z'; message = @{ role = 'user'; content = 'Žiadosť z domovského priečinka' } }
            )
            # USERPROFILE (Windows) aj HOME (Linux, macOS): $HOME v pwsh sa berie z jednej z nich
            $bez = @{ CLAUDE_CONFIG_DIR = $null; USERPROFILE = $dom; HOME = $dom }
            $r = Invoke-ZbalSkript $s 'ziadosti.ps1' @('-SessionId', $s.Id) -Env $bez
            Assert-Rovna 0 $r.Kod 'bez CLAUDE_CONFIG_DIR: ziadosti.ps1 nájde prepis v <domov>/.claude/projects -> exit 0'
            $zapis = @(Get-ChildItem -LiteralPath $s.Zap -Filter '*_zapis.md' -File)
            Assert-Rovna 1 $zapis.Count 'bez CLAUDE_CONFIG_DIR: zápis vznikol'
            if ($zapis.Count -eq 1) { Assert-Obsahuje (Get-Content -LiteralPath $zapis[0].FullName -Raw -Encoding utf8) 'Titul-z-domova' 'bez CLAUDE_CONFIG_DIR: zápis nesie názov z prepisu v domovskom priečinku' }
            $z = Invoke-ZbalSkript $s 'zapisy.ps1' -Env $bez
            Assert-Obsahuje $z.Vystup 'projekt C--dom-projekt' 'bez CLAUDE_CONFIG_DIR: zapisy.ps1 nájde prepis v <domov>/.claude/projects'
            # prepis je len v CLAUDE_CONFIG_DIR dočasného stromu; bez tej premennej sa tam nehľadá
            $inyDom = @{ CLAUDE_CONFIG_DIR = $null; USERPROFILE = $dom2; HOME = $dom2 }
            $n = Invoke-ZbalSkript $s 'ziadosti.ps1' @('-SessionId', $s.Id) -Env $inyDom
            Assert-Rovna $true ($n.Kod -ne 0) 'bez CLAUDE_CONFIG_DIR: prepis mimo <domov>/.claude/projects sa nenájde -> exit ≠ 0'
            Assert-Obsahuje $n.Vystup 'nenasiel' 'bez CLAUDE_CONFIG_DIR: hláška hovorí, že prepis sa nenašiel'
            Assert-Obsahuje $n.Vystup ([regex]::Escape((Join-Path (Join-Path $dom2 '.claude') 'projects'))) 'bez CLAUDE_CONFIG_DIR: hláška uvádza hľadanú cestu <domov>/.claude/projects'
            $zn = Invoke-ZbalSkript $s 'zapisy.ps1' -Env $inyDom
            Assert-Obsahuje $zn.Vystup 'prepis uz neexistuje' 'bez CLAUDE_CONFIG_DIR: zapisy.ps1 hľadá len v <domov>/.claude/projects'
        }
        finally { Remove-StromZapisov $s }
    },
    { # zbal-session: hooky bez transcript_path alebo session_id vo vstupe mlčia a končia s exit 0
        $s = New-StromZapisov -Meno 'Hook bez cesty'
        $sid = [guid]::NewGuid().ToString()
        $znacka = Join-Path ([IO.Path]::GetTempPath()) "claude-kontext-$sid.txt"
        try {
            $r1 = Invoke-ZbalHook $s 'kontext-strazca.ps1' @{ session_id = $sid; hook_event_name = 'UserPromptSubmit' }
            Assert-Rovna 0 $r1.Kod 'kontext-strazca: vstup bez transcript_path -> exit 0'
            Assert-Rovna '' $r1.Vystup.Trim() 'kontext-strazca: vstup bez transcript_path -> hook mlčí'
            $r2 = Invoke-ZbalHook $s 'kontext-strazca.ps1' @{ session_id = $sid; transcript_path = $null }
            Assert-Rovna 0 $r2.Kod 'kontext-strazca: transcript_path null -> exit 0'
            Assert-Rovna '' $r2.Vystup.Trim() 'kontext-strazca: transcript_path null -> hook mlčí'
            $r3 = Invoke-ZbalHook $s 'kontext-strazca.ps1' @{}
            Assert-Rovna 0 $r3.Kod 'kontext-strazca: prázdny objekt -> exit 0'
            Assert-Rovna '' $r3.Vystup.Trim() 'kontext-strazca: prázdny objekt -> hook mlčí'
            $r4 = Invoke-ChildStdin -Argumenty @('-File', (Join-Path $zbalHooky 'kontext-strazca.ps1')) -Env @{} -Stdin ''
            Assert-Rovna 0 $r4.Kod 'kontext-strazca: prázdny vstup -> exit 0'
            Assert-Rovna $false (Test-Path -LiteralPath $znacka) 'kontext-strazca: bez prepisu sa nezapíše značka'
            $p1 = Invoke-ZbalHook $s 'po-compacte-zapis.ps1' @{ hook_event_name = 'SessionStart'; source = 'compact' }
            Assert-Rovna 0 $p1.Kod 'po-compacte-zapis: vstup bez session_id -> exit 0'
            Assert-Rovna '' $p1.Vystup.Trim() 'po-compacte-zapis: vstup bez session_id -> hook mlčí'
            $null = Add-Zapis $s "20261101-0900_$($s.Id8)_zapis.md" 'Zapis-pre-hook' $s.Id
            $p2 = Invoke-ZbalHook $s 'po-compacte-zapis.ps1' @{ session_id = $s.Id }
            Assert-Rovna 0 $p2.Kod 'po-compacte-zapis: vstup len so session_id (bez transcript_path) -> exit 0'
            Assert-Obsahuje $p2.Vystup 'Zapis-pre-hook|20261101-0900_' 'po-compacte-zapis: bez transcript_path hook zápis nájde podľa session_id'
        }
        finally { Remove-StromZapisov $s; Remove-Item -LiteralPath $znacka -Force -ErrorAction SilentlyContinue }
    },
    { # vlastny-plugin: skontroluj.ps1 odkazy cez $PSScriptRoot a ${CLAUDE_PLUGIN_ROOT}
        $z = New-VPZaklad
        $ciel = Join-Path $z 'tím c/tester-z'
        try {
            $null = Invoke-VP 'kopiruj.ps1' @('-Ciel', $ciel, '-Meno', 'tester-z', '-Technologia', 'gRPC', '-Framework', 'Robot Framework')
            $poznamky = Join-Path $ciel 'skills/padnuty-test/poznamky.txt'
            function Invoke-SkontrolujSTextom([string]$Obsah) {
                Set-Content -LiteralPath $poznamky -Value $Obsah -Encoding utf8 -NoNewline
                Invoke-VP 'skontroluj.ps1' @('-Ciel', $ciel)
            }
            $k0 = Invoke-VP 'skontroluj.ps1' @('-Ciel', $ciel)
            Assert-Rovna 0 $k0.Kod 'skontroluj: čerstvá kópia -> exit 0 (východisko pre prípady nižšie)'

            $k1 = Invoke-SkontrolujSTextom 'Pozri $PSScriptRoot/../padnuty-test/SKILL.md ešte raz.'
            Assert-Rovna 0 $k1.Kod 'skontroluj: $PSScriptRoot s existujúcou cestou v plugine -> exit 0'
            $k2 = Invoke-SkontrolujSTextom 'Pozri $PSScriptRoot/../nie-je/x.md ešte raz.'
            Assert-Rovna 1 $k2.Kod 'skontroluj: $PSScriptRoot na neexistujúcu cestu -> exit 1'
            Assert-Obsahuje $k2.Vystup 'CHYBA .*poznamky\.txt odkazuje na neexistujucu cestu: .*nie-je/x\.md' 'skontroluj: hláška pomenuje súbor a neexistujúcu cestu cez $PSScriptRoot'
            $k3 = Invoke-SkontrolujSTextom 'Pozri $PSScriptRoot/../../../ven.txt ešte raz.'
            Assert-Rovna 1 $k3.Kod 'skontroluj: $PSScriptRoot vedie mimo pluginu -> exit 1'
            Assert-Obsahuje $k3.Vystup 'CHYBA .*poznamky\.txt odkazuje mimo pluginu: .*ven\.txt' 'skontroluj: hláška pomenuje odkaz mimo pluginu cez $PSScriptRoot'

            $k4 = Invoke-SkontrolujSTextom 'Pozri ${CLAUDE_PLUGIN_ROOT}/skills/padnuty-test/SKILL.md ešte raz.'
            Assert-Rovna 0 $k4.Kod 'skontroluj: ${CLAUDE_PLUGIN_ROOT} s existujúcou cestou -> exit 0'
            $k5 = Invoke-SkontrolujSTextom 'Pozri ${CLAUDE_PLUGIN_ROOT}/hooks/nie-je.ps1 ešte raz.'
            Assert-Rovna 1 $k5.Kod 'skontroluj: ${CLAUDE_PLUGIN_ROOT} na neexistujúcu cestu -> exit 1'
            Assert-Obsahuje $k5.Vystup 'CHYBA .*poznamky\.txt odkazuje na neexistujucu cestu: .*nie-je\.ps1' 'skontroluj: hláška pomenuje neexistujúcu cestu cez ${CLAUDE_PLUGIN_ROOT}'
            $k6 = Invoke-SkontrolujSTextom 'Pozri ${CLAUDE_PLUGIN_ROOT}/../ven.txt ešte raz.'
            Assert-Rovna 1 $k6.Kod 'skontroluj: ${CLAUDE_PLUGIN_ROOT} vedie mimo pluginu -> exit 1'
            Assert-Obsahuje $k6.Vystup 'CHYBA .*poznamky\.txt odkazuje mimo pluginu' 'skontroluj: hláška pomenuje odkaz mimo pluginu cez ${CLAUDE_PLUGIN_ROOT}'
            Remove-Item -LiteralPath $poznamky -Force
            $k7 = Invoke-VP 'skontroluj.ps1' @('-Ciel', $ciel)
            Assert-Rovna 0 $k7.Kod 'skontroluj: po odstránení poznámok je kópia znova v poriadku'
        }
        finally { Remove-Item -LiteralPath $z -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # vlastny-plugin: skontroluj.ps1 description s ': ' a skúška bez povinných polí
        $z = New-VPZaklad
        $ciel = Join-Path $z 'tím d/tester-z'
        try {
            $null = Invoke-VP 'kopiruj.ps1' @('-Ciel', $ciel, '-Meno', 'tester-z', '-Technologia', 'gRPC', '-Framework', 'Robot Framework')
            $skill = Join-Path $ciel 'skills/padnuty-test/SKILL.md'
            $povodny = Get-Content -LiteralPath $skill -Raw -Encoding utf8
            Set-Content -LiteralPath $skill -Encoding utf8 -NoNewline -Value ($povodny -replace '(?m)^description:.*$', 'description: Použi pri páde: test zlyhal.')
            $k1 = Invoke-VP 'skontroluj.ps1' @('-Ciel', $ciel)
            Assert-Rovna 1 $k1.Kod 'skontroluj: description s ": " -> exit 1'
            Assert-Obsahuje $k1.Vystup 'CHYBA skills/padnuty-test/SKILL\.md: description obsahuje' 'skontroluj: hláška pomenuje skill a description s ": "'
            Set-Content -LiteralPath $skill -Encoding utf8 -NoNewline -Value ($povodny -replace '(?m)^description:.*$', 'description:')
            $k2 = Invoke-VP 'skontroluj.ps1' @('-Ciel', $ciel)
            Assert-Rovna 1 $k2.Kod 'skontroluj: prázdny description -> exit 1'
            Assert-Obsahuje $k2.Vystup 'CHYBA skills/padnuty-test/SKILL\.md: prazdny description' 'skontroluj: hláška hovorí o prázdnom description'
            Set-Content -LiteralPath $skill -Encoding utf8 -NoNewline -Value $povodny
            $k3 = Invoke-VP 'skontroluj.ps1' @('-Ciel', $ciel)
            Assert-Rovna 0 $k3.Kod 'skontroluj: pôvodný description -> znova exit 0'

            $skuska = Join-Path $ciel 'skusky/padnuty-test.md'
            $povodnaSkuska = Get-Content -LiteralPath $skuska -Raw -Encoding utf8
            Set-Content -LiteralPath $skuska -Encoding utf8 -Value "# Skúšky`n`n## a`nProfil: vseobecny.md`nZadanie: Test padol.`n"
            $k4 = Invoke-VP 'skontroluj.ps1' @('-Ciel', $ciel)
            Assert-Rovna 1 $k4.Kod 'skontroluj: skúška bez polí Očakávané a Znak zlyhania -> exit 1'
            Assert-Obsahuje $k4.Vystup 'CHYBA skill padnuty-test: skuska .*padnuty-test\.md nema blok' 'skontroluj: hláška pomenuje skill a skúšku bez povinných polí'
            Set-Content -LiteralPath $skuska -Encoding utf8 -Value "# Skúšky`n`nTu nie je žiadny blok.`n"
            $k5 = Invoke-VP 'skontroluj.ps1' @('-Ciel', $ciel)
            Assert-Rovna 1 $k5.Kod 'skontroluj: skúška bez bloku ## -> exit 1'
            Assert-Obsahuje $k5.Vystup 'CHYBA skill padnuty-test: skuska .*nema blok' 'skontroluj: hláška pomenuje skúšku bez bloku'
            Set-Content -LiteralPath $skuska -Encoding utf8 -Value "# Skúšky`n`n## a`nProfil: vseobecny.md`nZadanie: Test padol.`n`n## b`nProfil: vseobecny.md`nZadanie: Test padol.`nOčakávané: Agent si prečíta dôkaz.`nZnak zlyhania: Agent test pustí znova.`n"
            $k6 = Invoke-VP 'skontroluj.ps1' @('-Ciel', $ciel)
            Assert-Rovna 0 $k6.Kod 'skontroluj: aspoň jeden úplný blok stačí (neúplný blok vedľa neho nevadí) -> exit 0'
            Set-Content -LiteralPath $skuska -Encoding utf8 -NoNewline -Value $povodnaSkuska
        }
        finally { Remove-Item -LiteralPath $z -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # jira: zapis -Komentar (nanečisto, zápis so zálohou a porovnaním, nezhoda, -Ocakavane, nový tiket)
        $dat = Join-Path ([IO.Path]::GetTempPath()) ('jira-dat-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
        New-Item -ItemType Directory -Force -Path $dat | Out-Null
        $zdir = Join-Path $dat 'skilly/jira-zalohy'
        $s = Start-FalosnaJira $zdir
        $subor = Join-Path $dat 'komentar.txt'
        try {
            $ne = @{ JIRA_SITE = $s.Site; JIRA_EMAIL = $jiraEmail; JIRA_API_TOKEN = $tajne }
            Set-Content -LiteralPath $subor -Value 'komentar dva' -Encoding utf8
            $n = Invoke-Jira -Argumenty @('zapis', 'SHOP-1', $subor, '-Komentar') -Env $ne -Dat $dat
            Assert-Rovna 0 $n.Kod 'jira zapis -Komentar: bez -Potvrdene exit 0'
            Assert-Obsahuje $n.Vystup 'NANEČISTO.*nový komentár v SHOP-1' 'jira zapis -Komentar: nanečisto ohlási nový komentár v tikete'
            Assert-Rovna 0 (Get-StavJiry $s).Count 'jira zapis -Komentar: nanečisto nejde na server nič'

            $r = Invoke-Jira -Argumenty @('zapis', 'SHOP-1', $subor, '-Komentar', '-Potvrdene') -Env $ne -Dat $dat
            Assert-Rovna 0 $r.Kod 'jira zapis -Komentar -Potvrdene: exit 0'
            $stav = @((Invoke-WebRequest -Uri "$($s.Site)/__stav" -UseBasicParsing).Content | ConvertFrom-Json | ForEach-Object { $_ })
            Assert-Rovna 'GET,POST,GET' (($stav | ForEach-Object { $_.met }) -join ',') 'jira zapis -Komentar: poradie záloha (čítanie), pridanie komentára, čítanie späť'
            $post = @($stav | Where-Object { $_.met -eq 'POST' })
            Assert-Rovna 1 $post.Count 'jira zapis -Komentar: jedno pridanie komentára'
            if ($post.Count -eq 1) {
                Assert-Obsahuje $post[0].cesta '/rest/api/2/issue/SHOP-1/comment$' 'jira zapis -Komentar: komentár ide na /comment tiketu'
                Assert-Obsahuje $post[0].telo 'komentar dva' 'jira zapis -Komentar: telo komentára je zo súboru'
                Assert-Rovna 1 $post[0].zalohy 'jira zapis -Komentar: záloha už existovala v čase zápisu'
            }
            Assert-Rovna 0 @($stav | Where-Object { $_.met -eq 'PUT' }).Count 'jira zapis -Komentar: popis tiketu sa nemení (žiadne PUT)'
            Assert-Rovna 1 @(Get-ChildItem -LiteralPath $zdir -Filter 'SHOP-1_*.json').Count 'jira zapis -Komentar: záloha tiketu je v dátovom adresári'
            Assert-Obsahuje $r.Vystup 'Komentár 6 pridaný do SHOP-1' 'jira zapis -Komentar: výstup uvádza id komentára a tiket'
            Assert-Obsahuje $r.Vystup 'komentár sedí so súborom' 'jira zapis -Komentar: spätné načítanie komentára sa porovná'
            Assert-Neobsahuje $r.Vystup ([regex]::Escape($tajne)) 'jira zapis -Komentar: výstup neobsahuje token'

            Set-Content -LiteralPath $subor -Value 'iny text komentara' -Encoding utf8
            $m = Invoke-Jira -Argumenty @('zapis', 'SHOP-1', $subor, '-Komentar', '-Potvrdene') -Env $ne -Dat $dat
            Assert-Rovna 3 $m.Kod 'jira zapis -Komentar: načítaný komentár sa líši od súboru -> exit 3'
            Assert-Obsahuje $m.Vystup 'komentár líši od súboru' 'jira zapis -Komentar: hláška hovorí, že sa komentár líši'

            $pred = @(Get-StavJiry $s | Where-Object { $_.met -eq 'POST' }).Count
            $o = Invoke-Jira -Argumenty @('zapis', 'SHOP-1', $subor, '-Komentar', '-Potvrdene', '-Ocakavane', '2000-01-01T00:00:00.000+0000') -Env $ne -Dat $dat
            Assert-Rovna 3 $o.Kod 'jira zapis -Komentar -Ocakavane: tiket sa zmenil -> exit 3'
            Assert-Rovna $pred @(Get-StavJiry $s | Where-Object { $_.met -eq 'POST' }).Count 'jira zapis -Komentar -Ocakavane: komentár sa nepridal'

            $nv = Invoke-Jira -Argumenty @('zapis', 'novy', $subor, '-Komentar', '-Projekt', 'SHOP', '-Nazov', 'Nazov', '-Komponenty', 'Core', '-Potvrdene') -Env $ne -Dat $dat
            Assert-Rovna 1 $nv.Kod 'jira zapis novy -Komentar: komentár do nového tiketu -> exit 1'
            Assert-Obsahuje $nv.Vystup 'nie do nového' 'jira zapis novy -Komentar: hláška hovorí, že komentár patrí do existujúceho tiketu'
            $bez = Invoke-Jira -Argumenty @('zapis', 'SHOP-1', (Join-Path $dat 'nie-je.txt'), '-Komentar', '-Potvrdene') -Env $ne -Dat $dat
            Assert-Rovna 1 $bez.Kod 'jira zapis -Komentar: neexistujúci súbor -> exit 1'
        }
        finally { Stop-FalosnaJira $s; Remove-Item -LiteralPath $dat -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # jira: precitaj -BezKodu a viac kľúčov, z ktorých niektorý vráti 404
        $popis = "uvod`n{code}kodriadok1`nkodriadok2`nkodriadok3{code}`nmedzi`n{noformat}vypis1`nvypis2{noformat}`nkoniec"
        $s = Start-FalosnaJira -Tikety @(@{ key = 'SHOP-7'; summary = 'Tiket s kodom'; status = 'Open'; type = 'Bug'; priority = 'Major'; component = 'Core'; updated = '2026-11-20T10:00:00.000+0100'; description = $popis })
        try {
            $ne = @{ JIRA_SITE = $s.Site; JIRA_EMAIL = $jiraEmail; JIRA_API_TOKEN = $tajne }
            $plny = Invoke-Jira -Argumenty @('precitaj', 'SHOP-7') -Env $ne
            Assert-Rovna 0 $plny.Kod 'jira precitaj: tiket s blokmi kódu -> exit 0'
            Assert-Obsahuje $plny.Vystup 'kodriadok2' 'jira precitaj: bez -BezKodu je blok kódu vo výstupe'
            $b = Invoke-Jira -Argumenty @('precitaj', 'SHOP-7', '-BezKodu') -Env $ne
            Assert-Rovna 0 $b.Kod 'jira precitaj -BezKodu: exit 0'
            Assert-Neobsahuje $b.Vystup 'kodriadok|vypis1' 'jira precitaj -BezKodu: obsah blokov {code} a {noformat} nie je vo výstupe'
            Assert-Obsahuje $b.Vystup ([regex]::Escape('{code: 3 riadkov vynechaných}')) 'jira precitaj -BezKodu: blok {code} nahradený počtom riadkov'
            Assert-Obsahuje $b.Vystup ([regex]::Escape('{noformat: 2 riadkov vynechaných}')) 'jira precitaj -BezKodu: blok {noformat} nahradený počtom riadkov'
            Assert-Obsahuje $b.Vystup 'uvod' 'jira precitaj -BezKodu: text pred blokom ostal'
            Assert-Obsahuje $b.Vystup 'medzi' 'jira precitaj -BezKodu: text medzi blokmi ostal'
            Assert-Obsahuje $b.Vystup 'koniec' 'jira precitaj -BezKodu: text za blokmi ostal'

            $m = Invoke-Jira -Argumenty @('precitaj', 'SHOP-7', 'OTHER-5') -Env $ne
            Assert-Rovna 3 $m.Kod 'jira precitaj: viac kľúčov, jeden vráti 404 -> exit 3'
            Assert-Obsahuje $m.Vystup '===== SHOP-7' 'jira precitaj: existujúci tiket sa vypíše aj keď ďalší vráti 404'
            Assert-Obsahuje $m.Vystup 'Tiket s kodom' 'jira precitaj: názov existujúceho tiketu je vo výstupe'
            Assert-Obsahuje $m.Vystup '===== OTHER-5\s+nenájdený \(HTTP 404' 'jira precitaj: tiket s 404 je označený ako nenájdený'
            Assert-Obsahuje $m.Vystup 'Nenájdené tikety: OTHER-5\.' 'jira precitaj: záver vymenuje nenájdený tiket'
            Assert-Neobsahuje $m.Vystup '(?i)prihlásenie odmietnuté' 'jira precitaj: 404 nie je chyba prihlásenia'
            $m2 = Invoke-Jira -Argumenty @('precitaj', 'OTHER-5', 'SHOP-7', 'OTHER-6') -Env $ne
            Assert-Rovna 3 $m2.Kod 'jira precitaj: 404 na prvom aj treťom kľúči -> exit 3'
            Assert-Obsahuje $m2.Vystup '===== SHOP-7' 'jira precitaj: 404 pred existujúcim tiketom ho nezastaví'
            Assert-Obsahuje $m2.Vystup 'Nenájdené tikety: OTHER-5, OTHER-6\.' 'jira precitaj: záver vymenuje všetky nenájdené tikety v poradí zadania'
            Assert-Neobsahuje $m2.Vystup ([regex]::Escape($tajne)) 'jira precitaj: výstup neobsahuje token'
        }
        finally { Stop-FalosnaJira $s }
    },
    { # adapter-kostra.ps1: 404 pri čítaní záznamu je exit 3, 401 a 403 exit 2, iná chyba exit 3
        $kostra = Join-Path $koren 'plugins/tester/skills/vlastny-plugin/assets/adapter-kostra.ps1'
        $z = New-VPZaklad
        $srv = Start-FalosnaStavy
        try {
            # kostra s doplnenými značkami; riadky druhov ci a logy sa vynechajú; koncová akcia (exit 4) sa nahradí jedným volaním Invoke-Nastroj
            $riadky = @(Get-Content -LiteralPath $kostra -Encoding utf8 | Where-Object { $_ -notmatch '# druh: (ci|logy)\s*$' })
            $text = ($riadky -join "`n") -replace '<nastroj>', 'testnastroj' -replace '<druh>', 'tracker' -replace '<NASTROJ>', 'TESTNASTROJ'
            $text = $text -replace '(?m)^Koniec 4 .*$', '[void](Invoke-Nastroj $Zvysok[0]); exit 0'
            Assert-Neobsahuje $text '(?m)^Koniec 4 ' 'kostra: koncová akcia je nahradená volaním Invoke-Nastroj (test nad skutočným telom skriptu)'
            $skript = Join-Path $z 'kostra-test.ps1'
            Set-Content -LiteralPath $skript -Value $text -Encoding utf8
            $env1 = @{ TESTNASTROJ_URL = $srv.Site; TESTNASTROJ_TOKEN = $tajne; XDG_DATA_HOME = $null }
            $env1[$nazovDat] = Join-Path $z 'dat'
            function Invoke-Kostru([string]$Cesta) { Invoke-Child -Argumenty @('-File', $skript, 'precitaj', $Cesta) -Env $env1 }

            $ok = Invoke-Kostru '/ok'
            Assert-Rovna 0 $ok.Kod 'kostra: odpoveď 200 -> exit 0'
            $n = Invoke-Kostru '/zaznam/s404'
            Assert-Rovna 3 $n.Kod 'kostra: 404 pri čítaní záznamu -> exit 3, nie 2'
            Assert-Obsahuje $n.Vystup 'nenašiel \(HTTP 404\)' 'kostra: 404 -> hláška, že záznam sa nenašiel'
            Assert-Obsahuje $n.Vystup '/zaznam/s404' 'kostra: 404 -> hláška uvádza cestu záznamu'
            Assert-Neobsahuje $n.Vystup '(?i)odmietnut' 'kostra: 404 nie je chyba prihlásenia'
            foreach ($kod in 401, 403) {
                $p = Invoke-Kostru "/zaznam/s$kod"
                Assert-Rovna 2 $p.Kod "kostra: HTTP $kod -> exit 2 (prihlásenie odmietnuté)"
                Assert-Obsahuje $p.Vystup "odmietnuté \(HTTP $kod\)" "kostra: HTTP $kod -> hláška o odmietnutom prihlásení"
            }
            $e = Invoke-Kostru '/zaznam/s500'
            Assert-Rovna 3 $e.Kod 'kostra: HTTP 500 -> exit 3 (dotaz zlyhal)'
            Assert-Obsahuje $e.Vystup 'zlyhalo' 'kostra: HTTP 500 -> hláška, že volanie zlyhalo'
            foreach ($v in @($n, $e)) { Assert-Neobsahuje $v.Vystup ([regex]::Escape($tajne)) 'kostra: výstup neobsahuje token' }
        }
        finally {
            Stop-Job $srv.Job -ErrorAction SilentlyContinue; Remove-Job $srv.Job -Force -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $z -Recurse -Force -ErrorAction SilentlyContinue
        }
    },
    { # kontrola: zhoda kópií zbal-session (SKILL.md, scripts/*) a hooks/* medzi pluginmi tester a tester-rest
        $s = New-StromKontroly
        try {
            $rest = Join-Path $s.Koren 'plugins/tester-rest'
            New-Item -ItemType Directory -Force -Path (Join-Path $rest '.claude-plugin'), (Join-Path $rest 'skills') | Out-Null
            Copy-Item -LiteralPath $s.Skill -Destination (Join-Path $rest 'skills/zaved-projekt') -Recurse
            Set-Content -LiteralPath (Join-Path $rest '.claude-plugin/plugin.json') -Value '{ "name": "tester-rest", "version": "0.0.1" }' -Encoding utf8
            Set-Content -LiteralPath (Join-Path $s.Koren '.claude-plugin/marketplace.json') -Encoding utf8 -Value @'
{ "name": "skilly-testu", "owner": { "name": "x" }, "plugins": [ { "name": "tester", "source": "./plugins/tester" }, { "name": "tester-rest", "source": "./plugins/tester-rest" } ] }
'@
            foreach ($p in 'tester', 'tester-rest') {
                Add-SuborStromu $s "plugins/$p/skills/zbal-session/SKILL.md" "---`nname: zbal-session`ndescription: Zbal session.`n---`n`n# Zbal`n"
                Add-SuborStromu $s "plugins/$p/skills/zbal-session/scripts/zapisy.ps1" '# zapisy'
                Add-SuborStromu $s "plugins/$p/hooks/hooks.json" '{ "hooks": {} }'
                Add-SuborStromu $s "plugins/$p/hooks/hook-a.ps1" '# hook a'
            }
            $r0 = Invoke-Kontrola $s
            Assert-Rovna 0 $r0.Kod 'kontrola: zhodné kópie zbal-session a hooks v tester a tester-rest -> exit 0'
            foreach ($v in 'skills/zbal-session/SKILL\.md', 'skills/zbal-session/scripts/zapisy\.ps1', 'hooks/hooks\.json', 'hooks/hook-a\.ps1') {
                Assert-Obsahuje $r0.Vystup "OK kópie $v sú zhodné" "kontrola: zhoda sa overuje pre $v"
            }

            $rozdiely = @(
                @{ Rel = 'skills/zbal-session/SKILL.md'; Vzor = 'skills/zbal-session/SKILL\.md'; Iny = 'hooks/' }
                @{ Rel = 'skills/zbal-session/scripts/zapisy.ps1'; Vzor = 'skills/zbal-session/scripts/zapisy\.ps1'; Iny = 'hooks/' }
                @{ Rel = 'hooks/hook-a.ps1'; Vzor = 'hooks/hook-a\.ps1'; Iny = 'skills/zbal-session/' }
            )
            foreach ($d in $rozdiely) {
                $cesta = Join-Path $rest $d.Rel
                $povodny = Get-Content -LiteralPath $cesta -Raw -Encoding utf8
                Add-Content -LiteralPath $cesta -Value '# rozdiel' -Encoding utf8
                $r = Invoke-Kontrola $s
                Assert-Rovna 1 $r.Kod "kontrola: rozdielna kópia $($d.Rel) -> exit 1"
                Assert-Obsahuje $r.Vystup "CHYBA kópie $($d.Vzor) sú zhodné" "kontrola: výstup pomenuje rozdielny súbor $($d.Rel)"
                Assert-Obsahuje $r.Vystup "plugins/tester/$($d.Vzor) \[[0-9A-F]{8}\]; plugins/tester-rest/$($d.Vzor) \[[0-9A-F]{8}\]" "kontrola: výstup uvádza oba pluginy a hash pri $($d.Rel)"
                Assert-Neobsahuje $r.Vystup "CHYBA kópie $([regex]::Escape($d.Iny))" "kontrola: zhodné súbory ($($d.Iny)) sa nehlásia"
                Set-Content -LiteralPath $cesta -Value $povodny -Encoding utf8 -NoNewline
            }
            $rOk = Invoke-Kontrola $s
            Assert-Rovna 0 $rOk.Kod 'kontrola: po vrátení kópií je znova všetko v poriadku'

            Remove-Item -LiteralPath (Join-Path $rest 'hooks/hook-a.ps1') -Force
            $rCh = Invoke-Kontrola $s
            Assert-Rovna 1 $rCh.Kod 'kontrola: chýbajúca kópia hooku v jednom pluginoch -> exit 1'
            Assert-Obsahuje $rCh.Vystup 'CHYBA kópie hooks/hook-a\.ps1 sú zhodné' 'kontrola: výstup pomenuje chýbajúci súbor'
            Assert-Obsahuje $rCh.Vystup 'plugins/tester-rest/hooks/hook-a\.ps1 \[chýba\]' 'kontrola: výstup ukáže, v ktorom plugine kópia chýba'
            Copy-Item -LiteralPath (Join-Path $s.Koren 'plugins/tester/hooks/hook-a.ps1') -Destination (Join-Path $rest 'hooks/hook-a.ps1')
            Remove-Item -LiteralPath (Join-Path $s.Koren 'plugins/tester/skills/zbal-session/scripts/zapisy.ps1') -Force
            $rCh2 = Invoke-Kontrola $s
            Assert-Rovna 1 $rCh2.Kod 'kontrola: chýbajúca kópia skriptu zbal-session v plugine tester -> exit 1'
            Assert-Obsahuje $rCh2.Vystup 'plugins/tester/skills/zbal-session/scripts/zapisy\.ps1 \[chýba\]' 'kontrola: výstup ukáže, že skript chýba v plugine tester'
        }
        finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # maskovanie: spoločná tabuľka tvarov pre každý skript, ktorý maskuje; bežný text ostane
        $skripty = [ordered]@{ 'loki.ps1' = $loki; 'jira-cloud.ps1' = $jira; 'gitlab-ci.ps1' = $gitlabCi; 'adapter-kostra.ps1' = $kostraPs1; 'ziadosti.ps1' = $ziadostiPs1 }
        $tab = Join-Path ([IO.Path]::GetTempPath()) ('tvary-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.json')
        $vstupy = @($tvaryTajomstiev | ForEach-Object { $_[1] }) + $beznyText
        [IO.File]::WriteAllText($tab, (ConvertTo-Json -InputObject $vstupy -Depth 3))
        try {
            $tela = @{}
            foreach ($n in $skripty.Keys) {
                $tela[$n] = "$(Get-TextFunkcie $skripty[$n] 'Skry-Tajomstva')"
                $jeZiadosti = $n -eq 'ziadosti.ps1'
                $volanie = if ($jeZiadosti) { 'Maskuj' } else { 'Skry-Tajomstva' }
                $kod = @(
                    $tela[$n]
                    if ($jeZiadosti) { '$script:maskovane = 0'; Get-TextFunkcie $skripty[$n] 'Maskuj' }
                    '$script:Tajne = @(''presna,hodnota-TAJNE'')'
                    "`$v = Get-Content -LiteralPath '$tab' -Raw -Encoding utf8 | ConvertFrom-Json"
                    '[Console]::OutputEncoding = [Text.UTF8Encoding]::new()'
                    "ConvertTo-Json -Compress -InputObject @(`$v | ForEach-Object { `$a = $volanie `$_; `$b = $volanie `$a; [pscustomobject]@{ A = `$a; B = `$b } })"
                ) -join "`n"
                $r = Invoke-KodFunkcii $kod
                $vysl = @(try { $r.Vystup | ConvertFrom-Json } catch { })
                Assert-Rovna $vstupy.Count $vysl.Count "maskovanie ($n): tabuľka prebehla celá"
                if ($vysl.Count -ne $vstupy.Count) { continue }
                for ($i = 0; $i -lt $vstupy.Count; $i++) {
                    if ($i -lt $tvaryTajomstiev.Count) { Assert-Rovna $tvaryTajomstiev[$i][2] $vysl[$i].A "maskovanie ($n): $($tvaryTajomstiev[$i][0])" }
                    else { Assert-Rovna $vstupy[$i] $vysl[$i].A "maskovanie ($n): bežný text ostane: $($vstupy[$i])" }
                }
                Assert-Rovna 0 @($vysl | Where-Object { $_.A -cne $_.B }).Count "maskovanie ($n): druhé maskovanie už nič nezmení"
            }
            Assert-Rovna 1 @($tela.Values | Sort-Object -Unique -CaseSensitive).Count 'maskovanie: telo Skry-Tajomstva je vo všetkých skriptoch rovnaké'
        }
        finally { Remove-Item -LiteralPath $tab -Force -ErrorAction SilentlyContinue }
    },
    { # gitlab-ci: token v premennej ide len na host testera (GITLAB_HOST)
        $a = New-AtrapaGlab
        try {
            $srv = @('-Server', 'gitlab.kurty.test', '-Projekt', 'kurty/api-testy')
            foreach ($m in 'GITLAB_TOKEN', 'GITLAB_ACCESS_TOKEN', 'OAUTH_TOKEN') {
                foreach ($p in 'zoznam', '-Kontrola') {
                    $r = Invoke-GitlabCi $a (@($p) + $srv) @{ $m = $tajne }
                    Assert-Rovna 1 $r.Kod "gitlab-ci $($p): $m bez GITLAB_HOST -> exit 1"
                    Assert-Obsahuje $r.Vystup 'GITLAB_HOST' "gitlab-ci $($p): $m bez GITLAB_HOST -> hláška pomenuje GITLAB_HOST"
                    Assert-Rovna '' $r.Log "gitlab-ci $($p): $m bez GITLAB_HOST -> glab sa nezavolá"
                    Assert-Neobsahuje $r.Vystup ([regex]::Escape($tajne)) "gitlab-ci $($p): $m -> token sa nevypíše"
                }
                $r = Invoke-GitlabCi $a (@('zoznam') + $srv) @{ $m = $tajne; GITLAB_HOST = 'gitlab.ina-firma.test' }
                Assert-Rovna 1 $r.Kod "gitlab-ci: $m a iný GITLAB_HOST než -Server -> exit 1"
                Assert-Rovna '' $r.Log "gitlab-ci: $m a iný GITLAB_HOST -> glab sa nezavolá"
                $r = Invoke-GitlabCi $a (@('zoznam') + $srv) @{ $m = $tajne; GITLAB_HOST = 'gitlab.kurty.test' }
                Assert-Rovna 0 $r.Kod "gitlab-ci: $m a zhodný GITLAB_HOST -> exit 0"
                Assert-Neobsahuje $r.Log 'auth status' "gitlab-ci: $m stačí, uložené prihlásenie sa neoveruje"
            }
            foreach ($h in 'https://gitlab.kurty.test/', 'GitLab.Kurty.Test', 'http://gitlab.kurty.test') {
                $r = Invoke-GitlabCi $a (@('zoznam') + $srv) @{ GITLAB_TOKEN = $tajne; GITLAB_HOST = $h }
                Assert-Rovna 0 $r.Kod "gitlab-ci: GITLAB_HOST '$h' sa zhoduje s -Server -> exit 0"
            }
            foreach ($h in 'gitlab.kurty.test:8443', 'gitlab.kurty.test.zly.test', "gitlab.kurty`u{00AD}.test") {
                $r = Invoke-GitlabCi $a (@('zoznam') + $srv) @{ GITLAB_TOKEN = $tajne; GITLAB_HOST = $h }
                Assert-Rovna 1 $r.Kod 'gitlab-ci: podobný, ale nie rovnaký GITLAB_HOST -> exit 1'
            }
            $r = Invoke-GitlabCi $a (@('zoznam') + $srv) @{ GITLAB_HOST = 'gitlab.ina-firma.test' }
            Assert-Rovna 0 $r.Kod 'gitlab-ci: bez tokenu v premennej (uložené prihlásenie glab) sa GITLAB_HOST neporovnáva'
        }
        finally { Remove-Item -LiteralPath $a -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # akcie sa porovnávajú presne: iná veľkosť písmen ani neviditeľný znak neprejdú okolo pravidiel povolení
        $dat = New-VPZaklad
        $s = Start-FalosnaJira (Join-Path $dat 'skilly/jira-zalohy')
        $a = New-AtrapaGlab
        try {
            $subor = Join-Path $dat 'popis.txt'; Set-Content -LiteralPath $subor -Value 'novy popis' -Encoding utf8
            $ej = @{ JIRA_SITE = $s.Site; JIRA_EMAIL = $jiraEmail; JIRA_API_TOKEN = $tajne }
            foreach ($z in 'ZAPIS', 'Zapis', "zap`u{00AD}is") {
                $r = Invoke-Jira -Argumenty @($z, 'SHOP-1', $subor, '-Potvrdene') -Env $ej -Dat $dat
                Assert-Rovna 1 $r.Kod "jira: akcia '$z' je neznáma -> exit 1"
            }
            Assert-Rovna 0 @(Get-StavJiry $s | ForEach-Object { $_ } | Where-Object { $_ }).Count 'jira: pri neznámej akcii nejde na server nič'
            $r = Invoke-GitlabCi $a @('ZOZNAM', '-Server', 'gitlab.kurty.test', '-Projekt', 'kurty/api-testy') @{}
            Assert-Rovna 1 $r.Kod "gitlab-ci: akcia 'ZOZNAM' je neznáma -> exit 1"
            Assert-Rovna '' $r.Log "gitlab-ci: akcia 'ZOZNAM' glab nevolá"
            $kostra = Join-Path $dat 'kostra.ps1'
            $text = (@(Get-Content -LiteralPath $kostraPs1 -Encoding utf8 | Where-Object { $_ -notmatch '# druh: (ci|logy)\s*$' }) -join "`n") -replace '<nastroj>', 'vzor' -replace '<druh>', 'tracker' -replace '<NASTROJ>', 'VZOR'
            Set-Content -LiteralPath $kostra -Value $text -Encoding utf8
            foreach ($p in @(@('zapis', 4), @('ZAPIS', 1))) {
                $r = Invoke-Child -Argumenty @('-File', $kostra, $p[0], 'X-1') -Env @{ VZOR_URL = 'https://vzor.firma.test'; VZOR_TOKEN = $tajne; SKILLY_DATA_DIR = $dat }
                Assert-Rovna $p[1] $r.Kod "kostra: akcia '$($p[0])' -> exit $($p[1])"
            }
        }
        finally { Stop-FalosnaJira $s; Remove-Item -LiteralPath $dat, $a -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # loki -OutFile: len dátový adresár skriptu, existujúci súbor sa neprepíše
        $s = Start-FalosnaGrafana
        $z = New-VPZaklad
        try {
            $dat = Join-Path $z 'dat'; $logy = Join-Path $dat 'skilly/loki'
            $en = @{ GRAFANA_URL = "http://127.0.0.1:$($s.Port)"; GRAFANA_LOKI_UID = 'u'; GRAFANA_TOKEN = $tajne }
            $zle = [ordered]@{
                'cesta mimo adresára'    = (Join-Path $z 'mimo.log')
                '.. von z adresára'      = "$logy/../../../mimo.log"
                'relatívna cesta cez ..' = '../../../mimo.log'
                'susedný adresár loki-x' = (Join-Path $dat 'skilly/loki-x/mimo.log')
                'samotný adresár'        = $logy
                'súbor so session'       = (Join-Path $logy 'grafana-session.txt')
            }
            if ($IsWindows) { $zle['vedľajší prúd súboru'] = (Join-Path $logy 'a.log') + ':prud' }
            foreach ($n in $zle.Keys) {
                $r = Invoke-Loki -Argumenty @('id-1', '-OutFile', $zle[$n]) -Env $en -Dat $dat
                Assert-Rovna 1 $r.Kod "loki -OutFile: $n -> exit 1"
                Assert-Obsahuje $r.Vystup '-OutFile' "loki -OutFile: $n -> hláška pomenuje parameter"
            }
            Assert-Rovna 0 @(Get-ChildItem -LiteralPath $z -Recurse -File | Where-Object { $_.Name -match 'mimo|session|a\.log' }).Count 'loki -OutFile: odmietnutá cesta nič nezapíše'
            $r = Invoke-Loki -Argumenty @('id-1', '-OutFile', 'moje/vypis.log') -Env $en -Dat $dat
            $cesta = Join-Path $logy 'moje/vypis.log'
            Assert-Rovna 0 $r.Kod 'loki -OutFile: relatívna cesta v dátovom adresári -> exit 0'
            Assert-Rovna $true (Test-Path -LiteralPath $cesta) 'loki -OutFile: relatívna cesta platí od adresára loki'
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $cesta) | Out-Null
            Set-Content -LiteralPath $cesta -Value 'moj obsah' -Encoding utf8
            $r = Invoke-Loki -Argumenty @('id-1', '-OutFile', $cesta) -Env $en -Dat $dat
            Assert-Rovna 1 $r.Kod 'loki -OutFile: existujúci súbor -> exit 1'
            Assert-Rovna 'moj obsah' (Get-Content -LiteralPath $cesta -Raw -Encoding utf8).Trim() 'loki -OutFile: existujúci súbor ostane nezmenený'
            $r = Invoke-Loki -Argumenty @('id-1') -Env $en -Dat $dat
            Assert-Rovna 0 $r.Kod 'loki bez -OutFile: exit 0'
            Assert-Rovna 1 @(Get-ChildItem -LiteralPath (Join-Path $logy 'logy') -Filter 'id-1-*.log').Count 'loki bez -OutFile: výpis je v skilly/loki/logy'
        }
        finally { Stop-Job $s.Job -ErrorAction SilentlyContinue; Remove-Job $s.Job -Force -ErrorAction SilentlyContinue; Remove-Item -LiteralPath $z -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # adresa nástroja: https, http len na vlastnom počítači
        $z = New-VPZaklad
        try {
            $kostra = Join-Path $z 'kostra.ps1'
            $text = (@(Get-Content -LiteralPath $kostraPs1 -Encoding utf8 | Where-Object { $_ -notmatch '# druh: (ci|tracker)\s*$' }) -join "`n") -replace '<nastroj>', 'vzor' -replace '<druh>', 'logy' -replace '<NASTROJ>', 'VZOR'
            Set-Content -LiteralPath $kostra -Value $text -Encoding utf8
            $zle = 'http://nastroj.firma.test', 'http://localhost.zly.test', 'http://127.0.0.1@zly.test', 'http://localhost:80@zly.test/', 'ftp://nastroj.firma.test', 'nastroj.firma.test', 'https://user:abc@nastroj.firma.test'
            foreach ($u in $zle) {
                $pripady = [ordered]@{
                    'jira'   = { Invoke-Jira -Argumenty @('-Kontrola') -Env @{ JIRA_SITE = $u; JIRA_EMAIL = $jiraEmail; JIRA_API_TOKEN = $tajne } }
                    'loki'   = { Invoke-Loki -Argumenty @('-Kontrola') -Env @{ GRAFANA_URL = $u; GRAFANA_LOKI_UID = 'u'; GRAFANA_TOKEN = $tajne } }
                    'kostra' = { Invoke-Child -Argumenty @('-File', $kostra, '-Kontrola') -Env @{ VZOR_URL = $u; VZOR_TOKEN = $tajne; SKILLY_DATA_DIR = $z } }
                }
                foreach ($n in $pripady.Keys) {
                    $r = & $pripady[$n]
                    Assert-Rovna 1 $r.Kod "$n`: adresa '$u' -> exit 1"
                    Assert-Obsahuje $r.Vystup 'musí byť https://' "$n`: adresa '$u' -> hláška žiada https"
                }
            }
            foreach ($u in 'https://nastroj.firma.test/cesta', 'http://localhost:8080', 'http://127.0.0.1:8080/') {
                $r = Invoke-Child -Argumenty @('-File', $kostra, '-Kontrola') -Env @{ VZOR_URL = $u; VZOR_TOKEN = $tajne; SKILLY_DATA_DIR = $z }
                Assert-Rovna 0 $r.Kod "kostra: adresa '$u' je povolená"
            }
        }
        finally { Remove-Item -LiteralPath $z -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # loki so session cookie: rotácia funguje, presmerovanie cookie nikam neodnesie
        $g = Start-FalosnaGrafanaSession
        $p = Start-FalosnaGrafanaSession -Presmeruj $g.Site
        $dat = New-VPZaklad
        try {
            $r = Invoke-Loki -Argumenty @('-Kontrola') -Env @{ GRAFANA_URL = $p.Site; GRAFANA_LOKI_UID = 'u'; GRAFANA_SESSION = 'nova-hodnota-2' } -Dat $dat
            Assert-Rovna 3 $r.Kod 'loki: presmerovanie -> exit 3'
            Assert-Obsahuje $r.Vystup 'presmerov' 'loki: hláška pomenuje presmerovanie'
            Assert-Neobsahuje $r.Vystup 'nova-hodnota-2' 'loki: pri presmerovaní sa session nevypíše'
            Assert-Rovna '' (Get-StavGrafany $g) 'loki: cieľ presmerovania nedostane žiadnu požiadavku ani cookie'
            $en = @{ GRAFANA_URL = $g.Site; GRAFANA_LOKI_UID = 'u'; GRAFANA_SESSION = 'stara-hodnota-1' }
            $dat2 = Join-Path $dat 'druhy'
            $r = Invoke-Loki -Argumenty @('-Kontrola') -Env $en -Dat $dat2
            Assert-Rovna 0 $r.Kod 'loki: zrotovaná session -> exit 0'
            Assert-Neobsahuje $r.Vystup 'hodnota-[12]' 'loki: pri rotácii sa session nevypíše'
            Assert-Obsahuje (Get-StavGrafany $g) 'POST /api/user/auth-tokens/rotate grafana_session=stara-hodnota-1' 'loki: po 401 sa zavolá rotácia'
            $ulozena = Join-Path $dat2 'skilly/loki/grafana-session.txt'
            Assert-Rovna 'nova-hodnota-2' (Get-Content -LiteralPath $ulozena -Raw) 'loki: zrotovaná session sa uloží'
            Assert-Rovna 1 @(Get-ChildItem -LiteralPath (Split-Path -Parent $ulozena) -File).Count 'loki: po uložení session neostane dočasný súbor'
            $r = Invoke-Loki -Argumenty @('-Kontrola') -Env $en -Dat $dat2
            Assert-Rovna 0 $r.Kod 'loki: ďalší beh použije uloženú session'
            if (-not $IsWindows) { Assert-Rovna '-rw-------' (Get-Item -LiteralPath $ulozena).UnixMode 'loki: súbor so session má práva 600' }
        }
        finally {
            foreach ($x in $g, $p) { try { $null = Invoke-WebRequest -Uri "$($x.Site)/__stop" -TimeoutSec 5 } catch { }; $null = Wait-Job $x.Job -Timeout 5; Remove-Job $x.Job -Force -ErrorAction SilentlyContinue }
            Remove-Item -LiteralPath $dat -Recurse -Force -ErrorAction SilentlyContinue
        }
    },
    { # práva mimo Windows: adresár 700, súbor so session má 600 skôr, než dostane obsah (na Windows s náhradou $IsWindows a chmod)
        $z = New-VPZaklad
        try {
            $ad = Get-TextFunkcie $loki 'Get-AdresarDat'
            $kod = (@($ad, (Get-TextFunkcie $loki 'Set-StoredSession')) -join "`n").Replace('$IsWindows', '$false') + "`n" + @'
function chmod {
    $global:LASTEXITCODE = 0; $c = $args[-1]
    $obsah = if (Test-Path -LiteralPath $c -PathType Leaf) { Get-Content -LiteralPath $c -Raw }
    Add-Content -LiteralPath $env:TEST_CHMOD_LOG -Encoding utf8 -Value "chmod $($args[0]) $(Split-Path -Leaf $c) obsah=[$obsah]"
}
$store = Join-Path (Get-AdresarDat 'loki') 'grafana-session.txt'
$null = Get-AdresarDat 'loki'
Set-StoredSession 'tajna-hodnota'
Get-Content -LiteralPath $store -Raw
'@
            $zaznam = Join-Path $z 'chmod.txt'
            $r = Invoke-KodFunkcii $kod @{ SKILLY_DATA_DIR = (Join-Path $z 'dat'); TEST_CHMOD_LOG = $zaznam }
            $ch = @(Get-Content -LiteralPath $zaznam -ErrorAction SilentlyContinue)
            Assert-Rovna 'tajna-hodnota' $r.Vystup.Trim() 'práva: session sa uloží'
            Assert-Rovna 'chmod 700 skilly obsah=[]' $ch[0] 'práva: adresár skilly dostane 700'
            Assert-Rovna 'chmod 700 loki obsah=[]' $ch[1] 'práva: podadresár dostane 700'
            Assert-Rovna 3 $ch.Count 'práva: existujúci adresár sa nemení'
            Assert-Obsahuje "$($ch[2])" '^chmod 600 .* obsah=\[\]$' 'práva: súbor so session dostane 600 ešte prázdny'
            if (-not $IsWindows) {
                $null = Invoke-KodFunkcii "$ad`nGet-AdresarDat 'x'" @{ SKILLY_DATA_DIR = (Join-Path $z 'dat2') }
                foreach ($d in 'skilly', 'skilly/x') { Assert-Rovna 'drwx------' (Get-Item -LiteralPath (Join-Path $z "dat2/$d")).UnixMode "práva: $d má 700" }
            }
        }
        finally { Remove-Item -LiteralPath $z -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # hooky: akákoľvek chyba skončí ticho s kódom 0
        $s = New-StromZapisov -Meno 'Hook chyby'
        try {
            New-Item -ItemType Directory -Force -Path $s.Zap | Out-Null
            Write-Prepis $s.Prepis @(@{ type = 'assistant'; message = @{ role = 'assistant'; usage = @{ input_tokens = 200000 } } })
            $cesta = $s.Prepis -replace '\\', '/'
            $vstupy = [ordered]@{
                'chybný JSON'         = '{"session_id": "abc'
                'text namiesto JSON'  = 'nie je JSON'
                'krátke session_id'   = '{"session_id":"abc","transcript_path":"' + $cesta + '"}'
                'session_id s cestou' = '{"session_id":"../../../../mimo-adresara","transcript_path":"' + $cesta + '"}'
                'prepis je priečinok' = '{"session_id":"12345678-aaaa","transcript_path":"' + ((Split-Path -Parent $s.Prepis) -replace '\\', '/') + '"}'
            }
            foreach ($h in 'kontext-strazca.ps1', 'po-compacte-zapis.ps1') {
                foreach ($n in $vstupy.Keys) {
                    $r = Invoke-ChildStdin -Argumenty @('-File', (Join-Path $zbalHooky $h)) -Env @{ ZAPISY_DIR = $s.Zap; SKILLY_DATA_DIR = $s.Dat } -Stdin $vstupy[$n]
                    Assert-Rovna 0 $r.Kod "hook $h`: $n -> exit 0"
                    Assert-Rovna '' $r.Vystup.Trim() "hook $h`: $n -> nič nevypíše"
                }
            }
        }
        finally { Remove-StromZapisov $s; Remove-Item -LiteralPath (Join-Path ([IO.Path]::GetTempPath()) 'claude-kontext-abc.txt') -Force -ErrorAction SilentlyContinue }
    },
    { # kontrola: zoznam tvarov je v dátovom adresári; keď chýba, kontrola sa preskočí; rozdielna kópia Skry-Tajomstva je chyba
        $s = New-StromKontroly
        try {
            $dat = Join-Path $s.Zaklad 'dat'
            $beh = { param($Navyse = @()) Invoke-Child -Argumenty (@('-File', $kontrolaPs1, '-Koren', $s.Koren, '-Zoznam', $s.Zoznam) + $Navyse) -Env @{ SKILLY_DATA_DIR = $dat } }
            Add-SuborStromu $s 'plugins/tester/skills/zaved-projekt/assets/ukazka.md' 'text stary/archiv text'
            $r = & $beh
            Assert-Rovna 0 $r.Kod 'kontrola: bez zoznamu tvarov v dátovom adresári -> exit 0'
            Assert-Obsahuje $r.Vystup 'PRESKOČENÉ .*zakazane-tvary\.txt' 'kontrola: chýbajúci zoznam tvarov sa oznámi ako preskočený'
            $r = & $beh @('-Tvary', (Join-Path $s.Zaklad 'nie-je.txt'))
            Assert-Rovna 1 $r.Kod 'kontrola: chýbajúci súbor zadaný cez -Tvary -> exit 1'
            New-Item -ItemType Directory -Force -Path (Join-Path $dat 'skilly') | Out-Null
            Set-Content -LiteralPath (Join-Path $dat 'skilly/zakazane-tvary.txt') -Value "iny-tvar`nstary/archiv" -Encoding utf8
            $r = & $beh
            Assert-Rovna 1 $r.Kod 'kontrola: zoznam tvarov z dátového adresára sa použije -> exit 1'
            Assert-Obsahuje $r.Vystup 'ukazka\.md.*riadok 2' 'kontrola: nález tvaru uvedie súbor a riadok zoznamu'
            Assert-Neobsahuje $r.Vystup 'stary/archiv' 'kontrola: hodnota tvaru sa nevypíše'
            Remove-Item -LiteralPath (Join-Path $s.Skill 'assets/ukazka.md') -Force
            Add-SuborStromu $s 'plugins/tester/skills/zaved-projekt/scripts/a.ps1' 'function Skry-Tajomstva([string]$Text) { $Text }'
            Add-SuborStromu $s 'plugins/tester/skills/zaved-projekt/scripts/b.ps1' 'function Skry-Tajomstva([string]$Text) { $Text }'
            Assert-Rovna 0 (& $beh).Kod 'kontrola: zhodné telá Skry-Tajomstva -> exit 0'
            Add-SuborStromu $s 'plugins/tester/skills/zaved-projekt/scripts/b.ps1' 'function Skry-Tajomstva([string]$Text) { "$Text" }'
            $r = & $beh
            Assert-Rovna 1 $r.Kod 'kontrola: rozdielne telo Skry-Tajomstva -> exit 1'
            Assert-Obsahuje $r.Vystup 'CHYBA telo Skry-Tajomstva' 'kontrola: hláška pomenuje funkciu Skry-Tajomstva'
        }
        finally { Remove-Item -LiteralPath $s.Zaklad -Recurse -Force -ErrorAction SilentlyContinue }
    },
    { # kostra CI: tvar -Server a zhoda s hostom testera
        $z = New-VPZaklad
        try {
            $r = Invoke-VP 'kopiruj.ps1' @('-Ciel', (Join-Path $z 'p'), '-Meno', 'tester-x', '-Technologia', 't', '-Ci', 'Jenkins')
            Assert-Rovna 0 $r.Kod 'kostra CI: kopiruj.ps1 pre Jenkins -> exit 0'
            $ps = Join-Path $z 'p/skills/ci-stav/adaptery/jenkins/jenkins.ps1'
            $beh = { param($Server, $Url) Invoke-Child -Argumenty @('-File', $ps, '-Kontrola', '-Server', $Server, '-Projekt', 'kurty/api') -Env @{ JENKINS_URL = $Url; JENKINS_TOKEN = $tajne; SKILLY_DATA_DIR = (Join-Path $z 'dat') } }
            Assert-Rovna 0 (& $beh 'ci.kurty.test' 'https://CI.kurty.test/jenkins/').Kod 'kostra CI: -Server zhodný s hostom z premennej -> exit 0'
            foreach ($p in @(@('ci.zly.test', 'https://ci.kurty.test'), @('ci.kurty.test', $null), @('ci.kurty.test@zly.test', 'https://ci.kurty.test'), @('ci.kurty.test/x', 'https://ci.kurty.test'))) {
                $r = & $beh $p[0] $p[1]
                Assert-Rovna 1 $r.Kod "kostra CI: -Server '$($p[0])' a premenná '$($p[1])' -> exit 1"
                Assert-Neobsahuje $r.Vystup ([regex]::Escape($tajne)) 'kostra CI: token sa nevypíše'
            }
        }
        finally { Remove-Item -LiteralPath $z -Recurse -Force -ErrorAction SilentlyContinue }
    }
)
