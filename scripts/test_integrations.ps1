<#
  Runs the public API and the mods that send events in an isolated Factorio profile:
    1. without the other mods: the API, the example mod and wrong contracts;
    2. with Kopernik, First of His Name and FATtorio from local checkouts, when they exist.
  With -SinglePlayer the second run is a real single-player game: it opens a window, and a player translates the messages.
  FATtorio targets Factorio 2.0; its isolated copy is marked as a 2.1 mod for this test only.
#>
param(
  [string]$FactorioExe = 'D:\Program Files (x86)\Steam\steamapps\common\Factorio\bin\x64\factorio.exe',
  [string]$ModsRoot = '',
  [switch]$SinglePlayer
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path $PSScriptRoot -Parent
if (-not $ModsRoot) { $ModsRoot = Split-Path $repoRoot -Parent }
$testRoot = Join-Path ([IO.Path]::GetTempPath()) ('telemetry-integrations-' + [guid]::NewGuid().ToString('N'))
$gameRoot = Split-Path (Split-Path (Split-Path $FactorioExe -Parent) -Parent) -Parent
$utf8 = [Text.UTF8Encoding]::new($false)
$failures = [Collections.Generic.List[string]]::new()

function Check([bool]$Good, [string]$Text) {
  Write-Host ($(if ($Good) { 'PASS ' } else { 'FAIL ' }) + $Text)
  if (-not $Good) { $failures.Add($Text) }
}

# The game keeps its log open for writing.
function Read-Shared([string]$Path) {
  $stream = [IO.FileStream]::new($Path, 'Open', 'Read', 'ReadWrite')
  try { [IO.StreamReader]::new($stream).ReadToEnd() } finally { $stream.Dispose() }
}

function Invoke-Game([string]$Name, [string[]]$Official, [string[]]$ModDirs, [bool]$Window) {
  $root = Join-Path $testRoot $Name
  $mods = Join-Path $root 'mods'
  New-Item -ItemType Directory -Path $mods -Force | Out-Null
  $names = @($Official)
  foreach ($dir in $ModDirs) {
    $info = [IO.File]::ReadAllText((Join-Path $dir 'info.json')) | ConvertFrom-Json
    $target = Join-Path $mods $info.name
    Copy-Item -LiteralPath $dir -Destination $target -Recurse
    $names += $info.name
    if ($info.name -eq 'telemetry-mod') {
      $path = Join-Path $target 'settings.lua'
      $text = [IO.File]::ReadAllText($path)
      $text = [regex]::Replace($text, '(name = "telemetry-output-udp-enabled",\s+setting_type = "runtime-global",\s+default_value = )false', '${1}true')
      # Equal AFK and evolution intervals from the start. Only the owner of a setting may change it, so the isolated copy gets a test interface.
      if ($Name -eq 'alone') {
        $text = [regex]::Replace($text, '(name = "telemetry-(?:afk|evolution)-interval-seconds",\s+setting_type = "runtime-global",\s+default_value = )\d+', '${1}1')
        [IO.File]::AppendAllText((Join-Path $target 'control.lua'), @'

local poll_counts = {}
local function count_polls(name, api)
  local poll = api[name]
  api[name] = function(event)
    poll_counts[name] = (poll_counts[name] or 0) + 1
    poll(event)
  end
end
count_polls("afk_poll", ensure_afk_event_api())
count_polls("evolution_poll", ensure_evolution_event_api())
remote.add_interface("telemetry_test", {
  set = function(name, value) settings.global[name] = { value = value } end,
  take_counts = function()
    local result = (poll_counts.afk_poll or 0) .. " " .. (poll_counts.evolution_poll or 0)
    poll_counts = {}
    return result
  end
})
'@, $utf8)
      }
      [IO.File]::WriteAllText($path, $text, $utf8)
    }
    if ($info.name -eq 'kopernik') {
      $path = Join-Path $target 'settings.lua'
      $text = [IO.File]::ReadAllText($path)
      $text = [regex]::Replace($text, '(name = "kopernik-telemetry-layout-interval", setting_type = "runtime-global",\s+default_value = )0', '${1}10')
      $text = $text.Replace('"nauvis>vulcanus, nauvis>gleba, nauvis>fulgora"', '"nauvis>vulcanus, nauvis > gleba; nauvis>fulgora, nauvis>aquilo, vulcanus>nauvis, gleba>nauvis, fulgora>nauvis, vulcanus>gleba, gleba>vulcanus, fulgora>gleba, nauvis>nowhere"')
      [IO.File]::WriteAllText($path, $text, $utf8)
    }
    if ($info.name -eq 'fattorio') {
      $path = Join-Path $target 'info.json'
      [IO.File]::WriteAllText($path, [IO.File]::ReadAllText($path).Replace('"factorio_version": "2.0"', '"factorio_version": "2.1"'), $utf8)
    }
  }
  $list = @{ mods = @($names | ForEach-Object { @{ name = $_; enabled = $true } }) } | ConvertTo-Json -Depth 4
  [IO.File]::WriteAllText((Join-Path $mods 'mod-list.json'), $list, $utf8)
  $config = Join-Path $root 'config.ini'
  [IO.File]::WriteAllText($config, "; version=13`n[path]`nread-data=$((Join-Path $gameRoot 'data').Replace('\','/'))`nwrite-data=$($root.Replace('\','/'))`n[other]`ncheck-updates=false`nenable-blueprint-storage-cloud-sync=false`n[general]`nlocale=pl`n", $utf8)
  $save = Join-Path $root 'test.zip'
  $common = @('--config', "`"$config`"", '--mod-directory', "`"$mods`"", '--enable-lua-udp=34198')
  $log = Join-Path $root 'factorio-current.log'

  $create = Start-Process -FilePath $FactorioExe -ArgumentList ($common + @('--create', "`"$save`"")) -WindowStyle Hidden -Wait -PassThru -RedirectStandardOutput (Join-Path $root 'create.log')
  if ($create.ExitCode -ne 0) { throw "$Name`: map creation failed, see $log" }

  # A private local server or a single-player game: --benchmark sends no UDP. The driver raises game.speed.
  $server = Join-Path $root 'server-settings.json'
  [IO.File]::WriteAllText($server, (@{ name = 'telemetry-test'; description = ''; tags = @(); max_players = 0; visibility = @{ public = $false; lan = $false }
    username = ''; password = ''; token = ''; game_password = ''; require_user_verification = $false; auto_pause = $false; autosave_interval = 0 } | ConvertTo-Json), $utf8)
  Remove-Item -LiteralPath $log
  $receiver = [Net.Sockets.UdpClient]::new(34199)
  $receiver.Client.ReceiveBufferSize = 4MB
  $packets = [Collections.Generic.List[string]]::new()
  $mode = if ($Window) { @('--load-game', "`"$save`"", '--disable-audio', '--window-size', '1280x720') }
    else { @('--start-server', "`"$save`"", '--server-settings', "`"$server`"", '--bind', '127.0.0.1', '--port', '35521') }
  if ($Window) {
    # Without its id Steam would start the game again with the normal profile.
    [IO.File]::WriteAllText((Join-Path $root 'steam_appid.txt'), "427520`n", $utf8)
    $env:SteamAppId = $env:SteamGameId = '427520'
  }
  try {
    $game = Start-Process -FilePath $FactorioExe -ArgumentList ($common + $mode) -WorkingDirectory $root -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $root 'run.log')
    $null = $game.Handle
    $endpoint = [Net.IPEndPoint]::new([Net.IPAddress]::Any, 0)
    $deadline = (Get-Date).AddMinutes(8)
    $finished = $false
    while (-not $finished -or $receiver.Available -gt 0) {
      if ($receiver.Available -gt 0) { $packets.Add([Text.Encoding]::UTF8.GetString($receiver.Receive([ref]$endpoint))); continue }
      if ($game.HasExited) { throw "$Name`: the game stopped, see $log" }
      if ((Get-Date) -gt $deadline) { throw "$Name`: no result after 8 minutes, see $log" }
      Start-Sleep -Milliseconds 200
      $text = if (Test-Path -LiteralPath $log) { Read-Shared $log } else { '' }
      if ($text -match 'TELEMETRY_INTEGRATION failed|non-recoverable error') { throw "$Name`: a Lua error stopped the test, see $log" }
      $finished = $text -match 'TELEMETRY_INTEGRATION done'
      if ($finished) { Start-Sleep -Milliseconds 500 }
    }
  } finally {
    $receiver.Dispose()
    if ($game -and -not $game.HasExited) { Stop-Process -Id $game.Id -Force; $game.WaitForExit() }
  }
  $logText = Read-Shared $log
  # ConvertFrom-Json fails on invalid JSON, so this also checks every line.
  [pscustomobject]@{
    Log = $logText
    Udp = @($packets | ForEach-Object { $_ | ConvertFrom-Json })
    Jsonl = @([IO.File]::ReadAllLines((Join-Path $root 'script-output\telemetry.jsonl')) | ForEach-Object { $_ | ConvertFrom-Json })
  }
}

$telemetry = Join-Path $repoRoot 'mod\telemetry-mod'
$example = Join-Path $repoRoot 'examples\factorio-mod'
$driver = Join-Path $repoRoot 'tests\factorio-integrations'
try {
  Write-Host '--- without other mods'
  $run = Invoke-Game 'alone' @('base') @($telemetry, $example, $driver) $false
  Check ($run.Log -match 'TELEMETRY_INTEGRATION api ok') 'the API checks in Lua passed'
  Check ($run.Log -notmatch 'declared event of .* failed') 'no declared event failed'
  Check ($run.Log -match 'TELEMETRY_INTEGRATION timers ok') 'AFK and evolution polls keep running with equal and changed intervals'
  $full = @($run.Jsonl | Where-Object { $_.type -eq 'custom' -and $_.event -eq 'full' })
  Check ($full.Count -eq 1 -and $full[0].message -eq "tab`tquote`" zażółć" -and $full[0].force -eq 'player' -and $full[0].surface -eq 'nauvis') 'custom event with text and game objects'
  $data = $full[0].data
  Check ($data.list.Count -eq 3 -and $data.list[1] -eq 2.5 -and $data.nested.ok -and $data.force -eq 'enemy' -and $data.int -eq -3 -and $data.big -eq 1e20 -and -not $data.PSObject.Properties['nan'] -and -not $data.PSObject.Properties['infinite']) 'structured data'
  $notes = @($run.Jsonl | Where-Object { $_.type -eq 'notify' -and $_.source -eq 'api' })
  Check (($notes.message -join '|') -eq 'with data|plain text|only.key' -and $notes[0].data.a -eq 1) 'notify: data and text without a translator'
  Write-Host "     $($run.Udp.Count) datagrams, $($run.Jsonl.Count) lines"
  Check (@($run.Udp | Where-Object { $_.event -eq 'transient' }).Count -eq 1 -and @($run.Jsonl | Where-Object { $_.event -eq 'transient' }).Count -eq 0) 'a transient event goes only over UDP'
  $rocket = @($run.Jsonl | Where-Object { $_.source -eq 'telemetry-example' -and $_.type -eq 'notify' })
  Check ($rocket.Count -eq 1 -and $rocket[0].message -eq 'Rocket 3 launched from nauvis' -and $rocket[0].code -eq 'rocket-launched' -and $rocket[0].force -eq 'player') 'the example mod: declared event, source is the mod name'
  $plain = @($run.Jsonl | Where-Object { $_.source -eq 'contract-test' })
  Check ($plain.Count -eq 2 -and $plain[0].event -eq 'plain' -and $plain[0].data.amount -eq 7 -and -not $plain[0].data.PSObject.Properties['other'] -and $plain[1].data.other -eq 'o' -and $plain[0].surface -eq 'nauvis' -and $plain[0].force -eq 'player') 'declared custom events with and without a field list'
  Check ([regex]::Matches($run.Log, '\[telemetry-mod\] ignored: mod-data').Count -eq 4) 'four wrong declarations are ignored with a log line'

  $kopernik = Join-Path $ModsRoot 'KopernikMod\mod\kopernik'
  $first = Join-Path $ModsRoot 'FirstOfHisName\mod\first-of-his-name'
  $fattorio = Join-Path $ModsRoot 'FATtorio\factorio\fattorio'
  $missing = @(@($kopernik, $first, $fattorio) | Where-Object { -not (Test-Path -LiteralPath $_) })
  if ($missing.Count) {
    Write-Warning "Integrations NOT tested, missing: $($missing -join ', ')"
  } else {
    Write-Host '--- with Kopernik, First of His Name and FATtorio'
    $run = Invoke-Game 'together' @('base', 'elevated-rails', 'quality', 'recycler', 'space-age') @($telemetry, $example, $driver, $kopernik, $first, $fattorio) $SinglePlayer
    Check ($run.Log -notmatch 'declared event of .* failed|FOHN could not' -and [regex]::Matches($run.Log, 'Kopernik: Telemetry Mod: ').Count -eq 1 -and $run.Log -match 'Kopernik: Telemetry Mod: .*nowhere') 'no error, only the window to an unknown place is refused'
    $k = @($run.Udp | Where-Object { $_.source -eq 'kopernik' })
    $k | Where-Object { $_.event -ne 'layout' } | ForEach-Object { Write-Host "     $($_.tick) $($_.type) $($_.event)$($_.code) $($_.message)" }
    # The player of the single-player game has the Polish locale, a server without players falls back to English.
    $arrived = if ($SinglePlayer) { 'Platforma Ship "A" na miejscu: Gleba' } else { 'Ship "A" arrived at gleba' }
    $traded = if ($SinglePlayer) { '^Dostawa Ship "A" → #999: 40 \p{L}+, 2 \p{L}+ \p{L}+$' } else { '^Ship "A" delivered to #999: 40 coal, 2 iron-plate$' }
    $notify = @($k | Where-Object { $_.type -eq 'notify' })
    Check (@($notify | Where-Object { $_.code -eq 'platform-arrived' -and $_.message -eq $arrived }).Count -eq 1) 'a real arrival is a notification'
    Check (@($k | Where-Object { $_.event -eq 'platform-departed' -and $_.data.platform_name -eq 'Ship "A"' -and $_.data.from -eq 'nauvis' }).Count -eq 1) 'a real departure is a custom event'
    Check (@($notify | Where-Object { $_.code -eq 'platforms-traded' -and $_.message -match $traded }).Count -eq 1) 'trade'
    Check (@($notify | Where-Object { $_.code -eq 'hold-out-of-fuel' -and $_.severity -eq 'warning' }).Count -eq 1 -and @($k | Where-Object { $_.event -eq 'hold-out-of-fuel' }).Count -eq 1) 'a repeated notification becomes a custom event'
    Check (@($k | Where-Object { $_.event -eq 'season-changed' -and $_.data.season -eq 'winter' }).Count -ge 1 -and @($k | Where-Object { $_.event -eq 'point-added' }).Count -eq 1) 'seasons and points are custom events'
    $windows = @($k | Where-Object { "$($_.event)$($_.code)" -match '^window-' })
    Check (@($notify | Where-Object { $_.code -eq 'window-opened' -and $_.data.from -eq 'nauvis' -and $_.data.to -eq 'aquilo' }).Count -eq 1 -and @($windows | Where-Object { $_.data.from -eq 'foreign' }).Count -eq 0) "$($windows.Count) real window events, none of another mod"
    $layouts = @($run.Udp | Where-Object { $_.event -eq 'layout' })
    $bodies = $layouts[0].data.bodies.name
    Check ($layouts.Count -ge 18 -and 'nauvis' -in $bodies -and $layouts[1].data.platforms[0].name -eq 'Ship "A"' -and @($run.Jsonl | Where-Object { $_.event -eq 'layout' }).Count -eq 0) "$($layouts.Count) live layouts over UDP, none in the buffer"
    $f = @($run.Udp | Where-Object { $_.source -eq 'first-of-his-name' })
    $f | ForEach-Object { Write-Host "     $($_.tick) $($_.code) $($_.message)" }
    Check ($f.Count -eq 2 -and $f[0].code -eq 'first-built' -and $f[0].data.prototype -eq 'steel-chest' -and $f[0].surface -eq 'nauvis' -and $f[0].data.name -and $f[1].code -eq 'first-destroyed' -and $f[1].severity -eq 'warning') 'a new First and its end, each reported once'
    Check (@($run.Udp | Where-Object { $_.type -eq 'research' -and $_.technology -eq 'fattorio-awakening' }).Count -eq 1) 'a discovery of FATtorio is a research event'
  }
} catch {
  $failures.Add([string]$_)
  Write-Host "FAIL $_"
} finally {
  if ($failures.Count) { Write-Warning "Test artifacts kept for diagnosis: $testRoot" }
  elseif (Test-Path -LiteralPath $testRoot) { Remove-Item -LiteralPath $testRoot -Recurse -Force }
}
if ($failures.Count) { exit 1 }
Write-Host 'Integration tests passed.'
