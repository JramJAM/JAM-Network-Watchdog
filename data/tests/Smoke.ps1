# Run in a fresh Windows PowerShell 5.1 process with -STA.
$ErrorActionPreference = 'Stop'
$dataDirectory = Split-Path -Parent $PSScriptRoot
$root = Split-Path -Parent $dataDirectory
$batch = [IO.File]::ReadAllText((Join-Path $root 'watchdog.bat'))
$launcher = [IO.File]::ReadAllText((Join-Path $root 'Watchdog Settings.bat'))
if (!$launcher.Contains('"%~dp0data\watchdog-settings.ps1"')) { throw 'Settings launcher target changed.' }
foreach ($file in 'watchdog-settings.ps1', 'watchdog-theme.ps1') {
    [void][scriptblock]::Create([IO.File]::ReadAllText((Join-Path $dataDirectory $file)))
}
$marker = [regex]::Match($batch, '(?m)^:embedded_supervisor\r?\n')
if (!$marker.Success) { throw 'Missing embedded supervisor.' }
[void][scriptblock]::Create($batch.Substring($marker.Index + $marker.Length))
$config = [regex]::Match($batch, '(?ms)^# BEGIN WATCHDOG CONFIGURATION\r?\n(.*?)^# END WATCHDOG CONFIGURATION\s*$')
if (!$config.Success) { throw 'Missing settings definitions.' }

$originalData = $env:LOCALAPPDATA
$sandbox = Join-Path ([IO.Path]::GetTempPath()) ('JAM-Watchdog-test-' + [guid]::NewGuid().ToString('N'))
$directory = Join-Path $sandbox 'NetworkWatchdog'
$fixture = Join-Path $directory 'settings.json'
try {
    [void][IO.Directory]::CreateDirectory($directory)
    $env:LOCALAPPDATA = $sandbox
    # Load the same configuration block as the editor, never the supervisor loop.
    . ([scriptblock]::Create($config.Groups[1].Value))
    if ($settingsPath -ne $fixture) { throw 'Settings path escaped the sandbox.' }
    $settings = Read-WatchdogSettings
    if (!$settings.DRY_RUN -or $settings.TARGETS -ne '127.0.0.1') { throw 'Unexpected first-run settings.' }
    $settings.TARGETS = '127.0.0.1 localhost'
    $settings.FAILURE_RULE = 'Required'
    $settings.REQUIRED_HOSTS = 'localhost'
    [IO.File]::WriteAllText($fixture, ($settings | ConvertTo-Json))
    $loaded = Read-WatchdogSettings
    if (!$loaded.DRY_RUN -or $loaded.REQUIRED_HOSTS -ne 'localhost' -or
        $loaded.TARGETS -ne $settings.TARGETS) { throw 'Settings round trip failed.' }
    $loaded.REQUIRED_HOSTS = 'unlisted.invalid'
    $rejected = $false
    try { [void](ConvertTo-WatchdogSettings $loaded) } catch { $rejected = $true }
    if (!$rejected) { throw 'Accepted a required host outside the monitored list.' }

    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    $script:preferredMode = 'System'
    . (Join-Path $dataDirectory 'watchdog-theme.ps1')
    $appearance = Get-WindowsAppearance
    if (!$appearance.Family -or $appearance.Scale -le 0) { throw 'Windows appearance unavailable.' }
} finally {
    $env:LOCALAPPDATA = $originalData
    [IO.File]::Delete($fixture)
    if ([IO.Directory]::Exists($directory)) { [IO.Directory]::Delete($directory) }
    if ([IO.Directory]::Exists($sandbox)) { [IO.Directory]::Delete($sandbox) }
    if (Test-Path -LiteralPath $sandbox) { throw "Test directory remains at $sandbox" }
}
Write-Output 'PASS: launchers, script parsing, isolated settings, validation and Windows appearance.'
