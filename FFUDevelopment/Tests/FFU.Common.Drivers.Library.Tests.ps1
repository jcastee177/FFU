BeforeAll {
    $modulePath = Join-Path $PSScriptRoot '..\FFU.Common\FFU.Common.Drivers.Library.psm1'
    Import-Module -Name $modulePath -Force
}

Describe 'Get-DriverModelClassification' {
    It 'reads Latitude 5450 as Latitude and does not invent a year or generation' {
        $result = Get-DriverModelClassification -Make 'Dell' -ModelName 'Latitude 5450'
        $result.Family | Should -Be 'Latitude'
        $result.Generation | Should -Be 'Other'
        $result.Generation | Should -Not -Be '5450'
        $result.Generation | Should -Not -Be '2025'
        $result.Generation | Should -Not -Be '2024'
    }

    It 'uses the Dell catalog Brand for every Dell row that has one' {
        1..40 | ForEach-Object {
            $brand = @('Latitude', 'OptiPlex', 'Precision', 'XPS', 'Dell Pro')[$_ % 5]
            $result = Get-DriverModelClassification -Make 'Dell' -ModelName "Sample Model $_" -Brand $brand
            $result.Family | Should -Be $brand
        }
    }

    It 'keeps the catalog Brand when the model name would parse as a different family' {
        $result = Get-DriverModelClassification -Make 'Dell' -ModelName 'Latitude 5450' -Brand 'Dell Pro'
        $result.Family | Should -Be 'Dell Pro'
        $result.Generation | Should -Be 'Other'
    }

    It 'parses HP EliteBook 840 G11 including a system id suffix' {
        foreach ($name in @(
                'HP EliteBook 840 G11',
                'HP EliteBook 840 G11 Notebook PC',
                'hp elitebook 840 g11 notebook pc (8d03)'
            )) {
            $result = Get-DriverModelClassification -Make 'HP' -ModelName $name
            $result.Family | Should -Be 'EliteBook'
            $result.Generation | Should -Be 'G11'
        }
    }

    It 'parses an HP AMD or Intel generation suffix' {
        $result = Get-DriverModelClassification -Make 'HP' -ModelName 'HP EliteBook X G1a'
        $result.Family | Should -Be 'EliteBook'
        $result.Generation | Should -Be 'G1a'
    }

    It 'parses ThinkPad T14 Gen 5 and ignores the machine type' {
        foreach ($name in @('ThinkPad T14 Gen 5', 'Lenovo ThinkPad T14 Gen 5 (21ML)')) {
            $result = Get-DriverModelClassification -Make 'Lenovo' -ModelName $name
            $result.Family | Should -Be 'ThinkPad'
            $result.Generation | Should -Be 'Gen 5'
        }
    }

    It 'parses Surface Laptop 7th Edition and Surface Pro 11th Edition' {
        $laptop = Get-DriverModelClassification -Make 'Microsoft' -ModelName 'Surface Laptop 7th Edition'
        $laptop.Family | Should -Be 'Surface Laptop'
        $laptop.Generation | Should -Be '7th Edition'

        $pro = Get-DriverModelClassification -Make 'Microsoft' -ModelName 'Surface Pro for Business (11th Edition)'
        $pro.Family | Should -Be 'Surface Pro'
        $pro.Generation | Should -Be '11th Edition'

        $studio = Get-DriverModelClassification -Make 'Microsoft' -ModelName 'Surface Laptop Studio 2'
        $studio.Family | Should -Be 'Surface Laptop Studio'
        $studio.Generation | Should -Be '2'
    }

    It 'uses Other when the family or generation is not known' {
        $result = Get-DriverModelClassification -Make 'HP' -ModelName 'Completely Unknown Widget'
        $result.Family | Should -Be 'Other'
        $result.Generation | Should -Be 'Other'
    }

    It 'fills generation for most HP G-number names and family for every supplied Dell brand' {
        $hpPatterns = @(
            'HP EliteBook 840 G11 Notebook PC',
            'HP EliteBook 860 G10',
            'HP ProBook 450 G9',
            'HP ZBook Firefly 14 inch G11',
            'HP EliteDesk 800 G6',
            'HP ProDesk 600 G5',
            'HP 250 G9 Notebook PC',
            'HP OmniBook 5'
        )
        $hpRows = [System.Collections.Generic.List[object]]::new()
        $dellRows = [System.Collections.Generic.List[object]]::new()
        for ($index = 0; $index -lt 1400; $index++) {
            $hpRows.Add((Get-DriverModelClassification -Make 'HP' -ModelName $hpPatterns[$index % $hpPatterns.Count]))
        }
        for ($index = 0; $index -lt 1400; $index++) {
            $dellRows.Add((Get-DriverModelClassification -Make 'Dell' -ModelName "Latitude 5450 ($index)" -Brand 'Latitude'))
        }

        @($dellRows | Where-Object { $_.Family -ne 'Latitude' }).Count | Should -Be 0
        $withGeneration = @($hpRows | Where-Object { $_.Generation -ne 'Other' }).Count
        ($withGeneration / $hpRows.Count) | Should -BeGreaterThan 0.8
    }
}

Describe 'Driver library filters and summary' {
    BeforeAll {
        $script:filterModels = @(
            [pscustomobject]@{ IsSelected = $true; Make = 'Dell'; Model = 'Latitude 5450 (0ABC)'; Family = 'Latitude'; Generation = 'Other'; LibraryState = 'Folder'; LibraryOnDisk = $true; LibrarySizeBytes = [int64]2GB },
            [pscustomobject]@{ IsSelected = $false; Make = 'HP'; Model = 'HP EliteBook 840 G11'; Family = 'EliteBook'; Generation = 'G11'; LibraryState = 'Compressed WIM'; LibraryOnDisk = $true; LibrarySizeBytes = [int64]800MB },
            [pscustomobject]@{ IsSelected = $true; Make = 'Lenovo'; Model = 'ThinkPad T14 Gen 5'; Family = 'ThinkPad'; Generation = 'Gen 5'; LibraryState = 'Not downloaded'; LibraryOnDisk = $true; LibrarySizeBytes = [int64]20MB },
            [pscustomobject]@{ IsSelected = $false; Make = 'Microsoft'; Model = 'Surface Laptop 7th Edition'; Family = 'Surface Laptop'; Generation = '7th Edition'; LibraryState = 'Not downloaded'; LibraryOnDisk = $false; LibrarySizeBytes = [int64]0 }
        )
    }

    It 'combines make, family, generation, downloaded, selected, name, and my library with AND' {
        Test-DriverLibraryModelFilter -Model $script:filterModels[0] -Make 'Dell' -Family 'Latitude' -Downloaded 'Yes' -SelectedOnly -Name '5450' | Should -BeTrue
        Test-DriverLibraryModelFilter -Model $script:filterModels[0] -Make 'HP' -Family 'Latitude' | Should -BeFalse
        Test-DriverLibraryModelFilter -Model $script:filterModels[1] -Downloaded 'Yes' -Generation 'G11' | Should -BeTrue
        Test-DriverLibraryModelFilter -Model $script:filterModels[1] -SelectedOnly | Should -BeFalse
        Test-DriverLibraryModelFilter -Model $script:filterModels[2] -LibraryOnly -Downloaded 'No' | Should -BeTrue
        Test-DriverLibraryModelFilter -Model $script:filterModels[3] -LibraryOnly | Should -BeFalse
        Test-DriverLibraryModelFilter -Model $script:filterModels[3] -Name 'laptop' -Generation '7th Edition' | Should -BeTrue
    }

    It 'summarizes selected count, gigabytes already downloaded, and models that still need a download' {
        $summary = Get-DriverLibrarySummary -Models $script:filterModels
        $summary.Selected | Should -Be 2
        $summary.OnDiskBytes | Should -Be ([int64]2GB)
        $summary.NeedDownload | Should -Be 1
        $text = Get-DriverLibrarySummaryText -Models $script:filterModels
        $text | Should -Be 'Selected: 2    On disk: 2.00 GB    Need download: 1'
    }

    It 'filters about 2800 Dell and HP rows in under 300 milliseconds' {
        $rows = [System.Collections.Generic.List[object]]::new()
        for ($index = 0; $index -lt 1500; $index++) {
            $rows.Add([pscustomobject]@{
                    IsSelected       = ($index % 10 -eq 0)
                    Make             = 'Dell'
                    Model            = "Latitude 5450 ($index)"
                    Family           = 'Latitude'
                    Generation       = 'Other'
                    LibraryState     = 'Not downloaded'
                    LibraryOnDisk    = $false
                    LibrarySizeBytes = [int64]0
                })
        }
        for ($index = 0; $index -lt 1300; $index++) {
            $rows.Add([pscustomobject]@{
                    IsSelected       = $false
                    Make             = 'HP'
                    Model            = "HP EliteBook 840 G11 ($index)"
                    Family           = 'EliteBook'
                    Generation       = 'G11'
                    LibraryState     = 'Folder'
                    LibraryOnDisk    = $true
                    LibrarySizeBytes = [int64]1MB
                })
        }

        $elapsed = Measure-Command {
            $matched = 0
            foreach ($row in $rows) {
                if (Test-DriverLibraryModelFilter -Model $row -Make 'HP' -Family 'EliteBook' -Generation 'G11' -Downloaded 'Yes' -Name 'EliteBook') {
                    $matched++
                }
            }
            if ($matched -ne 1300) {
                throw "Expected 1300 HP rows, matched $matched."
            }
        }
        $elapsed.TotalMilliseconds | Should -BeLessThan 300

        Initialize-FfuDriverLibraryFilter
        $compiledElapsed = Measure-Command {
            $matched = 0
            foreach ($row in $rows) {
                if ([FfuDriverLibraryFilter]::IsMatch($row, 'HP', 'EliteBook', 'G11', 'Yes', $false, 'EliteBook', $false)) {
                    $matched++
                }
            }
            if ($matched -ne 1300) {
                throw "Expected 1300 compiled HP rows, matched $matched."
            }
        }
        $compiledElapsed.TotalMilliseconds | Should -BeLessThan 300
    }
}

Describe 'Get-DriverLibraryInventory' {
    BeforeAll {
        $script:libraryRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("ffu-library-" + [guid]::NewGuid().ToString('n'))
        $dellFolder = Join-Path $script:libraryRoot 'Dell'
        $hpFolder = Join-Path $script:libraryRoot 'HP'
        $lenovoFolder = Join-Path $script:libraryRoot 'Lenovo'
        New-Item -ItemType Directory -Path $dellFolder, $hpFolder, $lenovoFolder -Force | Out-Null

        $folderModel = Join-Path $dellFolder 'Latitude 5450 (0ABC)'
        New-Item -ItemType Directory -Path $folderModel | Out-Null
        $folderFile = [System.IO.File]::Create((Join-Path $folderModel 'driver.bin'))
        try {
            $folderFile.SetLength(1MB + 1)
        }
        finally {
            $folderFile.Dispose()
        }

        $wimPath = Join-Path $hpFolder 'HP EliteBook 840 G11.wim'
        $wimFile = [System.IO.File]::Create($wimPath)
        try {
            $wimFile.SetLength(4096)
        }
        finally {
            $wimFile.Dispose()
        }

        $partialModel = Join-Path $lenovoFolder 'ThinkPad T14 Gen 5 (21ML)'
        New-Item -ItemType Directory -Path $partialModel | Out-Null
        $partialFile = [System.IO.File]::Create((Join-Path $partialModel 'partial.bin'))
        try {
            $partialFile.SetLength(2MB)
        }
        finally {
            $partialFile.Dispose()
        }
        Set-Content -LiteralPath ($partialModel + '.ffu-incomplete') -Value 'incomplete' -Encoding utf8

        Set-Content -LiteralPath (Join-Path $dellFolder 'CatalogIndexPC.xml') -Value '<catalog/>' -Encoding utf8
        Set-Content -LiteralPath (Join-Path $hpFolder 'platformList.cab') -Value 'cab' -Encoding utf8
        $linkPath = Join-Path $dellFolder 'linked-model'
        try {
            New-Item -ItemType SymbolicLink -Path $linkPath -Target $folderModel -ErrorAction Stop | Out-Null
        }
        catch {
            Write-Verbose "Driver library test did not create a reparse point: $($_.Exception.Message)"
        }
    }

    AfterAll {
        if ($script:libraryRoot -and (Test-Path -LiteralPath $script:libraryRoot)) {
            Remove-Item -LiteralPath $script:libraryRoot -Recurse -Force
        }
    }

    It 'reports a folder, a compressed WIM, and a partial download without catalog files' {
        $inventory = Get-DriverLibraryInventory -DriversFolder $script:libraryRoot
        $inventory.Items.Count | Should -Be 3
        $inventory.ReadErrors | Should -Be 0

        $folder = $inventory.Items | Where-Object { $_.Make -eq 'Dell' }
        $folder.Model | Should -Be 'Latitude 5450 (0ABC)'
        $folder.State | Should -Be 'Folder'
        $folder.SizeBytes | Should -Be (1MB + 1)
        $folder.Incomplete | Should -BeFalse

        $wim = $inventory.Items | Where-Object { $_.Make -eq 'HP' }
        $wim.Model | Should -Be 'HP EliteBook 840 G11'
        $wim.State | Should -Be 'Compressed WIM'
        $wim.SizeBytes | Should -Be 4096

        $partial = $inventory.Items | Where-Object { $_.Make -eq 'Lenovo' }
        $partial.State | Should -Be 'Not downloaded'
        $partial.Incomplete | Should -BeTrue
        $partial.SizeBytes | Should -Be 2MB

        @($inventory.Items.Model) | Should -Not -Contain 'CatalogIndexPC'
        @($inventory.Items.Model) | Should -Not -Contain 'platformList'
        @($inventory.Items.Model) | Should -Not -Contain 'linked-model'
    }

    It 'reuses cached folder sizes and can force one model to be measured again' {
        $first = Get-DriverLibraryInventory -DriversFolder $script:libraryRoot
        $first.SizesRecomputed | Should -BeGreaterThan 0
        $second = Get-DriverLibraryInventory -DriversFolder $script:libraryRoot -Cache $first.Cache
        $second.SizesRecomputed | Should -Be 0
        ($second.Items | Where-Object { $_.Make -eq 'Dell' }).SizeBytes | Should -Be (1MB + 1)

        $dellKey = Get-DriverLibraryMatchKey -Make 'Dell' -Model 'Latitude 5450 (0ABC)'
        $forced = Get-DriverLibraryInventory -DriversFolder $script:libraryRoot -Cache $second.Cache -ForceKeys @($dellKey)
        $forced.SizesRecomputed | Should -Be 1
    }

    It 'splits a downloaded folder name into the identifier Download Selected already expects' {
        $dell = Get-DriverLibraryRowIdentity -Make 'Dell' -Model 'Latitude 5450 (0abc)'
        $dell.BaseName | Should -Be 'Latitude 5450'
        $dell.SystemId | Should -Be '0abc'

        $lenovo = Get-DriverLibraryRowIdentity -Make 'Lenovo' -Model 'ThinkPad T14 Gen 5 (21ML)'
        $lenovo.ProductName | Should -Be 'ThinkPad T14 Gen 5'
        $lenovo.MachineType | Should -Be '21ML'
    }
}

Describe 'Drivers.json compatibility' {
    It 'keeps Convert-DriverItemToJsonModel limited to the existing Drivers.json fields' {
        $driversModule = Join-Path $PSScriptRoot '..\FFUUI.Core\FFUUI.Core.Drivers.psm1'
        $tokens = $null
        $parseErrors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($driversModule, [ref]$tokens, [ref]$parseErrors)
        $parseErrors.Count | Should -Be 0
        $function = $ast.Find({
                param($node)
                $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Convert-DriverItemToJsonModel'
            }, $true)
        $null -ne $function | Should -BeTrue
        $body = $function.Extent.Text
        foreach ($libraryKey in @('Family', 'Generation', 'LibraryState', 'LibrarySizeBytes', 'LibrarySizeText', 'LibraryDateText', 'LibraryOnDisk')) {
            $body | Should -Not -Match $libraryKey
        }
        foreach ($requiredKey in @('Name', 'IgnoreDriverDownloadErrors', 'SystemId', 'MachineType', 'Link', 'CabUrl')) {
            $body | Should -Match $requiredKey
        }
    }

    It 'sanitizes names the same way the driver downloader does' {
        Import-Module (Join-Path $PSScriptRoot '..\FFU.Common\FFU.Common.Core.psm1') -Force
        foreach ($name in @(
                'Latitude 5450 (0ABC)',
                'HP EliteBook 840 G11',
                'Model: bad*name?',
                '  trailing. '
            )) {
            ConvertTo-DriverLibrarySafeName -Name $name | Should -Be (ConvertTo-SafeName -Name $name)
        }
    }
}
