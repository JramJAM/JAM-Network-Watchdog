@echo off
setlocal EnableExtensions DisableDelayedExpansion

if /i "%~1"=="supervised" goto worker
if /i "%~1"=="interrupted" goto worker
set "WATCHDOG_LAUNCHER=%~f0"
set "SUPERVISOR=%LOCALAPPDATA%\NetworkWatchdog\watchdog-cmd-runtime.ps1"
powershell.exe -NoProfile -NonInteractive -Command ^
    "$ErrorActionPreference = 'Stop';" ^
    "try {" ^
    "    $startup = [Environment]::GetFolderPath('Startup', 'Create');" ^
    "    if (-not $startup) { throw 'The Startup folder could not be located.' };" ^
    "    $startupCopy = [IO.Path]::Combine($startup, 'JAM Network Watchdog.bat');" ^
    "    $legacyCopy = [IO.Path]::Combine($startup, 'watchdog.bat');" ^
    "    if (-not [IO.File]::Exists($startupCopy) -and -not [IO.File]::Exists($legacyCopy)) {" ^
    "        $temporary = $startupCopy + '.' + [guid]::NewGuid().ToString('N') + '.tmp';" ^
    "        try { [IO.File]::Copy($env:WATCHDOG_LAUNCHER, $temporary); [IO.File]::Move($temporary, $startupCopy) }" ^
    "        catch [IO.IOException] { if (-not [IO.File]::Exists($startupCopy)) { throw } }" ^
    "        finally { [IO.File]::Delete($temporary) }" ^
    "    }" ^
    "} catch { Write-Warning ('Could not copy JAM Network Watchdog to Startup. ' + $_.Exception.Message) };" ^
    "$source = [IO.File]::ReadAllText($env:WATCHDOG_LAUNCHER);" ^
    "$marker = [regex]::Match($source, '(?m)^:embedded_supervisor\r?\n');" ^
    "if (-not $marker.Success) { throw 'Embedded supervisor was not found.' };" ^
    "$script = $source.Substring($marker.Index + $marker.Length);" ^
    "if ([IO.File]::Exists($env:SUPERVISOR) -and [IO.File]::ReadAllText($env:SUPERVISOR) -ceq $script) { exit 0 };" ^
    "[void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($env:SUPERVISOR));" ^
    "$temporary = $env:SUPERVISOR + '.' + [guid]::NewGuid().ToString('N') + '.tmp';" ^
    "try {" ^
    "    [IO.File]::WriteAllText($temporary, $script);" ^
    "    try { [IO.File]::Move($temporary, $env:SUPERVISOR) }" ^
    "    catch [IO.IOException] {" ^
    "        if (-not [IO.File]::Exists($env:SUPERVISOR)) { throw };" ^
    "        [IO.File]::Replace($temporary, $env:SUPERVISOR, [NullString]::Value)" ^
    "    }" ^
    "} finally { [IO.File]::Delete($temporary) }"
if errorlevel 1 (
    echo Could not prepare the JAM Network Watchdog supervisor.
    exit /b 1
)
start "" /min powershell.exe -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "%SUPERVISOR%" "%WATCHDOG_LAUNCHER%"
exit /b

:worker
title JAM Network Watchdog
if not defined WATCHDOG_WORKER_DIR exit /b 1
if not defined WATCHDOG_RUNTIME exit /b 1
set "WATCHDOG_MODE=%~1"
set "WATCHDOG_POWERSHELL=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
"%WATCHDOG_POWERSHELL%" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "%WATCHDOG_RUNTIME%" -WorkerMode %WATCHDOG_MODE% -InitializeWorker
if errorlevel 1 exit /b 1

:monitor_loop
"%WATCHDOG_POWERSHELL%" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "%WATCHDOG_RUNTIME%" -WorkerMode %WATCHDOG_MODE%
set "WATCHDOG_STEP_CODE=%ERRORLEVEL%"
set "WATCHDOG_MODE=supervised"
if "%WATCHDOG_STEP_CODE%"=="64" exit 64
REM Successful checks return 100 plus the number of seconds until the next check.
if %WATCHDOG_STEP_CODE% LSS 101 exit /b 1
if %WATCHDOG_STEP_CODE% GTR 100099 exit /b 1
set /a WATCHDOG_WAIT=WATCHDOG_STEP_CODE-100
echo Next check in %WATCHDOG_WAIT% seconds.
timeout /t %WATCHDOG_WAIT% /nobreak >nul
goto monitor_loop

:embedded_supervisor
[CmdletBinding()]
param(
    [string]$WatchdogPath,
    [ValidateSet('supervised', 'interrupted')]
    [string]$WorkerMode,
    [switch]$InitializeWorker
)

$ErrorActionPreference = 'Stop'

# BEGIN WATCHDOG CONFIGURATION
$watchdogDirectory = Join-Path $env:LOCALAPPDATA 'NetworkWatchdog'
$settingsPath = Join-Path $watchdogDirectory 'settings.json'
$eventPath = Join-Path $watchdogDirectory 'watchdog-events.log'
$legacyAppsPath = Join-Path $watchdogDirectory 'legacy-apps.json'
$failureRules = [ordered]@{
    Any = 'Any monitored host reaches the threshold'
    All = 'All monitored hosts reach the threshold'
    Required = 'Any required host reaches the threshold'
}
$watchdogDefaults = [ordered]@{
    TARGETS = '127.0.0.1'
    HOST_PING_DELAY = 5
    STARTUP_GRACE_SECONDS = 5
    NORMAL_INTERVAL = 60
    COUNTDOWN_INTERVAL = 10
    SHUTDOWN_DELAY_MINUTES = 240
    MAX_FAILS = 5
    FAILURE_RULE = 'Any'
    REQUIRED_HOSTS = ''
    DRY_RUN = $true
    LOCK_WORKSTATION = $true
    SCHEDULE_SHUTDOWN = $true
    CLOSE_APPS = @()
}
$watchdogNumbers = @(
    @{ Key = 'STARTUP_GRACE_SECONDS'; Label = 'Startup grace period (seconds)'; Min = 0; Max = 99999 }
    @{ Key = 'HOST_PING_DELAY'; Label = 'Pause between hosts (seconds)'; Min = 0; Max = 99999 }
    @{ Key = 'NORMAL_INTERVAL'; Label = 'Normal check interval (seconds)'; Min = 1; Max = 99999 }
    @{ Key = 'COUNTDOWN_INTERVAL'; Label = 'Countdown check interval (seconds)'; Min = 1; Max = 99999 }
    @{ Key = 'SHUTDOWN_DELAY_MINUTES'; Label = 'Shutdown delay (minutes)'; Min = 0; Max = 5256000 }
    @{ Key = 'MAX_FAILS'; Label = 'Consecutive misses per host'; Min = 1; Max = 2147483647 }
)

function ConvertTo-WatchdogHosts([string]$Text) {
    $names = @($Text.Trim() -split '\s+')
    if (($names -join ' ').Length -gt 2048) { throw 'The combined host list must be 2,048 characters or fewer.' }
    $seen = @{}
    foreach ($name in $names) {
        if ($name.Length -gt 254 -or
            $name -notmatch '\A[A-Za-z0-9][A-Za-z0-9.-]*\z|\A[0-9A-Fa-f.]*:[0-9A-Fa-f.:]*\z' -or
            [Uri]::CheckHostName($name) -eq 'Unknown') {
            throw 'Enter at least one valid hostname or IP address. Separate entries with spaces or new lines.'
        }
        if ($seen.ContainsKey($name)) { throw "The host '$name' is listed more than once." }
        $seen[$name] = $true
    }
    return $names
}

function Test-WatchdogImage($Name) {
    return $Name -is [string] -and $Name.Length -le 255 -and
        $Name.EndsWith('.exe', [StringComparison]::OrdinalIgnoreCase) -and
        $Name.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -lt 0 -and
        $Name.TrimStart().Length -eq $Name.Length -and $Name.Substring(0, $Name.Length - 4) -match '[^.\s]'
}

function ConvertTo-WatchdogApps($Apps) {
    if ($Apps -isnot [array]) { throw 'The apps to close must be a list.' }
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    # Old settings stored group IDs. Only a local file can supply the image names.
    if ($Apps.Count -and $Apps[0] -is [string]) {
        $groups = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($legacyAppsPath)) -ErrorAction Stop
        if ($groups -isnot [pscustomobject]) { throw 'Invalid local app groups.' }
        foreach ($key in $Apps) {
            if ($key -isnot [string] -or $key -cnotin $groups.PSObject.Properties.Name -or !$seen.Add($key)) {
                throw 'The saved app selections contain an unknown or repeated entry.'
            }
        }
        $selected = $Apps
        $Apps = @(foreach ($group in $groups.PSObject.Properties) {
            if ($group.Value -isnot [array] -or !$group.Value.Count) { throw 'Invalid local app group.' }
            foreach ($image in $group.Value) {
                [ordered]@{ Image = $image; Enabled = $group.Name -cin $selected }
            }
        })
        $seen.Clear()
    }
    foreach ($app in $Apps) {
        if (!(Test-WatchdogImage $app.Image) -or $app.Enabled -isnot [bool]) {
            throw 'Each app needs a valid .exe file name and a checked or unchecked state.'
        }
        if (!$seen.Add($app.Image)) { throw 'Each .exe file name can appear only once.' }
        [ordered]@{ Image = $app.Image; Enabled = $app.Enabled }
    }
}

function ConvertTo-WatchdogSettings([Collections.IDictionary]$Values) {
    $result = [ordered]@{}
    $names = @(ConvertTo-WatchdogHosts $Values.TARGETS)
    $result.TARGETS = $names -join ' '
    foreach ($field in $watchdogNumbers) {
        $number = 0
        $rawValue = $Values[$field.Key]
        if ($field.Key -eq 'STARTUP_GRACE_SECONDS' -and -not $Values.Contains($field.Key)) {
            $rawValue = $watchdogDefaults[$field.Key]
        }
        if (-not [int]::TryParse([string]$rawValue, [ref]$number) -or
            $number -lt $field.Min -or $number -gt $field.Max) {
            throw ('{0} must be a whole number from {1} to {2}.' -f $field.Label, $field.Min, $field.Max)
        }
        $result[$field.Key] = $number
    }
    foreach ($key in 'FAILURE_RULE', 'REQUIRED_HOSTS', 'DRY_RUN', 'LOCK_WORKSTATION', 'SCHEDULE_SHUTDOWN', 'CLOSE_APPS') {
        $result[$key] = $watchdogDefaults[$key]
        if ($Values.Contains($key)) { $result[$key] = $Values[$key] }
    }
    if ([string]$result.FAILURE_RULE -cnotin $failureRules.Keys) { throw 'Choose a failure rule.' }
    if ($result.FAILURE_RULE -eq 'Required') {
        $required = @(ConvertTo-WatchdogHosts $result.REQUIRED_HOSTS)
        foreach ($name in $required) {
            if ($name -notin $names) { throw "Required host '$name' must also be in the monitored host list." }
        }
        $result.REQUIRED_HOSTS = $required -join ' '
    } else {
        $result.REQUIRED_HOSTS = ''
    }
    foreach ($key in 'DRY_RUN', 'LOCK_WORKSTATION', 'SCHEDULE_SHUTDOWN') {
        if ($result[$key] -isnot [bool]) { throw "$key must be true or false." }
    }
    $result.CLOSE_APPS = @(ConvertTo-WatchdogApps $result.CLOSE_APPS)
    return $result
}

function Read-WatchdogSettings {
    $script:missingAppGroups = $false
    if (-not [IO.File]::Exists($settingsPath)) { return ConvertTo-WatchdogSettings $watchdogDefaults }
    $document = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($settingsPath)) -ErrorAction Stop
    if ($document -isnot [pscustomobject]) { throw 'The settings file must contain a JSON object.' }
    $values = [ordered]@{}
    foreach ($property in $document.PSObject.Properties) {
        $values[$property.Name] = $property.Value
    }
    # Keep the saved hosts on older installations that lack a local group map.
    if ($values.CLOSE_APPS -is [array] -and $values.CLOSE_APPS[0] -is [string] -and
        ![IO.File]::Exists($legacyAppsPath)) {
        $script:missingAppGroups = $true
        $values.CLOSE_APPS = @()
        $values.DRY_RUN = $true
    }
    return ConvertTo-WatchdogSettings $values
}
# END WATCHDOG CONFIGURATION

function Write-WatchdogEvent([string]$Message) {
    $line = '{0:yyyy-MM-dd HH:mm:ss zzz}  {1}' -f [DateTimeOffset]::Now, $Message
    Write-Host $line
    try {
        [void][IO.Directory]::CreateDirectory($watchdogDirectory)
        $file = [IO.FileInfo]::new($eventPath)
        if ($file.Exists -and $file.Length -ge 1MB) {
            $archive = $eventPath + '.1'
            [IO.File]::Delete($archive)
            [IO.File]::Move($eventPath, $archive)
        }
        [IO.File]::AppendAllText($eventPath, $line + [Environment]::NewLine)
    } catch {
        Write-Warning ('Could not write event history. ' + $_.Exception.Message)
    }
}

function Get-WatchdogCheck($Settings, [hashtable]$Failures, [string[]]$Names, [string[]]$RecoveryHosts) {
    $failed = [Collections.Generic.List[string]]::new()
    $recovered = $true
    $allHostsReplied = $true
    $ping = [Net.NetworkInformation.Ping]::new()
    try {
        for ($index = 0; $index -lt $Names.Count; $index++) {
            if ($index -gt 0 -and $Settings.HOST_PING_DELAY -gt 0) {
                if ($workerProcess.WaitForExit(1000 * $Settings.HOST_PING_DELAY)) { exit 1 }
            }
            $name = $Names[$index]
            $reply = $false
            try { $reply = $ping.Send($name, 5000).Status -eq 'Success' } catch {}
            if ($reply) {
                if ($Failures[$name] -gt 0) { Write-WatchdogEvent "Reply restored from $name." }
                $Failures[$name] = 0
                Write-Host "Reply from $name."
                continue
            }
            $allHostsReplied = $false
            if ($name -in $RecoveryHosts) { $recovered = $false }
            if ($Failures[$name] -eq 0) { Write-WatchdogEvent "No reply from $name." }
            if ($Failures[$name] -lt $Settings.MAX_FAILS) { $Failures[$name]++ }
            Write-Host ('{0}: {1}/{2} consecutive misses' -f $name, $Failures[$name], $Settings.MAX_FAILS)
            if ($Failures[$name] -ge $Settings.MAX_FAILS) { $failed.Add($name) }
        }
    } finally {
        $ping.Dispose()
    }

    $triggerHosts = @($failed | Where-Object { $_ -in $RecoveryHosts })
    $triggered = if ($Settings.FAILURE_RULE -eq 'All') {
        $triggerHosts.Count -eq $Names.Count
    } else {
        $triggerHosts.Count -gt 0
    }
    return @{
        Triggered = $triggered
        TriggerHosts = $triggerHosts
        Recovered = $recovered
        AllHostsReplied = $allHostsReplied
    }
}

function Get-WatchdogAppMatches($Processes, [string[]]$Images, [int[]]$WatchdogIds) {
    # Match a single snapshot literally, including names containing brackets.
    $targets = [Collections.Generic.HashSet[string]]::new($Images, [StringComparer]::OrdinalIgnoreCase)
    foreach ($process in $Processes) {
        if ($process.Id -le 4 -or $process.Id -in $WatchdogIds) { continue }
        if ($targets.Contains($process.ProcessName + '.exe')) { $process }
    }
}

function Invoke-WatchdogResponse($Settings) {
    if ($Settings.LOCK_WORKSTATION) {
        if ($Settings.DRY_RUN) {
            Write-WatchdogEvent 'Dry run: would lock the workstation.'
        } else {
            if ($workerProcess.HasExited) { exit 1 }
            Start-Process -FilePath rundll32.exe -ArgumentList 'user32.dll,LockWorkStation' -WindowStyle Hidden
            Write-WatchdogEvent 'Requested workstation lock.'
        }
    }
    # A running worker may still have the previous version's IDs in state.xml.
    $images = foreach ($app in (ConvertTo-WatchdogApps @($Settings.CLOSE_APPS))) {
        if (!$app.Enabled) { continue }
        if ($Settings.DRY_RUN) {
            Write-WatchdogEvent ('Dry run: would force-close {0}.' -f $app.Image)
        } elseif (!$env:WATCHDOG_SUPERVISOR_PID -and $app.Image -eq 'powershell.exe') {
            Write-WatchdogEvent 'Skipped powershell.exe because this older supervisor has no recorded process ID.'
        } else {
            $app.Image
        }
    }
    if ($Settings.DRY_RUN -or !$images) { return }

    $watchdogIds = @($PID, $workerProcess.Id, [int]$env:WATCHDOG_SUPERVISOR_PID)
    $snapshot = Get-Process -ErrorAction SilentlyContinue
    try {
        foreach ($process in (Get-WatchdogAppMatches $snapshot $images $watchdogIds)) {
            $image = $process.ProcessName + '.exe'
            if ($workerProcess.HasExited) { exit 1 }
            try {
                Stop-Process -InputObject $process -Force -ErrorAction Stop
                Write-WatchdogEvent "Force-closed $image (PID $($process.Id))."
            } catch {
                Write-WatchdogEvent "Could not close $image (PID $($process.Id)). $($_.Exception.Message)"
            }
        }
    } finally {
        foreach ($process in $snapshot) { $process.Dispose() }
    }
}

function Invoke-WatchdogCommand([string]$FileName, [string]$Arguments) {
    if ($workerProcess.HasExited) { exit 1 }
    $path = Join-Path $env:SystemRoot ('System32\' + $FileName)
    $process = Start-Process -FilePath $path -ArgumentList $Arguments -WindowStyle Hidden -Wait -PassThru
    try { return $process.ExitCode }
    finally { $process.Dispose() }
}

function Initialize-WatchdogWorker([string]$Mode) {
    try {
        $settings = Read-WatchdogSettings
        if ($script:missingAppGroups) {
            Write-WatchdogEvent 'Older app groups unavailable. Running in dry run. Choose apps again in Settings.'
        }
    } catch {
        $settings = ConvertTo-WatchdogSettings $watchdogDefaults
        $settings.DRY_RUN = $true
        Write-WatchdogEvent ('Settings could not be loaded. Running in dry-run mode with defaults. ' + $_.Exception.Message)
    }

    $names = @($settings.TARGETS -split ' ')
    $failures = @{}
    foreach ($name in $names) { $failures[$name] = 0 }
    $activity = if ($settings.DRY_RUN) { 'dry run' } else { 'live' }
    Write-WatchdogEvent ('Monitoring started ({0}, {1} rule, {2} consecutive misses). Hosts: {3}.' -f
        $activity, $settings.FAILURE_RULE, $settings.MAX_FAILS, ($names -join ', '))

    if ($Mode -eq 'supervised' -and $settings.SCHEDULE_SHUTDOWN -and -not $settings.DRY_RUN) {
        $startupAbortCode = Invoke-WatchdogCommand shutdown.exe '/a'
        if ($startupAbortCode -eq 0) { Write-WatchdogEvent 'Canceled a pending shutdown at startup.' }
        elseif ($startupAbortCode -ne 1116) { Write-WatchdogEvent "Startup shutdown cancellation failed (Windows code $startupAbortCode)." }
    }

    if ($Mode -eq 'supervised' -and $settings.STARTUP_GRACE_SECONDS -gt 0) {
        Write-WatchdogEvent "Startup grace period: first check in $($settings.STARTUP_GRACE_SECONDS) seconds."
        if ($workerProcess.WaitForExit(1000 * $settings.STARTUP_GRACE_SECONDS)) { exit 1 }
    }

    return @{
        Settings = $settings
        Failures = $failures
        Responding = $false
        Countdown = $false
        Deadline = $null
        ShutdownExpired = $false
    }
}

function Invoke-WatchdogCheckStep([hashtable]$State, [string]$Mode) {
    $settings = $State.Settings
    $names = @($settings.TARGETS -split ' ')
    $recoveryHosts = $names
    if ($settings.FAILURE_RULE -eq 'Required') { $recoveryHosts = @($settings.REQUIRED_HOSTS -split ' ') }
    $clockRate = [Diagnostics.Stopwatch]::Frequency
    $wasMonitoringNormally = -not $State.Responding

    if ($Mode -eq 'interrupted') {
        $triggerDetail = 'Worker exited unexpectedly. Starting the failure response.'
        $check = @{ Triggered = $true; Recovered = $false; AllHostsReplied = $false }
    } else {
        $check = Get-WatchdogCheck $settings $State.Failures $names $recoveryHosts
        if ($workerProcess.HasExited) { exit 1 }
        $triggerDetail = 'Failure threshold reached by {0}.' -f ($check.TriggerHosts -join ', ')
    }

    if ($State.Responding -and $check.Recovered) {
        if ($State.Countdown -and -not $settings.DRY_RUN) {
            $abortCode = Invoke-WatchdogCommand shutdown.exe '/a'
            if ($abortCode -eq 0) {
                Write-WatchdogEvent 'Hosts recovered. Canceled the scheduled Windows shutdown.'
            } elseif ($abortCode -eq 1116) {
                Write-WatchdogEvent 'Hosts recovered. Windows has no shutdown pending.'
            } else {
                Write-WatchdogEvent "Hosts recovered, but Windows shutdown cancellation failed (code $abortCode). Will retry."
            }
        } else {
            $abortCode = 0
            if ($State.Countdown -and -not $State.ShutdownExpired) {
                Write-WatchdogEvent 'Dry run: hosts recovered. Would cancel the scheduled shutdown.'
            } else {
                Write-WatchdogEvent 'Hosts recovered. Resuming normal monitoring.'
            }
        }
        if ($abortCode -in 0, 1116) {
            $State.Responding = $false
            $State.Countdown = $false
            $State.Deadline = $null
            $State.ShutdownExpired = $false
        }
    }

    if (-not $State.Responding -and $check.Triggered) {
        $State.Responding = $true
        Write-WatchdogEvent $triggerDetail
        Invoke-WatchdogResponse $settings
    }

    if ($State.Responding -and $settings.SCHEDULE_SHUTDOWN -and -not $State.Countdown) {
        $seconds = 60 * $settings.SHUTDOWN_DELAY_MINUTES
        $scheduleStarted = [Diagnostics.Stopwatch]::GetTimestamp()
        if ($settings.DRY_RUN) {
            $scheduleCode = 0
            Write-WatchdogEvent "Dry run: would schedule a forced shutdown in $($settings.SHUTDOWN_DELAY_MINUTES) minutes."
        } else {
            $scheduleCode = Invoke-WatchdogCommand shutdown.exe "/s /t $seconds /f"
            if ($scheduleCode -eq 0) {
                Write-WatchdogEvent "Scheduled a forced shutdown in $($settings.SHUTDOWN_DELAY_MINUTES) minutes."
            } elseif ($scheduleCode -in 1115, 1190) {
                Write-WatchdogEvent 'Windows already has a pending shutdown.'
            } else {
                Write-WatchdogEvent "Could not schedule shutdown (Windows code $scheduleCode). Will retry while the outage continues."
            }
        }
        if ($scheduleCode -in 0, 1115, 1190) { $State.Countdown = $true }
        if ($scheduleCode -eq 0) { $State.Deadline = $scheduleStarted + ([long]$seconds * $clockRate) }
    }

    if ($null -ne $State.Deadline) {
        $remaining = [Math]::Ceiling(($State.Deadline - [Diagnostics.Stopwatch]::GetTimestamp()) / $clockRate)
        if ($remaining -le 0) {
            if (-not $settings.DRY_RUN) {
                Write-WatchdogEvent 'Shutdown deadline reached.'
                exit 64
            }
            Write-WatchdogEvent 'Dry run: shutdown deadline reached. Monitoring continues.'
            $State.ShutdownExpired = $true
            $State.Deadline = $null
        } else {
            Write-Host ('Time until {0}shutdown: {1}' -f $(if ($settings.DRY_RUN) { 'simulated ' }), [TimeSpan]::FromSeconds($remaining))
        }
    }

    if ($wasMonitoringNormally -and $check.AllHostsReplied) {
        Clear-Host
        Write-Host 'All hosts replied.'
    }

    $interval = $settings.NORMAL_INTERVAL
    if ($State.Countdown -and -not $State.ShutdownExpired) { $interval = $settings.COUNTDOWN_INTERVAL }
    if ($null -ne $State.Deadline) { $interval = [Math]::Min($interval, [Math]::Max(0, $remaining)) }
    return [int]$interval
}

if ($WorkerMode) {
    $pidPath = Join-Path $env:WATCHDOG_WORKER_DIR 'worker.pid'
    $statePath = Join-Path $env:WATCHDOG_WORKER_DIR 'state.xml'

    # A worker can start before Start-Process returns its PID to the supervisor.
    for ($attempt = 0; $attempt -lt 40 -and -not [IO.File]::Exists($pidPath); $attempt++) {
        Start-Sleep -Milliseconds 50
    }
    $workerId = [int][IO.File]::ReadAllText($pidPath)
    $workerProcess = [Diagnostics.Process]::GetProcessById($workerId)
    try {
        if ($workerProcess.HasExited) { exit 1 }
        if ($InitializeWorker) {
            $state = Initialize-WatchdogWorker $WorkerMode
            $exitCode = 0
        } else {
            $state = Import-Clixml -LiteralPath $statePath
            $exitCode = 100 + (Invoke-WatchdogCheckStep $state $WorkerMode)
        }
        if ($workerProcess.HasExited) { exit 1 }
        $state | Export-Clixml -LiteralPath $statePath -Depth 5
        exit $exitCode
    } finally {
        $workerProcess.Dispose()
    }
}

if (-not $WatchdogPath) { throw 'The path to JAM Network Watchdog.bat is required.' }

$ownsMutex = $false
$mutex = [Threading.Mutex]::new($true, 'Local\NetworkWatchdog.Supervisor', [ref]$ownsMutex)

try {
    if (-not $ownsMutex) {
        return
    }

    Add-Type -Namespace NetworkWatchdog -Name Session -MemberDefinition @"
        [System.Runtime.InteropServices.DllImport("user32.dll")]
        public static extern int GetSystemMetrics(int index);
"@

    # SM_SHUTTINGDOWN is set while the Windows session is ending.
    $sessionEndingMetric = 0x2000
    $mode = 'supervised'
    $cmdPath = Join-Path $env:SystemRoot 'System32\cmd.exe'
    $env:WATCHDOG_LAUNCHER = $WatchdogPath
    $env:WATCHDOG_RUNTIME = $PSCommandPath
    $env:WATCHDOG_SUPERVISOR_PID = [string]$PID

    while ([NetworkWatchdog.Session]::GetSystemMetrics($sessionEndingMetric) -eq 0) {
        if (-not (Test-Path -LiteralPath $WatchdogPath -PathType Leaf)) {
            throw "Missing JAM Network Watchdog batch file: $WatchdogPath"
        }

        $workerDirectory = Join-Path ([IO.Path]::GetTempPath()) ('NetworkWatchdog-' + [guid]::NewGuid().ToString('N'))
        [void][IO.Directory]::CreateDirectory($workerDirectory)
        $pidPath = Join-Path $workerDirectory 'worker.pid'
        $temporaryPidPath = $pidPath + '.tmp'
        $env:WATCHDOG_WORKER_DIR = $workerDirectory
        $worker = $null
        try {
            # Use a separate console. Expand the batch path once, including any literal percent signs in it.
            $arguments = '/d /v:off /c ""%WATCHDOG_LAUNCHER%" {0}"' -f $mode
            $worker = Start-Process -FilePath $cmdPath -ArgumentList $arguments -WindowStyle Minimized -PassThru
            [IO.File]::WriteAllText($temporaryPidPath, [string]$worker.Id)
            [IO.File]::Move($temporaryPidPath, $pidPath)
            $worker.WaitForExit()
            if ($worker.ExitCode -eq 64) {
                break
            }
        } finally {
            if ($worker) { $worker.Dispose() }
            try {
                [IO.File]::Delete($temporaryPidPath)
                [IO.File]::Delete($pidPath)
                [IO.File]::Delete((Join-Path $workerDirectory 'state.xml'))
                [IO.Directory]::Delete($workerDirectory)
            } catch [IO.IOException] {
                Write-Warning ('Could not clean up worker state. ' + $_.Exception.Message)
            }
        }

        $mode = 'interrupted'
        # Give Windows time to signal logoff and avoid rapid relaunches on a crash.
        Start-Sleep -Milliseconds 1000
    }
} catch {
    $logPath = Join-Path $PSScriptRoot 'watchdog-supervisor.log'
    Add-Content -LiteralPath $logPath -Value ('{0:s} {1}' -f (Get-Date), $_.Exception.Message)
    throw
} finally {
    if ($ownsMutex) {
        $mutex.ReleaseMutex()
    }
    $mutex.Dispose()
}
