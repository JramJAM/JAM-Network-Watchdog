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
                foreach ($role in 'surface','primaryText','controlBorder','inputBackground','inputText',
                    'primaryAction','onPrimaryAction','focusIndicator','disabledText','selectedBackground',
                    'selectedForeground','primaryHover','onPrimaryHover','primaryPressed','onPrimaryPressed') {
                    if (!$roles[$role]) { throw 'Missing theme role.' }
                }
                $result[$id] = @{
                    Name = [string]$item.name; Dark = $item.appearance -eq 'dark'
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
    if ((Get-WindowsAppearance).Contrast) { return }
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
        Name = 'ThemePicker'; Text = 'Choose a theme'; StartPosition = 'CenterParent'
        FormBorderStyle = 'FixedDialog'; MinimizeBox = $false; MaximizeBox = $false
        ClientSize = [Drawing.Size]::new(492, 542); AutoScaleMode = 'None'
    }
    try {
        $hint = if (!$script:palettes.Count) { 'Themes unavailable. Restore the catalog to use custom themes.' }
            elseif ($script:preferredMode -in 'Light','Dark') { "Current mode: $script:preferredMode. Choose System Default to follow Windows." }
            else { 'Choose a theme for Watchdog Settings.' }
        [void](Add-Label $picker $hint 18 16 456 25)
        $list = [WatchdogAppearance.ThemeList]@{
            Name = 'ThemeList'; AccessibleName = 'Theme options'
            Location = [Drawing.Point]::new(18, 48); Size = [Drawing.Size]::new(456, 428)
        }
        $picker.Controls.Add($list)
        $ids = @('System') + @($script:palettes.Keys)
        $list.AddOption('System Default', $null, 'Windows')
        foreach ($scheme in $script:palettes.Values) {
            $kind = if ($scheme.Dark) { 'Dark' } else { 'Light' }
            $list.AddOption($scheme.Name, $scheme.Swatches, $kind)
        }
        $list.SelectedIndex = [Math]::Max(0, [Array]::IndexOf($ids, $script:preferredMode))
        $apply = Add-Button $picker 'Apply' 260 492 102
        $apply.Name = 'ApplyTheme'
        $apply.DialogResult = 'OK'
        $cancel = Add-Button $picker 'Cancel' 372 492 102
        $cancel.DialogResult = 'Cancel'
        $picker.CancelButton = $cancel
        $picker.AcceptButton = $apply
        $picker.ActiveControl = $list
        $list.Add_DoubleClick({ $apply.PerformClick() })
        Set-TabOrder @($list,$apply,$cancel)
        Initialize-DialogAppearance $picker
        if ($picker.ShowDialog($form) -eq 'OK' -and $list.SelectedIndex -ge 0) {
            Set-WatchdogAppearance $ids[$list.SelectedIndex]
        }
    } finally { $picker.Dispose() }
}
