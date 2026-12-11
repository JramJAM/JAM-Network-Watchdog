$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()
. (Join-Path $PSScriptRoot 'watchdog-theme.ps1')

$watchdogPath = Join-Path (Split-Path -Parent $PSScriptRoot) 'watchdog.bat'
$source = [IO.File]::ReadAllText($watchdogPath)
$config = [regex]::Match($source, '(?ms)^# BEGIN WATCHDOG CONFIGURATION\r?\n(.*?)^# END WATCHDOG CONFIGURATION\s*$')
if (-not $config.Success) { throw 'Watchdog settings definitions could not be found.' }
. ([scriptblock]::Create($config.Groups[1].Value))

$appearancePath = Join-Path $watchdogDirectory 'appearance.txt'
$savedMode = Get-Content -LiteralPath $appearancePath -Raw -ErrorAction SilentlyContinue
$script:preferredMode = "$savedMode".Trim()
if ($script:preferredMode -notin 'Light', 'Dark') { $script:preferredMode = 'System' }

function Write-SettingsFile([string]$path, [string]$content) {
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))
    $temporary = $path + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
    try {
        [IO.File]::WriteAllText($temporary, $content)
        try { [IO.File]::Move($temporary, $path) }
        catch [IO.IOException] {
            if (-not [IO.File]::Exists($path)) { throw }
            [IO.File]::Replace($temporary, $path, [NullString]::Value)
        }
    } finally { [IO.File]::Delete($temporary) }
}

$form = [Windows.Forms.Form]@{
    Text = 'Watchdog Settings'
    ClientSize = [Drawing.Size]::new(650, 646)
    FormBorderStyle = 'FixedDialog'
    MaximizeBox = $false
    StartPosition = 'CenterScreen'
    AutoScaleMode = 'Dpi'
    Font = [Drawing.Font]::new([Drawing.SystemFonts]::MessageBoxFont.FontFamily, 10)
}

function Add-Label($parent, $caption, $x, $y, $width, $height) {
    $label = [WatchdogAppearance.Label]@{
        Text = $caption
        Location = [Drawing.Point]::new($x, $y)
        Size = [Drawing.Size]::new($width, $height)
    }
    $parent.Controls.Add($label)
    return $label
}
function Add-Button($parent, $caption, $x, $y, $width) {
    $button = [Windows.Forms.Button]@{
        Text = $caption
        Location = [Drawing.Point]::new($x, $y)
        Size = [Drawing.Size]::new($width, 32)
        UseVisualStyleBackColor = $true
    }
    $parent.Controls.Add($button)
    return $button
}
function Add-TextBox($parent, $name, $x, $y, $width, $height) {
    $box = [Windows.Forms.TextBox]@{
        Multiline = $true
        ScrollBars = 'Vertical'
        Location = [Drawing.Point]::new($x, $y)
        Size = [Drawing.Size]::new($width, $height)
        AccessibleName = $name
    }
    $parent.Controls.Add($box)
    return $box
}
function Add-CheckBox($parent, $caption, $x, $y) {
    $box = [Windows.Forms.CheckBox]@{
        Text = $caption
        Location = [Drawing.Point]::new($x, $y)
        Size = [Drawing.Size]::new(550, 27)
    }
    $parent.Controls.Add($box)
    return $box
}

$title = Add-Label $form 'Watchdog settings' 20 14 388 34
$title.Font = [Drawing.Font]::new([Drawing.SystemFonts]::MessageBoxFont.FontFamily, 18, [Drawing.FontStyle]::Bold)
$modeTip = [Windows.Forms.ToolTip]::new()
$symbolFont = [Drawing.Font]::new('Segoe MDL2 Assets', 13)
$followWindows = Add-Button $form 'Follow Windows' 418 15 156
$modeButton = Add-Button $form '' 584 15 46
$modeButton.Font = $symbolFont
function Set-ColorMode([string]$nextMode) {
    try {
        Write-SettingsFile $appearancePath $nextMode
    } catch {
        Show-SettingsError "Could not save the color mode. $($_.Exception.Message)"
        return
    }
    $script:preferredMode = $nextMode
    Update-WindowsAppearance
}
$followWindows.Add_Click({ Set-ColorMode 'System' })
$modeButton.Add_Click({
    if ((Get-WindowsAppearance).Dark) { Set-ColorMode 'Light' }
    else { Set-ColorMode 'Dark' }
})
$tabs = [WatchdogAppearance.Tabs]@{
    Location = [Drawing.Point]::new(20, 58)
    Size = [Drawing.Size]::new(610, 486)
}
$form.Controls.Add($tabs)
$monitor = [Windows.Forms.TabPage]::new('Monitoring')
$response = [Windows.Forms.TabPage]::new('Failure response')
$history = [Windows.Forms.TabPage]::new('Event history')
foreach ($tab in $monitor, $response, $history) {
    $tabs.TabPages.Add($tab)
}

$null = Add-Label $monitor 'Monitored hosts (one hostname or IP address per line)' 16 12 568 24
$hostBox = Add-TextBox $monitor 'Monitored hosts' 16 38 568 65
$testButton = Add-Button $monitor 'Test hosts' 16 112 105
$testStatus = Add-Label $monitor 'Ping the hosts entered above.' 132 117 440 24
$testOutput = Add-TextBox $monitor 'Host test results' 16 152 568 61
$testOutput.ReadOnly = $true

$null = Add-Label $monitor 'Failure rule' 16 227 115 24
$ruleBox = [Windows.Forms.ComboBox]@{
    DropDownStyle = 'DropDownList'
    Location = [Drawing.Point]::new(141, 224)
    Size = [Drawing.Size]::new(443, 27)
    AccessibleName = 'Failure rule'
}
$ruleKeys = @($failureRules.Keys)
$ruleBox.Items.AddRange([object[]]@($failureRules.Values))
$monitor.Controls.Add($ruleBox)
$ruleHint = Add-Label $monitor '' 16 256 568 24
$requiredLabel = Add-Label $monitor 'Required hosts (from the monitored list)' 16 282 568 24
$requiredBox = Add-TextBox $monitor 'Required hosts' 16 306 568 38

$inputs = @{}
$monitorY = 350
$responseY = 366
foreach ($field in $watchdogNumbers) {
    if ($field.Key -in 'COUNTDOWN_INTERVAL', 'SHUTDOWN_DELAY_MINUTES') {
        $page = $response
        $y = $responseY
        $responseY += 30
    } else {
        $page = $monitor
        $y = $monitorY
        $monitorY += 26
    }
    $null = Add-Label $page $field.Label 16 ($y + 2) 390 24
    $inputBox = [Windows.Forms.NumericUpDown]@{
        Minimum = $field.Min
        Maximum = $field.Max
        Location = [Drawing.Point]::new(428, $y)
        Size = [Drawing.Size]::new(156, 27)
        AccessibleName = $field.Label
    }
    $page.Controls.Add($inputBox)
    $inputs[$field.Key] = $inputBox
}

$dryRun = Add-CheckBox $response 'Dry run' 16 14
$null = Add-Label $response 'Log and simulate the selected actions without locking Windows, closing apps, or changing a pending shutdown.' 36 42 540 50
$null = Add-Label $response 'When Watchdog detects a failure or its worker closes unexpectedly' 16 105 568 27
$lock = Add-CheckBox $response 'Lock the workstation' 16 138
$null = Add-Label $response 'Force-close selected apps' 16 178 568 24
$appBoxes = @{}
$appY = 203
foreach ($key in $watchdogApps.Keys) {
    $appBoxes[$key] = Add-CheckBox $response $watchdogApps[$key].Label 32 $appY
    $appY += 27
}
$shutdown = Add-CheckBox $response 'Schedule a forced shutdown' 16 327

$null = Add-Label $history 'Latest events from monitoring, failure responses, and recovery.' 16 15 568 27
$historyBox = Add-TextBox $history 'Watchdog event history' 16 48 568 350
$historyBox.ReadOnly = $true
$refresh = Add-Button $history 'Refresh' 16 409 102
$historyStatus = Add-Label $history '' 129 416 455 23

$status = Add-Label $form 'Saved settings take effect the next time the updated Watchdog starts.' 20 550 610 22
$startupStatus = Add-Label $form '' 20 573 610 24
$reset = Add-Button $form 'Restore defaults' 20 603 145
$save = Add-Button $form 'Save' 441 603 89
$close = Add-Button $form 'Close' 541 603 89
$form.CancelButton = $close
$close.DialogResult = 'Cancel'

function Update-RuleControls {
    $required = $ruleBox.SelectedIndex -eq [Array]::IndexOf($ruleKeys, 'Required')
    $requiredBox.Enabled = $required
    $requiredLabel.Enabled = $required
    $ruleHint.Text = if ($required) {
        'All required hosts must reply in the same check to clear a failure.'
    } else {
        'All monitored hosts must reply in the same check to clear a failure.'
    }
}
function Update-ShutdownControls {
    $inputs.COUNTDOWN_INTERVAL.Enabled = $shutdown.Checked
    $inputs.SHUTDOWN_DELAY_MINUTES.Enabled = $shutdown.Checked
}
function Set-FormValues($values) {
    $hostBox.Lines = [string[]]($values.TARGETS -split ' ')
    $ruleBox.SelectedIndex = [Array]::IndexOf($ruleKeys, $values.FAILURE_RULE)
    $requiredBox.Lines = [string[]]($values.REQUIRED_HOSTS -split ' ')
    $dryRun.Checked = $values.DRY_RUN
    $lock.Checked = $values.LOCK_WORKSTATION
    $shutdown.Checked = $values.SCHEDULE_SHUTDOWN
    foreach ($key in $appBoxes.Keys) {
        $appBoxes[$key].Checked = $key -in $values.CLOSE_APPS
    }
    foreach ($field in $watchdogNumbers) {
        $inputs[$field.Key].Value = $values[$field.Key]
    }
    Update-RuleControls
    Update-ShutdownControls
}
function Update-EventHistory {
    $recent = [Collections.Generic.Queue[string]]::new()
    try {
        foreach ($file in ($eventPath + '.1'), $eventPath) {
            try {
                $stream = [IO.File]::Open($file, 'Open', 'Read', ('ReadWrite, Delete'))
            } catch [IO.FileNotFoundException], [IO.DirectoryNotFoundException] {
                continue
            }
            try {
                $reader = [IO.StreamReader]::new($stream)
                try {
                    while ($null -ne ($line = $reader.ReadLine())) {
                        if ($recent.Count -ge 250) { [void]$recent.Dequeue() }
                        $recent.Enqueue($line)
                    }
                } finally { $reader.Dispose() }
            } finally { $stream.Dispose() }
        }
        $historyBox.Lines = $recent.ToArray()
        $historyBox.SelectionStart = $historyBox.TextLength
        $historyBox.ScrollToCaret()
        $historyStatus.Text = if ($recent.Count) {
            "Showing $($recent.Count) recent events."
        } else {
            'No events recorded yet.'
        }
    } catch {
        $historyStatus.Text = 'Could not read event history. Try refreshing.'
    }
}

$ruleBox.Add_SelectedIndexChanged({ Update-RuleControls })
$shutdown.Add_CheckedChanged({ Update-ShutdownControls })
$refresh.Add_Click({ Update-EventHistory })
$tabs.Add_SelectedIndexChanged({ if ($tabs.SelectedTab -eq $history) { Update-EventHistory } })
$reset.Add_Click({ Set-FormValues $watchdogDefaults; $status.Text = 'Defaults loaded. Click Save to apply them.' })
$save.Add_Click({
    try {
        $values = @{
            TARGETS = $hostBox.Text
            FAILURE_RULE = $ruleKeys[$ruleBox.SelectedIndex]
            REQUIRED_HOSTS = $requiredBox.Text
            DRY_RUN = $dryRun.Checked
            LOCK_WORKSTATION = $lock.Checked
            SCHEDULE_SHUTDOWN = $shutdown.Checked
            CLOSE_APPS = @($watchdogApps.Keys | Where-Object { $appBoxes[$_].Checked })
        }
        foreach ($field in $watchdogNumbers) {
            $values[$field.Key] = $inputs[$field.Key].Value
        }
        $validated = ConvertTo-WatchdogSettings $values
        Write-SettingsFile $settingsPath ($validated | ConvertTo-Json)
        $status.Text = 'Saved. Changes take effect the next time the updated Watchdog starts.'
    } catch {
        Show-SettingsError $_.Exception.Message
    }
})

$hostTest = @{ Names = @(); Index = 0; Task = $null; Ping = $null }
$timer = [Windows.Forms.Timer]@{ Interval = 75 }
$testButton.Add_Click({
    $testOutput.Clear()
    try {
        $hostTest.Names = @(ConvertTo-WatchdogHosts $hostBox.Text)
    } catch {
        $testStatus.Text = 'Check the host list.'
        $testOutput.Text = $_.Exception.Message
        return
    }
    $hostTest.Index = 0
    $testButton.Enabled = $false
    $testStatus.Text = 'Testing hosts...'
    $timer.Start()
})
$timer.Add_Tick({
    if ($hostTest.Index -ge $hostTest.Names.Count) {
        $timer.Stop()
        $testButton.Enabled = $true
        $testStatus.Text = 'Host test complete.'
        return
    }
    $name = $hostTest.Names[$hostTest.Index]
    $result = 'No reply or name could not be resolved.'
    try {
        if ($null -eq $hostTest.Task) {
            $hostTest.Ping = [Net.NetworkInformation.Ping]::new()
            $hostTest.Task = $hostTest.Ping.SendPingAsync($name, 5000)
        }
        if (-not $hostTest.Task.IsCompleted) { return }
        $reply = $hostTest.Task.GetAwaiter().GetResult()
        $result = if ($reply.Status -eq 'Success') {
            "Reply from $($reply.Address) in $($reply.RoundtripTime) ms."
        } else {
            "No reply ($($reply.Status))."
        }
    } catch {}
    if ($hostTest.Ping) { $hostTest.Ping.Dispose() }
    $hostTest.Ping = $null
    $hostTest.Task = $null
    $hostTest.Index++
    $testOutput.AppendText(('{0}  {1}' -f $name, $result) + [Environment]::NewLine)
})

try {
    Set-FormValues (Read-WatchdogSettings)
} catch {
    Set-FormValues $watchdogDefaults
    $dryRun.Checked = $true
    $status.Text = 'Saved settings could not be read. Dry-run defaults are shown.'
}
$startupFolder = [Environment]::GetFolderPath('Startup', 'DoNotVerify')
if ($startupFolder) {
    $startupCopy = Join-Path $startupFolder 'watchdog.bat'
    try {
        if ([IO.File]::Exists($startupCopy) -and [IO.File]::ReadAllText($startupCopy) -cne $source) {
            $startupStatus.Text = 'Windows Startup has a different copy. It may ignore these settings.'
        }
    } catch {
        $startupStatus.Text = 'The Windows Startup copy could not be checked.'
    }
}
# Poll on the UI thread, including during modal dialogs, so changes also reach
# controls on inactive tabs without disturbing the editor's current values.
$appearanceTimer = [Windows.Forms.Timer]@{ Interval = 750 }
$appearanceTimer.Add_Tick({ Update-WindowsAppearance })
$form.Add_Load({ Update-WindowsAppearance; $appearanceTimer.Start() })
try { [void]$form.ShowDialog() }
finally {
    $appearanceTimer.Dispose()
    $timer.Dispose()
    if ($hostTest.Ping) { $hostTest.Ping.Dispose() }
    $form.Dispose()
    $modeTip.Dispose()
    $symbolFont.Dispose()
}
