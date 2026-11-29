<#
.SYNOPSIS
    Drivers tab library columns, filters, and background folder scan.
.DESCRIPTION
    UI hooks for the driver library. Filtering and family parsing live in FFU.Common.Drivers.Library.
    This module keeps the window responsive by reading the Drivers folder on a background runspace.
#>

function Get-DriverLibraryComboText {
    param($Combo)

    if ($null -eq $Combo -or [string]::IsNullOrWhiteSpace([string]$Combo.SelectedItem)) {
        return 'All'
    }
    return [string]$Combo.SelectedItem
}

function Sync-DriverLibraryComboItem {
    param(
        $Combo,
        $Values,
        [string]$Preferred
    )

    if ($null -eq $Combo) {
        return
    }
    $Combo.Items.Clear()
    [void]$Combo.Items.Add('All')
    foreach ($value in @($Values | Sort-Object -Unique)) {
        if (-not [string]::IsNullOrWhiteSpace($value) -and $value -ne 'All') {
            [void]$Combo.Items.Add($value)
        }
    }
    $selected = 'All'
    if (-not [string]::IsNullOrWhiteSpace($Preferred) -and $Combo.Items.Contains($Preferred)) {
        $selected = $Preferred
    }
    $Combo.SelectedItem = $selected
}

function Sync-DriverLibraryFacet {
    param(
        [Parameter(Mandatory = $true)]
        [psobject]$State
    )

    $models = $State.Data.allDriverModels
    $previousSuppress = [bool]$State.Flags.driverLibrarySuppress
    $State.Flags.driverLibrarySuppress = $true
    try {
        $selectedMake = Get-DriverLibraryComboText -Combo $State.Controls.cmbLibraryMake
        $selectedFamily = Get-DriverLibraryComboText -Combo $State.Controls.cmbLibraryFamily
        $selectedGeneration = Get-DriverLibraryComboText -Combo $State.Controls.cmbLibraryGeneration

        $makes = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        $families = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        $generations = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        if ($null -ne $models) {
            foreach ($model in $models) {
                if ($null -eq $model) { continue }
                $make = [string]$model.Make
                if (-not [string]::IsNullOrWhiteSpace($make)) {
                    [void]$makes.Add($make)
                }
            }
        }

        Sync-DriverLibraryComboItem -Combo $State.Controls.cmbLibraryMake -Values $makes -Preferred $selectedMake
        $selectedMake = Get-DriverLibraryComboText -Combo $State.Controls.cmbLibraryMake
        $families.Clear()
        if ($null -ne $models) {
            foreach ($model in $models) {
                if ($null -eq $model) { continue }
                $make = [string]$model.Make
                $makeMatches = $selectedMake -eq 'All' -or $make -eq $selectedMake
                if (-not $makeMatches) { continue }
                $family = [string]$model.Family
                if (-not [string]::IsNullOrWhiteSpace($family)) {
                    [void]$families.Add($family)
                }
            }
        }
        Sync-DriverLibraryComboItem -Combo $State.Controls.cmbLibraryFamily -Values $families -Preferred $selectedFamily
        $selectedFamily = Get-DriverLibraryComboText -Combo $State.Controls.cmbLibraryFamily
        $generations.Clear()
        if ($null -ne $models) {
            foreach ($model in $models) {
                if ($null -eq $model) { continue }
                $make = [string]$model.Make
                $family = [string]$model.Family
                $makeMatches = $selectedMake -eq 'All' -or $make -eq $selectedMake
                $familyMatches = $selectedFamily -eq 'All' -or $family -eq $selectedFamily
                if (-not $makeMatches -or -not $familyMatches) { continue }
                $generation = [string]$model.Generation
                if (-not [string]::IsNullOrWhiteSpace($generation)) {
                    [void]$generations.Add($generation)
                }
            }
        }
        Sync-DriverLibraryComboItem -Combo $State.Controls.cmbLibraryGeneration -Values $generations -Preferred $selectedGeneration
    }
    finally {
        $State.Flags.driverLibrarySuppress = $previousSuppress
    }
}

function Sync-DriverLibraryFooter {
    param(
        [Parameter(Mandatory = $true)]
        [psobject]$State
    )

    if ($null -eq $State.Controls.txtDriverLibrarySummary) {
        return
    }
    $readErrors = 0
    if ($null -ne $State.Data.driverLibraryReadErrors) {
        $readErrors = [int]$State.Data.driverLibraryReadErrors
    }
    $State.Controls.txtDriverLibrarySummary.Text = Get-DriverLibrarySummaryText -Models $State.Data.allDriverModels -Scanning:([bool]$State.Flags.driverLibraryScanInProgress) -ReadErrors $readErrors
}

function Sync-DriverLibraryView {
    <#
    .SYNOPSIS
        Applies the combined driver library filters and refreshes the footer.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [psobject]$State,
        [switch]$RefreshFacets
    )

    if ($null -eq $State.Controls.lstDriverModels) {
        return
    }
    if ($RefreshFacets) {
        Sync-DriverLibraryFacet -State $State
    }

    $models = $State.Data.allDriverModels
    if ($null -ne $models -and $State.Controls.lstDriverModels.ItemsSource -ne $models) {
        $State.Controls.lstDriverModels.ItemsSource = $models
    }

    $view = $null
    if ($null -ne $State.Controls.lstDriverModels.ItemsSource) {
        $view = [System.Windows.Data.CollectionViewSource]::GetDefaultView($State.Controls.lstDriverModels.ItemsSource)
    }
    if ($null -ne $view) {
        $make = Get-DriverLibraryComboText -Combo $State.Controls.cmbLibraryMake
        $family = Get-DriverLibraryComboText -Combo $State.Controls.cmbLibraryFamily
        $generation = Get-DriverLibraryComboText -Combo $State.Controls.cmbLibraryGeneration
        $downloaded = Get-DriverLibraryComboText -Combo $State.Controls.cmbLibraryDownloaded
        $name = ''
        if ($null -ne $State.Controls.txtModelFilter) {
            $name = [string]$State.Controls.txtModelFilter.Text
        }
        $selectedOnly = $false
        if ($null -ne $State.Controls.chkLibrarySelectedOnly) {
            $selectedOnly = [bool]$State.Controls.chkLibrarySelectedOnly.IsChecked
        }
        $libraryOnly = $false
        if ($null -ne $State.Controls.chkDriverLibraryOnly) {
            $libraryOnly = [bool]$State.Controls.chkDriverLibraryOnly.IsChecked
        }
        $unfiltered = ($make -eq 'All') -and ($family -eq 'All') -and ($generation -eq 'All') -and ($downloaded -eq 'All') -and
            (-not $selectedOnly) -and (-not $libraryOnly) -and [string]::IsNullOrWhiteSpace($name)
        if ($unfiltered) {
            $view.Filter = $null
        }
        else {
            try {
                $view.Filter = Get-DriverLibraryFilterPredicate -Make $make -Family $family -Generation $generation -Downloaded $downloaded -SelectedOnly $selectedOnly -Name $name -LibraryOnly $libraryOnly
            }
            catch {
                WriteLog "Driver library filter could not be compiled. $($_.Exception.Message)"
                $view.Filter = {
                    param($item)
                    return (Test-DriverLibraryModelFilter -Model $item -Make $make -Family $family -Generation $generation -Downloaded $downloaded -SelectedOnly:$selectedOnly -Name $name -LibraryOnly:$libraryOnly)
                }.GetNewClosure()
            }
        }
    }

    Sync-DriverLibraryFooter -State $State
}

function Clear-DriverLibraryFilter {
    <#
    .SYNOPSIS
        Resets the driver library filters without changing which models are selected.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [psobject]$State
    )

    $previousSuppress = [bool]$State.Flags.driverLibrarySuppress
    $State.Flags.driverLibrarySuppress = $true
    try {
        foreach ($comboName in @('cmbLibraryMake', 'cmbLibraryFamily', 'cmbLibraryGeneration', 'cmbLibraryDownloaded')) {
            $combo = $State.Controls[$comboName]
            if ($null -ne $combo -and $combo.Items.Contains('All')) {
                $combo.SelectedItem = 'All'
            }
        }
        if ($null -ne $State.Controls.chkLibrarySelectedOnly) {
            $State.Controls.chkLibrarySelectedOnly.IsChecked = $false
        }
        if ($null -ne $State.Controls.chkDriverLibraryOnly) {
            $State.Controls.chkDriverLibraryOnly.IsChecked = $false
        }
        if ($null -ne $State.Controls.txtModelFilter -and -not [string]::IsNullOrEmpty($State.Controls.txtModelFilter.Text)) {
            $State.Controls.txtModelFilter.Text = ''
        }
    }
    finally {
        $State.Flags.driverLibrarySuppress = $previousSuppress
    }
    Sync-DriverLibraryView -State $State -RefreshFacets
}

function Sync-DriverLibrarySelection {
    <#
    .SYNOPSIS
        Updates the library footer after a model is selected or cleared.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [psobject]$State
    )

    if ($null -eq $State) {
        return
    }
    Sync-DriverLibraryFooter -State $State
    if ($null -eq $State.Controls.chkLibrarySelectedOnly -or -not $State.Controls.chkLibrarySelectedOnly.IsChecked) {
        return
    }
    if ($null -eq $State.Controls.lstDriverModels -or $null -eq $State.Controls.lstDriverModels.ItemsSource) {
        return
    }
    $view = [System.Windows.Data.CollectionViewSource]::GetDefaultView($State.Controls.lstDriverModels.ItemsSource)
    if ($null -ne $view) {
        $view.Refresh()
    }
}

function Show-DriverLibraryPanel {
    param(
        [Parameter(Mandatory = $true)]
        [psobject]$State
    )

    foreach ($name in @('spModelFilterSection', 'lstDriverModels', 'spDriverActionButtons')) {
        $control = $State.Controls[$name]
        if ($null -ne $control) {
            $control.Visibility = 'Visible'
        }
    }
}

function Get-DriverLibraryCacheCopy {
    param($Cache)

    if ($null -eq $Cache) {
        return $null
    }
    $sourceItems = $null
    $root = ''
    if ($Cache -is [System.Collections.IDictionary]) {
        $sourceItems = $Cache['Items']
        $root = [string]$Cache['Root']
    }
    else {
        $sourceItems = $Cache.Items
        $root = [string]$Cache.Root
    }
    $items = [System.Collections.Generic.List[object]]::new()
    foreach ($item in @($sourceItems)) {
        if ($null -eq $item) { continue }
        if ($item -is [System.Collections.IDictionary]) {
            $items.Add([pscustomobject]@{
                    Key             = [string]$item['Key']
                    Stamp           = [string]$item['Stamp']
                    FolderSizeBytes = [int64]$item['FolderSizeBytes']
                })
        }
        else {
            $items.Add([pscustomobject]@{
                    Key             = [string]$item.Key
                    Stamp           = [string]$item.Stamp
                    FolderSizeBytes = [int64]$item.FolderSizeBytes
                })
        }
    }
    return @{ Version = 1; Root = $root; Items = $items }
}

function Get-DriverLibraryCachePath {
    $root = [System.Environment]::GetFolderPath('LocalApplicationData')
    if ([string]::IsNullOrWhiteSpace($root)) {
        $root = [System.IO.Path]::GetTempPath()
    }
    return (Join-Path (Join-Path $root 'FFUBuilder') 'driver-library-cache.json')
}

function Read-DriverLibraryCache {
    param([string]$Path)

    if ([string]::IsNullOrWhiteSpace($Path) -or -not (Test-Path -LiteralPath $Path)) {
        return $null
    }
    try {
        $raw = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
        if ($null -eq $raw -or [int]$raw.Version -ne 1) {
            return $null
        }
        return @{ Version = 1; Root = [string]$raw.Root; Items = @($raw.Items) }
    }
    catch {
        WriteLog "Driver library cache could not be read and will be rebuilt. $($_.Exception.Message)"
        return $null
    }
}

function Write-DriverLibraryCache {
    param(
        $Cache,
        [string]$Path
    )

    if ($null -eq $Cache -or [string]::IsNullOrWhiteSpace($Path)) {
        return
    }
    try {
        $parent = Split-Path -Path $Path -Parent
        if (-not (Test-Path -LiteralPath $parent)) {
            New-Item -Path $parent -ItemType Directory -Force | Out-Null
        }
        $items = @()
        $sourceItems = if ($Cache -is [System.Collections.IDictionary]) { $Cache['Items'] } else { $Cache.Items }
        foreach ($item in @($sourceItems)) {
            if ($null -eq $item) { continue }
            if ($item -is [System.Collections.IDictionary]) {
                $items += [pscustomobject]@{
                    Key             = [string]$item['Key']
                    Stamp           = [string]$item['Stamp']
                    FolderSizeBytes = [int64]$item['FolderSizeBytes']
                }
            }
            else {
                $items += [pscustomobject]@{
                    Key             = [string]$item.Key
                    Stamp           = [string]$item.Stamp
                    FolderSizeBytes = [int64]$item.FolderSizeBytes
                }
            }
        }
        $root = if ($Cache -is [System.Collections.IDictionary]) { [string]$Cache['Root'] } else { [string]$Cache.Root }
        $payload = [pscustomobject]@{ Version = 1; Root = $root; Items = $items }
        $payload | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $Path -Encoding UTF8
    }
    catch {
        WriteLog "Driver library cache could not be saved. Sizes will be calculated again next time. $($_.Exception.Message)"
    }
}

function Get-DriverLibraryDiskModel {
    param($Item)

    $identity = Get-DriverLibraryRowIdentity -Make $Item.Make -Model $Item.Model
    $id = $Item.Model
    if (-not [string]::IsNullOrWhiteSpace($identity.SystemId)) {
        $id = $identity.SystemId
    }
    elseif (-not [string]::IsNullOrWhiteSpace($identity.MachineType)) {
        $id = $identity.MachineType
    }
    $row = [pscustomobject]@{
        IsSelected                  = $false
        IgnoreDriverDownloadErrors  = $false
        Make                        = [string]$Item.Make
        Model                       = [string]$Item.Model
        Link                        = $null
        Id                          = $id
        ProductName                 = $identity.ProductName
        MachineType                 = $identity.MachineType
        Version                     = ''
        Type                        = ''
        Size                        = ''
        Arch                        = ''
        DownloadStatus              = ''
    }
    if (-not [string]::IsNullOrWhiteSpace($identity.SystemId)) {
        $row | Add-Member -NotePropertyName 'SystemId' -NotePropertyValue $identity.SystemId
    }
    Add-DriverModelLibraryInfo -Model $row
    return $row
}

function Sync-DriverLibraryModelInventory {
    param(
        $Model,
        $Item
    )

    if ($null -eq $Model.PSObject.Properties['LibraryState']) {
        Add-DriverModelLibraryInfo -Model $Model
    }
    if ($null -eq $Item) {
        $Model.LibraryState = 'Not downloaded'
        $Model.LibrarySizeBytes = [int64]0
        $Model.LibrarySizeText = ''
        $Model.LibraryDateText = ''
        $Model.LibraryDateSort = ''
        $Model.LibraryOnDisk = $false
        return
    }

    $Model.LibraryState = [string]$Item.State
    $Model.LibrarySizeBytes = [int64]$Item.SizeBytes
    $Model.LibrarySizeText = Format-DriverLibrarySize -Bytes ([int64]$Item.SizeBytes)
    $Model.LibraryOnDisk = $true
    if ($null -ne $Item.DownloadedUtc) {
        $localTime = ([datetime]$Item.DownloadedUtc).ToLocalTime()
        $Model.LibraryDateText = $localTime.ToString('yyyy-MM-dd HH:mm')
        $Model.LibraryDateSort = $localTime.ToString('yyyy-MM-dd HH:mm:ss')
    }
    else {
        $Model.LibraryDateText = ''
        $Model.LibraryDateSort = ''
    }
}

function Sync-DriverLibraryInventory {
    param(
        [Parameter(Mandatory = $true)]
        [psobject]$State,
        $Result,
        [string]$Reason
    )

    if ($null -eq $Result) {
        return
    }
    $State.Data.driverLibraryCache = $Result.Cache
    $State.Data.driverLibraryReadErrors = [int]$Result.ReadErrors
    Write-DriverLibraryCache -Cache $Result.Cache -Path (Get-DriverLibraryCachePath)

    $lookup = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($item in @($Result.Items)) {
        $lookup[$item.Key] = $item
    }

    $added = [System.Collections.Generic.List[pscustomobject]]::new()
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $addMissing = $Reason -eq 'MyLibrary' -or [bool]($State.Controls.chkDriverLibraryOnly.IsChecked)
    if ($null -ne $State.Data.allDriverModels) {
        foreach ($model in @($State.Data.allDriverModels)) {
            if ($null -eq $model) { continue }
            if ($null -eq $model.PSObject.Properties['Family']) {
                Add-DriverModelLibraryInfo -Model $model
            }
            $key = Get-DriverLibraryMatchKey -Make $model.Make -Model $model.Model
            [void]$seen.Add($key)
            if ($lookup.ContainsKey($key)) {
                Sync-DriverLibraryModelInventory -Model $model -Item $lookup[$key]
            }
            elseif ([int]$Result.ReadErrors -eq 0) {
                Sync-DriverLibraryModelInventory -Model $model -Item $null
            }
        }
    }
    if ($addMissing) {
        foreach ($item in @($Result.Items)) {
            if ($seen.Contains($item.Key)) { continue }
            $added.Add((Get-DriverLibraryDiskModel -Item $item))
            Sync-DriverLibraryModelInventory -Model $added[$added.Count - 1] -Item $item
        }
    }

    if ($added.Count -gt 0) {
        $newList = [System.Collections.Generic.List[pscustomobject]]::new()
        foreach ($model in @($State.Data.allDriverModels)) {
            if ($null -ne $model) { $newList.Add($model) }
        }
        foreach ($model in $added) { $newList.Add($model) }
        $State.Data.allDriverModels = $newList
        $State.Controls.lstDriverModels.ItemsSource = $newList
    }
    elseif ($null -ne $State.Controls.lstDriverModels) {
        $State.Controls.lstDriverModels.Items.Refresh()
    }

    if ($addMissing -or ($null -ne $State.Data.allDriverModels -and $State.Data.allDriverModels.Count -gt 0)) {
        Show-DriverLibraryPanel -State $State
    }
    Sync-DriverLibraryView -State $State -RefreshFacets
    if ($null -ne $State.Controls.lstDriverModels) {
        Request-ListViewColumnAutoResize -ListView $State.Controls.lstDriverModels
    }

    if ($Reason -eq 'MyLibrary' -and $null -ne $State.Controls.txtStatus) {
        if ([string]::IsNullOrWhiteSpace([string]$Result.Root) -or -not (Test-Path -LiteralPath ([string]$Result.Root))) {
            $State.Controls.txtStatus.Text = 'Drivers folder was not found. Choose the folder that already contains downloaded models.'
        }
        else {
            $State.Controls.txtStatus.Text = "My library: $(@($Result.Items).Count) models already in the Drivers folder."
        }
    }
    WriteLog "Driver library scan finished. Models on disk: $(@($Result.Items).Count). Folder sizes recalculated: $($Result.SizesRecomputed). Read errors: $($Result.ReadErrors)."
}

function Receive-DriverLibraryScan {
    param($Info)

    if ($Info.Finished) {
        return
    }
    $Info.Finished = $true
    $state = $Info.State
    $powershell = $Info.PowerShell
    try {
        if ($Info.Generation -ne $state.Data.driverLibraryScanGeneration) {
            return
        }
        $output = @()
        try {
            $output = @($powershell.EndInvoke($Info.Async))
        }
        catch {
            WriteLog "Driver library scan failed. $($_.Exception.Message)"
        }
        foreach ($errorRecord in @($powershell.Streams.Error)) {
            WriteLog "Driver library scan error. $errorRecord"
        }
        $result = $null
        foreach ($entry in $output) {
            if ($null -ne $entry -and $null -ne $entry.PSObject.Properties['Items']) {
                $result = $entry
            }
        }
        if ($null -ne $result) {
            Sync-DriverLibraryInventory -State $state -Result $result -Reason $Info.Reason
        }
        else {
            $state.Flags.driverLibraryScanInProgress = $false
            Sync-DriverLibraryFooter -State $state
            if ($Info.Reason -eq 'MyLibrary' -and $null -ne $state.Controls.txtStatus) {
                $state.Controls.txtStatus.Text = 'Could not read the Drivers folder. See the FFU log.'
            }
        }
    }
    finally {
        $state.Flags.driverLibraryScanInProgress = $false
        Sync-DriverLibraryFooter -State $state
        if ($null -ne $powershell) {
            $powershell.Dispose()
        }
        if ($state.Flags.driverLibraryScanQueued) {
            $state.Flags.driverLibraryScanQueued = $false
            $forceSelected = [bool]$state.Flags.driverLibraryScanForceQueued
            $state.Flags.driverLibraryScanForceQueued = $false
            Request-DriverLibraryScan -State $state -Reason $Info.Reason -ForceSelected:$forceSelected
        }
    }
}

function Request-DriverLibraryScan {
    <#
    .SYNOPSIS
        Starts a background read of the Drivers folder and refreshes library columns when it finishes.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [psobject]$State,
        [string]$Reason = 'Refresh',
        [switch]$ForceSelected
    )

    if ($null -eq $State.Window) {
        return
    }
    if ($State.Flags.driverLibraryScanInProgress) {
        $State.Flags.driverLibraryScanQueued = $true
        if ($ForceSelected) {
            $State.Flags.driverLibraryScanForceQueued = $true
        }
        return
    }

    $driversFolder = ''
    if ($null -ne $State.Controls.txtDriversFolder) {
        $driversFolder = [string]$State.Controls.txtDriversFolder.Text
    }
    if ([string]::IsNullOrWhiteSpace($driversFolder)) {
        return
    }

    if ($null -eq $State.Data.driverLibraryCache) {
        $State.Data.driverLibraryCache = Read-DriverLibraryCache -Path (Get-DriverLibraryCachePath)
    }
    $cacheCopy = Get-DriverLibraryCacheCopy -Cache $State.Data.driverLibraryCache
    $forceKeys = [System.Collections.Generic.List[string]]::new()
    if ($ForceSelected -and $null -ne $State.Data.allDriverModels) {
        foreach ($model in $State.Data.allDriverModels) {
            if ($null -ne $model -and $model.IsSelected) {
                $forceKeys.Add((Get-DriverLibraryMatchKey -Make $model.Make -Model $model.Model))
            }
        }
    }

    $generation = [int]$State.Data.driverLibraryScanGeneration + 1
    $State.Data.driverLibraryScanGeneration = $generation
    $State.Flags.driverLibraryScanInProgress = $true
    Sync-DriverLibraryFooter -State $State
    if ($Reason -eq 'MyLibrary' -and $null -ne $State.Controls.txtStatus) {
        $State.Controls.txtStatus.Text = 'Reading models already in the Drivers folder...'
    }

    $modulePath = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\FFU.Common\FFU.Common.Drivers.Library.psm1'))
    $powershell = [powershell]::Create()
    $null = $powershell.AddScript({
            param($LoadedModulePath, $Folder, $Cache, $Forced)
            Import-Module -Name $LoadedModulePath -Force -ErrorAction Stop
            Get-DriverLibraryInventory -DriversFolder $Folder -Cache $Cache -ForceKeys $Forced
        }).AddArgument($modulePath).AddArgument($driversFolder).AddArgument($cacheCopy).AddArgument($forceKeys.ToArray())
    $asyncResult = $powershell.BeginInvoke()

    $timer = $State.Data.driverLibraryScanTimer
    if ($null -eq $timer) {
        $timer = New-Object System.Windows.Threading.DispatcherTimer
        $timer.Interval = [TimeSpan]::FromMilliseconds(200)
        $timer.Add_Tick({
                param($timerSender)
                $info = $timerSender.Tag
                if ($null -eq $info -or $info.Finished -or -not $info.Async.IsCompleted) {
                    return
                }
                $timerSender.Stop()
                Receive-DriverLibraryScan -Info $info
            })
        $State.Data.driverLibraryScanTimer = $timer
    }
    $timer.Tag = @{
        PowerShell = $powershell
        Async      = $asyncResult
        Generation = $generation
        State      = $State
        Reason     = $Reason
        Finished   = $false
    }
    $timer.Start()
    WriteLog "Driver library scan started for '$driversFolder'."
}

function Add-DriverLibrarySortColumn {
    param(
        [System.Windows.Controls.GridView]$GridView,
        [string]$Header,
        [string]$DisplayProperty,
        [string]$SortProperty,
        [int]$Width,
        [string]$ToolTip
    )

    $column = New-Object System.Windows.Controls.GridViewColumn
    $headerControl = New-Object System.Windows.Controls.GridViewColumnHeader
    $headerControl.Content = $Header
    $headerControl.Tag = $SortProperty
    $headerControl.ToolTip = $ToolTip
    $headerControl.HorizontalContentAlignment = [System.Windows.HorizontalAlignment]::Left
    $column.Header = $headerControl
    $column.Width = $Width

    $cellTemplate = New-Object System.Windows.DataTemplate
    $textFactory = New-Object System.Windows.FrameworkElementFactory([System.Windows.Controls.TextBlock])
    $textFactory.SetBinding([System.Windows.Controls.TextBlock]::TextProperty, (New-Object System.Windows.Data.Binding($DisplayProperty)))
    $textFactory.SetValue([System.Windows.FrameworkElement]::VerticalAlignmentProperty, [System.Windows.VerticalAlignment]::Center)
    $cellTemplate.VisualTree = $textFactory
    $column.CellTemplate = $cellTemplate
    $GridView.Columns.Add($column)
}

function Add-DriverLibraryColumn {
    <#
    .SYNOPSIS
        Adds Family, Generation, Downloaded, Size, and Downloaded date to the model list.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [psobject]$State
    )

    $listView = $State.Controls.lstDriverModels
    if ($null -eq $listView -or -not ($listView.View -is [System.Windows.Controls.GridView])) {
        return
    }
    $gridView = [System.Windows.Controls.GridView]$listView.View
    foreach ($column in $gridView.Columns) {
        $header = $column.Header -as [System.Windows.Controls.GridViewColumnHeader]
        if ($null -ne $header -and [string]$header.Tag -eq 'Family') {
            return
        }
    }

    Add-SortableColumn -gridView $gridView -header 'Family' -binding 'Family' -width 140 -headerHorizontalAlignment Left
    $gridView.Columns[$gridView.Columns.Count - 1].Header.ToolTip = 'Product family. Dell uses the catalog Brand. Other makes are read from the model name. Unknown values are Other.'
    Add-SortableColumn -gridView $gridView -header 'Generation' -binding 'Generation' -width 120 -headerHorizontalAlignment Left
    $gridView.Columns[$gridView.Columns.Count - 1].Header.ToolTip = 'Generation when the name has an HP G-number, a Lenovo Gen number, or a Surface edition. Unknown values are Other. Model year is not shown.'
    Add-SortableColumn -gridView $gridView -header 'Downloaded' -binding 'LibraryState' -width 140 -headerHorizontalAlignment Left
    $gridView.Columns[$gridView.Columns.Count - 1].Header.ToolTip = 'Not downloaded, Folder, or Compressed WIM. A partial download stays Not downloaded.'
    Add-DriverLibrarySortColumn -GridView $gridView -Header 'Size' -DisplayProperty 'LibrarySizeText' -SortProperty 'LibrarySizeBytes' -Width 100 -ToolTip 'Space used by this model folder and WIM file.'
    Add-DriverLibrarySortColumn -GridView $gridView -Header 'Downloaded date' -DisplayProperty 'LibraryDateText' -SortProperty 'LibraryDateSort' -Width 150 -ToolTip 'When the downloaded folder or WIM was last written.'
}

function Register-DriverLibraryHandler {
    <#
    .SYNOPSIS
        Wires the driver library filter row, My library checkbox, and background scan.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [psobject]$State
    )

    if ($State.Flags.driverLibraryHandlersRegistered) {
        return
    }
    $window = $State.Window
    foreach ($name in @(
            'cmbLibraryMake', 'cmbLibraryFamily', 'cmbLibraryGeneration', 'cmbLibraryDownloaded',
            'chkLibrarySelectedOnly', 'chkDriverLibraryOnly', 'btnClearDriverFilters', 'txtDriverLibrarySummary',
            'spDriverModelActions'
        )) {
        if ($null -eq $State.Controls[$name]) {
            $State.Controls[$name] = $window.FindName($name)
        }
    }
    if ($null -eq $State.Controls.cmbLibraryDownloaded) {
        WriteLog 'Driver library controls were not found in the window.'
        return
    }

    $State.Flags.driverLibraryHandlersRegistered = $true
    $State.Flags.driverLibrarySuppress = $false
    $State.Flags.driverLibraryScanInProgress = $false
    $State.Data.driverLibraryScanGeneration = 0
    $State.Data.driverLibraryReadErrors = 0

    $downloaded = $State.Controls.cmbLibraryDownloaded
    $downloaded.Items.Clear()
    foreach ($choice in @('All', 'Yes', 'No')) {
        [void]$downloaded.Items.Add($choice)
    }
    $downloaded.SelectedItem = 'All'
    foreach ($comboName in @('cmbLibraryMake', 'cmbLibraryFamily', 'cmbLibraryGeneration')) {
        $combo = $State.Controls[$comboName]
        if ($null -ne $combo -and $combo.Items.Count -eq 0) {
            [void]$combo.Items.Add('All')
            $combo.SelectedItem = 'All'
        }
    }

    $nameTimer = New-Object System.Windows.Threading.DispatcherTimer
    $nameTimer.Interval = [TimeSpan]::FromMilliseconds(250)
    $nameTimer.Tag = $State
    $nameTimer.Add_Tick({
            param($timerSender)
            $timerSender.Stop()
            Sync-DriverLibraryView -State $timerSender.Tag
        })
    $State.Data.driverLibraryNameTimer = $nameTimer

    $folderTimer = New-Object System.Windows.Threading.DispatcherTimer
    $folderTimer.Interval = [TimeSpan]::FromMilliseconds(600)
    $folderTimer.Tag = $State
    $folderTimer.Add_Tick({
            param($timerSender)
            $timerSender.Stop()
            $folderState = $timerSender.Tag
            $hasModels = $null -ne $folderState.Data.allDriverModels -and $folderState.Data.allDriverModels.Count -gt 0
            $libraryOnly = $null -ne $folderState.Controls.chkDriverLibraryOnly -and [bool]$folderState.Controls.chkDriverLibraryOnly.IsChecked
            if ($hasModels -or $libraryOnly) {
                Request-DriverLibraryScan -State $folderState -Reason 'Folder'
            }
        })
    $State.Data.driverLibraryFolderTimer = $folderTimer

    $State.Controls.txtModelFilter.Add_TextChanged({
            param($sourceObject)
            $filterWindow = [System.Windows.Window]::GetWindow($sourceObject)
            if ($null -eq $filterWindow) { return }
            $localState = $filterWindow.Tag
            if ($localState.Flags.driverLibrarySuppress) { return }
            $timer = $localState.Data.driverLibraryNameTimer
            if ($null -eq $timer) { return }
            $timer.Stop()
            $timer.Start()
        })

    $selectionHandler = {
        param($sourceObject)
        $selectionWindow = [System.Windows.Window]::GetWindow($sourceObject)
        if ($null -eq $selectionWindow) { return }
        $localState = $selectionWindow.Tag
        if ($localState.Flags.driverLibrarySuppress) { return }
        Sync-DriverLibraryView -State $localState -RefreshFacets
    }
    $State.Controls.cmbLibraryMake.Add_SelectionChanged($selectionHandler)
    $State.Controls.cmbLibraryFamily.Add_SelectionChanged($selectionHandler)
    $State.Controls.cmbLibraryGeneration.Add_SelectionChanged($selectionHandler)
    $State.Controls.cmbLibraryDownloaded.Add_SelectionChanged($selectionHandler)

    $State.Controls.chkLibrarySelectedOnly.Add_Checked($selectionHandler)
    $State.Controls.chkLibrarySelectedOnly.Add_Unchecked($selectionHandler)

    $libraryChecked = {
        param($sourceObject)
        $libraryWindow = [System.Windows.Window]::GetWindow($sourceObject)
        if ($null -eq $libraryWindow) { return }
        $localState = $libraryWindow.Tag
        if ($localState.Flags.driverLibrarySuppress) { return }
        Show-DriverLibraryPanel -State $localState
        Request-DriverLibraryScan -State $localState -Reason 'MyLibrary'
        Sync-DriverLibraryView -State $localState -RefreshFacets
    }
    $State.Controls.chkDriverLibraryOnly.Add_Checked($libraryChecked)
    $State.Controls.chkDriverLibraryOnly.Add_Unchecked($selectionHandler)

    $State.Controls.btnClearDriverFilters.Add_Click({
            param($sourceObject)
            $clearWindow = [System.Windows.Window]::GetWindow($sourceObject)
            if ($null -eq $clearWindow) { return }
            Clear-DriverLibraryFilter -State $clearWindow.Tag
        })

    if ($null -ne $State.Controls.txtDriversFolder) {
        $State.Controls.txtDriversFolder.Add_TextChanged({
                param($sourceObject)
                $folderWindow = [System.Windows.Window]::GetWindow($sourceObject)
                if ($null -eq $folderWindow) { return }
                $localState = $folderWindow.Tag
                $timer = $localState.Data.driverLibraryFolderTimer
                if ($null -eq $timer) { return }
                $timer.Stop()
                $timer.Start()
            })
    }

    Sync-DriverLibraryFooter -State $State
}

Export-ModuleMember -Function @(
    'Add-DriverLibraryColumn',
    'Register-DriverLibraryHandler',
    'Sync-DriverLibraryView',
    'Clear-DriverLibraryFilter',
    'Sync-DriverLibrarySelection',
    'Request-DriverLibraryScan'
)
