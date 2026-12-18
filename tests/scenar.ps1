# Skúška skillu: spustí claude v dočasnom adresári, v izolovanom konfiguračnom priečinku, s pluginom z tohto repa.
# Použitie: pwsh -File tests/scenar.ps1 -Plugin <plugin> -Skill <skill> -Scenar <id> [-Nanecisto] [-BezPluginu] [-Explicitne] [-KonfigDir <cesta>]
#   -Plugin     plugin z plugins/<plugin> (napr. tester, tester-rest)
#   -Nanecisto  vypíše príkaz a nič nespustí (kontrola konfiguračného priečinka prebehne aj tak)
#   -BezPluginu základná skúška bez skillu: bez --plugin-dir. Konfiguračný priečinok je čistý, takže skill
#               nie je dostupný ani pod menom bez prefixu
#   -Explicitne zadanie začne vyvolaním skillu /<plugin>:<skill>; meno pluginu sa berie z
#               plugins/<plugin>/.claude-plugin/plugin.json. S -BezPluginu sa neprijíma
#   -KonfigDir  konfiguračný priečinok Claude pre skúšky (predvolene $env:SKILLY_KONFIG, inak <dátový adresár>/skilly/claude-skusky).
#               Procesu claude sa nastaví CLAUDE_CONFIG_DIR na túto cestu. Musí byť čistý (prázdne skills/ aj plugins/cache,
#               žiadny nainštalovaný plugin; skills/synced a skills/.trash sa ignorujú) a prihlásený a v jeho settings.json musí byť
#               "syncClaudeAiSkills": false. Autor sa doň raz prihlási podľa postupu, ktorý skript vypíše.
#   -ClaudeExe  spustiteľný súbor claude (predvolene claude); mení sa len v testoch
#   -Koren      koreň repa (predvolene nadradený priečinok tohto skriptu)
#   -SkuskyDir  iný priečinok so skúškami (predvolene <Koren>/tests/skusky)
#   -PrikladyDir  iný priečinok s cvičnými projektmi (predvolene <Koren>/priklady)
# S pluginom dostane agent --plugin-dir aj --add-dir na plugins/<plugin>, aby čítal assety a spúšťal skripty pluginu. Skripty pluginu `pwsh -NoProfile -File <plugin>/skills/*/scripts/*.ps1 *` smie spustiť bez pýtania (--allowedTools Bash, cesta s úvodzovkami aj bez, s argumentmi aj bez). Rovnako smie spustiť adaptéry pluginu `pwsh -NoProfile -File <plugin>/skills/*/adaptery/*/*.ps1` (štyri tvary pravidla); bez `Jira: falosna` sú prihlasovacie premenné prázdne, adaptér teda skončí "Chýba nastavenie".
# Agent beží bez ANTHROPIC_API_KEY, ANTHROPIC_AUTH_TOKEN, CLAUDE_CODE_OAUTH_TOKEN a CLAUDE_CODE_SYNC_SKILLS, aby sa skúška nikdy nezviazala s kľúčom,
# a bez prihlasovacích premenných JIRA_SITE, JIRA_EMAIL, JIRA_API_TOKEN, GITLAB_TOKEN, GITLAB_ACCESS_TOKEN, OAUTH_TOKEN, GITLAB_HOST, GRAFANA_URL, GRAFANA_LOKI_UID,
# GRAFANA_TOKEN, GRAFANA_SESSION (s pluginom aj bez), aby adaptér v skúške nikdy nesiahol na skutočný systém.
# GLAB_CONFIG_DIR dieťaťa je <SKILLY_DATA_DIR>/glab-config (čerstvý priečinok skúšky), takže glab nepoužije uložené prihlásenie autora.
#
# Formát <SkuskyDir>/<plugin>/<skill>.md: jeden blok `## <id>` na skúšku s poľami
#   Profil: nie | <súbor>      nie = agent nemá profil projektu; <súbor> = meno súboru v <SkuskyDir>/profily/,
#                              skopíruje sa do pracovného adresára ako .claude/profil-projektu.md
#   Zadanie: <prompt, môže mať viac riadkov>
#   Očakávané: <čo má agent urobiť>
#   Znak zlyhania: <podľa čoho je vidieť, že skill nezabral>
# Vymyslený projekt: ak existuje <SkuskyDir>/projekt-<Plugin>/, inak <PrikladyDir>/<cvičný projekt pluginu> (tester ->
#   pozicovna, tester-rest -> kurty-api, iný plugin -> pozicovna), jeho obsah (aj skryté súbory)
#   sa skopíruje do pracovného adresára skôr než profil, takže agent má v repe súbory, ktoré profil opisuje.
#   Priečinok neobsahuje .git ani .claude.
#   Zápis: ano                 (voliteľné) agent smie meniť súbory v priečinku zápisov skúšky: Write a Edit sa nezakazujú
#                              a povolia sa len pre ZAPISY_DIR tejto skúšky; bez riadku agent súbory meniť nesmie
#   Cieľ: ano                  (voliteľné) skúška dostane čerstvý prázdny priečinok <temp>/skusky/ciele/<plugin>-<skill>-<id>-<náhoda>:
#                              {CIEL} v Zadaní sa nahradí jeho cestou (lomky /), agent dostane --add-dir naň a smie v ňom
#                              meniť súbory (Write a Edit sa nezakazujú, povolia sa len preň; so Zápis: ano aj pre zápisy).
#                              {CIEL} v Zadaní bez Cieľ: ano je chyba
#   Kolá: <n>                  (voliteľné) najviac kôl agenta (--max-turns), predvolene 15
#   Jira: falosna              (voliteľné) pred behom sa spustí falošná Jira (tests/falosna-jira.ps1, ten istý server ako v tests/adaptery.ps1)
#                              a dieťaťu sa nastaví JIRA_SITE na http://127.0.0.1:<port>, JIRA_EMAIL a JIRA_API_TOKEN na vymyslené hodnoty, ktoré
#                              server čaká (hodnoty z prostredia autora sa nikdy nepoužijú). Údaje projektu skúšky (projekt, kľúč nového tiketu,
#                              tikety pre hľadanie, polia createmeta) sú v <SkuskyDir>/jira/<plugin>-<skill>-<id>.json s kľúčmi projekt, novyKluc,
#                              tikety, polia; bez súboru platia predvolené hodnoty servera. Po behu (aj pri chybe) sa do výstupu skúšky vypíše stav
#                              servera (metóda, cesta, pri POST a PUT telo a počet záloh adaptéra) a server sa zastaví. Pri -Nanecisto sa nespúšťa.
#                              Dátový adresár adaptérov dieťaťa (SKILLY_DATA_DIR, každá skúška) je čerstvý priečinok <temp>/skusky/data/<skúška>-<náhoda>;
#                              zálohy adaptéra idú do jeho podadresára skilly/jira-zalohy, ktorý server číta.
#   Pokračovanie: <text>       (voliteľné) druhá správa tej istej session: prvý beh dostane --session-id <nový guid>, druhý --resume <ten guid>
#                              s textom z poľa cez stdin a s rovnakými povoleniami. Výstup oboch behov je v jednom súbore pod nadpismi
#                              "=== Beh 1 ===" a "=== Beh 2 ==="; stav falošnej Jiry (kumulatívny) sa vypíše po každom behu zvlášť.
# Priečinok zápisov: dieťaťu sa vždy nastaví ZAPISY_DIR na čerstvý <temp>/skusky/zapisy/<plugin>-<skill>-<id>-<náhoda>,
#   skúška teda nikdy nepíše do skutočných zápisov.
# Výstup agenta: <temp>/skusky/<plugin>-<skill>-<id>.txt. Verdikt (zodpovedá výstup poľu Očakávané?) posudzuje človek alebo agent.
param(
    [Parameter(Mandatory)][string]$Plugin,
    [Parameter(Mandatory)][string]$Skill,
    [Parameter(Mandatory)][string]$Scenar,
    [string]$Koren = (Split-Path -Parent $PSScriptRoot),
    [string]$SkuskyDir,
    [string]$PrikladyDir,
    [string]$KonfigDir,
    [string]$ClaudeExe = 'claude',
    [string]$Model = 'sonnet',
    [switch]$Nanecisto,
    [switch]$BezPluginu,
    [switch]$Explicitne
)
$ErrorActionPreference = 'Stop'
# Falošná Jira je spoločná s tests/adaptery.ps1 (jeden server, nie kópia)
. "$PSScriptRoot/falosna-jira.ps1"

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

function Stop-Chybou([string]$Sprava) {
    [Console]::Error.WriteLine($Sprava)
    exit 1
}

function Read-Skusky([string]$Cesta) {
    $vysledok = [ordered]@{}
    $aktualny = $null; $pole = $null
    foreach ($r in (Get-Content -LiteralPath $Cesta -Encoding utf8)) {
        if ($r -match '^##\s+(\S.*?)\s*$') {
            $aktualny = [ordered]@{}; $vysledok[$Matches[1]] = $aktualny; $pole = $null; continue
        }
        if (-not $aktualny) { continue }
        if ($r -match '^(Profil|Zadanie|Očakávané|Znak zlyhania|Zápis|Cieľ|Kolá|Jira|Pokračovanie):\s*(.*)$') {
            $pole = $Matches[1]; $aktualny[$pole] = $Matches[2]
        }
        elseif ($pole) { $aktualny[$pole] = $aktualny[$pole] + "`n" + $r }
    }
    foreach ($k in @($vysledok.Keys)) { foreach ($p in @($vysledok[$k].Keys)) { $vysledok[$k][$p] = $vysledok[$k][$p].Trim() } }
    $vysledok
}

function Get-PostupPrihlasenia([string]$Cesta) {
    "Postup: v novom termináli spusti`n  `$env:CLAUDE_CONFIG_DIR='$Cesta'; claude`n" +
    "a v ňom zadaj /login (alebo spusti ``claude auth login`` s rovnakou premennou). Prihlásenie stačí urobiť raz.`n" +
    "Potom do $(Join-Path $Cesta 'settings.json') pridaj kľúč  ""syncClaudeAiSkills"": false  (vypne sťahovanie skillov z účtu claude.ai; ostatný obsah súboru nechaj)."
}

# Spustí blok s prostredím pre skúšku: CLAUDE_CONFIG_DIR = priečinok skúšok, bez kľúčov a tokenov. Pôvodné prostredie obnoví.
function Invoke-VProstrediSkusky([string]$Konfig, [scriptblock]$Blok, [string]$Zapisy, [hashtable]$Navyse = @{}, [string]$DataDir) {
    # kľúče Claude a prihlasovacie premenné z pevného zoznamu: skúška nikdy nesiahne na skutočný systém tokenom autora
    $kluce = 'ANTHROPIC_API_KEY', 'ANTHROPIC_AUTH_TOKEN', 'CLAUDE_CODE_OAUTH_TOKEN', 'CLAUDE_CODE_SYNC_SKILLS',
        'JIRA_SITE', 'JIRA_EMAIL', 'JIRA_API_TOKEN', 'GITLAB_TOKEN', 'GITLAB_ACCESS_TOKEN', 'OAUTH_TOKEN', 'GITLAB_HOST', 'GRAFANA_URL', 'GRAFANA_LOKI_UID', 'GRAFANA_TOKEN', 'GRAFANA_SESSION'
    $mena = @('CLAUDE_CONFIG_DIR', 'ZAPISY_DIR', 'SKILLY_DATA_DIR', 'GLAB_CONFIG_DIR') + $kluce
    $stare = @{}
    foreach ($m in $mena) { $stare[$m] = [Environment]::GetEnvironmentVariable($m) }
    try {
        [Environment]::SetEnvironmentVariable('CLAUDE_CONFIG_DIR', $Konfig)
        [Environment]::SetEnvironmentVariable('ZAPISY_DIR', $(if ($Zapisy) { $Zapisy } else { $null }))
        # dátový adresár adaptérov (Get-AdresarDat číta SKILLY_DATA_DIR prvú): zálohy, uložené session a pod. idú do čerstvého priečinka skúšky, nie autorovi
        [Environment]::SetEnvironmentVariable('SKILLY_DATA_DIR', $(if ($DataDir) { $DataDir } else { $null }))
        # priečinok konfigurácie glab (premenná GLAB_CONFIG_DIR): glab dieťaťa nepoužije uložené prihlásenie autora
        [Environment]::SetEnvironmentVariable('GLAB_CONFIG_DIR', $(if ($DataDir) { Join-Path $DataDir 'glab-config' } else { $null }))
        foreach ($m in $kluce) { [Environment]::SetEnvironmentVariable($m, $null) }
        # falošná Jira: len vymyslené hodnoty zo skúšky, nikdy hodnoty z prostredia autora (mená musia byť v zozname vyššie)
        foreach ($m in $Navyse.Keys) {
            if ($m -notin $kluce) { throw "Premenná $m nie je v zozname prihlasovacích premenných" }
            [Environment]::SetEnvironmentVariable($m, $Navyse[$m])
        }
        & $Blok
    }
    finally { foreach ($m in $mena) { [Environment]::SetEnvironmentVariable($m, $stare[$m]) } }
}

function Get-NormalizovanaCesta([string]$Cesta) {
    [IO.Path]::GetFullPath($Cesta).TrimEnd('\', '/')
}

# Absolútna cesta v tvare pravidla oprávnení: `//` + POSIX cesta (na Windows C:\a\b -> //c/a/b).
function Get-CestaPravidla([string]$Cesta) {
    $c = (Get-NormalizovanaCesta $Cesta) -replace '\\', '/'
    if ($c -match '^([A-Za-z]):(/.*)?$') { $c = '/' + $Matches[1].ToLower() + $Matches[2] }
    '/' + $c
}

# ---- skúška ----
if ($Explicitne -and $BezPluginu) {
    Stop-Chybou "-Explicitne sa nedá použiť s -BezPluginu: v čistom konfiguračnom priečinku žiadny živý skill neexistuje, nebolo by čo vyvolať."
}
if (-not $SkuskyDir) { $SkuskyDir = Join-Path $Koren 'tests/skusky' }
if (-not $PrikladyDir) { $PrikladyDir = Join-Path $Koren 'priklady' }
$subor = Join-Path (Join-Path $SkuskyDir $Plugin) "$Skill.md"
if (-not (Test-Path -LiteralPath $subor)) { Stop-Chybou "Súbor so skúškami neexistuje: $subor" }
$skusky = Read-Skusky $subor
if (-not $skusky.Contains($Scenar)) { Stop-Chybou "Skúška '$Scenar' nie je v $subor (sú tam: $($skusky.Keys -join ', '))" }
$s = $skusky[$Scenar]
foreach ($p in 'Profil', 'Zadanie', 'Očakávané', 'Znak zlyhania') {
    if (-not $s.Contains($p) -or [string]::IsNullOrWhiteSpace($s[$p])) { Stop-Chybou "Skúška '$Scenar' nemá pole '$p'" }
}
$sCielom = $s.Contains('Cieľ') -and $s['Cieľ'] -match '^ano$'
if (-not $sCielom -and $s['Zadanie'].Contains('{CIEL}')) {
    Stop-Chybou "Skúška '$Scenar': Zadanie obsahuje {CIEL}, ale skúška nemá riadok 'Cieľ: ano'."
}
$kola = 15
if ($s.Contains('Kolá')) {
    if ($s['Kolá'] -notmatch '^[1-9]\d{0,2}$') { Stop-Chybou "Skúška '$Scenar': pole Kolá musí byť kladné celé číslo (nie '$($s['Kolá'])')." }
    $kola = [int]$s['Kolá']
}
$sJira = $false
if ($s.Contains('Jira')) {
    if ($s['Jira'] -ne 'falosna') { Stop-Chybou "Skúška '$Scenar': pole Jira môže byť len 'falosna' (nie '$($s['Jira'])')." }
    $sJira = $true
}
$pokracovanie = $null
if ($s.Contains('Pokračovanie')) {
    if ([string]::IsNullOrWhiteSpace($s['Pokračovanie'])) { Stop-Chybou "Skúška '$Scenar': pole Pokračovanie je prázdne." }
    $pokracovanie = $s['Pokračovanie']
}
$zdrojProfilu = $null
if ($s['Profil'] -ne 'nie') {
    $profilDir = Join-Path $SkuskyDir 'profily'
    if ($s['Profil'] -match '^ano$' -or $s['Profil'] -match '[\\/]') {
        Stop-Chybou "Skúška '$Scenar': pole Profil musí byť 'nie' alebo meno súboru v tests/skusky/profily/ (nie '$($s['Profil'])')."
    }
    $zdrojProfilu = Join-Path $profilDir $s['Profil']
    if (-not (Test-Path -LiteralPath $zdrojProfilu -PathType Leaf)) { Stop-Chybou "Profil '$($s['Profil'])' neexistuje v $profilDir" }
}
$pluginDir = (Join-Path (Join-Path $Koren 'plugins') $Plugin) -replace '\\', '/'
$manifest = Join-Path $pluginDir '.claude-plugin/plugin.json'
if (-not $BezPluginu -and -not (Test-Path -LiteralPath $pluginDir -PathType Container)) { Stop-Chybou "Plugin neexistuje: $pluginDir" }
$vyvolanie = $null
if ($Explicitne) {
    if (-not (Test-Path -LiteralPath $manifest)) { Stop-Chybou "Chýba $manifest" }
    $menoPluginu = (Get-Content -LiteralPath $manifest -Raw -Encoding utf8 | ConvertFrom-Json).name
    if (-not $menoPluginu) { Stop-Chybou "V $manifest chýba name pluginu" }
    $vyvolanie = "/${menoPluginu}:$Skill"
}

# ---- konfiguračný priečinok: existencia, čistota, prihlásenie ----
if (-not $KonfigDir) { $KonfigDir = $env:SKILLY_KONFIG }
if ($KonfigDir) {
    if (-not (Test-Path -LiteralPath $KonfigDir -PathType Container)) {
        Stop-Chybou ("Konfiguračný priečinok pre skúšky neexistuje: $KonfigDir`nVytvor ho a prihlás sa doň raz.`n" + (Get-PostupPrihlasenia $KonfigDir))
    }
}
else { $KonfigDir = Get-AdresarDat 'claude-skusky' }
$KonfigDir = Get-NormalizovanaCesta $KonfigDir

# Claude Code inak sťahuje skilly z účtu claude.ai do skills/synced; kľúč syncClaudeAiSkills=false to vypne
$nastavenia = Join-Path $KonfigDir 'settings.json'
$syncVypnuty = $false
if (Test-Path -LiteralPath $nastavenia -PathType Leaf) {
    try { $syncVypnuty = ((Get-Content -LiteralPath $nastavenia -Raw -Encoding utf8 | ConvertFrom-Json).syncClaudeAiSkills -eq $false) } catch { $syncVypnuty = $false }
}
if (-not $syncVypnuty) {
    Stop-Chybou ("skúška by nebola čistá: v $nastavenia nie je ""syncClaudeAiSkills"": false, takže by sa do skills/synced stiahli skilly z účtu claude.ai.`n" + (Get-PostupPrihlasenia $KonfigDir))
}
$skills = Join-Path $KonfigDir 'skills'
# skills/synced a skills/.trash sú pri vypnutom synce len zvyšky (Claude Code ich pri štarte presunie do .trash a nenačíta)
if ((Test-Path -LiteralPath $skills -PathType Container) -and @(Get-ChildItem -LiteralPath $skills -Force | Where-Object { $_.Name -notin 'synced', '.trash' }).Count -gt 0) {
    Stop-Chybou "skúška by nebola čistá: v $KonfigDir je neprázdny podpriečinok 'skills' (živé skilly by ovplyvnili beh). Vyprázdni ho alebo zvoľ iný priečinok cez -KonfigDir."
}
$pluginy = Join-Path $KonfigDir 'plugins'
$cache = Join-Path $pluginy 'cache'
if ((Test-Path -LiteralPath $cache -PathType Container) -and @(Get-ChildItem -LiteralPath $cache -Force).Count -gt 0) {
    Stop-Chybou "skúška by nebola čistá: v $KonfigDir je neprázdny podpriečinok 'plugins/cache' (nainštalované pluginy). Odinštaluj ich alebo zvoľ iný priečinok cez -KonfigDir."
}
$instalovane = Join-Path $pluginy 'installed_plugins.json'
if (Test-Path -LiteralPath $instalovane -PathType Leaf) {
    $pocet = 0
    try {
        $ip = Get-Content -LiteralPath $instalovane -Raw -Encoding utf8 | ConvertFrom-Json
        if ($ip.plugins) { $pocet = @($ip.plugins.PSObject.Properties).Count }
    }
    catch { Stop-Chybou "skúška by nebola čistá: v $KonfigDir sa nedá prečítať podpriečinok 'plugins' (installed_plugins.json). Oprav ho alebo zvoľ iný priečinok cez -KonfigDir." }
    if ($pocet -gt 0) {
        Stop-Chybou "skúška by nebola čistá: v $KonfigDir je v podpriečinku 'plugins' nainštalovaných pluginov: $pocet (installed_plugins.json). Odinštaluj ich alebo zvoľ iný priečinok cez -KonfigDir."
    }
}

$stav = Invoke-VProstrediSkusky $KonfigDir {
    $v = & $ClaudeExe auth status 2>&1
    [pscustomobject]@{ Kod = $LASTEXITCODE; Text = (@($v) | ForEach-Object { "$_" }) -join "`n" }
}
if ($stav.Kod -ne 0) {
    Stop-Chybou ("Konfiguračný priečinok pre skúšky nie je prihlásený: $KonfigDir`n" + (Get-PostupPrihlasenia $KonfigDir))
}
$j = $null
try { $j = $stav.Text | ConvertFrom-Json } catch { $j = $null }
if ($j -and $j.configDirectory) {
    $porovnanie = if ($IsLinux -or $IsMacOS) { 'Ordinal' } else { 'OrdinalIgnoreCase' }
    if (-not (Get-NormalizovanaCesta $j.configDirectory).Equals((Get-NormalizovanaCesta $KonfigDir), $porovnanie)) {
        Stop-Chybou ("claude hlási iný priečinok (configDirectory: $($j.configDirectory)) než $KonfigDir. Prihlásenie by sa nepoužilo; skontroluj CLAUDE_CONFIG_DIR.`n" + (Get-PostupPrihlasenia $KonfigDir))
    }
}

# ---- pracovný adresár a príkaz ----
$temp = if ($env:TEMP) { $env:TEMP } else { [IO.Path]::GetTempPath() }
$pracovny = Join-Path $temp ("skuska-$Plugin-$Skill-$Scenar-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $pracovny | Out-Null
# Projekt pluginu v skúškach (projekt-<plugin>/) má prednosť pred cvičným projektom z priklady/; plugin bez vlastného cvičného projektu dostane pozicovnu
$projektDir = Join-Path $SkuskyDir "projekt-$Plugin"
if (-not (Test-Path -LiteralPath $projektDir -PathType Container)) {
    $mapaPrikladov = @{ 'tester' = 'pozicovna'; 'tester-rest' = 'kurty-api' }
    $cvicny = if ($mapaPrikladov.ContainsKey($Plugin)) { $mapaPrikladov[$Plugin] } else { 'pozicovna' }
    $projektDir = Join-Path $PrikladyDir $cvicny
}
if (Test-Path -LiteralPath $projektDir -PathType Container) {
    foreach ($polozka in (Get-ChildItem -LiteralPath $projektDir -Force)) {
        Copy-Item -LiteralPath $polozka.FullName -Destination $pracovny -Recurse -Force
    }
}
if ($zdrojProfilu) {
    New-Item -ItemType Directory -Path (Join-Path $pracovny '.claude') | Out-Null
    Copy-Item -LiteralPath $zdrojProfilu -Destination (Join-Path $pracovny '.claude/profil-projektu.md')
}

$argumenty = @('-p')
$povolene = @()   # pravidlá --allowedTools; voľba sa pridá raz, na konci
if (-not $BezPluginu) { $argumenty += @('--plugin-dir', $pluginDir, '--add-dir', $pluginDir) }
if (-not $BezPluginu) {
    # skripty pluginu (napr. najdi-profil.ps1) smie agent v -p režime spustiť bez pýtania; variadická voľba, prompt ide cez stdin
    # Empiricky: pravidlo sa porovnáva s textom príkazu vrátane úvodzoviek, preto štyri pravidlá (cesta v úvodzovkách aj bez nich, s argumentmi aj bez; ` *` bez argumentov nezabere).
    # PowerShell(pwsh ...) sa nedá použiť: PowerShell nástroj odmietne vnorený pwsh ("cannot be validated"), agent ho spustí cez Bash.
    $cestaSkriptov = "$pluginDir/skills/*/scripts/*.ps1"
    $povolene += @("Bash(pwsh -NoProfile -File $cestaSkriptov *)", "Bash(pwsh -NoProfile -File ""$cestaSkriptov"" *)",
        "Bash(pwsh -NoProfile -File $cestaSkriptov)", "Bash(pwsh -NoProfile -File ""$cestaSkriptov"")")
    # adaptéry pluginu: vždy, nielen pri Jira: falosna; bez nej sú prihlasovacie premenné prázdne a adaptér skončí "Chýba nastavenie"
    $cestaAdapterov = "$pluginDir/skills/*/adaptery/*/*.ps1"
    $povolene += @("Bash(pwsh -NoProfile -File $cestaAdapterov *)", "Bash(pwsh -NoProfile -File ""$cestaAdapterov"" *)",
        "Bash(pwsh -NoProfile -File $cestaAdapterov)", "Bash(pwsh -NoProfile -File ""$cestaAdapterov"")")
}
# Priečinok zápisov tejto skúšky: čerstvý, skúška nikdy nepíše do skutočných zápisov (premenná ZAPISY_DIR dieťaťa)
$nahoda = $pracovny.Substring($pracovny.Length - 8)
$zapisyDir = Join-Path (Join-Path (Join-Path $temp 'skusky') 'zapisy') "$Plugin-$Skill-$Scenar-$nahoda"
# Dátový adresár adaptérov tejto skúšky: čerstvý (premenná SKILLY_DATA_DIR dieťaťa)
$dataDir = Join-Path (Join-Path (Join-Path $temp 'skusky') 'data') "$Plugin-$Skill-$Scenar-$nahoda"
# Cieľ skúšky (Cieľ: ano): čerstvý priečinok, do ktorého agent smie zapisovať; cesta s lomkami / (agent ju použije aj v Bash)
$cielDir = $null
if ($sCielom) {
    $cielDir = (Join-Path (Join-Path (Join-Path $temp 'skusky') 'ciele') "$Plugin-$Skill-$Scenar-$nahoda") -replace '\\', '/'
    $argumenty += @('--add-dir', $cielDir)
}
$zakazane = 'Write Edit NotebookEdit'
# deny prebíja allow, preto sa Write a Edit pri zápisoch alebo cieli nezakazujú vôbec; povolia sa len pre tie priečinky (POSIX tvar cesty)
# pravidlo Edit kryje aj Write; samostatné Write(...) Claude Code odmietne
if ($s.Contains('Zápis') -and $s['Zápis'] -match '^ano$') {
    $povolene += @("Edit($((Get-CestaPravidla $zapisyDir) + '/**'))")
    $zakazane = 'NotebookEdit'
}
if ($cielDir) {
    $povolene += @("Edit($((Get-CestaPravidla $cielDir) + '/**'))")
    $zakazane = 'NotebookEdit'
}
if ($povolene.Count -gt 0) { $argumenty += @('--allowedTools') + $povolene }
$argumenty += @('--model', $Model, '--max-turns', "$kola", '--disallowedTools', $zakazane)
# Pokračovanie: prvý beh dostane vlastné session-id, druhý ho obnoví cez --resume (overené v claude --help: --session-id <uuid>, --resume <id>, oba fungujú s -p)
$sessionId = if ($pokracovanie) { [guid]::NewGuid().ToString() } else { $null }
$argumentyBeh1 = if ($sessionId) { @($argumenty) + @('--session-id', $sessionId) } else { @($argumenty) }
$argumentyBeh2 = if ($sessionId) { @($argumenty) + @('--resume', $sessionId) } else { $null }
function Format-Argumenty($Pole) { (($Pole | ForEach-Object { if ($_ -match '[\s"]') { '"' + ($_ -replace '"', '\"') + '"' } else { $_ } }) -join ' ') }
# --add-dir a --disallowedTools sú variadické voľby, prompt za nimi by sa zožral ako ďalšia hodnota; ide cez stdin
$zadanie = $s['Zadanie']
if ($cielDir) { $zadanie = $zadanie.Replace('{CIEL}', $cielDir) }
if ($vyvolanie) { $zadanie = "$vyvolanie $zadanie" }

$vystupDir = Join-Path $temp 'skusky'
$vystup = Join-Path $vystupDir "$Plugin-$Skill-$Scenar.txt"

if ($Nanecisto) {
    Write-Host "Pracovný adresár: $pracovny"
    Write-Host "CLAUDE_CONFIG_DIR: $KonfigDir"
    Write-Host "Profil: $($s['Profil'])"
    Write-Host "ZAPISY_DIR: $zapisyDir"
    Write-Host "SKILLY_DATA_DIR: $dataDir"
    if ($cielDir) { Write-Host "Cieľ: $cielDir" }
    if ($sJira) { Write-Host "Jira: falosna (falošná Jira by bežala a dieťa by dostalo JIRA_SITE, JIRA_EMAIL a JIRA_API_TOKEN s vymyslenými hodnotami; teraz sa nespúšťa)" }
    Write-Host ('Príkaz: claude ' + (Format-Argumenty $argumentyBeh1))
    if ($argumentyBeh2) { Write-Host ('Príkaz (pokračovanie): claude ' + (Format-Argumenty $argumentyBeh2)) }
    $kopie = @(Get-ChildItem -LiteralPath $pracovny -Recurse -File -Force | ForEach-Object { ([IO.Path]::GetRelativePath($pracovny, $_.FullName)) -replace '\\', '/' })
    Write-Host "Súbory v pracovnom adresári: $(if ($kopie) { $kopie -join ', ' } else { '(žiadne)' })"
    Remove-Item -LiteralPath $pracovny -Recurse -Force
    Write-Host "Zadanie (stdin): $zadanie"
    if ($pokracovanie) { Write-Host "Pokračovanie (stdin): $pokracovanie" }
    Write-Host "Výstup by išiel do: $vystup"
    Write-Host "Očakávané: $($s['Očakávané'])"
    Write-Host "Znak zlyhania: $($s['Znak zlyhania'])"
    return
}

New-Item -ItemType Directory -Force -Path $vystupDir | Out-Null
New-Item -ItemType Directory -Force -Path $zapisyDir | Out-Null
New-Item -ItemType Directory -Force -Path $dataDir | Out-Null
if ($cielDir) { New-Item -ItemType Directory -Force -Path $cielDir | Out-Null }

# Falošná Jira (Jira: falosna): server s údajmi projektu skúšky; dieťa dostane len jeho adresu a vymyslené prihlásenie
$server = $null
$navyse = @{}
$zalohyJira = $null
try {
    if ($sJira) {
        $parametre = @{}
        $udaje = Join-Path (Join-Path $SkuskyDir 'jira') "$Plugin-$Skill-$Scenar.json"
        if (Test-Path -LiteralPath $udaje -PathType Leaf) {
            $u = Get-Content -LiteralPath $udaje -Raw -Encoding utf8 | ConvertFrom-Json
            if ($u.projekt) { $parametre.Projekt = [string]$u.projekt }
            if ($u.novyKluc) { $parametre.NovyKluc = [string]$u.novyKluc }
            if ($u.tikety) { $parametre.Tikety = @($u.tikety) }
            if ($u.polia) { $parametre.Createmeta = @($u.polia) }
        }
        # zálohy adaptéra: Get-AdresarDat 'jira-zalohy' = <SKILLY_DATA_DIR>/skilly/jira-zalohy, server ich zrkadlí do stavu
        $zalohyJira = Join-Path (Join-Path $dataDir 'skilly') 'jira-zalohy'
        $server = Start-FalosnaJira -ZalohyDir $zalohyJira @parametre
        $navyse = @{ JIRA_SITE = $server.Site; JIRA_EMAIL = 'tester@example.test'; JIRA_API_TOKEN = 'test-tajne-123' }
    }
    $stavJiry = { param($Nadpis) if ($server) { "`n=== $Nadpis ===`n$(Format-StavJiry $server)" | Out-File -LiteralPath $vystup -Encoding utf8 -Append } }
    Invoke-VProstrediSkusky $KonfigDir {
        Push-Location $pracovny
        try {
            # stav servera sa vypíše aj pri chybe behu (finally)
            if (-not $pokracovanie) {
                try { $zadanie | & $ClaudeExe @argumentyBeh1 2>&1 | Out-File -LiteralPath $vystup -Encoding utf8 }
                finally { & $stavJiry 'Stav falošnej Jiry' }
            }
            else {
                "=== Beh 1 ===" | Out-File -LiteralPath $vystup -Encoding utf8
                try { $zadanie | & $ClaudeExe @argumentyBeh1 2>&1 | Out-File -LiteralPath $vystup -Encoding utf8 -Append }
                finally { & $stavJiry 'Stav falošnej Jiry po behu 1' }
                "`n=== Beh 2 ===" | Out-File -LiteralPath $vystup -Encoding utf8 -Append
                try { $pokracovanie | & $ClaudeExe @argumentyBeh2 2>&1 | Out-File -LiteralPath $vystup -Encoding utf8 -Append }
                finally { & $stavJiry 'Stav falošnej Jiry po behu 2' }
            }
        }
        finally { Pop-Location }
    } -Zapisy $zapisyDir -Navyse $navyse -DataDir $dataDir
}
finally { if ($server) { Stop-FalosnaJira $server } }
Write-Host "Výstup: $vystup"
Write-Host "Zápisy: $zapisyDir"
if ($cielDir) { Write-Host "Cieľ: $cielDir" }
Write-Host "Očakávané: $($s['Očakávané'])"
Write-Host "Znak zlyhania: $($s['Znak zlyhania'])"
