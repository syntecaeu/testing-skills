# Nájde profil projektu a voliteľne vráti jednu jeho sekciu.
# Použitie: pwsh -File najdi-profil.ps1 [-Od <adresar>] [-Sekcia <nazov bez ##>]
# Poradie hľadania: env TEST_PROFIL, potom od -Od (predvolene aktuálny adresár) smerom nahor
# prvý súbor `.claude/profil-projektu.md` alebo `profil-projektu.md`.
# Výstup: riadok 1 = absolútna cesta profilu; s -Sekcia ďalej obsah sekcie po ďalší `## `.
# Exit: 0 OK, 2 profil sa nenašiel (stderr: prejdené adresáre),
#       3 sekcia chýba alebo má len zástupný text <…>, 4 TEST_PROFIL ukazuje na neexistujúci súbor.
param(
    [string]$Od = (Get-Location).Path,
    [string]$Sekcia
)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new()

$profil = $null
if ($env:TEST_PROFIL) {
    if (-not (Test-Path -LiteralPath $env:TEST_PROFIL -PathType Leaf)) {
        [Console]::Error.WriteLine("TEST_PROFIL ukazuje na neexistujúci súbor: $($env:TEST_PROFIL)")
        exit 4
    }
    $profil = (Resolve-Path -LiteralPath $env:TEST_PROFIL).Path
}
else {
    $prejdene = @()
    $dir = [IO.Path]::GetFullPath($Od)
    while ($dir) {
        $prejdene += $dir
        foreach ($rel in '.claude/profil-projektu.md', 'profil-projektu.md') {
            $kandidat = Join-Path $dir $rel
            if (Test-Path -LiteralPath $kandidat -PathType Leaf) { $profil = $kandidat; break }
        }
        if ($profil) { break }
        $dir = Split-Path -Parent $dir
    }
    if (-not $profil) {
        [Console]::Error.WriteLine("Profil projektu sa nenašiel. Prejdené adresáre:`n" + ($prejdene -join "`n"))
        exit 2
    }
}

Write-Output $profil
if (-not $Sekcia) { exit 0 }

$riadky = Get-Content -LiteralPath $profil -Encoding utf8
$obsah = $null
foreach ($r in $riadky) {
    if ($r -match '^##\s+(.+?)\s*$') {
        if ($null -ne $obsah) { break }
        if ($Matches[1] -eq $Sekcia) { $obsah = [System.Collections.Generic.List[string]]::new() }
        continue
    }
    if ($null -ne $obsah) { $obsah.Add($r) }
}
if ($null -eq $obsah) {
    [Console]::Error.WriteLine("Sekcia '## $Sekcia' v profile chýba: $profil")
    exit 3
}
# Zástupný text: každý riadok obsahu (mimo prázdnych, komentárov a citácií-otázok) je po odstránení odrážky a návestia Názov: len jeden token <…>
$vecne = @($obsah | Where-Object { $_.Trim() -and $_ -notmatch '^\s*(>|<!--)' })
if ($vecne.Count -eq 0 -or -not ($vecne | Where-Object { $_ -notmatch '^\s*[-*]?\s*(?:[^:<]+:\s*)?<[^>]+>\.?\s*$' })) {
    [Console]::Error.WriteLine("Sekcia '## $Sekcia' obsahuje len zástupný text: $profil")
    exit 3
}
Write-Output ($obsah -join "`n").Trim()
exit 0
