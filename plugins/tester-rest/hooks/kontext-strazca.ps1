# UserPromptSubmit hook: ked kontext prekroci prah 125 tis. tokenov, pripomenie agentovi,
# aby rozrobenu pracu dokoncil a potom session zbalil skillom zbal-session (zapis pred koncom session).
# Velkost kontextu berie z usage posledneho assistant zaznamu v prepise session (transcript_path zo stdin).
# Hlasi sa raz pri prekroceni prahu a potom kazdych dalsich 100 000 tokenov; po poklese pod prah sa znacka zmaze.
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new() } catch { }
$prah = 125000
$krok = 100000

# Hook nesmie rusit pracu: pri akejkolvek chybe (zly JSON, necitatelny subor) ticho skonci s kodom 0.
try {
  # stdin ako UTF-8 bez ohladu na kodovanie konzoly (cesta k prepisu moze mat diakritiku)
  $text_vstupu = [IO.StreamReader]::new([Console]::OpenStandardInput(), [System.Text.UTF8Encoding]::new($false)).ReadToEnd()
  if (-not $text_vstupu.Trim()) { exit 0 }
  $vstup = $text_vstupu | ConvertFrom-Json
  if ("$($vstup.session_id)" -notmatch '^[A-Za-z0-9-]{8,}\z') { exit 0 }   # id ide do mena suboru
  $cesta = $vstup.transcript_path
  if (-not $cesta -or -not (Test-Path -LiteralPath $cesta)) { exit 0 }

  $tokeny = 0
  $riadky = @(Get-Content -LiteralPath $cesta -Tail 400 -Encoding UTF8)
  for ($i = $riadky.Count - 1; $i -ge 0; $i--) {
    if ($riadky[$i] -notmatch '"usage"') { continue }
    try { $z = $riadky[$i] | ConvertFrom-Json } catch { continue }
    $u = $z.message.usage
    if ($z.type -eq 'assistant' -and $u) {
      $tokeny = [int64]$u.input_tokens + [int64]$u.cache_creation_input_tokens + [int64]$u.cache_read_input_tokens
      break
    }
  }

  $znacka = Join-Path ([IO.Path]::GetTempPath()) "claude-kontext-$($vstup.session_id).txt"
  if ($tokeny -lt $prah) {
    if (Test-Path -LiteralPath $znacka) { Remove-Item -LiteralPath $znacka }
    exit 0
  }
  $stupen = [int][math]::Floor(($tokeny - $prah) / $krok)
  $posledny = if (Test-Path -LiteralPath $znacka) { [int](Get-Content -LiteralPath $znacka) } else { -1 }
  if ($stupen -le $posledny) { exit 0 }
  Set-Content -LiteralPath $znacka $stupen

  $k = [math]::Round($tokeny / 1000)
  $text = "Kontext session ma ~$k tis. tokenov (prah $($prah / 1000) tis.). " +
    "Ak mas rozrobenu pracu, najprv ju dokonci - neprerusuj ju kvoli tomu. " +
    "Ked je hotova (bug zapisany, test zeleny, tema uzavreta), povedz pouzivatelovi jednou vetou, " +
    "ze je vhodny cas zbalit session, a na jeho suhlas pouzi skill zbal-session (zapis ziadosti, rozhodnuti " +
    "a dovodov)."
  @{ hookSpecificOutput = @{ hookEventName = 'UserPromptSubmit'; additionalContext = $text } } | ConvertTo-Json -Compress -Depth 5
}
catch { }
exit 0
