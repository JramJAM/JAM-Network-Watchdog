# Read personalization through Windows APIs in the settings UI's STA.
Add-Type -Path (Join-Path $PSScriptRoot 'watchdog-theme.cs') -ReferencedAssemblies System.Drawing,System.Windows.Forms
$windowsUI = [Windows.UI.ViewManagement.UISettings,Windows.UI.ViewManagement,ContentType=WindowsRuntime]::new()

function Get-WindowsColor($role) {
    $color = $windowsUI.GetColorValue($role)
    return [Drawing.Color]::FromArgb($color.R, $color.G, $color.B)
}

function Get-WindowsAppearance([bool]$contrast = [Windows.Forms.SystemInformation]::HighContrast) {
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
    if (!$contrast) {
        $accent = [WatchdogAppearance.NativeTheme]::Readable($panel, $accent, $foreground, 3)
        $border = [WatchdogAppearance.NativeTheme]::Readable($panel, $border, $foreground, 3)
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
    if ($control -is [WatchdogAppearance.Label] -or $control -is [WatchdogAppearance.Button]) {
        $control.DisabledInk = if ($theme.Contrast) { [Drawing.SystemColors]::GrayText } else {
            $subtle = [WatchdogAppearance.NativeTheme]::Tint($theme.Panel,$theme.Text,65)
            [WatchdogAppearance.NativeTheme]::Readable($theme.Panel, $subtle, $theme.Text, 4.5)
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
        if ($control -is [WatchdogAppearance.Button] -and !$theme.Contrast) {
            $control.FocusInk = $theme.Text
            if ($control -eq $save) {
                $control.BackColor = $theme.Accent
                $control.FlatAppearance.BorderColor = $theme.Accent
                if ([WatchdogAppearance.NativeTheme]::Contrast($theme.Accent, $theme.Text) -lt 4.5) {
                    $control.ForeColor = Get-WindowsColor Background
                    if ([WatchdogAppearance.NativeTheme]::Contrast($theme.Accent, $control.ForeColor) -lt 4.5) {
                        $control.ForeColor = Get-WindowsColor Foreground
                    }
                }
                $control.FocusInk = $control.ForeColor
            }
            foreach ($state in 'MouseOverBackColor','MouseDownBackColor') {
                $amount = if ($state -eq 'MouseOverBackColor') { 7 } else { 13 }
                $color = [WatchdogAppearance.NativeTheme]::Tint($control.BackColor,$control.ForeColor,$amount)
                $control.FlatAppearance.$state = if ([WatchdogAppearance.NativeTheme]::Contrast($color,$control.ForeColor) -ge 4.5) {
                    $color
                } else { $control.BackColor }
            }
        }
    }
    if ($control -is [WatchdogAppearance.Tabs]) {
        $control.Surface = $theme.Panel
        $control.Ink = $theme.Text
        $control.Accent = $theme.Accent
    }
    if ($control -is [Windows.Forms.Form]) {
        [WatchdogAppearance.NativeTheme]::Child($control,$theme.Dark)
        [WatchdogAppearance.NativeTheme]::Frame($control,$theme.Dark,$theme.Effects)
    } else {
        [WatchdogAppearance.NativeTheme]::Child($control,$theme.Dark)
    }
    foreach ($child in $control.Controls) {
        Set-ControlAppearance $child $theme
    }
    $control.Invalidate()
}

function Initialize-DialogAppearance($window) {
    $window.Tag = [WatchdogAppearance.DialogLayout]::new($window)
    $window.Add_Load({ $script:appearanceKey = ''; Update-WindowsAppearance })
    $window.Add_Disposed({ $this.Tag.Dispose() })
}

function Update-WindowsAppearance {
    $theme = Get-WindowsAppearance
    $followWindows.Visible = !$theme.Contrast -and $script:preferredMode -ne 'System'
    $key = ($theme.Keys | Sort-Object | ForEach-Object {
        $value = $theme[$_]
        if ($value -is [Drawing.Color]) { $value.ToArgb() } else { [string]$value }
    }) -join '|'
    $key += "|$script:preferredMode"
    $windows = @([Windows.Forms.Application]::OpenForms | Where-Object {
        $_.Tag -is [WatchdogAppearance.DialogLayout] -and $_.WindowState -ne 'Minimized'
    })
    foreach ($window in $windows) {
        $key += "|$([Windows.Forms.Screen]::FromControl($window).WorkingArea)|$([WatchdogAppearance.NativeTheme]::GetDpiForWindow($window.Handle))"
    }
    if ($key -eq $script:appearanceKey) { return }
    $script:appearanceKey = $key
    $modeButton.Enabled = !$theme.Contrast
    $modeButton.Text = if ($theme.SwitchDark) { [char]0xE708 } else { [char]0xE706 }
    $action = if ($theme.Contrast) { 'Windows contrast theme is active' }
        elseif ($theme.Dark) { 'Switch to light mode' } else { 'Switch to dark mode' }
    $modeButton.AccessibleName = $action
    $modeTip.SetToolTip($modeButton, $action)
    [WatchdogAppearance.NativeTheme]::Menus($theme.Contrast, $script:preferredMode -eq 'System', $theme.Dark)
    foreach ($window in $windows) {
        if ($window -eq $form) {
            $window.Tag.Fit($window, $theme.Family, $theme.Scale, $title, $modeButton)
        } else {
            $window.Tag.Fit($window, $theme.Family, $theme.Scale, $null, $null)
        }
        Set-ControlAppearance $window $theme
        if ($window -eq $form) { Update-AppControls }
    }
}

function Show-SettingsNotice([string]$caption, [string]$message, [string]$action) {
    $height = if ($message.Length -gt 160) { 215 } else { 92 }
    $dialog = [Windows.Forms.Form]@{
        Text = $caption; StartPosition = 'CenterParent'
        FormBorderStyle = 'FixedDialog'; MinimizeBox = $false; MaximizeBox = $false
        ClientSize = [Drawing.Size]::new(470, $height + 78)
    }
    try {
        $details = Add-TextBox $dialog $caption 16 16 438 $height
        $details.ReadOnly = $true
        $details.Text = $message
        $dismiss = Add-Button $dialog $(if ($action) { 'Cancel' } else { 'OK' }) 354 ($height + 29) 100
        $dismiss.DialogResult = 'Cancel'
        if ($action) {
            $accept = Add-Button $dialog $action 192 ($height + 29) 150
            $accept.DialogResult = 'OK'
            Set-TabOrder @($details,$accept,$dismiss)
        }
        $dialog.CancelButton = $dismiss
        $dialog.ActiveControl = $dismiss
        Initialize-DialogAppearance $dialog
        return $dialog.ShowDialog($form) -eq 'OK'
    } finally { $dialog.Dispose() }
}

function Show-SettingsError([string]$message) {
    [void](Show-SettingsNotice 'JAM Network Watchdog Settings' $message '')
}
