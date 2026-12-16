# Open only Settings, with a private profile and no Startup check.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
$root = Split-Path -Parent $PSScriptRoot
$editor = Join-Path $root 'src\watchdog-settings.ps1'
$catalogPath = Join-Path $root 'assets\modern-color-schemes.json'
$hash = (Get-FileHash -LiteralPath $catalogPath -Algorithm SHA256).Hash.ToLowerInvariant()
$approved = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'catalog.sha256'))
if ($approved -cne ($hash + [char]10)) { throw 'The catalog differs from the reviewed export.' }
$expectedThemes = ([IO.File]::ReadAllText($catalogPath) | ConvertFrom-Json).themes
if (!$expectedThemes.Count) { throw 'Expected a nonempty theme catalog.' }

function Assert-ThemeSelection($id) {
    if ($script:preferredMode -cne $id -or [IO.File]::ReadAllText($appearancePath) -cne $id) {
        throw 'Theme selection and saved preference differ.'
    }
}

function Test-ThemeCatalog {
    $badCatalog = Join-Path $sandbox 'malformed.json'
    if ((Read-WatchdogPalettes $badCatalog).Count) { throw 'Missing catalog did not fall back.' }
    [IO.File]::WriteAllText($badCatalog,'{broken')
    if ((Read-WatchdogPalettes $badCatalog).Count) { throw 'Malformed catalog did not fall back.' }
    Set-WatchdogAppearance 'invalid preference'
    Assert-ThemeSelection $expectedThemes[-1].id
    $ids = @($script:palettes.Keys)
    if ($ids.Count -ne $expectedThemes.Count) { throw 'Not all themes loaded.' }
    for ($i = 0; $i -lt $ids.Count; $i++) {
        $entry = $expectedThemes[$i]
        $palette = $script:palettes[$ids[$i]]
        if ($ids[$i] -cne $entry.id -or $palette.Name -cne $entry.name -or
            $palette.Dark -ne ($entry.appearance -eq 'dark') -or $palette.Swatches.Count -ne 5) {
            throw "Theme metadata or order differs at index $i."
        }
        for ($j = 0; $j -lt 5; $j++) {
            $slot = 's' + ($j + 1)
            $color = [Drawing.ColorTranslator]::FromHtml($entry.swatches.$slot)
            if ($palette.Swatches[$j].ToArgb() -ne $color.ToArgb()) { throw "Unexpected $slot in theme $i." }
        }
        foreach ($role in $entry.roles.PSObject.Properties) {
            $expected = [Drawing.ColorTranslator]::FromHtml($entry.swatches.($role.Value))
            if ($palette.Roles[$role.Name].ToArgb() -ne $expected.ToArgb()) {
                throw "Incorrect role $($role.Name) in theme $i."
            }
        }
        Set-WatchdogAppearance $entry.id
        Assert-ThemeSelection $entry.id
        $actual = Get-WindowsAppearance
        if (!$actual.Custom -or $actual.Dark -ne $palette.Dark -or $modeButton.ShowSun -eq $palette.Dark -or
            $form.BackColor.ToArgb() -ne $palette.Roles.surface.ToArgb() -or
            $hostBox.BackColor.ToArgb() -ne $palette.Roles.inputBackground.ToArgb() -or
            $save.BackColor.ToArgb() -ne $palette.Roles.primaryAction.ToArgb()) {
            throw "Theme $i did not reach the editor."
        }
        foreach ($control in $hostBox,$appList,$save,$historyBox,$ruleBox,$paletteButton,$modeButton) {
            if ([WatchdogAppearance.NativeTheme]::Contrast($control.BackColor,$control.ForeColor) -lt 4.5) {
                throw "Low contrast in theme $i on $($control.AccessibleName)."
            }
        }
    }
}

function Invoke-ThemePicker([int]$wantedRow, [switch]$Escape) {
    # Inspect the real modal dialog on its nested message loop.
    $pickerProbe = [Windows.Forms.Timer]@{ Interval = 150 }
    $pickerState = @{ Opened = $false; Error = $null }
    $pickerProbe.Add_Tick({
        $pickerProbe.Stop()
        $popup = [Windows.Forms.Application]::OpenForms['ThemePicker']
        try {
            if (!$popup) { throw 'Missing theme picker.' }
            $choices = $popup.Controls.Find('ThemeList',$true)[0]
            $done = $popup.Controls.Find('DoneTheme',$true)[0]
            if ($popup.Text -cne 'Color themes' -or $done.Text -cne 'Done' -or
                $popup.CancelButton -ne $done -or $popup.AcceptButton -ne $done) {
                throw 'Expected a single Done action and Escape to close.'
            }
            if (!$choices.AccessibleName -or !$choices.TabStop -or $choices.DrawMode -eq 'Normal' -or
                $choices.Items.Count -ne ($expectedThemes.Count + 1) -or
                $choices.GetItemText($choices.Items[0]) -cne 'System Default') {
                throw 'The accessible swatch list or System Default option is missing.'
            }
            for ($row = 0; $row -lt $expectedThemes.Count; $row++) {
                if ($choices.GetItemText($choices.Items[$row + 1]) -cne $expectedThemes[$row].name) {
                    throw "Unexpected palette label at index $row."
                }
            }
            $choices.SelectedIndex = $wantedRow
            $expected = if ($wantedRow) { $expectedThemes[$wantedRow - 1].id } else { 'System' }
            Assert-ThemeSelection $expected
            if (!$popup.Visible) { throw 'Selection closed the gallery.' }
            if ($Escape) {
                # Route WM_KEYDOWN through the list and its parent without sending keys to the desktop.
                $key = [Windows.Forms.Message]::Create($choices.Handle, 0x100, [intptr]27, [intptr]::Zero)
                if (!$choices.PreProcessMessage([ref]$key)) { throw 'The picker did not handle Escape.' }
            } else { $done.PerformClick() }
            if ($popup.DialogResult -ne 'Cancel') { throw 'Done or Escape did not dismiss the picker.' }
            $pickerState.Opened = $true
        } catch {
            $pickerState.Error = $_
            foreach ($child in @($form.OwnedForms)) { $child.Close() }
        }
    })
    try {
        $pickerProbe.Start()
        $paletteButton.PerformClick()
        if ($pickerState.Error) { throw $pickerState.Error }
        if ($form.ActiveControl -ne $paletteButton) { throw 'Closing the picker did not restore palette focus.' }
        if (!$pickerState.Opened) { throw 'The palette button did not open its dialog.' }
    } finally { $pickerProbe.Dispose() }
}

function Assert-ModeButton([bool]$dark) {
    $action = if ($dark) { 'Switch to light mode' } else { 'Switch to dark mode' }
    if (!$modeButton.Enabled -or $modeButton.ShowSun -eq $dark -or
        $modeButton.AccessibleName -cne $action -or $modeTip.GetToolTip($modeButton) -cne $action) {
        throw 'The mode icon or next action does not match the current appearance.'
    }
}

function Test-Palette {
    # Simulate text scaling and contrast changes only inside this call.
    $readAppearance = (Get-Command Get-WindowsAppearance).ScriptBlock
    $display = @{ Contrast = $false; Scale = 1 }
    function Get-WindowsAppearance {
        $appearance = & $readAppearance $display.Contrast
        $appearance.Scale = $display.Scale
        return $appearance
    }
    foreach ($factor in 2,1) {
        $display.Scale = $factor
        Update-WindowsAppearance
        if (!$paletteButton.Visible -or !$paletteButton.AccessibleName -or !$paletteButton.TabStop -or
            $paletteButton.Size -ne $modeButton.Size -or $paletteButton.Right -gt $modeButton.Left -or $paletteButton.Top -ne $modeButton.Top -or
            $paletteButton.Left -lt $title.Right -or $paletteButton.TabIndex -ge $modeButton.TabIndex) {
            throw 'Expected an accessible palette button between the heading and the sun/moon button.'
        }
    }
    Assert-ThemeSelection $expectedThemes[-1].id
    if (!(Get-WindowsAppearance).Custom) { throw 'Saved palette was not restored.' }
    Test-ThemeCatalog
    Invoke-ThemePicker 0 -Escape
    Assert-ThemeSelection 'System'
    Invoke-ThemePicker 1
    Assert-ThemeSelection $expectedThemes[0].id
    $display.Contrast = $true
    Update-WindowsAppearance
    if ($paletteButton.Enabled -or !$modeButton.Enabled -or (Get-WindowsAppearance).Custom -or
        $hostBox.ForeColor -ne [Drawing.SystemColors]::WindowText) { throw 'Contrast mode did not take priority.' }
    $display.Contrast = $false
    Update-WindowsAppearance
    Assert-ThemeSelection $expectedThemes[0].id
    if (!(Get-WindowsAppearance).Custom) { throw 'The custom theme did not resume after contrast mode.' }
    foreach ($kind in 'light','dark') {
        $scheme = $expectedThemes | Where-Object appearance -eq $kind | Select-Object -First 1
        if (!$scheme) { throw "Missing $kind test palette." }
        Invoke-ThemePicker ([array]::IndexOf($expectedThemes,$scheme) + 1) -Escape:($kind -eq 'dark')
        Assert-ThemeSelection $scheme.id
        $selected = Get-WindowsAppearance
        $dark = $kind -eq 'dark'
        if (!$selected.Custom -or $selected.Dark -ne $dark) { throw 'Closing the picker changed the theme.' }
        Assert-ModeButton $dark
        $modeButton.PerformClick()
        $switched = Get-WindowsAppearance
        if ($switched.Custom -or $switched.Dark -eq $dark) { throw 'The sun/moon button did not switch modes.' }
        Assert-ModeButton (!$dark)
        $saved = if ($switched.WindowsDark -eq $switched.Dark) { 'System' } elseif ($dark) { 'Light' } else { 'Dark' }
        Assert-ThemeSelection $saved
    }
    Invoke-ThemePicker 1
    $display.Contrast = $true
    Update-WindowsAppearance
    $modeButton.PerformClick()
    Assert-ThemeSelection 'System'
    $display.Contrast = $false
    Update-WindowsAppearance
    Invoke-ThemePicker 0
    Assert-ThemeSelection 'System'
    $automatic = Get-WindowsAppearance
    if ($automatic.Custom -or $automatic.Dark -ne $automatic.WindowsDark) { throw 'System Default did not resume.' }
}

$originalLocal = $env:LOCALAPPDATA
$temp = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
$folderName = 'JAM-Watchdog-palette-' + [guid]::NewGuid().ToString('N')
$sandbox = Join-Path $temp $folderName
$fixture = Join-Path $sandbox 'NetworkWatchdog\appearance.txt'
$probe = [Windows.Forms.Timer]@{ Interval = 150 }
$check = @{ Done = $false; Error = $null }
$probe.Add_Tick({
    $probe.Stop()
    try {
        if ($appearancePath -ne $fixture -or !$dryRun.Checked) { throw 'Expected an isolated dry-run profile.' }
        Test-Palette
        if (Test-Path -LiteralPath $settingsPath) { throw 'Appearance changed the monitoring configuration.' }
        $check.Done = $true
    } catch {
        $check.Error = $_
    } finally { $form.Close() }
})
if (Test-Path -LiteralPath $sandbox) { throw 'Test directory already exists.' }
try {
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $fixture))
    $env:LOCALAPPDATA = $sandbox
    [IO.File]::WriteAllText($fixture,$expectedThemes[-1].id)
    $probe.Start()
    . $editor -SkipStartupCheck
    if ($check.Error) { throw $check.Error }
    if (!$check.Done) { throw 'Settings exited before completing palette checks.' }
} finally {
    $probe.Dispose()
    $env:LOCALAPPDATA = $originalLocal
    if (Test-Path -LiteralPath $sandbox) {
        $item = Get-Item -LiteralPath $sandbox
        if ($item.FullName -ne [IO.Path]::Combine($temp,$folderName) -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw 'Unexpected test directory.'
        }
        Remove-Item -LiteralPath $item.FullName -Recurse -Force
        if (Test-Path -LiteralPath $sandbox) { throw 'Test directory remains.' }
    }
}
"PASS: $($expectedThemes.Count) reviewed palettes, picker, scaling, saved mode, high contrast and System Default."
