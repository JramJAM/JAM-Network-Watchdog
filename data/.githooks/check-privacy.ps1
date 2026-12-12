# Inspect Git objects, never execute staged code or print private matches.
param([string]$Range)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)

function Read-Git {
    $output = & git @args
    if ($LASTEXITCODE) { throw 'Git read failed.' }
    return $output
}

function Get-LocalValues {
    $directory = Join-Path $env:LOCALAPPDATA 'NetworkWatchdog'
    $path = Join-Path $directory 'settings.json'
    if ([IO.File]::Exists($path)) {
        $settings = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($path))
        ($settings.TARGETS + ' ' + $settings.REQUIRED_HOSTS) -split '\s+'
        foreach ($app in $settings.CLOSE_APPS) {
            if ($app -is [string]) { $app } else { $app.Image }
        }
    }
    $path = Join-Path $directory 'default-targets.txt'
    if ([IO.File]::Exists($path)) { [IO.File]::ReadAllText($path) -split '\s+' }
    $path = Join-Path $directory 'legacy-apps.json'
    if ([IO.File]::Exists($path)) {
        $groups = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($path))
        foreach ($group in $groups.PSObject.Properties) {
            $group.Name
            $group.Value
        }
    }
}

function Block([string]$reason) {
    [Console]::Error.WriteLine("JAM Network Watchdog privacy check blocked Git. $reason")
    exit 1
}

function Check-Text([string]$text) {
    if ($privatePattern -and $text -match $privatePattern) {
        Block 'Found a local host or app value. Review the snapshot and commit message privately.'
    }
    if ($text -match '"(TARGETS|REQUIRED_HOSTS|CLOSE_APPS)"\s*:') {
        Block 'Found a copy of JAM Network Watchdog settings.'
    }
}

try {
    $patterns = @(Get-LocalValues | Where-Object { $_ -and $_ -notin '127.0.0.1', 'localhost', '::1' } |
        Sort-Object -Unique | ForEach-Object { [regex]::Escape($_) })
    if ($patterns.Count) { $privatePattern = '(?<!\w)(?:' + ($patterns -join '|') + ')(?!\w)' }

    if ($Range) {
        if ($Range -notmatch '^([a-f0-9]{40}\.\.)?[a-f0-9]{40}$') { throw 'Invalid revision range.' }
        $revisions = Read-Git rev-list $Range
    } else {
        $revisions = Read-Git write-tree
    }
    # Only the two reviewed historical files may use the old launcher name.
    # Both still pass through the same content and safe-default checks below.
    $historicalLaunchers = @(
        'ec128bffdfdd0beb1a28be5a9d4ace3b3a55a32c'
        '410e317a89baa2a77e28ee64f255a1c59d3fbbfa'
    )
    $checked = @{}
    foreach ($revision in $revisions) {
        if ($Range) { Check-Text ((Read-Git log -1 --format=%B $revision) -join "`n") }
        $launcher = $null
        foreach ($entry in (Read-Git -c core.quotepath=false ls-tree -r $revision)) {
            if ($entry -notmatch '^\d+ blob ([a-f0-9]+)\t(.+)$') { throw 'Unexpected tree entry.' }
            $id = $Matches[1]
            $path = $Matches[2]
            if ($path -match '(^|/)(NetworkWatchdog(-[^/]*)?/|((settings|legacy-apps)\.json|default-targets\.txt|appearance\.txt|state\.xml|worker\.pid|watchdog-(cmd-runtime|runtime|supervisor)\.ps1|[^/]+\.log)(\.|$))') {
                Block 'Remove local settings, runtime files or logs from Git.'
            }
            Check-Text $path
            if ($path -ieq 'watchdog.bat') {
                if (!$Range -or $path -cne 'watchdog.bat' -or $id -notin $historicalLaunchers) {
                    Block 'Only reviewed historical commits may use the old launcher name.'
                }
                if ($launcher) { Block 'Multiple launchers.' }
                $launcher = $id
            } elseif ($path -ceq 'JAM Network Watchdog.bat') {
                if ($launcher) { Block 'Multiple launchers.' }
                $launcher = $id
            }
            if (!$checked.ContainsKey($id)) {
                $text = (Read-Git cat-file blob $id) -join "`n"
                Check-Text $text
                $checked[$id] = $text
            }
        }
        if (!$launcher) { Block 'Missing launcher.' }
        $config = [regex]::Match($checked[$launcher], '(?ms)^# BEGIN WATCHDOG CONFIGURATION$(.*?)^# END WATCHDOG CONFIGURATION$').Groups[1].Value
        if ($config -match '[^''"\s]\.exe[''"]' -or $config -match '\$watchdogDefaults\.(TARGETS|REQUIRED_HOSTS|CLOSE_APPS|DRY_RUN)\s*=') {
            Block 'The shared configuration cannot embed app names or override safe defaults.'
        }
        $defaults = [regex]::Match($config, '(?ms)^\$watchdogDefaults = \[ordered\]@\{(.*?)^\}').Groups[1].Value
        foreach ($line in "TARGETS = '127.0.0.1'", "REQUIRED_HOSTS = ''", 'CLOSE_APPS = @()', 'DRY_RUN = $true') {
            if ($defaults -cnotmatch ('(?m)^\s*' + [regex]::Escape($line) + '\s*$')) {
                Block 'The launcher must default to loopback, no required hosts, no apps and dry run.'
            }
        }
    }
} catch {
    Block 'Could not verify local settings or Git objects. Check the profile files and repository.'
}
