# Pomocné funkcie pre testy. Použitie: . "$PSScriptRoot/pomoc.ps1"
$script:Zlyhania = 0

function Assert-Rovna {
    param($Ocakavane, $Skutocne, [string]$Popis)
    if ("$Ocakavane" -ceq "$Skutocne") { Write-Host "OK $Popis" }
    else { Write-Host "CHYBA ${Popis}: očakávané '$Ocakavane', skutočné '$Skutocne'"; $script:Zlyhania++ }
}

function Assert-Obsahuje {
    param([string]$Text, [string]$Vzor, [string]$Popis)
    if ($Text -match $Vzor) { Write-Host "OK $Popis" }
    else { Write-Host "CHYBA ${Popis}: vzor '$Vzor' sa v texte nenašiel"; $script:Zlyhania++ }
}

function Assert-Neobsahuje {
    param([string]$Text, [string]$Vzor, [string]$Popis)
    if ($Text -notmatch $Vzor) { Write-Host "OK $Popis" }
    else { Write-Host "CHYBA ${Popis}: vzor '$Vzor' sa v texte nachádza"; $script:Zlyhania++ }
}

# Každý test je scriptblock; výnimka v ňom = CHYBA. Vráti exit 0 (bez chýb) alebo 1.
function Spust-Testy {
    param([scriptblock[]]$Testy)
    foreach ($t in $Testy) {
        try { & $t }
        catch { Write-Host "CHYBA test spadol: $($_.Exception.Message)"; $script:Zlyhania++ }
    }
    if ($script:Zlyhania -gt 0) { Write-Host "Zlyhania: $($script:Zlyhania)"; exit 1 }
    Write-Host "Všetko OK"; exit 0
}
