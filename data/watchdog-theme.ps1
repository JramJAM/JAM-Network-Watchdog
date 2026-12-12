# Read personalization through Windows APIs in the settings UI's STA.
Add-Type -Path (Join-Path $PSScriptRoot 'watchdog-theme.cs') -ReferencedAssemblies System.Drawing,System.Windows.Forms
$windowsUI = [Windows.UI.ViewManagement.UISettings,Windows.UI.ViewManagement,ContentType=WindowsRuntime]::new()

function Get-WindowsColor($role) {
    $color = $windowsUI.GetColorValue($role)
    return [Drawing.Color]::FromArgb($color.R, $color.G, $color.B)
}

function Get-WindowsAppearance {
    $contrast = [Windows.Forms.SystemInformation]::HighContrast
    $background = Get-WindowsColor Background
    $foreground = Get-WindowsColor Foreground
    $windowsDark = $foreground.GetBrightness() -gt $background.GetBrightness()
    $dark = $windowsDark
    if (!$contrast -and $script:preferredMode -in 'Dark', 'Light') {
        $dark = $script:preferredMode -eq 'Dark'
        if ($dark -ne $windowsDark) {
            $background, $foreground = $foreground, $background
        }
    }
    $accent = if ($dark) { Get-WindowsColor AccentLight1 } else { Get-WindowsColor AccentDark1 }
    $panel = [WatchdogAppearance.NativeTheme]::Tint($background,$foreground,7)
    $inputColor = $background
    $border = [WatchdogAppearance.NativeTheme]::Tint($background,$foreground,42)
    if ($contrast) {
        $dark = $false
        $panel = [Drawing.SystemColors]::Control
        $inputColor = [Drawing.SystemColors]::Window
        $foreground = [Drawing.SystemColors]::ControlText
        $accent = [Drawing.SystemColors]::WindowText
        $border = [Drawing.SystemColors]::WindowFrame
    } elseif ($dark) {
        $panel = [WatchdogAppearance.NativeTheme]::ReadDarkSurface('ImmersiveDarkChromeMedium',
            [WatchdogAppearance.NativeTheme]::Tint($background, $foreground, 13))
        $inputColor = [WatchdogAppearance.NativeTheme]::ReadDarkSurface('ImmersiveDarkChromeMediumLow',
            [WatchdogAppearance.NativeTheme]::Tint($panel, $foreground, 5))
        $border = [WatchdogAppearance.NativeTheme]::Tint($panel, $foreground, 42)
    }
    return @{
        Dark = $dark; SwitchDark = $($contrast -and $windowsDark -or $dark)
        Contrast = $contrast; Panel = $panel; Input = $inputColor
        Text = $foreground; Accent = $accent; Border = $border
        Effects = !$contrast -and $windowsUI.AdvancedEffectsEnabled
        Scale = [single]$windowsUI.TextScaleFactor
        Family = [Drawing.SystemFonts]::MessageBoxFont.FontFamily.Name
    }
}

function Set-ControlAppearance($control, $theme) {
    $control.BackColor = $theme.Panel
    $control.ForeColor = $theme.Text
    if ($control -is [WatchdogAppearance.Label]) {
        $control.DisabledInk = if ($theme.Contrast) { [Drawing.SystemColors]::GrayText } else {
            [WatchdogAppearance.NativeTheme]::Tint($theme.Panel,$theme.Text,65)
        }
    }
    if ($control -is [Windows.Forms.TextBoxBase] -or $control -is [Windows.Forms.UpDownBase] -or
        $control -is [Windows.Forms.ComboBox] -or $control -is [Windows.Forms.ListView]) {
        $control.BackColor = $theme.Input
        if ($theme.Contrast) { $control.ForeColor = [Drawing.SystemColors]::WindowText }
    }
    if ($control -is [Windows.Forms.ButtonBase]) {
        $control.FlatStyle = if ($theme.Contrast) { 'System' } else { 'Flat' }
        $control.FlatAppearance.BorderColor = $theme.Border
        if ($control -is [Windows.Forms.Button] -and $control -eq $save -and !$theme.Contrast) {
            $control.FlatAppearance.BorderColor = $theme.Accent
        }
    }
    if ($control -is [WatchdogAppearance.Tabs]) {
        $control.Surface = $theme.Panel
        $control.Ink = $theme.Text
        $control.Accent = $theme.Accent
    }
    if ($control -is [Windows.Forms.Form]) {
        [WatchdogAppearance.NativeTheme]::Frame($control,$theme.Dark,$theme.Effects)
    } else {
        [WatchdogAppearance.NativeTheme]::Child($control,$theme.Dark)
    }
    foreach ($child in $control.Controls) {
        Set-ControlAppearance $child $theme
    }
    $control.Invalidate()
}

function Update-WindowsAppearance {
    $theme = Get-WindowsAppearance
    $followWindows.Visible = !$theme.Contrast -and $script:preferredMode -ne 'System'
    $key = ($theme.Keys | Sort-Object | ForEach-Object {
        $value = $theme[$_]
        if ($value -is [Drawing.Color]) { $value.ToArgb() } else { [string]$value }
    }) -join '|'
    if ($key -eq $script:appearanceKey) { return }
    $script:appearanceKey = $key
    $modeButton.Enabled = !$theme.Contrast
    $modeButton.Text = if ($theme.SwitchDark) { [char]0xE708 } else { [char]0xE706 }
    $action = if ($theme.Contrast) { 'Windows contrast theme is active' }
        elseif ($theme.Dark) { 'Switch to light mode' } else { 'Switch to dark mode' }
    $modeButton.AccessibleName = $action
    $modeTip.SetToolTip($modeButton, $action)
    [WatchdogAppearance.NativeTheme]::Menus($theme.Contrast, $theme.Dark)
    foreach ($window in @([Windows.Forms.Application]::OpenForms)) {
        Set-ControlAppearance $window $theme
        if (!$window.Tag) {
            $window.Tag = @{ Scale = [single]1; Size = $window.ClientSize }
        }
        $previousScale = $window.Tag.Scale
        if ($previousScale -ne $theme.Scale) {
            $window.AutoScrollPosition = [Drawing.Point]::Empty
            $ratio = $theme.Scale / $previousScale
            $window.Scale([Drawing.SizeF]::new($ratio,$ratio))
            $desired = [Drawing.Size]::new($window.Tag.Size.Width * $theme.Scale, $window.Tag.Size.Height * $theme.Scale)
            $work = [Windows.Forms.Screen]::FromControl($window).WorkingArea
            $window.AutoScroll = $true
            $window.AutoScrollMinSize = $desired
            $window.ClientSize = [Drawing.Size]::new([Math]::Min($desired.Width,$work.Width - 28), [Math]::Min($desired.Height,$work.Height - 60))
            $window.Top = [Math]::Max($work.Top, [Math]::Min($window.Top,$work.Bottom - $window.Height))
            $window.Left = [Math]::Max($work.Left, [Math]::Min($window.Left,$work.Right - $window.Width))
        }
        $window.Tag.Scale = $theme.Scale
        if ($window.Font.Name -ne $theme.Family -or $window.Font.Size -ne (10 * $theme.Scale)) {
            $window.Font = [Drawing.Font]::new($theme.Family,10 * $theme.Scale)
        }
        if ($window -eq $form -and ($title.Font.Name -ne $theme.Family -or $title.Font.Size -ne (18 * $theme.Scale))) {
            $title.Font = [Drawing.Font]::new($theme.Family,18 * $theme.Scale,[Drawing.FontStyle]::Bold)
        }
    }
}

function Show-SettingsError([string]$message) {
    $dialog = [Windows.Forms.Form]@{
        Text = 'Could not save settings'; StartPosition = 'CenterParent'
        FormBorderStyle = 'FixedDialog'; MinimizeBox = $false; MaximizeBox = $false
        Font = $form.Font; ClientSize = [Drawing.Size]::new(430,145)
    }
    $icon = [Windows.Forms.PictureBox]@{ Image = [Drawing.SystemIcons]::Error.ToBitmap(); Location = [Drawing.Point]::new(16,16); Size = [Drawing.Size]::new(32,32) }
    $dialog.Controls.Add($icon)
    $null = Add-Label $dialog $message 61 16 350 78
    $ok = Add-Button $dialog 'OK' 326 99 86
    $ok.DialogResult = 'OK'
    $dialog.AcceptButton = $ok
    $dialog.CancelButton = $ok
    $dialog.Add_Load({ $script:appearanceKey = ''; Update-WindowsAppearance })
    try { [void]$dialog.ShowDialog($form) }
    finally { $icon.Image.Dispose(); $dialog.Dispose() }
}
