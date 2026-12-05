BeforeAll {
    # Load the test doubles and write the script copy that runs unelevated
    . (Join-Path -Path $PSScriptRoot -ChildPath "..\Support\OZOTestDoubles.ps1")
    $script:ScriptUnderTest = New-OZOScriptUnderTest
    # Set the VM names from the build sheet and the prerequisites URL
    $script:Alma = "OZO Linux Lab AlmaLinux"
    $script:Debian = "OZO Linux Lab Debian"
    $script:PrerequisitesURL = "https://onezeroone.dev/active-directory-lab-part-iii-installation-prerequisites/"
    # Make every unmocked Hyper-V command throw, then check that the specific mocks reach the class methods before any test runs
    Add-OZOTestFailClosedMock
    Add-OZOTestMock
    Assert-OZOTestMockReach -Path $script:ScriptUnderTest
    # Get-Result function; returns the result for one VM
    Function Get-Result {
        # Parameters
        Param ([Object[]]$Results, [String]$VMName)
        # Return the result whose VMName matches
        $Results | Where-Object { $_.VMName -eq $VMName }
    }
}

AfterAll {
    # Remove the global fake environment
    Remove-OZOTestState
}

Describe "ozo-linux-lab-create-vms" {
    BeforeEach {
        # Reset the fake environment and create a fresh folder with both ISOs
        Add-OZOTestMock
        $script:Parameters = New-OZOTestEnvironment
    }

    Describe "Creating both VMs" {
        BeforeEach {
            # Run the script once; keep its results and the VHDX folder
            $script:Results = @(& $script:ScriptUnderTest @script:Parameters)
            $script:VHDXDir = $script:Parameters.VHDXDir
        }
        It "writes one Created result object per VM" {
            $script:Results.Count | Should -Be 2
            $script:Results.VMName | Should -Be @($script:Alma, $script:Debian)
            $script:Results.Status | Should -Be @("Created", "Created")
            $script:Results[0].PSObject.TypeNames | Should -Contain "OZOLinuxLabVMResult"
            Get-OZOTestLogMessage -Level Error | Should -BeNullOrEmpty
        }
        It "reports the build-sheet settings in the result objects" {
            $Alma = Get-Result -Results $script:Results -VMName $script:Alma
            $Alma.ProcessorCount | Should -Be 4
            $Alma.MemoryBytes | Should -Be 12GB
            $Alma.NestedVirtualization | Should -BeTrue
            $Alma.HyperVSwitch | Should -Be "OZO [Unit] Test Switch"
            $Alma.ISOPath | Should -Be $script:Parameters.AlmaLinuxISOPath
            $Alma.OSDiskPath | Should -Be (Join-Path -Path $script:VHDXDir -ChildPath "OZO Linux Lab AlmaLinux.vhdx")
            $Alma.DataDiskPaths.Count | Should -Be 4
            $Debian = Get-Result -Results $script:Results -VMName $script:Debian
            $Debian.ProcessorCount | Should -Be 2
            $Debian.MemoryBytes | Should -Be 4GB
            $Debian.NestedVirtualization | Should -BeFalse
            $Debian.DataDiskPaths.Count | Should -Be 2
        }
        It "reports the exact disk, ISO and switch values for <TargetVM>" -ForEach @(
            @{ TargetVM = "OZO Linux Lab AlmaLinux"; ISOKey = "AlmaLinuxISOPath"; Count = 4 }
            @{ TargetVM = "OZO Linux Lab Debian"; ISOKey = "DebianISOPath"; Count = 2 }
        ) {
            $Result = Get-Result -Results $script:Results -VMName $TargetVM
            $Expected = @(For ($Disk = 1; $Disk -le $Count; $Disk++) { Join-Path -Path $script:VHDXDir -ChildPath ($TargetVM + " Data " + $Disk + ".vhdx") })
            $Result.DataDiskPaths | Should -Be $Expected
            $Result.OSDiskPath | Should -Be (Join-Path -Path $script:VHDXDir -ChildPath ($TargetVM + ".vhdx"))
            $Result.ISOPath | Should -Be $script:Parameters[$ISOKey]
            $Result.HyperVSwitch | Should -Be "OZO [Unit] Test Switch"
        }
        It "keeps the output shape: the OZOLinuxLabVMResult type name and the property names in order" {
            # Callers depend on this shape after 1.0.0; change it only in a compatible way
            $script:Results[0].PSObject.TypeNames[0] | Should -Be "OZOLinuxLabVMResult"
            @($script:Results[0].PSObject.Properties.Name) | Should -Be @("VMName", "Status", "ProcessorCount", "MemoryBytes", "NestedVirtualization", "HyperVSwitch", "ISOPath", "OSDiskPath", "DataDiskPaths", "Messages")
            ,$script:Results[0].DataDiskPaths | Should -BeOfType [String[]]
            ,$script:Results[0].Messages | Should -BeOfType [String[]]
        }
        It "never starts a VM" {
            Should -Invoke -CommandName Start-VM -Times 0 -Exactly
        }
        It "creates <TargetVM> as Generation 2 with <MemoryBytes> bytes, an <OSDiskBytes>-byte OS disk and the switch" -ForEach @(
            @{ TargetVM = "OZO Linux Lab AlmaLinux"; MemoryBytes = 12GB; OSDiskBytes = 80GB }
            @{ TargetVM = "OZO Linux Lab Debian"; MemoryBytes = 4GB; OSDiskBytes = 40GB }
        ) {
            $OSDiskPath = Join-Path -Path $script:VHDXDir -ChildPath ($TargetVM + ".vhdx")
            Should -Invoke -CommandName New-VM -Times 1 -Exactly -ParameterFilter {
                $Name -eq $TargetVM -and $Generation -eq 2 -and $MemoryStartupBytes -eq $MemoryBytes -and $SwitchName -eq "OZO [Unit] Test Switch" -and $NewVHDPath -eq $OSDiskPath -and $NewVHDSizeBytes -eq $OSDiskBytes
            }
        }
        It "sets <ExpectedCount> vCPUs, start action Nothing, stop action ShutDown, standard checkpoints and no automatic checkpoints on <TargetVM>" -ForEach @(
            @{ TargetVM = "OZO Linux Lab AlmaLinux"; ExpectedCount = 4 }
            @{ TargetVM = "OZO Linux Lab Debian"; ExpectedCount = 2 }
        ) {
            Should -Invoke -CommandName Set-VM -Times 1 -Exactly -ParameterFilter {
                $Name -eq $TargetVM -and $ProcessorCount -eq $ExpectedCount -and "$AutomaticStartAction" -eq "Nothing" -and "$AutomaticStopAction" -eq "ShutDown" -and "$CheckpointType" -eq "Standard" -and $AutomaticCheckpointsEnabled -eq $false
            }
        }
        It "sets <MemoryBytes> bytes of static memory on <TargetVM>" -ForEach @(
            @{ TargetVM = "OZO Linux Lab AlmaLinux"; MemoryBytes = 12GB }
            @{ TargetVM = "OZO Linux Lab Debian"; MemoryBytes = 4GB }
        ) {
            Should -Invoke -CommandName Set-VMMemory -Times 1 -Exactly -ParameterFilter {
                $VMName -eq $TargetVM -and $DynamicMemoryEnabled -eq $false -and $StartupBytes -eq $MemoryBytes
            }
        }
        It "sets nested virtualization to <Nested> and processor compatibility off on <TargetVM>" -ForEach @(
            @{ TargetVM = "OZO Linux Lab AlmaLinux"; Nested = $true }
            @{ TargetVM = "OZO Linux Lab Debian"; Nested = $false }
        ) {
            Should -Invoke -CommandName Set-VMProcessor -Times 1 -Exactly -ParameterFilter {
                $VMName -eq $TargetVM -and $ExposeVirtualizationExtensions -eq $Nested -and $CompatibilityForMigrationEnabled -eq $false
            }
        }
        It "creates and attaches <Count> dynamic 10 GB data disks for <TargetVM>" -ForEach @(
            @{ TargetVM = "OZO Linux Lab AlmaLinux"; Count = 4 }
            @{ TargetVM = "OZO Linux Lab Debian"; Count = 2 }
        ) {
            For ($Disk = 1; $Disk -le $Count; $Disk++) {
                $DiskPath = Join-Path -Path $script:VHDXDir -ChildPath ($TargetVM + " Data " + $Disk + ".vhdx")
                Should -Invoke -CommandName New-VHD -Times 1 -Exactly -ParameterFilter { $Path -eq $DiskPath -and $SizeBytes -eq 10GB -and $Dynamic.IsPresent }
                Should -Invoke -CommandName Add-VMHardDiskDrive -Times 1 -Exactly -ParameterFilter { $VMName -eq $TargetVM -and $Path -eq $DiskPath -and "$ControllerType" -eq "SCSI" }
            }
            $NotExpected = Join-Path -Path $script:VHDXDir -ChildPath ($TargetVM + " Data " + ($Count + 1) + ".vhdx")
            Should -Invoke -CommandName New-VHD -Times 0 -Exactly -ParameterFilter { $Path -eq $NotExpected }
        }
        It "creates exactly six data disks and the two OS disks, and no other files" {
            Should -Invoke -CommandName New-VHD -Times 6 -Exactly
            @(Get-ChildItem -LiteralPath $script:VHDXDir -File).Count | Should -Be 8
        }
        It "adds the ISO as a DVD drive and makes it the first boot device with Secure Boot off on <TargetVM>" -ForEach @(
            @{ TargetVM = "OZO Linux Lab AlmaLinux"; ISOKey = "AlmaLinuxISOPath" }
            @{ TargetVM = "OZO Linux Lab Debian"; ISOKey = "DebianISOPath" }
        ) {
            $ISOPath = $script:Parameters[$ISOKey]
            Should -Invoke -CommandName Add-VMDvdDrive -Times 1 -Exactly -ParameterFilter { $VMName -eq $TargetVM -and $Path -eq $ISOPath -and $Passthru.IsPresent }
            Should -Invoke -CommandName Set-VMFirmware -Times 1 -Exactly -ParameterFilter {
                $VMName -eq $TargetVM -and "$EnableSecureBoot" -eq "Off" -and $FirstBootDevice.DvdVMName -eq $TargetVM -and $FirstBootDevice.DvdPath -eq $ISOPath
            }
        }
        It "turns on MAC address spoofing on the AlmaLinux VM only" {
            Should -Invoke -CommandName Set-VMNetworkAdapter -Times 1 -Exactly -ParameterFilter { $VMName -eq "OZO Linux Lab AlmaLinux" -and "$MacAddressSpoofing" -eq "On" }
            Should -Invoke -CommandName Set-VMNetworkAdapter -Times 1 -Exactly
        }
        It "turns on every integration service of both VMs" {
            Should -Invoke -CommandName Get-VMIntegrationService -Times 1 -Exactly -ParameterFilter { $VMName -eq "OZO Linux Lab AlmaLinux" }
            Should -Invoke -CommandName Get-VMIntegrationService -Times 1 -Exactly -ParameterFilter { $VMName -eq "OZO Linux Lab Debian" }
            Should -Invoke -CommandName Enable-VMIntegrationService -Times 12 -Exactly
        }
        It "doesn't remove anything" {
            Should -Invoke -CommandName Remove-VM -Times 0 -Exactly
        }
        It "logs the start, each VM and the end" {
            $Messages = @(Get-OZOTestLogMessage -Level Information)
            $Messages[0] | Should -Be "Process starting."
            $Messages[-1] | Should -Be "Process complete."
            ($Messages -join "`n") | Should -Match "OZO Linux Lab AlmaLinux: Created"
            ($Messages -join "`n") | Should -Match "OZO Linux Lab Debian: Created"
        }
    }

    Describe "Skipping and per-VM checks" {
        It "skips an existing VM and still creates the other" {
            (Get-OZOTestState).VMs.Add([PSCustomObject]@{ Name = $script:Alma })
            $Results = @(& $script:ScriptUnderTest @script:Parameters)
            (Get-Result -Results $Results -VMName $script:Alma).Status | Should -Be "Skipped"
            (Get-Result -Results $Results -VMName $script:Debian).Status | Should -Be "Created"
            Should -Invoke -CommandName New-VM -Times 0 -Exactly -ParameterFilter { $Name -eq "OZO Linux Lab AlmaLinux" }
            Should -Invoke -CommandName New-VM -Times 1 -Exactly -ParameterFilter { $Name -eq "OZO Linux Lab Debian" }
            Get-OZOTestLogMessage -Level Error | Should -BeNullOrEmpty
        }
        It "doesn't treat a VM whose name only starts with the lab VM name as the lab VM" {
            (Get-OZOTestState).VMs.Add([PSCustomObject]@{ Name = "OZO Linux Lab AlmaLinux Old" })
            $Results = @(& $script:ScriptUnderTest @script:Parameters)
            (Get-Result -Results $Results -VMName $script:Alma).Status | Should -Be "Created"
        }
        It "marks a VM invalid when its ISO is missing and still creates the other" {
            Remove-Item -LiteralPath $script:Parameters.DebianISOPath
            $Results = @(& $script:ScriptUnderTest @script:Parameters)
            $Debian = Get-Result -Results $Results -VMName $script:Debian
            $Debian.Status | Should -Be "Invalid"
            ($Debian.Messages -join " ") | Should -Match "Cannot find the ISO"
            (Get-Result -Results $Results -VMName $script:Alma).Status | Should -Be "Created"
            Should -Invoke -CommandName New-VM -Times 0 -Exactly -ParameterFilter { $Name -eq "OZO Linux Lab Debian" }
            ((Get-OZOTestLogMessage -Level Error) -join " ") | Should -Match "OZO Linux Lab Debian: Invalid"
        }
        It "marks a VM invalid when its <Disk> VHDX file already exists, and leaves that file alone" -ForEach @(
            @{ Disk = "OS"; FileName = "OZO Linux Lab AlmaLinux.vhdx" }
            @{ Disk = "third data"; FileName = "OZO Linux Lab AlmaLinux Data 3.vhdx" }
        ) {
            $Existing = Join-Path -Path $script:Parameters.VHDXDir -ChildPath $FileName
            Set-Content -LiteralPath $Existing -Value "keep me"
            $Results = @(& $script:ScriptUnderTest @script:Parameters)
            $Alma = Get-Result -Results $Results -VMName $script:Alma
            $Alma.Status | Should -Be "Invalid"
            ($Alma.Messages -join " ") | Should -Match "already exists"
            Should -Invoke -CommandName New-VM -Times 0 -Exactly -ParameterFilter { $Name -eq "OZO Linux Lab AlmaLinux" }
            Should -Invoke -CommandName New-VHD -Times 0 -Exactly -ParameterFilter { $Path -like "*AlmaLinux*" }
            Get-Content -LiteralPath $Existing | Should -Be "keep me"
            (Get-Result -Results $Results -VMName $script:Debian).Status | Should -Be "Created"
        }
        It "marks both VMs invalid when the VM list can't be read" {
            Mock -CommandName Get-VM -MockWith { Write-Error -Message "Injected Get-VM failure" }
            $Results = @(& $script:ScriptUnderTest @script:Parameters)
            $Results.Status | Should -Be @("Invalid", "Invalid")
            ($Results[0].Messages -join " ") | Should -Match "Injected Get-VM failure"
            Should -Invoke -CommandName New-VM -Times 0 -Exactly
        }
    }

    Describe "Environment checks" {
        It "creates nothing and points to the prerequisites when <Case>" -ForEach @(
            @{ Case = "the Hyper-V feature is disabled"; Setup = { (Get-OZOTestState).FeatureState = "Disabled" }; Pattern = "Hyper-V feature is not enabled" }
            @{ Case = "the Hyper-V feature is pending a restart"; Setup = { (Get-OZOTestState).FeatureState = "EnablePending" }; Pattern = "Hyper-V feature is not enabled" }
            @{ Case = "the Hyper-V feature can't be read"; Setup = { Mock -CommandName Get-WindowsOptionalFeature -MockWith { Write-Error -Message "Injected feature failure" } }; Pattern = "Unable to check the Hyper-V feature" }
            @{ Case = "the switch is missing"; Setup = { (Get-OZOTestState).Switches = @("Default Switch") }; Pattern = "switch 'OZO \[Unit] Test Switch' was not found" }
            @{ Case = "the switches can't be listed"; Setup = { Mock -CommandName Get-VMSwitch -MockWith { Write-Error -Message "Injected switch failure" } }; Pattern = "Unable to list the Hyper-V switches" }
        ) {
            . $Setup
            $Results = @(& $script:ScriptUnderTest @script:Parameters)
            $Results.Status | Should -Be @("Invalid", "Invalid")
            ($Results[0].Messages -join " ") | Should -Match $Pattern
            ($Results[0].Messages -join " ") | Should -Match ([Regex]::Escape($script:PrerequisitesURL))
            ((Get-OZOTestLogMessage -Level Error) -join " ") | Should -Match $Pattern
            Should -Invoke -CommandName Get-VM -Times 0 -Exactly
            Should -Invoke -CommandName New-VM -Times 0 -Exactly
            Should -Invoke -CommandName New-VHD -Times 0 -Exactly
        }
        It "creates nothing when the VHDX folder isn't writable" {
            (Get-OZOTestState).Writable = $false
            $Results = @(& $script:ScriptUnderTest @script:Parameters)
            $Results.Status | Should -Be @("Invalid", "Invalid")
            ($Results[1].Messages -join " ") | Should -Match "is not writable"
            Should -Invoke -CommandName Test-OZOPath -Times 1 -Exactly -ParameterFilter { $Path -eq $script:Parameters.VHDXDir -and $Writable.IsPresent }
            Should -Invoke -CommandName New-VM -Times 0 -Exactly
        }
        It "reports every environment problem at once" {
            (Get-OZOTestState).FeatureState = "Disabled"
            (Get-OZOTestState).Switches = @()
            (Get-OZOTestState).Writable = $false
            $Results = @(& $script:ScriptUnderTest @script:Parameters)
            $Results[0].Messages.Count | Should -Be 3
        }
    }

    Describe "Free-space warning" {
        It "warns when the VHDX drive would drop below 50 GB free" {
            # Both VMs at full size need 180 GB; 200 GB free leaves 20 GB
            (Get-OZOTestState).FreeBytes = [Int64]200GB
            $Results = @(& $script:ScriptUnderTest @script:Parameters)
            $Results.Status | Should -Be @("Created", "Created")
            ((Get-OZOTestLogMessage -Level Warning) -join " ") | Should -Match "180 GB.*20 GB will be left, below the recommended 50 GB"
        }
        It "counts only the VMs that will be created" {
            # Only Debian (60 GB) will be created; 120 GB free leaves 60 GB
            (Get-OZOTestState).VMs.Add([PSCustomObject]@{ Name = $script:Alma })
            (Get-OZOTestState).FreeBytes = [Int64]120GB
            $null = & $script:ScriptUnderTest @script:Parameters
            Get-OZOTestLogMessage -Level Warning | Should -BeNullOrEmpty
        }
        It "doesn't warn when exactly 50 GB would be left" {
            # Both VMs at full size need 180 GB
            (Get-OZOTestState).FreeBytes = [Int64](180GB + 50GB)
            $null = & $script:ScriptUnderTest @script:Parameters
            Get-OZOTestLogMessage -Level Warning | Should -BeNullOrEmpty
        }
        It "warns when 1 byte less than 50 GB would be left" {
            (Get-OZOTestState).FreeBytes = [Int64](180GB + 50GB - 1)
            $null = & $script:ScriptUnderTest @script:Parameters
            @(Get-OZOTestLogMessage -Level Warning).Count | Should -Be 1
        }
        It "skips the check for a UNC VHDX folder, which has no drive letter" {
            # The fake New-VM refuses paths outside the TestDrive, so both VMs fail and roll back; only the free-space check matters here
            $script:Parameters.VHDXDir = "\\ozo-unit-test.invalid\share\Virtual Hard Disks"
            $Results = @(& $script:ScriptUnderTest @script:Parameters)
            ((Get-OZOTestLogMessage -Level Information) -join " ") | Should -Match ([Regex]::Escape("Unable to check the free space for '\\ozo-unit-test.invalid\share\Virtual Hard Disks'"))
            Get-OZOTestLogMessage -Level Warning | Should -BeNullOrEmpty
            Should -Invoke -CommandName Get-PSDrive -Times 0 -Exactly
            ($Results[0].Messages -join " ") | Should -Match "refused a path outside the TestDrive"
        }
        It "doesn't warn when there is enough space" {
            $null = & $script:ScriptUnderTest @script:Parameters
            Get-OZOTestLogMessage -Level Warning | Should -BeNullOrEmpty
        }
        It "skips the check without failing when the drive can't be read" {
            Mock -CommandName Get-PSDrive -MockWith { Write-Error -Message "Injected drive failure" }
            $Results = @(& $script:ScriptUnderTest @script:Parameters)
            $Results.Status | Should -Be @("Created", "Created")
            ((Get-OZOTestLogMessage -Level Information) -join " ") | Should -Match "Unable to check the free space"
        }
    }

    Describe "Rollback" {
        It "rolls back the AlmaLinux VM and only its new files when <Command> fails" -ForEach @(
            @{ Command = "Set-VM" }
            @{ Command = "Set-VMMemory" }
            @{ Command = "Set-VMProcessor" }
            @{ Command = "New-VHD" }
            @{ Command = "Add-VMHardDiskDrive" }
            @{ Command = "Add-VMDvdDrive" }
            @{ Command = "Set-VMFirmware" }
            @{ Command = "Set-VMNetworkAdapter" }
            @{ Command = "Get-VMIntegrationService" }
            @{ Command = "Enable-VMIntegrationService" }
        ) {
            # Create an unrelated VHDX file that must survive the rollback
            $Unrelated = Join-Path -Path $script:Parameters.VHDXDir -ChildPath "Unrelated.vhdx"
            Set-Content -LiteralPath $Unrelated -Value "keep me"
            # Fail the step for the AlmaLinux VM only; determine if the command is Set-VMFirmware
            If ($Command -eq "Set-VMFirmware") {
                # Command is Set-VMFirmware; remove the FirstBootDevice type so the fake DVD drive object binds
                Mock -CommandName $Command -RemoveParameterType FirstBootDevice -MockWith { Write-Error -Message "Injected failure" } -ParameterFilter { $VMName -eq "OZO Linux Lab AlmaLinux" }
            # ElseIf determine if the command is Enable-VMIntegrationService
            } ElseIf ($Command -eq "Enable-VMIntegrationService") {
                # Command is Enable-VMIntegrationService; remove the VMIntegrationService type so the fake service objects bind
                Mock -CommandName $Command -RemoveParameterType VMIntegrationService -MockWith { Write-Error -Message "Injected failure" } -ParameterFilter { $VMIntegrationService.ServiceVMName -eq "OZO Linux Lab AlmaLinux" }
            # ElseIf determine if the command is New-VHD
            } ElseIf ($Command -eq "New-VHD") {
                # Command is New-VHD; fail only the AlmaLinux data disks
                Mock -CommandName $Command -MockWith { Write-Error -Message "Injected failure" } -ParameterFilter { $Path -like "*AlmaLinux Data*" }
            } Else {
                # Command is another step; fail it for the VM whose name or VMName contains AlmaLinux
                Mock -CommandName $Command -MockWith { Write-Error -Message "Injected failure" } -ParameterFilter { ("" + $VMName + $Name) -match "AlmaLinux" }
            }
            $Results = @(& $script:ScriptUnderTest @script:Parameters)
            $Alma = Get-Result -Results $Results -VMName $script:Alma
            $Alma.Status | Should -Be "Failed"
            ($Alma.Messages -join " ") | Should -Match "Injected failure"
            ($Alma.Messages -join " ") | Should -Match "Rolled back"
            Should -Invoke -CommandName Remove-VM -Times 1 -Exactly -ParameterFilter { $Name -eq "OZO Linux Lab AlmaLinux" -and $Force.IsPresent }
            @(Get-ChildItem -LiteralPath $script:Parameters.VHDXDir -Filter "*AlmaLinux*").Count | Should -Be 0
            Get-Content -LiteralPath $Unrelated | Should -Be "keep me"
            (Get-OZOTestState).VMs.Name | Should -Not -Contain $script:Alma
            ((Get-OZOTestLogMessage -Level Error) -join " ") | Should -Match "OZO Linux Lab AlmaLinux: Failed"
            # Check that the Debian VM is unaffected
            (Get-Result -Results $Results -VMName $script:Debian).Status | Should -Be "Created"
            @(Get-ChildItem -LiteralPath $script:Parameters.VHDXDir -Filter "*Debian*").Count | Should -Be 3
        }
        It "deletes the earlier data disks when the third data disk fails" {
            Mock -CommandName New-VHD -MockWith { Write-Error -Message "Injected failure" } -ParameterFilter { $Path -like "*AlmaLinux Data 3.vhdx" }
            $Results = @(& $script:ScriptUnderTest @script:Parameters)
            (Get-Result -Results $Results -VMName $script:Alma).Status | Should -Be "Failed"
            Should -Invoke -CommandName New-VHD -Times 2 -Exactly -ParameterFilter { $Path -like "*AlmaLinux Data*" -and $Path -notlike "*Data 3.vhdx" }
            @(Get-ChildItem -LiteralPath $script:Parameters.VHDXDir -Filter "*AlmaLinux*").Count | Should -Be 0
        }
        It "removes the VM and the OS disk when New-VM fails after creating them" {
            Mock -CommandName New-VM -MockWith {
                $null = New-Item -ItemType File -Path $NewVHDPath -Force
                (Get-OZOTestState).VMs.Add([PSCustomObject]@{ Name = $Name })
                Write-Error -Message "Injected failure"
            } -ParameterFilter { $Name -eq "OZO Linux Lab AlmaLinux" }
            $Results = @(& $script:ScriptUnderTest @script:Parameters)
            (Get-Result -Results $Results -VMName $script:Alma).Status | Should -Be "Failed"
            Should -Invoke -CommandName Remove-VM -Times 1 -Exactly
            Test-Path -LiteralPath (Join-Path -Path $script:Parameters.VHDXDir -ChildPath "OZO Linux Lab AlmaLinux.vhdx") | Should -BeFalse
        }
        It "doesn't call Remove-VM when New-VM fails before creating the VM" {
            Mock -CommandName New-VM -MockWith { Write-Error -Message "Injected failure" } -ParameterFilter { $Name -eq "OZO Linux Lab AlmaLinux" }
            $Results = @(& $script:ScriptUnderTest @script:Parameters)
            (Get-Result -Results $Results -VMName $script:Alma).Status | Should -Be "Failed"
            Should -Invoke -CommandName Remove-VM -Times 0 -Exactly
        }
        It "stops without claiming a VHDX file that appears after validation" {
            $Late = Join-Path -Path $script:Parameters.VHDXDir -ChildPath "OZO Linux Lab AlmaLinux Data 1.vhdx"
            Mock -CommandName Set-VMProcessor -MockWith { Set-Content -LiteralPath $Late -Value "not ours" } -ParameterFilter { $VMName -eq "OZO Linux Lab AlmaLinux" }
            $Results = @(& $script:ScriptUnderTest @script:Parameters)
            $Alma = Get-Result -Results $Results -VMName $script:Alma
            $Alma.Status | Should -Be "Failed"
            ($Alma.Messages -join " ") | Should -Match "appeared after validation"
            Get-Content -LiteralPath $Late | Should -Be "not ours"
            Test-Path -LiteralPath (Join-Path -Path $script:Parameters.VHDXDir -ChildPath "OZO Linux Lab AlmaLinux.vhdx") | Should -BeFalse
        }
        It "reports RollbackFailed and leaves the files when the VM can't be removed" {
            Mock -CommandName Set-VMMemory -MockWith { Write-Error -Message "Injected failure" } -ParameterFilter { $VMName -eq "OZO Linux Lab AlmaLinux" }
            Mock -CommandName Remove-VM -MockWith { Write-Error -Message "Injected removal failure" }
            $Results = @(& $script:ScriptUnderTest @script:Parameters)
            $Alma = Get-Result -Results $Results -VMName $script:Alma
            $Alma.Status | Should -Be "RollbackFailed"
            ($Alma.Messages -join " ") | Should -Match "Injected removal failure"
            ($Alma.Messages -join " ") | Should -Match ([Regex]::Escape("OZO Linux Lab AlmaLinux.vhdx"))
            Test-Path -LiteralPath (Join-Path -Path $script:Parameters.VHDXDir -ChildPath "OZO Linux Lab AlmaLinux.vhdx") | Should -BeTrue
            ((Get-OZOTestLogMessage -Level Error) -join " ") | Should -Match "OZO Linux Lab AlmaLinux: RollbackFailed"
            (Get-Result -Results $Results -VMName $script:Debian).Status | Should -Be "Created"
        }
        It "reports RollbackFailed when a VHDX file can't be deleted" {
            Mock -CommandName Set-VMMemory -MockWith { Write-Error -Message "Injected failure" } -ParameterFilter { $VMName -eq "OZO Linux Lab AlmaLinux" }
            Mock -CommandName Remove-Item -MockWith { Write-Error -Message "Injected delete failure" }
            $Results = @(& $script:ScriptUnderTest @script:Parameters)
            $Alma = Get-Result -Results $Results -VMName $script:Alma
            $Alma.Status | Should -Be "RollbackFailed"
            ($Alma.Messages -join " ") | Should -Match "Injected delete failure"
            Should -Invoke -CommandName Remove-VM -Times 1 -Exactly
        }
    }

    Describe "WhatIf" {
        It "runs the checks but creates nothing" {
            $Results = @(& $script:ScriptUnderTest @script:Parameters -WhatIf)
            $Results.Status | Should -Be @("Declined", "Declined")
            Should -Invoke -CommandName Get-WindowsOptionalFeature -Times 1 -Exactly
            Should -Invoke -CommandName Test-OZOPath -Times 1 -Exactly
            ForEach ($Command in @("New-VM", "Set-VM", "Set-VMMemory", "Set-VMProcessor", "New-VHD", "Add-VMHardDiskDrive", "Add-VMDvdDrive", "Set-VMFirmware", "Set-VMNetworkAdapter", "Enable-VMIntegrationService", "Remove-VM")) {
                Should -Invoke -CommandName $Command -Times 0 -Exactly
            }
            @(Get-ChildItem -LiteralPath $script:Parameters.VHDXDir).Count | Should -Be 0
        }
        It "still reports an existing VM as skipped" {
            (Get-OZOTestState).VMs.Add([PSCustomObject]@{ Name = $script:Debian })
            $Results = @(& $script:ScriptUnderTest @script:Parameters -WhatIf)
            $Results.Status | Should -Be @("Declined", "Skipped")
        }
        It "names each VM as the ShouldProcess target" {
            # WhatIf messages go to the host, so a transcript is the only way to read them
            $Transcript = Join-Path -Path $TestDrive -ChildPath ([Guid]::NewGuid().Guid + ".txt")
            $null = Start-Transcript -LiteralPath $Transcript
            Try {
                $null = & $script:ScriptUnderTest @script:Parameters -WhatIf
            } Finally {
                $null = Stop-Transcript
            }
            $Text = Get-Content -LiteralPath $Transcript -Raw
            $Text | Should -Match ([Regex]::Escape('What if: Performing the operation "Create Hyper-V virtual machine" on target "OZO Linux Lab AlmaLinux"'))
            $Text | Should -Match ([Regex]::Escape('What if: Performing the operation "Create Hyper-V virtual machine" on target "OZO Linux Lab Debian"'))
        }
        It "creates both VMs with -Confirm:`$false" {
            $Results = @(& $script:ScriptUnderTest @script:Parameters -Confirm:$false)
            $Results.Status | Should -Be @("Created", "Created")
        }
    }

    Describe "Parameter validation" {
        It "rejects an empty -<_> before doing anything" -ForEach @("AlmaLinuxISOPath", "DebianISOPath", "HyperVSwitch", "VHDXDir") {
            $script:Parameters[$_] = ""
            { & $script:ScriptUnderTest @script:Parameters } | Should -Throw -ErrorId "ParameterArgumentValidationError*"
            Should -Invoke -CommandName New-OZOLogger -Times 0 -Exactly
            Should -Invoke -CommandName New-VM -Times 0 -Exactly
        }
    }
}
