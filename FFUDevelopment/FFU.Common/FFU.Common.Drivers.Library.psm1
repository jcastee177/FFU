<#
.SYNOPSIS
    Driver library classification, on-disk inventory, and list filtering.
.DESCRIPTION
    Pure helpers for the Drivers tab library view. Family and generation are derived
    from the Dell catalog Brand field or from the model name. Disk inventory records
    whether a model is a folder, a compressed WIM, or not downloaded, plus size and date.
    Nothing in this module deletes files or changes Drivers.json.
#>

$script:DriverLibraryOther = 'Other'
$script:DriverLibraryNotDownloaded = 'Not downloaded'
$script:DriverLibraryFolder = 'Folder'
$script:DriverLibraryWim = 'Compressed WIM'
$script:DriverLibraryCacheVersion = 1

$script:DriverLibraryHpGenerationRegex = [regex]::new('(?i)(?<![A-Za-z0-9])G(?<num>\d{1,2})(?<letter>[A-Za-z])?(?![A-Za-z0-9])', [System.Text.RegularExpressions.RegexOptions]::Compiled)
$script:DriverLibraryGenWordRegex = [regex]::new('(?i)(?<![A-Za-z0-9])Gen(?:eration)?\s+(?<num>\d+)(?![A-Za-z0-9])', [System.Text.RegularExpressions.RegexOptions]::Compiled)
$script:DriverLibraryNthGenRegex = [regex]::new('(?i)(?<![A-Za-z0-9])(?<num>\d+)(?:st|nd|rd|th)\s+Gen(?:eration)?(?![A-Za-z0-9])', [System.Text.RegularExpressions.RegexOptions]::Compiled)
$script:DriverLibraryEditionRegex = [regex]::new('(?i)(?<![A-Za-z0-9])(?<num>\d+)(?<suffix>st|nd|rd|th)\s+Edition(?![A-Za-z0-9])', [System.Text.RegularExpressions.RegexOptions]::Compiled)
$script:DriverLibrarySurfaceVersionRegex = [regex]::new('(?i)\s(?<ver>\d{1,2}[A-Za-z]?|\d\+)\s*$', [System.Text.RegularExpressions.RegexOptions]::Compiled)
$script:DriverLibraryWhitespaceRegex = [regex]::new('\s+', [System.Text.RegularExpressions.RegexOptions]::Compiled)

# Longest prefix first. Names are the canonical family text.
$script:DriverLibraryDellFamilies = @(
    'Dell Pro Max',
    'Dell Pro Premium',
    'Dell Pro Plus',
    'Dell Pro Rugged',
    'Dell Pro',
    'Precision',
    'Latitude',
    'OptiPlex',
    'Inspiron',
    'Vostro',
    'Alienware',
    'XPS',
    'PowerEdge',
    'PowerVault',
    'Chromebook',
    'G Series',
    'Wyse'
)

$script:DriverLibraryHpFamilies = @(
    'EliteBook x360',
    'Elite Dragonfly',
    'EliteBook',
    'ProBook x360',
    'ProBook',
    'ZBook Firefly',
    'ZBook Studio',
    'ZBook Power',
    'ZBook Fury',
    'ZBook Create',
    'ZBook',
    'EliteDesk',
    'ProDesk',
    'Elite Mini',
    'Pro Mini',
    'Elite Slice',
    'ElitePOS',
    'EliteOne',
    'ProOne',
    'OmniBook',
    'Dragonfly',
    'Chromebook',
    'Fortis',
    'Victus',
    'Pavilion',
    'Spectre',
    'Envy',
    'OMEN',
    'Stream',
    'Engage',
    'Z8',
    'Z6',
    'Z4',
    'Z2',
    'Z1'
)

$script:DriverLibraryLenovoFamilies = @(
    'ThinkStation',
    'ThinkCentre',
    'ThinkSmart',
    'ThinkEdge',
    'ThinkBook',
    'ThinkPad',
    'IdeaCentre',
    'IdeaPad',
    'IdeaTab',
    'Legion',
    'Yoga',
    'LOQ',
    'Chromebook'
)

$script:DriverLibrarySurfaceFamilies = @(
    'Surface Laptop Studio',
    'Surface Laptop Go',
    'Surface Laptop SE',
    'Surface Laptop',
    'Surface Studio',
    'Surface Book',
    'Surface Hub',
    'Surface Pro',
    'Surface Go',
    'Surface'
)

$script:DriverLibraryHpSuffixes = @(
    'Mobile Workstation',
    'All-in-One PC',
    'Desktop Mini PC',
    'Notebook PC',
    'Desktop PC',
    'Mini PC',
    'Workstation',
    'Convertible',
    'Notebook',
    'Desktop',
    'Tablet',
    'Laptop',
    'PC'
)

function ConvertTo-DriverLibrarySafeName {
    <#
    .SYNOPSIS
        Sanitizes a model name the same way ConvertTo-SafeName does, so library keys match download folders.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Name
    )

    $sanitized = $Name -replace '[<>:\"/\\|?*\x00-\x1F]', '-'
    $sanitized = $sanitized -replace '-{2,}', '-'
    $sanitized = $sanitized.Trim(' ', '.', '-')
    if ([string]::IsNullOrWhiteSpace($sanitized)) {
        $sanitized = 'Unnamed'
    }
    return $sanitized
}

function Get-DriverLibraryMatchKey {
    <#
    .SYNOPSIS
        Builds the case-insensitive inventory key for a make and model.
    #>
    [CmdletBinding()]
    param(
        [AllowEmptyString()]
        [string]$Make,
        [AllowEmptyString()]
        [string]$Model
    )

    $safeName = ConvertTo-DriverLibrarySafeName -Name $Model
    return ('{0}|{1}' -f $Make.Trim(), $safeName)
}

function Test-DriverLibraryNamePrefix {
    param(
        [string]$Name,
        [string]$Prefix
    )

    if ([string]::IsNullOrEmpty($Prefix) -or $Name.Length -lt $Prefix.Length) {
        return $false
    }
    if (-not $Name.StartsWith($Prefix, [System.StringComparison]::OrdinalIgnoreCase)) {
        return $false
    }
    if ($Name.Length -eq $Prefix.Length) {
        return $true
    }
    return -not [char]::IsLetterOrDigit($Name[$Prefix.Length])
}

function Get-DriverLibraryFamilyPrefix {
    param(
        [string]$Name,
        [string[]]$Prefixes
    )

    foreach ($prefix in $Prefixes) {
        if (Test-DriverLibraryNamePrefix -Name $Name -Prefix $prefix) {
            return $prefix
        }
    }
    return $null
}

function Get-DriverLibraryBaseName {
    param([string]$Name)

    $trimmed = $Name.Trim()
    if ($trimmed -notmatch '^(?<body>.*?)\s*\((?<inner>[^)]+)\)\s*$') {
        return $trimmed
    }

    $body = $Matches['body'].Trim()
    $inner = $Matches['inner'].Trim()
    if ($inner -match '(?i)edition|\bgen(?:eration)?\b|(?<![A-Za-z0-9])G\d') {
        return $trimmed
    }
    if ($inner -match '^[0-9A-Fa-f]{3,4}$' -or $inner -match '^[A-Za-z0-9]{4}$') {
        return $body
    }
    return $trimmed
}

function Get-DriverLibraryGenerationText {
    param(
        [string]$Make,
        [string]$Name
    )

    $edition = $script:DriverLibraryEditionRegex.Match($Name)
    if ($edition.Success -and ($Make -eq 'Microsoft' -or $Name -match '(?i)\bSurface\b')) {
        $suffix = $edition.Groups['suffix'].Value.ToLowerInvariant()
        return ('{0}{1} Edition' -f $edition.Groups['num'].Value, $suffix)
    }

    $useHpGeneration = ($Make -eq 'HP') -or ($Name -match '(?i)^(?:HP|Hewlett-Packard|Hewlett Packard)\b')
    if ($useHpGeneration) {
        $hpMatches = $script:DriverLibraryHpGenerationRegex.Matches($Name)
        if ($hpMatches.Count -gt 0) {
            $hpMatch = $hpMatches[$hpMatches.Count - 1]
            $generation = 'G' + $hpMatch.Groups['num'].Value
            if ($hpMatch.Groups['letter'].Success) {
                $generation += $hpMatch.Groups['letter'].Value.ToLowerInvariant()
            }
            return $generation
        }
    }

    $genWord = $script:DriverLibraryGenWordRegex.Match($Name)
    if ($genWord.Success) {
        return ('Gen {0}' -f [int]$genWord.Groups['num'].Value)
    }
    $nthGen = $script:DriverLibraryNthGenRegex.Match($Name)
    if ($nthGen.Success) {
        return ('Gen {0}' -f [int]$nthGen.Groups['num'].Value)
    }

    $useSurfaceVersion = ($Make -eq 'Microsoft') -or ($Name -match '(?i)\bSurface\b')
    if ($useSurfaceVersion) {
        $version = $script:DriverLibrarySurfaceVersionRegex.Match($Name)
        if ($version.Success) {
            return $version.Groups['ver'].Value
        }
    }

    return $script:DriverLibraryOther
}

function Get-DriverLibraryParsedFamily {
    param(
        [string]$Make,
        [string]$Name
    )

    $candidate = Get-DriverLibraryBaseName -Name $Name
    $candidate = $script:DriverLibraryWhitespaceRegex.Replace($candidate, ' ').Trim()

    $useSurface = ($Make -eq 'Microsoft') -or ($candidate -match '(?i)\bSurface\b')
    if ($useSurface -and $Make -ne 'Dell' -and $Make -ne 'HP' -and $Make -ne 'Lenovo') {
        $surfaceName = $candidate
        if ($surfaceName.StartsWith('Microsoft ', [System.StringComparison]::OrdinalIgnoreCase)) {
            $surfaceName = $surfaceName.Substring(10).Trim()
        }
        $surfaceFamily = Get-DriverLibraryFamilyPrefix -Name $surfaceName -Prefixes $script:DriverLibrarySurfaceFamilies
        if ($null -ne $surfaceFamily) {
            return $surfaceFamily
        }
    }

    if ($Make -eq 'Lenovo' -or $candidate.StartsWith('Lenovo ', [System.StringComparison]::OrdinalIgnoreCase) -or $candidate.StartsWith('Think', [System.StringComparison]::OrdinalIgnoreCase)) {
        $lenovoName = $candidate
        if ($lenovoName.StartsWith('Lenovo ', [System.StringComparison]::OrdinalIgnoreCase)) {
            $lenovoName = $lenovoName.Substring(7).Trim()
        }
        $lenovoFamily = Get-DriverLibraryFamilyPrefix -Name $lenovoName -Prefixes $script:DriverLibraryLenovoFamilies
        if ($null -ne $lenovoFamily) {
            return $lenovoFamily
        }
        if ($Make -eq 'Lenovo') {
            return $script:DriverLibraryOther
        }
    }

    if ($Make -eq 'HP' -or $candidate.StartsWith('HP ', [System.StringComparison]::OrdinalIgnoreCase) -or $candidate.StartsWith('Hewlett', [System.StringComparison]::OrdinalIgnoreCase)) {
        $hpName = $script:DriverLibraryHpGenerationRegex.Replace($candidate, ' ')
        $hpName = $script:DriverLibraryWhitespaceRegex.Replace($hpName, ' ').Trim()
        if ($hpName.StartsWith('Hewlett-Packard ', [System.StringComparison]::OrdinalIgnoreCase)) {
            $hpName = $hpName.Substring(16).Trim()
        }
        elseif ($hpName.StartsWith('Hewlett Packard ', [System.StringComparison]::OrdinalIgnoreCase)) {
            $hpName = $hpName.Substring(16).Trim()
        }
        elseif ($hpName.StartsWith('HP ', [System.StringComparison]::OrdinalIgnoreCase)) {
            $hpName = $hpName.Substring(3).Trim()
        }
        $suffixRemoved = $true
        while ($suffixRemoved) {
            $suffixRemoved = $false
            foreach ($suffix in $script:DriverLibraryHpSuffixes) {
                if ($hpName.EndsWith(' ' + $suffix, [System.StringComparison]::OrdinalIgnoreCase)) {
                    $hpName = $hpName.Substring(0, $hpName.Length - $suffix.Length).Trim()
                    $suffixRemoved = $true
                    break
                }
            }
        }
        $hpFamily = Get-DriverLibraryFamilyPrefix -Name $hpName -Prefixes $script:DriverLibraryHpFamilies
        if ($null -ne $hpFamily) {
            return $hpFamily
        }
        if ($hpName -match '^(?<series>\d{3,4})(?![A-Za-z0-9])') {
            return ('HP {0}' -f $Matches['series'])
        }
        if ($Make -eq 'HP') {
            return $script:DriverLibraryOther
        }
    }

    $dellName = Get-DriverLibraryBaseName -Name $candidate
    $dellFamily = Get-DriverLibraryFamilyPrefix -Name $dellName -Prefixes $script:DriverLibraryDellFamilies
    if ($null -ne $dellFamily) {
        return $dellFamily
    }
    if ($dellName.StartsWith('Dell ', [System.StringComparison]::OrdinalIgnoreCase)) {
        $dellFamily = Get-DriverLibraryFamilyPrefix -Name $dellName.Substring(5).Trim() -Prefixes $script:DriverLibraryDellFamilies
        if ($null -ne $dellFamily) {
            return $dellFamily
        }
    }

    if ($useSurface) {
        $surfaceName = $candidate
        if ($surfaceName.StartsWith('Microsoft ', [System.StringComparison]::OrdinalIgnoreCase)) {
            $surfaceName = $surfaceName.Substring(10).Trim()
        }
        $surfaceFamily = Get-DriverLibraryFamilyPrefix -Name $surfaceName -Prefixes $script:DriverLibrarySurfaceFamilies
        if ($null -ne $surfaceFamily) {
            return $surfaceFamily
        }
    }

    return $script:DriverLibraryOther
}

function Get-DriverModelClassification {
    <#
    .SYNOPSIS
        Returns the product family and generation for a driver model.
    .DESCRIPTION
        Dell rows use Brand when the catalog supplied it. HP, Lenovo, and Surface values are parsed
        from the model name. Unknown values are Other. This does not invent a model year.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$ModelName,
        [AllowEmptyString()]
        [string]$Make = '',
        [AllowEmptyString()]
        [string]$Brand
    )

    if ([string]::IsNullOrWhiteSpace($ModelName) -and [string]::IsNullOrWhiteSpace($Brand)) {
        return [pscustomobject]@{
            Family     = $script:DriverLibraryOther
            Generation = $script:DriverLibraryOther
        }
    }

    $normalizedName = $script:DriverLibraryWhitespaceRegex.Replace(([string]$ModelName).Trim(), ' ').Trim()
    $normalizedMake = ([string]$Make).Trim()
    $generation = Get-DriverLibraryGenerationText -Make $normalizedMake -Name $normalizedName

    $family = $null
    if ($normalizedMake -eq 'Dell' -and -not [string]::IsNullOrWhiteSpace($Brand)) {
        $family = $Brand.Trim()
    }
    if ([string]::IsNullOrWhiteSpace($family)) {
        $family = Get-DriverLibraryParsedFamily -Make $normalizedMake -Name $normalizedName
    }
    if ([string]::IsNullOrWhiteSpace($family)) {
        $family = $script:DriverLibraryOther
    }

    return [pscustomobject]@{
        Family     = $family
        Generation = $generation
    }
}

function Get-DriverLibraryRowIdentity {
    <#
    .SYNOPSIS
        Splits a downloaded folder name into the base name and the vendor identifier.
    #>
    [CmdletBinding()]
    param(
        [AllowEmptyString()]
        [string]$Make,
        [AllowEmptyString()]
        [string]$ModelName
    )

    $makeKey = ([string]$Make).Trim()
    $baseName = ([string]$ModelName).Trim()
    $systemId = $null
    $machineType = $null
    if ($baseName -match '^(?<body>.*?)\s*\((?<inner>[^)]+)\)\s*$') {
        $body = $Matches['body'].Trim()
        $inner = $Matches['inner'].Trim()
        if ($makeKey -in @('Dell', 'HP') -and $inner -match '^[0-9A-Fa-f]{3,4}$') {
            $systemId = $inner
            $baseName = $body
        }
        elseif ($makeKey -eq 'Lenovo' -and $inner -match '^[A-Za-z0-9]{4}$') {
            $machineType = $inner
            $baseName = $body
        }
    }

    $productName = $null
    if ($makeKey -in @('HP', 'Lenovo') -and -not [string]::IsNullOrWhiteSpace($baseName)) {
        $productName = $baseName
    }

    return [pscustomobject]@{
        BaseName    = $baseName
        SystemId    = $systemId
        MachineType = $machineType
        ProductName = $productName
    }
}

function Add-DriverLibraryNoteProperty {
    param(
        [psobject]$Model,
        [string]$Name,
        $Value
    )

    $property = $Model.PSObject.Properties[$Name]
    if ($null -eq $property) {
        $Model | Add-Member -NotePropertyName $Name -NotePropertyValue $Value
        return
    }
    $Model.$Name = $Value
}

function Add-DriverModelLibraryInfo {
    <#
    .SYNOPSIS
        Adds family, generation, and default library columns to a model row.
    .DESCRIPTION
        Existing download status is left in place so a later disk scan is not wiped
        when the row is classified again.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [psobject]$Model,
        [AllowEmptyString()]
        [string]$Brand
    )

    $brandValue = $Brand
    if ([string]::IsNullOrWhiteSpace($brandValue) -and $null -ne $Model.PSObject.Properties['Brand']) {
        $brandValue = [string]$Model.Brand
    }
    $modelName = ''
    if ($null -ne $Model.PSObject.Properties['Model'] -and $null -ne $Model.Model) {
        $modelName = [string]$Model.Model
    }
    $make = ''
    if ($null -ne $Model.PSObject.Properties['Make'] -and $null -ne $Model.Make) {
        $make = [string]$Model.Make
    }

    $classification = Get-DriverModelClassification -ModelName $modelName -Make $make -Brand $brandValue
    Add-DriverLibraryNoteProperty -Model $Model -Name 'Family' -Value $classification.Family
    Add-DriverLibraryNoteProperty -Model $Model -Name 'Generation' -Value $classification.Generation

    if ($null -eq $Model.PSObject.Properties['LibraryState']) {
        Add-DriverLibraryNoteProperty -Model $Model -Name 'LibraryState' -Value $script:DriverLibraryNotDownloaded
        Add-DriverLibraryNoteProperty -Model $Model -Name 'LibrarySizeBytes' -Value ([int64]0)
        Add-DriverLibraryNoteProperty -Model $Model -Name 'LibrarySizeText' -Value ''
        Add-DriverLibraryNoteProperty -Model $Model -Name 'LibraryDateText' -Value ''
        Add-DriverLibraryNoteProperty -Model $Model -Name 'LibraryDateSort' -Value ''
        Add-DriverLibraryNoteProperty -Model $Model -Name 'LibraryOnDisk' -Value $false
    }
}

function Format-DriverLibrarySize {
    <#
    .SYNOPSIS
        Formats a byte count the way the library Size column shows it.
    #>
    [CmdletBinding()]
    param(
        [int64]$Bytes
    )

    if ($Bytes -le 0) {
        return ''
    }
    if ($Bytes -ge 1GB) {
        return ('{0:N2} GB' -f ($Bytes / 1GB))
    }
    if ($Bytes -ge 1MB) {
        return ('{0:N0} MB' -f ($Bytes / 1MB))
    }
    if ($Bytes -ge 1KB) {
        return ('{0:N0} KB' -f ($Bytes / 1KB))
    }
    return ('{0} B' -f $Bytes)
}

function Get-DriverLibrarySummary {
    <#
    .SYNOPSIS
        Counts selected models, complete-download bytes, and models that still need a download.
    #>
    [CmdletBinding()]
    param(
        [System.Collections.IEnumerable]$Models
    )

    $selected = 0
    $onDiskBytes = [int64]0
    $needDownload = 0
    if ($null -eq $Models) {
        return [pscustomobject]@{
            Selected     = 0
            OnDiskBytes  = [int64]0
            NeedDownload = 0
        }
    }

    foreach ($model in $Models) {
        if ($null -eq $model) {
            continue
        }
        $selectedProperty = $model.PSObject.Properties['IsSelected']
        if ($null -eq $selectedProperty -or -not [bool]$selectedProperty.Value) {
            continue
        }
        $selected++
        $state = ''
        $stateProperty = $model.PSObject.Properties['LibraryState']
        if ($null -ne $stateProperty -and $null -ne $stateProperty.Value) {
            $state = [string]$stateProperty.Value
        }
        $downloaded = ($state -eq $script:DriverLibraryFolder) -or ($state -eq $script:DriverLibraryWim)
        if ($downloaded) {
            $sizeProperty = $model.PSObject.Properties['LibrarySizeBytes']
            if ($null -ne $sizeProperty -and $null -ne $sizeProperty.Value) {
                $onDiskBytes += [int64]$sizeProperty.Value
            }
        }
        else {
            $needDownload++
        }
    }

    return [pscustomobject]@{
        Selected     = $selected
        OnDiskBytes  = $onDiskBytes
        NeedDownload = $needDownload
    }
}

function Get-DriverLibrarySummaryText {
    <#
    .SYNOPSIS
        Builds the Drivers tab footer text.
    #>
    [CmdletBinding()]
    param(
        [System.Collections.IEnumerable]$Models,
        [bool]$Scanning = $false,
        [int]$ReadErrors = 0
    )

    $summary = Get-DriverLibrarySummary -Models $Models
    $gigabytes = '{0:N2}' -f ($summary.OnDiskBytes / 1GB)
    $text = 'Selected: {0}    On disk: {1} GB    Need download: {2}' -f $summary.Selected, $gigabytes, $summary.NeedDownload
    if ($Scanning) {
        $text += '    Scanning drivers folder...'
    }
    if ($ReadErrors -gt 0) {
        $text += '    Some folders could not be read.'
    }
    return $text
}

function Test-DriverLibraryModelFilter {
    <#
    .SYNOPSIS
        Returns whether one model row matches the combined library filters.
    #>
    param(
        [Parameter(Mandatory = $true)]
        $Model,
        [string]$Make = 'All',
        [string]$Family = 'All',
        [string]$Generation = 'All',
        [string]$Downloaded = 'All',
        [switch]$SelectedOnly,
        [string]$Name = '',
        [switch]$LibraryOnly
    )

    if ($null -eq $Model) {
        return $false
    }
    if ($SelectedOnly -and -not $Model.IsSelected) {
        return $false
    }
    if ($LibraryOnly -and -not $Model.LibraryOnDisk) {
        return $false
    }
    if ($Make -and $Make -ne 'All' -and $Model.Make -ne $Make) {
        return $false
    }
    if ($Family -and $Family -ne 'All' -and $Model.Family -ne $Family) {
        return $false
    }
    if ($Generation -and $Generation -ne 'All' -and $Model.Generation -ne $Generation) {
        return $false
    }
    if ($Downloaded -eq 'Yes' -or $Downloaded -eq 'No') {
        $state = [string]$Model.LibraryState
        if ([string]::IsNullOrEmpty($state)) {
            $state = $script:DriverLibraryNotDownloaded
        }
        $isDownloaded = $state -eq $script:DriverLibraryFolder -or $state -eq $script:DriverLibraryWim
        if ($Downloaded -eq 'Yes' -and -not $isDownloaded) {
            return $false
        }
        if ($Downloaded -eq 'No' -and $isDownloaded) {
            return $false
        }
    }
    if ($Name) {
        $needle = $Name.Trim()
        if ($needle -and ([string]$Model.Model).IndexOf($needle, [System.StringComparison]::OrdinalIgnoreCase) -lt 0) {
            return $false
        }
    }
    return $true
}

function Get-DriverLibraryCacheValue {
    param(
        $Item,
        [string]$Name
    )

    if ($null -eq $Item) {
        return $null
    }
    if ($Item -is [System.Collections.IDictionary]) {
        if ($Item.Contains($Name)) {
            return $Item[$Name]
        }
        return $null
    }
    $property = $Item.PSObject.Properties[$Name]
    if ($null -eq $property) {
        return $null
    }
    return $property.Value
}

function Get-DriverLibraryFolderSize {
    param(
        [System.IO.DirectoryInfo]$Directory,
        [ref]$ReadErrors
    )

    $total = [int64]0
    $pending = [System.Collections.Generic.Stack[System.IO.DirectoryInfo]]::new()
    $pending.Push($Directory)
    while ($pending.Count -gt 0) {
        $current = $pending.Pop()
        try {
            foreach ($entry in $current.EnumerateFileSystemInfos()) {
                if (($entry.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
                    continue
                }
                $file = $entry -as [System.IO.FileInfo]
                if ($null -ne $file) {
                    $total += $file.Length
                }
                else {
                    $pending.Push($entry)
                }
            }
        }
        catch {
            $ReadErrors.Value++
        }
    }
    return $total
}

function Get-DriverLibraryFolderStamp {
    param(
        [System.IO.DirectoryInfo]$Directory,
        [bool]$Incomplete,
        [System.IO.FileInfo]$Wim
    )

    $childCount = 0
    $maxTicks = [int64]0
    $immediateBytes = [int64]0
    $directoryTicks = [int64]0
    if ($null -ne $Directory) {
        try {
            $directoryTicks = $Directory.LastWriteTimeUtc.Ticks
            foreach ($entry in $Directory.EnumerateFileSystemInfos()) {
                if (($entry.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
                    continue
                }
                $childCount++
                $ticks = $entry.LastWriteTimeUtc.Ticks
                if ($ticks -gt $maxTicks) {
                    $maxTicks = $ticks
                }
                $file = $entry -as [System.IO.FileInfo]
                if ($null -ne $file) {
                    $immediateBytes += $file.Length
                }
            }
        }
        catch {
            return $null
        }
    }

    $wimTicks = [int64]0
    $wimLength = [int64]0
    if ($null -ne $Wim) {
        $wimTicks = $Wim.LastWriteTimeUtc.Ticks
        $wimLength = $Wim.Length
    }
    $incompleteBit = if ($Incomplete) { 1 } else { 0 }
    return '{0}|{1}|{2}|{3}|{4}|{5}|{6}' -f $incompleteBit, $directoryTicks, $childCount, $maxTicks, $immediateBytes, $wimTicks, $wimLength
}

function Get-DriverLibraryInventory {
    <#
    .SYNOPSIS
        Reads model folders and WIM files under a Drivers folder.
    .DESCRIPTION
        Catalog files are ignored. Reparse points are not followed. Folder sizes are reused when the
        cached stamp still matches. Pass ForceKeys to recompute specific models after a download.
        This function never deletes files.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$DriversFolder,
        $Cache,
        [AllowEmptyCollection()]
        [string[]]$ForceKeys
    )

    $items = [System.Collections.Generic.List[pscustomobject]]::new()
    $cacheItems = [System.Collections.Generic.List[hashtable]]::new()
    $empty = [pscustomobject]@{
        Root             = $DriversFolder
        Items            = $items
        Cache            = @{ Version = $script:DriverLibraryCacheVersion; Root = $DriversFolder; Items = $cacheItems }
        SizesRecomputed  = 0
        ReadErrors       = 0
    }

    if ([string]::IsNullOrWhiteSpace($DriversFolder)) {
        return $empty
    }

    $root = $null
    try {
        $root = [System.IO.Path]::GetFullPath($DriversFolder).TrimEnd('\', '/')
    }
    catch {
        return $empty
    }
    $empty.Root = $root
    $empty.Cache.Root = $root

    $rootInfo = [System.IO.DirectoryInfo]::new($root)
    if (-not $rootInfo.Exists) {
        return $empty
    }

    $cachedByKey = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $cacheRoot = [string](Get-DriverLibraryCacheValue -Item $Cache -Name 'Root')
    $cacheVersion = Get-DriverLibraryCacheValue -Item $Cache -Name 'Version'
    if ($cacheVersion -eq $script:DriverLibraryCacheVersion -and
        [string]::Equals($cacheRoot, $root, [System.StringComparison]::OrdinalIgnoreCase)) {
        $cachedItems = @(Get-DriverLibraryCacheValue -Item $Cache -Name 'Items')
        foreach ($cachedItem in $cachedItems) {
            $cachedKey = [string](Get-DriverLibraryCacheValue -Item $cachedItem -Name 'Key')
            if (-not [string]::IsNullOrWhiteSpace($cachedKey)) {
                $cachedByKey[$cachedKey] = $cachedItem
            }
        }
    }

    $forced = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($forceKey in @($ForceKeys)) {
        if (-not [string]::IsNullOrWhiteSpace($forceKey)) {
            [void]$forced.Add($forceKey)
        }
    }

    $readErrors = 0
    $sizesRecomputed = 0
    try {
        foreach ($makeDirectory in $rootInfo.EnumerateDirectories()) {
            if (($makeDirectory.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
                continue
            }

            $grouped = [System.Collections.Generic.Dictionary[string, hashtable]]::new([System.StringComparer]::OrdinalIgnoreCase)
            try {
                foreach ($child in $makeDirectory.EnumerateFileSystemInfos()) {
                    if (($child.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
                        continue
                    }
                    $asDirectory = $child -as [System.IO.DirectoryInfo]
                    if ($null -ne $asDirectory) {
                        if (-not $grouped.ContainsKey($asDirectory.Name)) {
                            $grouped[$asDirectory.Name] = @{ Folder = $null; Wim = $null; ModelName = $asDirectory.Name }
                        }
                        $grouped[$asDirectory.Name].Folder = $asDirectory
                        $grouped[$asDirectory.Name].ModelName = $asDirectory.Name
                        continue
                    }

                    $asFile = $child -as [System.IO.FileInfo]
                    if ($null -eq $asFile) {
                        continue
                    }
                    if (-not $asFile.Name.EndsWith('.wim', [System.StringComparison]::OrdinalIgnoreCase)) {
                        continue
                    }
                    $modelName = [System.IO.Path]::GetFileNameWithoutExtension($asFile.Name)
                    if ([string]::IsNullOrWhiteSpace($modelName)) {
                        continue
                    }
                    if (-not $grouped.ContainsKey($modelName)) {
                        $grouped[$modelName] = @{ Folder = $null; Wim = $null; ModelName = $modelName }
                    }
                    $grouped[$modelName].Wim = $asFile
                }
            }
            catch {
                $readErrors++
                continue
            }

            foreach ($group in $grouped.Values) {
                $modelName = [string]$group.ModelName
                $folder = $group.Folder -as [System.IO.DirectoryInfo]
                $wim = $group.Wim -as [System.IO.FileInfo]
                $incomplete = $false
                if ($null -ne $folder) {
                    $markerPath = ([System.IO.Path]::GetFullPath($folder.FullName).TrimEnd('\')) + '.ffu-incomplete'
                    $incomplete = [System.IO.File]::Exists($markerPath)
                }

                $key = Get-DriverLibraryMatchKey -Make $makeDirectory.Name -Model $modelName
                $stamp = Get-DriverLibraryFolderStamp -Directory $folder -Incomplete $incomplete -Wim $wim
                $folderSize = [int64]0
                $cached = $null
                if ($cachedByKey.ContainsKey($key)) {
                    $cached = $cachedByKey[$key]
                }
                $cachedStamp = [string](Get-DriverLibraryCacheValue -Item $cached -Name 'Stamp')
                $useCache = $null -ne $stamp -and $cachedStamp -eq $stamp -and -not $forced.Contains($key)
                if ($null -ne $folder) {
                    if ($useCache) {
                        $folderSize = [int64](Get-DriverLibraryCacheValue -Item $cached -Name 'FolderSizeBytes')
                    }
                    else {
                        $errorCount = $readErrors
                        $measuredErrors = 0
                        $folderSize = Get-DriverLibraryFolderSize -Directory $folder -ReadErrors ([ref]$measuredErrors)
                        $readErrors += $measuredErrors
                        $sizesRecomputed++
                        if ($measuredErrors -gt 0 -or $readErrors -gt $errorCount) {
                            $stamp = $null
                        }
                    }
                }

                $wimSize = [int64]0
                if ($null -ne $wim) {
                    $wimSize = $wim.Length
                }
                $sizeBytes = $folderSize + $wimSize
                $state = $script:DriverLibraryNotDownloaded
                if (-not $incomplete) {
                    if ($null -ne $wim) {
                        $state = $script:DriverLibraryWim
                    }
                    elseif ($null -ne $folder -and $folderSize -gt 1MB) {
                        $state = $script:DriverLibraryFolder
                    }
                }

                $downloadedUtc = $null
                if ($null -ne $wim -and -not $incomplete) {
                    $downloadedUtc = $wim.LastWriteTimeUtc
                }
                elseif ($null -ne $folder) {
                    $downloadedUtc = $folder.LastWriteTimeUtc
                }
                elseif ($null -ne $wim) {
                    $downloadedUtc = $wim.LastWriteTimeUtc
                }

                $items.Add([pscustomobject]@{
                        Key             = $key
                        Make            = $makeDirectory.Name
                        Model           = $modelName
                        State           = $state
                        SizeBytes       = $sizeBytes
                        FolderSizeBytes = $folderSize
                        DownloadedUtc   = $downloadedUtc
                        Stamp           = $stamp
                        Incomplete      = [bool]$incomplete
                    })
                if (-not [string]::IsNullOrWhiteSpace($stamp)) {
                    $cacheItems.Add(@{
                            Key             = $key
                            Stamp           = $stamp
                            FolderSizeBytes = $folderSize
                        })
                }
            }
        }
    }
    catch {
        $readErrors++
    }

    $sortedItems = [System.Collections.Generic.List[pscustomobject]]::new()
    foreach ($sorted in ($items | Sort-Object -Property Make, Model)) {
        $sortedItems.Add($sorted)
    }

    return [pscustomobject]@{
        Root            = $root
        Items           = $sortedItems
        Cache           = @{ Version = $script:DriverLibraryCacheVersion; Root = $root; Items = $cacheItems }
        SizesRecomputed = $sizesRecomputed
        ReadErrors      = $readErrors
    }
}

function Initialize-FfuDriverLibraryFilter {
    <#
    .SYNOPSIS
        Compiles the fast list filter used by the Drivers tab.
    #>
    [CmdletBinding()]
    param()

    if ('FfuDriverLibraryFilter' -as [type]) {
        return
    }

    $definition = @'
using System;
using System.Management.Automation;

public static class FfuDriverLibraryFilter
{
    public static Predicate<object> Create(string make, string family, string generation, string downloaded, bool selectedOnly, string name, bool libraryOnly)
    {
        return item => IsMatch(item, make, family, generation, downloaded, selectedOnly, name, libraryOnly);
    }

    public static bool IsMatch(object item, string make, string family, string generation, string downloaded, bool selectedOnly, string name, bool libraryOnly)
    {
        PSObject ps = item as PSObject;
        if (ps == null)
        {
            return false;
        }
        if (selectedOnly && !ReadBool(ps, "IsSelected"))
        {
            return false;
        }
        if (libraryOnly && !ReadBool(ps, "LibraryOnDisk"))
        {
            return false;
        }
        if (!IsAll(make) && !EqualsValue(ps, "Make", make))
        {
            return false;
        }
        if (!IsAll(family) && !EqualsValue(ps, "Family", family))
        {
            return false;
        }
        if (!IsAll(generation) && !EqualsValue(ps, "Generation", generation))
        {
            return false;
        }
        if (!IsAll(downloaded))
        {
            string state = Read(ps, "LibraryState");
            if (state.Length == 0)
            {
                state = "Not downloaded";
            }
            bool onDisk = state.Equals("Folder", StringComparison.Ordinal) || state.Equals("Compressed WIM", StringComparison.Ordinal);
            if (downloaded.Equals("Yes", StringComparison.OrdinalIgnoreCase) && !onDisk)
            {
                return false;
            }
            if (downloaded.Equals("No", StringComparison.OrdinalIgnoreCase) && onDisk)
            {
                return false;
            }
        }
        if (!string.IsNullOrWhiteSpace(name))
        {
            string model = Read(ps, "Model");
            if (model.IndexOf(name.Trim(), StringComparison.OrdinalIgnoreCase) < 0)
            {
                return false;
            }
        }
        return true;
    }

    private static bool IsAll(string value)
    {
        return string.IsNullOrWhiteSpace(value) || value.Equals("All", StringComparison.OrdinalIgnoreCase);
    }

    private static string Read(PSObject ps, string name)
    {
        PSPropertyInfo property = ps.Properties[name];
        if (property == null || property.Value == null)
        {
            return string.Empty;
        }
        string text = property.Value as string;
        return text ?? property.Value.ToString();
    }

    private static bool ReadBool(PSObject ps, string name)
    {
        PSPropertyInfo property = ps.Properties[name];
        if (property == null || property.Value == null)
        {
            return false;
        }
        if (property.Value is bool boxed)
        {
            return boxed;
        }
        bool parsed;
        return bool.TryParse(property.Value.ToString(), out parsed) && parsed;
    }

    private static bool EqualsValue(PSObject ps, string name, string expected)
    {
        return string.Equals(Read(ps, name), expected, StringComparison.OrdinalIgnoreCase);
    }
}
'@

    Add-Type -TypeDefinition $definition -ReferencedAssemblies @([psobject].Assembly.Location) -ErrorAction Stop
}

function Get-DriverLibraryFilterPredicate {
    <#
    .SYNOPSIS
        Creates a compiled predicate for the driver model list.
    #>
    [CmdletBinding()]
    param(
        [string]$Make = 'All',
        [string]$Family = 'All',
        [string]$Generation = 'All',
        [string]$Downloaded = 'All',
        [bool]$SelectedOnly = $false,
        [string]$Name = '',
        [bool]$LibraryOnly = $false
    )

    Initialize-FfuDriverLibraryFilter
    return [FfuDriverLibraryFilter]::Create($Make, $Family, $Generation, $Downloaded, $SelectedOnly, $Name, $LibraryOnly)
}

Export-ModuleMember -Function @(
    'ConvertTo-DriverLibrarySafeName',
    'Get-DriverLibraryMatchKey',
    'Get-DriverModelClassification',
    'Get-DriverLibraryRowIdentity',
    'Add-DriverModelLibraryInfo',
    'Format-DriverLibrarySize',
    'Get-DriverLibrarySummary',
    'Get-DriverLibrarySummaryText',
    'Test-DriverLibraryModelFilter',
    'Get-DriverLibraryInventory',
    'Initialize-FfuDriverLibraryFilter',
    'Get-DriverLibraryFilterPredicate'
)
