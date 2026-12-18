# Falošný Jira server pre testy a skúšky. Dot-sourcuje ho tests/adaptery.ps1 aj tests/scenar.ps1 (jeden server, nie kópie).
# Skutočná Jira sa nevolá nikdy: server počúva len na 127.0.0.1 a prijíma len vymyslený e-mail a token.
#
# Start-FalosnaJira [-ZalohyDir <priečinok záloh adaptéra>] [-Projekt SHOP] [-NovyKluc SHOP-99] [-Tikety <pole>] [-Createmeta <pole polí>]
#   -Projekt    kľúč projektu (cesty createmeta a GET/PUT tiketu); predvolene SHOP
#   -NovyKluc   kľúč, ktorý server vráti po založení tiketu (POST /rest/api/2/issue); predvolene SHOP-99
#   -Tikety     tikety, ktoré vráti hľadanie (POST /rest/api/3/search/jql) a čítanie podľa kľúča; pole hashtabuliek/objektov
#               s kľúčmi key, summary, status, resolution, type, priority, component, updated, description. Server JQL nevyhodnocuje:
#               hľadanie vráti vždy všetky. Predvolene jeden tiket SHOP-7.
#   -Createmeta pole polí pre createmeta typu Bug (fieldId, name, required, allowedValues); predvolene summary, priority, labels
# Autentifikácia: Basic s e-mailom tester@example.test a tokenom test-tajne-123, inak 401; cesta *DENY-1 -> 403;
# cesta *ECHO-1 -> 500 s telom, ktoré vráti hlavičku Authorization aj token. Server drží jeden popis v pamäti,
# zapisuje si každú požiadavku (aj to, či v čase PUT/POST už existovala záloha) a vydá ich na /__stav.
# Založenie (POST /rest/api/2/issue) server odmietne s 400 a telom {"errors":{"<pole>":"<názov> is required."}}, ak v tele chýba
# niektoré pole s required = true z createmeta (rovnako ako skutočná Jira: povinné pole sa nedá doplniť až po založení).
# Popis obsahujúci PREPISAT si server pri zápise pozmení (Jira prepíše markup).
function Start-FalosnaJira {
    param(
        [string]$ZalohyDir,
        [string]$Projekt = 'SHOP',
        [string]$NovyKluc = 'SHOP-99',
        $Tikety = @(@{ key = 'SHOP-7'; summary = 'Chyba pri ukladani'; status = 'Open'; type = 'Bug'; priority = 'Major'; component = 'Core'; updated = '2026-11-20T10:00:00.000+0100' }),
        $Createmeta = @(@{ fieldId = 'summary'; name = 'Summary'; required = $true }
            @{ fieldId = 'priority'; name = 'Priority'; required = $true; allowedValues = @(@{ name = 'Major' }, @{ name = 'Minor' }) }
            @{ fieldId = 'labels'; name = 'Labels'; required = $false })
    )
    $tcp = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0); $tcp.Start()
    $port = $tcp.LocalEndpoint.Port; $tcp.Stop()
    # parametre idú do úlohy ako JSON text (spoľahlivejšie než serializované objekty)
    $tiketyJson = ConvertTo-Json -InputObject @($Tikety) -Depth 6 -Compress
    $metaJson = ConvertTo-Json -InputObject @{ fields = @($Createmeta) } -Depth 8 -Compress
    $job = Start-Job -ArgumentList $port, 'test-tajne-123', 'tester@example.test', $ZalohyDir, $Projekt, $NovyKluc, $tiketyJson, $metaJson -ScriptBlock {
        param($p, $token, $email, $zdir, $proj, $novyKluc, $tiketyJson, $metaJson)
        $tikety = @($tiketyJson | ConvertFrom-Json)
        $l = [Net.HttpListener]::new(); $l.Prefixes.Add("http://127.0.0.1:$p/"); $l.Start()
        $ocakAuth = 'Basic ' + [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("${email}:${token}"))
        $popis = "stary popis`nriadok 2"; $nazov = 'Povodny nazov'; $updated = '2026-11-20T10:00:00.000+0000'; $log = @(); $koniec = $false
        $kluc1 = "$proj-1"
        $issue = {
            @{ key = $kluc1; fields = @{ summary = $nazov; status = @{ name = 'Open' }; resolution = $null; issuetype = @{ name = 'Bug' }
                priority = @{ name = 'Major' }; components = @(@{ name = 'Core' }); description = $popis; issuelinks = @()
                assignee = $null; labels = @(); updated = $updated
                comment = @{ comments = @(@{ id = '5'; body = 'komentar jedna'; created = '2026-11-19T09:00:00.000+0000' }, @{ id = '7'; body = 'komentar posledny'; created = '2026-11-19T10:00:00.000+0000' }) } } }
        }
        # tiket zo zoznamu Tikety v tvare odpovede Jiry (polia hľadania aj čítania)
        $tiket = {
            param($t)
            $pole = @{ summary = $t.summary; status = @{ name = $(if ($t.status) { $t.status } else { 'Open' }) }
                resolution = $(if ($t.resolution) { @{ name = $t.resolution } } else { $null })
                issuetype = @{ name = $(if ($t.type) { $t.type } else { 'Bug' }) }; priority = @{ name = $(if ($t.priority) { $t.priority } else { 'Major' }) }
                components = @(@{ name = $(if ($t.component) { $t.component } else { 'Core' }) }); updated = $(if ($t.updated) { $t.updated } else { '2026-11-20T10:00:00.000+0100' })
                description = [string]$t.description; issuelinks = @(); assignee = $null; labels = @()
                comment = @{ comments = @() } }
            @{ key = $t.key; fields = $pole }
        }
        while ($l.IsListening) {
            $c = $l.GetContext()
            $cesta = $c.Request.Url.AbsolutePath; $met = $c.Request.HttpMethod
            $surove = [IO.StreamReader]::new($c.Request.InputStream, [Text.Encoding]::UTF8).ReadToEnd()
            $auth = $c.Request.Headers['Authorization']
            $kod = 200
            if ($cesta -eq '/__stav') { $telo = ConvertTo-Json -InputObject @($log) -Depth 6 -Compress }
            elseif ($cesta -eq '/__stop') { $telo = '{}'; $koniec = $true }
            else {
                $zal = if ($zdir -and (Test-Path -LiteralPath $zdir)) { @(Get-ChildItem -LiteralPath $zdir -Filter '*.json').Count } else { 0 }
                $log += @{ met = $met; cesta = $cesta; zalohy = $zal; telo = $surove }
                $kk = ($cesta -split '/')[-1]
                $zoznam = @($tikety | Where-Object { $_.key -eq $kk } | Select-Object -First 1)
                if ($auth -ne $ocakAuth) { $kod = 401; $telo = '{"errorMessages":["Unauthorized"]}' }
                elseif ($cesta -like '*DENY-1') { $kod = 403; $telo = '{"errorMessages":["Forbidden"]}' }
                elseif ($cesta -like '*ECHO-1') { $kod = 500; $telo = '{"errorMessages":["chyba servera, Authorization: ' + $auth + ' token=' + $token + '"]}' }
                elseif ($cesta -like '*/rest/api/3/search/jql') {
                    $telo = ConvertTo-Json -Depth 8 -Compress -InputObject @{ isLast = $true; issues = @($tikety | ForEach-Object { & $tiket $_ }) }
                }
                elseif ($cesta -like '*/rest/api/2/myself') { $telo = '{"accountId":"abc","displayName":"tester"}' }
                elseif ($cesta -like "*/rest/api/3/issue/createmeta/$proj/issuetypes") { $telo = '{"issueTypes":[{"id":"10","name":"Bug"},{"id":"11","name":"Task"}]}' }
                elseif ($cesta -like "*/rest/api/3/issue/createmeta/$proj/issuetypes/10") { $telo = $metaJson }
                elseif ($met -eq 'GET' -and $cesta -like "*/rest/api/2/issue/$proj-*/comment/*") { $telo = '{"id":"6","body":"komentar dva"}' }
                elseif ($met -eq 'GET' -and $zoznam.Count -and $zoznam[0] -and $cesta -like '*/rest/api/2/issue/*') { $telo = ConvertTo-Json -Depth 8 -Compress -InputObject (& $tiket $zoznam[0]) }
                elseif ($met -eq 'GET' -and $cesta -like "*/rest/api/2/issue/$proj-*") { $telo = ConvertTo-Json -Depth 8 -Compress -InputObject (& $issue) }
                elseif ($met -eq 'PUT' -and $cesta -like "*/rest/api/2/issue/$proj-*") {
                    $d = ($surove | ConvertFrom-Json).fields.description
                    if ($null -ne $d) { $popis = if ($d -match 'PREPISAT') { "$d [prepisane Jirou]" } else { $d } }
                    $sm = ($surove | ConvertFrom-Json).fields.summary; if ($sm) { $nazov = $sm }
                    $updated = '2026-11-20T11:00:00.000+0000'; $kod = 204; $telo = ''
                }
                elseif ($met -eq 'POST' -and $cesta -like "*/rest/api/2/issue/$proj-*/comment") { $kod = 201; $telo = '{"id":"6","body":"komentar dva"}' }
                elseif ($met -eq 'POST' -and $cesta -like '*/rest/api/2/issue') {
                    $nf = ($surove | ConvertFrom-Json).fields
                    # ako skutočná Jira: povinné pole z createmeta, ktoré v tele chýba (alebo je prázdne), založenie odmietne (400 {"errors":{"<pole>":"… is required."}})
                    $chyby = [ordered]@{}
                    foreach ($m in @(($metaJson | ConvertFrom-Json).fields | Where-Object { $_.required })) {
                        $h = if ($nf) { $nf.PSObject.Properties[$m.fieldId] } else { $null }
                        if (-not $h -or $null -eq $h.Value -or ($h.Value -is [string] -and -not $h.Value) -or ($h.Value -is [array] -and $h.Value.Count -eq 0)) { $chyby[$m.fieldId] = "$($m.name) is required." }
                    }
                    if ($chyby.Count) {
                        $kod = 400; $telo = ConvertTo-Json -Compress -InputObject @{ errorMessages = @(); errors = $chyby }
                    }
                    else {
                        $popis = $nf.description; $nazov = $nf.summary; $kod = 201
                        $telo = ConvertTo-Json -Compress -InputObject @{ key = $novyKluc }
                        # po založení čítanie nového kľúča vráti práve založený tiket
                        $kluc1 = $novyKluc
                    }
                }
                else { $kod = 404; $telo = '{"errorMessages":["nenajdene"]}' }
            }
            $b = [Text.Encoding]::UTF8.GetBytes($telo)
            $c.Response.StatusCode = $kod; $c.Response.ContentType = 'application/json; charset=utf-8'
            if ($b.Length) { $c.Response.OutputStream.Write($b, 0, $b.Length) }
            $c.Response.Close()
            if ($koniec) { $l.Stop() }
        }
    }
    for ($i = 0; $i -lt 50; $i++) {
        try { $t = [Net.Sockets.TcpClient]::new('127.0.0.1', $port); $t.Close(); break } catch { Start-Sleep -Milliseconds 100 }
    }
    [pscustomobject]@{ Port = $port; Job = $job; Site = "http://127.0.0.1:$port" }
}

# Zastaví server požiadavkou /__stop (Stop-Job na úlohe blokovanej v GetContext môže visieť).
function Stop-FalosnaJira($Server) {
    try { [void](Invoke-RestMethod -Uri "$($Server.Site)/__stop" -TimeoutSec 5) } catch { }
    [void](Wait-Job $Server.Job -Timeout 5)
    Remove-Job $Server.Job -Force -ErrorAction SilentlyContinue
}

function Get-StavJiry($Server) { @(Invoke-RestMethod -Uri "$($Server.Site)/__stav") }

# Čitateľný stav: jeden riadok na požiadavku (metóda, cesta, pri POST a PUT aj telo). Hlavičky ani token sa nevypisujú.
function Format-StavJiry($Server) {
    # Invoke-RestMethod môže vrátiť pole ako jeden objekt: rozbal ho na jednotlivé požiadavky
    $riadky = foreach ($z in @(@(Get-StavJiry $Server) | ForEach-Object { $_ })) {
        if (-not $z) { continue }
        $r = "$($z.met) $($z.cesta)"
        if ($z.met -in 'POST', 'PUT') { $r += "  telo: $((([string]$z.telo) -replace '\s+', ' ').Trim())  [záloh adaptéra v čase zápisu: $($z.zalohy)]" }
        $r
    }
    if ($riadky) { $riadky -join "`n" } else { '(žiadne požiadavky)' }
}
