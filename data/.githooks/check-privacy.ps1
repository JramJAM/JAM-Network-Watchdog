# Inspect Git objects, never execute staged code or print private matches.
param([string]$Range)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)

function Read-Git {
    $output = & git --no-replace-objects @args 2>$null
    if ($LASTEXITCODE) { throw 'Git read failed.' }
    return $output
}

function Get-LocalValues {
    $directory = Join-Path $env:LOCALAPPDATA 'NetworkWatchdog'
    $path = Join-Path $directory 'settings.json'
    if ([IO.File]::Exists($path)) {
        $settings = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($path))
        if ($settings -isnot [pscustomobject] -or $settings.TARGETS -isnot [string]) {
            throw 'Invalid local settings.'
        }
        ($settings.TARGETS + ' ' + $settings.REQUIRED_HOSTS) -split '\s+'
        foreach ($app in $settings.CLOSE_APPS) {
            if ($app -is [string]) { $app }
            elseif ($app.Image -is [string]) { $app.Image }
            else { throw 'Invalid local app.' }
        }
    }
    $path = Join-Path $directory 'default-targets.txt'
    if ([IO.File]::Exists($path)) { [IO.File]::ReadAllText($path) -split '\s+' }
    $path = Join-Path $directory 'legacy-apps.json'
    if ([IO.File]::Exists($path)) {
        $groups = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($path))
        if ($groups -isnot [pscustomobject]) { throw 'Invalid local groups.' }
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
    if ($text.IndexOf([char]0) -ge 0 -or $text.IndexOf([char]0xfffd) -ge 0) {
        Block 'Cannot check binary or unreadable text.'
    }
    if ($privatePattern -and $text -match $privatePattern) {
        Block 'Found a local host or app value. Review the snapshot and commit message privately.'
    }
    if ($text -match '"(TARGETS|REQUIRED_HOSTS|CLOSE_APPS)"\s*:') {
        Block 'Found a copy of JAM Network Watchdog settings.'
    }
    if ($text -match '\b(?:10\.\d{1,3}|172\.(?:1[6-9]|2\d|3[01])|192\.168)\.\d{1,3}\.\d{1,3}\b' -or
        $text -match '[a-z]:[\\/]Users[\\/]') {
        Block 'Found a private network address or Windows user path.'
    }
    if ($text -match 'gh[pousr]_[a-z0-9]{20,}|github_pat_[a-z0-9_]{20,}|AKIA[A-Z0-9]{16}|-----BEGIN (?:[A-Z0-9]+ )*PRIVATE KEY-----' -or
        $text -match 'https?://[^\s/@]+:[^\s/@]+@') {
        Block 'Found a possible credential.'
    }
}

try {
    $patterns = @(Get-LocalValues | ForEach-Object {
        $_
        if ($_ -match '\.exe$') { $_ -replace '\.exe$', '' }
    } | Where-Object { $_ -and $_ -notin '127.0.0.1', 'localhost', '::1' } |
        Sort-Object -Unique | ForEach-Object { [regex]::Escape($_) })
    if ($patterns.Count) { $privatePattern = $patterns -join '|' }
    $identity = 'JramJAM <49222146+JramJAM@users.noreply.github.com>'

    if ($Range) {
        if ($Range -notmatch '^([a-f0-9]{40}\.\.)?[a-f0-9]{40}$') { throw 'Invalid revision range.' }
        $revisions = Read-Git rev-list $Range
    } else {
        foreach ($person in 'GIT_AUTHOR_IDENT', 'GIT_COMMITTER_IDENT') {
            if (!(Read-Git var $person).StartsWith("$identity ", [StringComparison]::Ordinal)) {
                Block 'Use the project GitHub login and noreply address.'
            }
        }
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
        if ($Range) {
            $commit = (Read-Git cat-file commit $revision) -join "`n"
            Check-Text $commit
            $headers = ($commit -split "`n`n", 2)[0]
            foreach ($role in 'author', 'committer') {
                if ($headers -cnotmatch ('(?m)^' + $role + ' ' + [regex]::Escape($identity) + ' \d+ [+-]\d{4}$')) {
                    Block 'Outgoing commits must use the project GitHub login and noreply address.'
                }
            }
        }
        $launcher = $null
        foreach ($entry in (Read-Git -c core.quotepath=false ls-tree -r $revision)) {
            if ($entry -notmatch '^100(?:644|755) blob ([a-f0-9]+)\t(.+)$') { throw 'Unexpected tree entry.' }
            $id = $Matches[1]
            $path = $Matches[2]
            if ($path.StartsWith('"') -or $path -match '(^|/)(\.env(?:\.|$)|(?:credentials|secrets)(?:\.|$)|id_(?:rsa|ed25519)|[^/]+\.(?:key|pem|p12|pfx|local|zip|7z|exe|dll|bak|tmp)(?:\.|$))') {
                Block 'Remove credentials, local files, archives or unsupported paths from Git.'
            }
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
