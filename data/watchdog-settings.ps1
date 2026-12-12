$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()
. (Join-Path $PSScriptRoot 'watchdog-theme.ps1')

$productName = 'JAM Network Watchdog'
$watchdogPath = Join-Path (Split-Path -Parent $PSScriptRoot) "$productName.bat"
$source = [IO.File]::ReadAllText($watchdogPath)
$config = [regex]::Match($source, '(?ms)^# BEGIN WATCHDOG CONFIGURATION\r?\n(.*?)^# END WATCHDOG CONFIGURATION\s*$')
if (-not $config.Success) { throw "Could not find the settings definitions in $productName.bat." }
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
    Text = "$productName Settings"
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

$title = Add-Label $form $productName 20 14 388 34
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
$null = Add-Label $response 'Log the selected actions without performing them.' 36 42 540 25
$null = Add-Label $response 'When a host check triggers a response or the monitor closes unexpectedly' 16 72 568 24
$lock = Add-CheckBox $response 'Lock the workstation' 16 95
$null = Add-Label $response 'Force-close checked apps (all matching instances)' 16 135 435 24
$appList = [Windows.Forms.ListView]@{
    Location = [Drawing.Point]::new(16, 161)
    Size = [Drawing.Size]::new(435, 153)
    AccessibleName = 'Apps to force-close'
    View = 'Details'
    HeaderStyle = 'None'
    CheckBoxes = $true
    FullRowSelect = $true
    HideSelection = $false
    ShowItemToolTips = $true
}
[void]$appList.Columns.Add('Executable', -2)
$response.Controls.Add($appList)
$addApp = Add-Button $response 'Add app...' 464 134 120
$browseApps = Add-Button $response 'Browse...' 464 171 120
$editApp = Add-Button $response 'Edit...' 464 208 120
$removeApp = Add-Button $response 'Remove' 464 245 120
$uncheckApps = Add-Button $response 'Uncheck all' 464 282 120
$modeTip.SetToolTip($addApp, 'Type an .exe name or choose a running process.')
$modeTip.SetToolTip($browseApps, 'Add one or more .exe files by name.')
$shutdown = Add-CheckBox $response 'Schedule a forced shutdown' 16 327

$null = Add-Label $history 'Latest events from monitoring, failure responses, and recovery.' 16 15 568 27
$historyBox = Add-TextBox $history "$productName event history" 16 48 568 350
$historyBox.ReadOnly = $true
$refresh = Add-Button $history 'Refresh' 16 409 102
$historyStatus = Add-Label $history '' 129 416 455 23

$status = Add-Label $form "Saved settings take effect when $productName restarts." 20 550 610 22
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
function Update-AppControls {
    $editApp.Enabled = $appList.SelectedItems.Count -eq 1
    $removeApp.Enabled = $appList.SelectedItems.Count -gt 0
    $uncheckApps.Enabled = $appList.Items.Count -gt 0
    $appList.Columns[0].Width = -2
}
function Add-AppItem([string]$Image, [bool]$Enabled) {
    $item = [Windows.Forms.ListViewItem]::new($Image)
    $item.Checked = $Enabled
    $item.ToolTipText = $Image
    [void]$appList.Items.Add($item)
    return $item
}
function Get-AppEntries {
    foreach ($item in $appList.Items) {
        [ordered]@{ Image = $item.Text; Enabled = $item.Checked }
    }
}
function Find-AppItem([string]$Image) {
    foreach ($item in $appList.Items) {
        if ([string]::Equals($item.Text, $Image, [StringComparison]::OrdinalIgnoreCase)) { return $item }
    }
}
function Select-AppItem($item) {
    $appList.SelectedItems.Clear()
    $item.Selected = $true
    $item.Focused = $true
    $item.EnsureVisible()
    [void]$appList.Focus()
    Update-AppControls
}
function Show-AppEditor($item) {
    $dialog = [Windows.Forms.Form]@{
        Text = $(if ($item) { 'Edit app' } else { 'Add app' })
        StartPosition = 'CenterParent'
        FormBorderStyle = 'FixedDialog'
        MaximizeBox = $false
        MinimizeBox = $false
        ClientSize = [Drawing.Size]::new(460, 175)
        Font = $form.Font
    }
    try {
        $null = Add-Label $dialog 'Type an .exe file name or choose a running process.' 16 15 428 24
        $nameBox = [Windows.Forms.ComboBox]@{
            Location = [Drawing.Point]::new(16, 42)
            Size = [Drawing.Size]::new(428, 27)
            AccessibleName = 'Executable file name'
            DropDownStyle = 'DropDown'
            AutoCompleteMode = 'Suggest'
            AutoCompleteSource = 'ListItems'
        }
        $dialog.Controls.Add($nameBox)
        $running = foreach ($process in (Get-Process -ErrorAction SilentlyContinue)) {
            try {
                if ($process.Id -gt 4 -and $process.ProcessName) { $process.ProcessName + '.exe' }
            } finally { $process.Dispose() }
        }
        $nameBox.Items.AddRange([object[]]@($running | Sort-Object -Unique))
        if ($item) { $nameBox.Text = $item.Text }
        $hint = Add-Label $dialog 'Use the name from Task Manager > Details, for example notepad.exe.' 16 77 428 42
        $confirm = Add-Button $dialog $(if ($item) { 'Apply' } else { 'Add' }) 254 127 90
        $cancel = Add-Button $dialog 'Cancel' 354 127 90
        $cancel.DialogResult = 'Cancel'
        $dialog.AcceptButton = $confirm
        $dialog.CancelButton = $cancel
        $confirm.Add_Click({
            $image = $nameBox.Text.Trim()
            $existing = Find-AppItem $image
            if (!(Test-WatchdogImage $image)) {
                $hint.Text = 'Enter just the .exe file name, without a path, wildcards or arguments.'
            } elseif ($existing -and $existing -ne $item) {
                $hint.Text = 'This app is already listed. Check its box to enable it.'
            } else {
                $dialog.DialogResult = 'OK'
            }
        })
        $dialog.Add_Load({ $script:appearanceKey = ''; Update-WindowsAppearance })
        if ($dialog.ShowDialog($form) -eq 'OK') {
            $image = $nameBox.Text.Trim()
            if ($item) {
                $item.Text = $image
                $item.ToolTipText = $image
            } else {
                $item = Add-AppItem $image $true
            }
            Select-AppItem $item
            $status.Text = 'App list changed. Click Save to apply it.'
        }
    } finally { $dialog.Dispose() }
}
function Add-AppFiles([string[]]$names) {
    foreach ($image in $names) {
        if (!(Test-WatchdogImage $image)) {
            $status.Text = 'Choose only .exe files. No apps were added.'
            return
        }
    }
    $added = 0
    foreach ($image in $names) {
        $item = Find-AppItem $image
        if (!$item) {
            $item = Add-AppItem $image $true
            $added++
        }
    }
    if ($item) { Select-AppItem $item }
    $status.Text = "Added $added of $($names.Count). Existing entries kept their check marks. Click Save to apply."
}
$appList.Add_SelectedIndexChanged({ Update-AppControls })
$appList.Add_ItemCheck({
    if ($appList.Focused) { $status.Text = 'App selection changed. Click Save to apply it.' }
})
$addApp.Add_Click({ Show-AppEditor $null })
$editApp.Add_Click({ Show-AppEditor $appList.SelectedItems[0] })
$browseApps.Add_Click({
    $picker = [Windows.Forms.OpenFileDialog]@{
        Title = 'Add apps by file name'
        Filter = 'Applications (*.exe)|*.exe'
        Multiselect = $true
        RestoreDirectory = $true
    }
    try {
        if ($picker.ShowDialog($form) -eq 'OK') { Add-AppFiles $picker.SafeFileNames }
    } finally { $picker.Dispose() }
})
$removeApp.Add_Click({
    foreach ($item in @($appList.SelectedItems)) { $item.Remove() }
    Update-AppControls
    $status.Text = 'App list changed. Click Save to apply it.'
})
$uncheckApps.Add_Click({
    foreach ($item in $appList.Items) { $item.Checked = $false }
    $status.Text = 'No apps checked. Click Save to apply this selection.'
})

function Set-FormValues($values) {
    $hostBox.Lines = [string[]]($values.TARGETS -split ' ')
    $ruleBox.SelectedIndex = [Array]::IndexOf($ruleKeys, $values.FAILURE_RULE)
    $requiredBox.Lines = [string[]]($values.REQUIRED_HOSTS -split ' ')
    $dryRun.Checked = $values.DRY_RUN
    $lock.Checked = $values.LOCK_WORKSTATION
    $shutdown.Checked = $values.SCHEDULE_SHUTDOWN
    $appList.BeginUpdate()
    try {
        $appList.Items.Clear()
        foreach ($app in $values.CLOSE_APPS) {
            $null = Add-AppItem $app.Image $app.Enabled
        }
    } finally { $appList.EndUpdate() }
    Update-AppControls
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
            CLOSE_APPS = @(Get-AppEntries)
        }
        foreach ($field in $watchdogNumbers) {
            $values[$field.Key] = $inputs[$field.Key].Value
        }
        $validated = ConvertTo-WatchdogSettings $values
        Write-SettingsFile $settingsPath ($validated | ConvertTo-Json -Depth 4)
        $status.Text = "Saved. Changes take effect when $productName restarts."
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
    if ($script:missingAppGroups) {
        $status.Text = 'Older app groups unavailable. Dry run is on. Choose apps again before saving.'
    } elseif ([IO.File]::Exists($settingsPath)) {
        $status.Text = 'Loaded saved settings from this Windows account. All copies share them.'
    }
} catch {
    Set-FormValues $watchdogDefaults
    $dryRun.Checked = $true
    $status.Text = 'Saved settings could not be read. Dry-run defaults are shown.'
}
$startupFolder = [Environment]::GetFolderPath('Startup', 'DoNotVerify')
if ($startupFolder) {
    $startupCopy = Join-Path $startupFolder "$productName.bat"
    $legacyCopy = Join-Path $startupFolder 'watchdog.bat'
    try {
        if ([IO.File]::Exists($legacyCopy)) {
            $startupStatus.Text = 'Windows Startup still has an older launcher. See the upgrade steps in README.md.'
        } elseif ([IO.File]::Exists($startupCopy) -and [IO.File]::ReadAllText($startupCopy) -cne $source) {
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
