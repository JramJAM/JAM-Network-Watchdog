# The repository and the portable package keep their assets in different locations.
function Read-WatchdogPalettes([string]$path) {
    $result = [ordered]@{}
    try {
        $catalog = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($path))
        if ($catalog.schemaVersion -ne 2) { return $result }
        foreach ($item in $catalog.themes) {
            $id = [string]$item.id
            if ($id -cnotmatch '^[a-z0-9]+(-[a-z0-9]+)*$' -or $id -in 'light','dark','system' -or
                $result.Contains($id) -or $item.schemaVersion -ne 2 -or !$item.name -or
                $item.appearance -notin 'light','dark') { continue }
            try {
                $swatches = [ordered]@{}
                foreach ($color in $item.swatches.PSObject.Properties) {
                    if ($color.Value -notmatch '^#[a-f0-9]{6}$') { throw 'Invalid swatch.' }
                    $swatches[$color.Name] = [Drawing.ColorTranslator]::FromHtml($color.Value)
                }
                if ($swatches.Count -ne 5) { continue }
                $roles = @{}
                foreach ($entry in $item.roles.PSObject.Properties) {
                    $roles[$entry.Name] = $swatches[[string]$entry.Value]
                }
                foreach ($role in 'appBackground','secondaryText','selectedBorder','surface','primaryText','controlBorder','inputBackground','inputText',
                    'primaryAction','onPrimaryAction','focusIndicator','disabledText','selectedBackground',
                    'selectedForeground','primaryHover','onPrimaryHover','primaryPressed','onPrimaryPressed') {
                    if (!$roles[$role]) { throw 'Missing theme role.' }
                }
                $result[$id] = @{
                    Name = [string]$item.name; Description = [string]$item.description; Dark = $item.appearance -eq 'dark'
                    Swatches = [Drawing.Color[]]@($swatches.Values); Roles = $roles
                }
            } catch { continue }
        }
    } catch { return [ordered]@{} }
    return $result
}

$catalogPath = if ((Split-Path -Leaf $PSScriptRoot) -eq 'src') {
    Join-Path (Split-Path -Parent $PSScriptRoot) 'assets\modern-color-schemes.json'
} else { Join-Path $PSScriptRoot 'modern-color-schemes.json' }
$script:palettes = Read-WatchdogPalettes $catalogPath

function Set-WatchdogAppearance([string]$id) {
    if ($id -ne 'System' -and (Get-WindowsAppearance).Contrast) { return }
    if ($id -cnotin 'Light','Dark','System' -and $id -cnotin $script:palettes.Keys) { return }
    try {
        Write-SettingsFile $appearancePath $id
    } catch {
        Show-SettingsError 'Check that your local settings folder is writable and has space for the appearance preference.'
        return
    }
    $script:preferredMode = $id
    Update-WindowsAppearance
}

function Show-WatchdogPalettes {
    $picker = [Windows.Forms.Form]@{
        Name = 'ThemePicker'; Text = 'Color themes'; StartPosition = 'CenterParent'
        FormBorderStyle = 'FixedDialog'; MinimizeBox = $false; MaximizeBox = $false
        ClientSize = [Drawing.Size]::new(680, 620); AutoScaleMode = 'None'
    }
    try {
        $heading = Add-Label $picker 'Color themes' 22 15 615 34
        $heading.Name = 'GalleryHeading'
        [void](Add-Label $picker 'Choose a theme to apply it immediately.' 23 51 610 23)
        $list = [WatchdogAppearance.ThemeList]@{
            Name = 'ThemeList'; AccessibleName = 'Color themes'
            Location = [Drawing.Point]::new(20, 82); Size = [Drawing.Size]::new(640, 486)
        }
        $picker.Controls.Add($list)
        $ids = @('System') + @($script:palettes.Keys)
        $list.AddOption('System Default', $null, 'Automatic', 'Follow Windows colors and appearance.')
        foreach ($scheme in $script:palettes.Values) {
            $kind = if ($scheme.Dark) { 'Dark' } else { 'Light' }
            $list.AddOption($scheme.Name, $scheme.Swatches, $kind, $scheme.Description)
        }
        $notice = Add-Label $picker 'Windows contrast themes take priority.' 23 580 508 30
        if (!$script:palettes.Count) { $notice.Text = 'Themes unavailable. Restore the catalog to use custom themes.' }
        elseif ($script:preferredMode -in 'Light','Dark') { $notice.Text = 'A manual light or dark mode is active.' }
        $list.SelectedIndex = [Array]::IndexOf($ids, $script:preferredMode)
        $list.Add_SelectedIndexChanged({
            if ($list.SelectedIndex -lt 0) { return }
            $choice = $ids[$list.SelectedIndex]
            if ($choice -ceq $script:preferredMode) { return }
            Set-WatchdogAppearance $choice
            if ($script:preferredMode -cne $choice) {
                $list.SelectedIndex = [Array]::IndexOf($ids, $script:preferredMode)
            } elseif ($script:palettes.Count) {
                $notice.Text = 'Windows contrast themes take priority.'
            }
        })
        $done = Add-Button $picker 'Done' 568 580 90
        $done.Name = 'DoneTheme'
        $done.DialogResult = 'Cancel'
        $picker.CancelButton = $done
        $picker.AcceptButton = $done
        $picker.ActiveControl = $list
        Set-TabOrder @($list,$done)
        Initialize-DialogAppearance $picker
        [void]$picker.ShowDialog($form)
        $paletteButton.Select()
    } finally { $picker.Dispose() }
}
