# Exercise the Git checks in an isolated repository, without running either launcher.
$ErrorActionPreference = 'Stop'
$data = Split-Path -Parent $PSScriptRoot
$guard = Join-Path $data '.githooks\check-privacy.ps1'
$root = Split-Path -Parent $data
$temp = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
$name = 'JAM-Network-Watchdog-privacy-' + [guid]::NewGuid().ToString('N')
$sandbox = Join-Path $temp $name
$repo = Join-Path $sandbox 'repo'
$local = Join-Path $sandbox 'profile'
$savedLocal = $env:LOCALAPPDATA
$savedGit = @(Get-ChildItem Env:GIT_*)
$token = [guid]::NewGuid().ToString('N')
$target = "node-$token.test"
$image = "fixture-$token.exe"

function Invoke-FixtureGit {
    $output = & git -C $repo @args
    if ($LASTEXITCODE -ne 0) { throw "Fixture Git command failed ($($args[0]))." }
    $output
}

function Assert-PrivacyCheck([string]$Case, [bool]$Allow, [string]$Range) {
    $extra = @()
    if ($Range) { $extra = @('-Range', $Range) }
    # Capture both streams even when the guard reports a rejection on stderr.
    $ErrorActionPreference = 'Continue'
    $output = & powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $guard @extra 2>&1
    $code = $LASTEXITCODE
    if (($output -join "`n") -match $token) { throw "Guard revealed a private value ($Case)." }
    if (($code -eq 0) -ne $Allow) { throw "Unexpected guard result ($Case, exit $code)." }
}

if (Test-Path -LiteralPath $sandbox) { throw 'Privacy test directory already exists.' }
try {
    foreach ($entry in $savedGit) { [Environment]::SetEnvironmentVariable($entry.Name, $null) }
    $env:GIT_CONFIG_NOSYSTEM = '1'
    $env:GIT_CONFIG_GLOBAL = Join-Path $sandbox 'empty.gitconfig'
    $env:GIT_CEILING_DIRECTORIES = $sandbox
    $env:LOCALAPPDATA = $local
    $profileDir = [IO.Directory]::CreateDirectory((Join-Path $local 'NetworkWatchdog'))
    $settings = @{
        TARGETS = "127.0.0.1 $target"
        REQUIRED_HOSTS = $target
        CLOSE_APPS = @(@{ Image = $image; Enabled = $true })
    } | ConvertTo-Json -Depth 4
    [IO.File]::WriteAllText((Join-Path $profileDir.FullName 'settings.json'), $settings)
    $groupImage = "older-$token.exe"
    $groups = @{ SampleGroup = @($groupImage) } | ConvertTo-Json
    [IO.File]::WriteAllText((Join-Path $profileDir.FullName 'legacy-apps.json'), $groups)

    $empty = [IO.Directory]::CreateDirectory((Join-Path $sandbox 'empty'))
    [void][IO.Directory]::CreateDirectory((Join-Path $repo 'data\tests'))
    Invoke-FixtureGit init -q "--template=$($empty.FullName)"
    Invoke-FixtureGit config --local core.hooksPath $empty.FullName
    Invoke-FixtureGit config --local user.name 'Privacy Test'
    Invoke-FixtureGit config --local user.email 'fixture@example.invalid'
    $batch = Join-Path $repo 'JAM Network Watchdog.bat'
    $docs = Join-Path $repo 'README.md'
    $test = Join-Path $repo 'data\tests\Fixture.ps1'
    Copy-Item -LiteralPath (Join-Path $root '.gitignore') -Destination $repo
    Copy-Item -LiteralPath (Join-Path $root 'JAM Network Watchdog.bat') -Destination $batch
    $clean = [IO.File]::ReadAllText($batch)
    Push-Location -LiteralPath $repo
    try {
        Invoke-FixtureGit add -- .gitignore 'JAM Network Watchdog.bat'
        Assert-PrivacyCheck 'clean index' $true
        Invoke-FixtureGit commit -qm 'Clean fixture'
        $start = Invoke-FixtureGit rev-parse HEAD
        [IO.File]::WriteAllText($docs, 'Fixture documentation')
        Invoke-FixtureGit add -- README.md
        Invoke-FixtureGit commit -qm 'Add clean documentation'
        $base = Invoke-FixtureGit rev-parse HEAD
        Assert-PrivacyCheck 'clean range' $true "$start..$base"

        Copy-Item -LiteralPath $batch -Destination (Join-Path $repo 'watchdog.bat')
        Invoke-FixtureGit add -- watchdog.bat
        Assert-PrivacyCheck 'extra legacy launcher in index' $false
        Invoke-FixtureGit rm -q --cached -- 'JAM Network Watchdog.bat'
        Assert-PrivacyCheck 'legacy name in index' $false
        Invoke-FixtureGit commit -qm 'Simulate an unreviewed launcher using the old name'
        $legacy = Invoke-FixtureGit rev-parse HEAD
        Assert-PrivacyCheck 'unreviewed legacy launcher in history' $false "$base..$legacy"
        Invoke-FixtureGit rm -q -- watchdog.bat
        Invoke-FixtureGit add -- 'JAM Network Watchdog.bat'
        Invoke-FixtureGit commit -qm 'Restore current launcher name'
        $base = Invoke-FixtureGit rev-parse HEAD

        [IO.File]::WriteAllText($docs, $target)
        Invoke-FixtureGit add -- README.md
        [IO.File]::WriteAllText($docs, 'Fixture documentation')
        Assert-PrivacyCheck 'host only in index' $false
        Invoke-FixtureGit commit -qm 'Simulate accidental disclosure'
        Invoke-FixtureGit add -- README.md
        Invoke-FixtureGit commit -qm 'Remove fixture host'
        $end = Invoke-FixtureGit rev-parse HEAD
        Assert-PrivacyCheck 'removed host in intermediate commit' $false "$base..$end"
        Invoke-FixtureGit commit --allow-empty -qm "Test message with $target"
        $messageCommit = Invoke-FixtureGit rev-parse HEAD
        Assert-PrivacyCheck 'host in message' $false "$end..$messageCommit"

        [IO.File]::WriteAllText($test, "# $image")
        Invoke-FixtureGit add -- data/tests/Fixture.ps1
        Assert-PrivacyCheck 'process in test' $false
        [IO.File]::WriteAllText($test, "# $groupImage")
        Invoke-FixtureGit add -- data/tests/Fixture.ps1
        Assert-PrivacyCheck 'older local process in test' $false
        Invoke-FixtureGit rm -q --cached -- data/tests/Fixture.ps1
        [IO.File]::WriteAllText((Join-Path $repo 'settings.json'), '{}')
        Invoke-FixtureGit add -f -- settings.json
        Assert-PrivacyCheck 'force-added settings' $false
        Invoke-FixtureGit rm -q --cached -- settings.json
        Assert-PrivacyCheck 'clean index after removals' $true

        $unsafe = $clean.Replace('CLOSE_APPS = @()', 'CLOSE_APPS = @($selected)')
        if ($unsafe -eq $clean) { throw 'Cannot find the empty app list fixture.' }
        [IO.File]::WriteAllText($batch, $unsafe)
        Invoke-FixtureGit add -- 'JAM Network Watchdog.bat'
        Assert-PrivacyCheck 'nonempty defaults unrelated to local settings' $false
    } finally {
        Pop-Location
    }
} finally {
    $env:LOCALAPPDATA = $savedLocal
    foreach ($key in 'GIT_CONFIG_NOSYSTEM', 'GIT_CONFIG_GLOBAL', 'GIT_CEILING_DIRECTORIES') {
        [Environment]::SetEnvironmentVariable($key, $null)
    }
    foreach ($entry in $savedGit) { [Environment]::SetEnvironmentVariable($entry.Name, $entry.Value) }
    if (Test-Path -LiteralPath $sandbox) {
        $item = Get-Item -LiteralPath $sandbox -Force
        if ($item.FullName -ne [IO.Path]::Combine($temp, $name) -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw 'Refusing to remove an unexpected test directory.'
        }
        Remove-Item -LiteralPath $item.FullName -Recurse -Force
        if (Test-Path -LiteralPath $sandbox) { throw "Privacy test directory remains at $sandbox" }
    }
}
Write-Output 'PASS: clean Git index and range, private hosts and apps, settings, defaults, intermediate commits and redaction.'
