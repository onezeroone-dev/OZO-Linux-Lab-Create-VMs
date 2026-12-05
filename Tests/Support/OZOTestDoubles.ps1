<#
    .SYNOPSIS
    Test doubles for the OZO-Linux-Lab-Create-VMs unit tests: command stubs, a fake logger, an in-memory fake Hyper-V and a copy of the script that can run unelevated.
    .DESCRIPTION
    Dot-source this script in a BeforeAll block, then call New-OZOScriptUnderTest once and Add-OZOTestMock in a BeforeEach block.

    The script declares #Requires -RunAsAdministrator and #Requires -Modules, so it can't run in a session that isn't elevated or that lacks OZOFiles and OZOLogger. New-OZOScriptUnderTest writes a copy without the #Requires lines under the Pester TestDrive; the script itself is not changed, and the tests check that its #Requires lines are still there.

    If OZOLogger, OZOFiles, Dism or Hyper-V commands aren't installed, stub functions are defined so that Pester can mock them. Every test mocks them, so the real commands never run. Remove-OZOTestState removes the stubs in AfterAll.

    Three safeguards keep the tests away from the real Hyper-V: this script throws when it's loaded in an elevated session; Add-OZOTestFailClosedMock makes every Hyper-V command without a specific mock throw; and the fake New-VM and New-VHD refuse any path outside the Pester TestDrive.

    The fake environment lives in one global variable, $global:OZOTestState, because the mocks run while the script under test is running: inside a mock, $script: refers to that script's scope, not to the test file's. Tests read and change it through Get-OZOTestState, and Remove-OZOTestState deletes it in AfterAll.
#>

# Parameters
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidGlobalVars', '', Justification = 'The mocks run inside the script under test, where $script: is that script''s scope; one global holds the fake environment and is removed in AfterAll.')]
Param ()

# Determine if the session is elevated
If ((New-Object -TypeName Security.Principal.WindowsPrincipal -ArgumentList ([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) -eq $true) {
    # Session is elevated; throw, so no test runs where a mock that failed to load could reach the real Hyper-V
    throw "Run the unit tests in a session that isn't elevated. They mock Hyper-V and never need Administrator rights."
}

# Set the parameters of the stub functions, for commands that aren't installed; the stubs only need the parameters that the script passes
$script:OZOTestStubParameters = [Ordered]@{
    "New-OZOLogger"               = ''
    "Test-OZOPath"                = '[String]$Path, [Switch]$Writable'
    "Get-WindowsOptionalFeature"  = '[Switch]$Online, [String]$FeatureName'
    "Get-VMSwitch"                = ''
    "Get-VM"                      = ''
    "New-VM"                      = '$Name, $Generation, $MemoryStartupBytes, $SwitchName, $NewVHDPath, $NewVHDSizeBytes'
    "Set-VM"                      = '$Name, $ProcessorCount, $AutomaticStartAction, $AutomaticStopAction, $CheckpointType, $AutomaticCheckpointsEnabled'
    "Set-VMMemory"                = '$VMName, $DynamicMemoryEnabled, $StartupBytes'
    "Set-VMProcessor"             = '$VMName, $ExposeVirtualizationExtensions, $CompatibilityForMigrationEnabled'
    "New-VHD"                     = '$Path, $SizeBytes, [Switch]$Dynamic'
    "Add-VMHardDiskDrive"         = '$VMName, $ControllerType, $Path'
    "Add-VMDvdDrive"              = '$VMName, $Path, [Switch]$Passthru'
    "Set-VMFirmware"              = '$VMName, $EnableSecureBoot, $FirstBootDevice'
    "Set-VMNetworkAdapter"        = '$VMName, $MacAddressSpoofing'
    "Get-VMIntegrationService"    = '$VMName'
    "Enable-VMIntegrationService" = '[Parameter(ValueFromPipeline = $true)]$VMIntegrationService'
    "Remove-VM"                   = '$Name, [Switch]$Force'
    "Start-VM"                    = '$Name'
}

# Record the stubs this file defines, so Remove-OZOTestState can remove them
$global:OZOTestStubNames = [System.Collections.Generic.List[String]]::new()
# Iterate over the commands to define a stub for each one that isn't installed
ForEach ($CommandName in $script:OZOTestStubParameters.Keys) {
    # Determine if the command is unavailable
    If ($null -eq (Get-Command -Name $CommandName -ErrorAction SilentlyContinue)) {
        # Command is unavailable; build a stub that throws, so that the tests can mock it
        $StubBody = '[CmdletBinding(SupportsShouldProcess = $true)] Param (' + $script:OZOTestStubParameters[$CommandName] + ') Process { throw "Stub; every test mocks this command." }'
        # Define the stub in the global scope
        $null = New-Item -Path ("Function:\global:" + $CommandName) -Value ([ScriptBlock]::Create($StubBody)) -Force
        # Record the stub's name
        $global:OZOTestStubNames.Add($CommandName)
    }
}

# New-OZOScriptUnderTest function
Function New-OZOScriptUnderTest {
    <#
        .SYNOPSIS
        Writes a copy of ozo-linux-lab-create-vms.ps1 without its #Requires lines under the Pester TestDrive and returns its path.
        .EXAMPLE
        $script:ScriptUnderTest = New-OZOScriptUnderTest
        Creates the copy and stores its path.
    #>

    # Parameters
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test helper; it writes files under the Pester TestDrive only.')]
    [CmdletBinding()]
    [OutputType([String])]
    Param ()
    # Read the script and remove only its #Requires lines
    $SourcePath = (Resolve-Path -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath "..\..\ozo-linux-lab-create-vms.ps1")).ProviderPath
    $SourceText = (Get-Content -LiteralPath $SourcePath -Raw) -replace '(?m)^#Requires .*\r?$', ''
    # Write the copy, keeping the file name
    $Folder = Join-Path -Path $TestDrive -ChildPath "ScriptUnderTest"
    $null = New-Item -ItemType Directory -Path $Folder -Force
    $Path = Join-Path -Path $Folder -ChildPath "ozo-linux-lab-create-vms.ps1"
    Set-Content -LiteralPath $Path -Value $SourceText -Encoding Ascii
    # Return the path
    return $Path
}

# New-OZOTestLogger function
Function New-OZOTestLogger {
    <#
        .SYNOPSIS
        Creates a fake OZOLogger object that records messages instead of writing events.
        .DESCRIPTION
        The object has a Write(Message, Level) script method, like the real OZOLogger class, and a Messages list of PSCustomObjects with Level and Message properties.
        .EXAMPLE
        $Logger = New-OZOTestLogger
        Creates a fake logger.
    #>

    # Parameters
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test helper; it builds objects in memory only.')]
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    Param ()
    # Create the logger object with an empty message list
    $Logger = [PSCustomObject]@{
        Messages = [System.Collections.Generic.List[PSCustomObject]]::new()
    }
    # Add a Write method that records the message and level
    $Logger | Add-Member -MemberType ScriptMethod -Name Write -Value {
        Param ([String]$Message, [String]$Level)
        $this.Messages.Add([PSCustomObject]@{ Level = $Level; Message = $Message })
    }
    # Return the logger
    return $Logger
}

# New-OZOTestEnvironment function
Function New-OZOTestEnvironment {
    <#
        .SYNOPSIS
        Creates a fresh folder under the Pester TestDrive with both ISOs and an empty VHDX folder, and returns the script parameters for it.
        .DESCRIPTION
        Each test gets its own folder, because the TestDrive is shared by every test in a Describe block.
        .EXAMPLE
        $Parameters = New-OZOTestEnvironment
        Creates the folder and returns a hashtable to splat onto the script.
    #>

    # Parameters
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test helper; it writes files under the Pester TestDrive only.')]
    [CmdletBinding()]
    [OutputType([Hashtable])]
    Param ()
    # Create the folders and the ISO files
    $Root = Join-Path -Path $TestDrive -ChildPath ([Guid]::NewGuid().Guid)
    $VHDXDir = Join-Path -Path $Root -ChildPath "Virtual Hard Disks"
    $null = New-Item -ItemType Directory -Path $VHDXDir -Force
    $AlmaLinuxISOPath = Join-Path -Path $Root -ChildPath "AlmaLinux-10.3-x86_64-boot.iso"
    $DebianISOPath = Join-Path -Path $Root -ChildPath "debian-13.8.0-amd64-netinst.iso"
    $null = New-Item -ItemType File -Path $AlmaLinuxISOPath, $DebianISOPath -Force
    # Return the script parameters
    return @{
        AlmaLinuxISOPath = $AlmaLinuxISOPath
        DebianISOPath    = $DebianISOPath
        HyperVSwitch     = "OZO [Unit] Test Switch"
        VHDXDir          = $VHDXDir
    }
}

# Add-OZOTestMock function
Function Add-OZOTestMock {
    <#
        .SYNOPSIS
        Mocks OZOLogger, OZOFiles, Dism, Get-PSDrive and every Hyper-V command with an in-memory fake Hyper-V.
        .DESCRIPTION
        Call it in a BeforeEach block. It resets $global:OZOTestState, which the mocks read and change:
        FeatureState (the Hyper-V feature state), FeatureQueried, Switches (switch names), Writable (the Test-OZOPath result), FreeBytes (free space on the VHDX drive), VMs (the fake VMs) and Logger (the fake logger).

        New-VM and New-VHD create empty files at the VHDX paths, as the real commands do, so the tests can check which files rollback deletes. They throw instead if the path is outside the Pester TestDrive, so no test can create a file in a real folder. Remove-Item, Test-Path and the other file commands are real and work on the TestDrive.
        .EXAMPLE
        BeforeEach { Add-OZOTestMock }
        Resets the fake Hyper-V and logger before each test.
    #>

    # Parameters
    [CmdletBinding()]
    Param ()
    # Reset the fake environment
    $global:OZOTestState = [PSCustomObject]@{
        FeatureState   = "Enabled"
        FeatureQueried = $false
        Switches       = @("OZO [Unit] Test Switch", "Default Switch")
        Writable       = $true
        FreeBytes      = [Int64]500GB
        VMs            = [System.Collections.Generic.List[PSCustomObject]]::new()
        Logger         = (New-OZOTestLogger)
        TestDriveRoot  = ([System.IO.Path]::GetFullPath($TestDrive).TrimEnd("\") + "\")
    }
    # Mock the logger and the writability check
    Mock -CommandName New-OZOLogger -MockWith { $global:OZOTestState.Logger }
    Mock -CommandName Test-OZOPath -MockWith { $global:OZOTestState.Writable }
    # Mock the Hyper-V feature check and record that it was reached
    Mock -CommandName Get-WindowsOptionalFeature -MockWith {
        $global:OZOTestState.FeatureQueried = $true
        [PSCustomObject]@{ FeatureName = $FeatureName; State = $global:OZOTestState.FeatureState }
    }
    # Mock the free-space lookup
    Mock -CommandName Get-PSDrive -MockWith { [PSCustomObject]@{ Name = $Name; Free = $global:OZOTestState.FreeBytes } }
    # Mock the switch and VM lists
    Mock -CommandName Get-VMSwitch -MockWith { ForEach ($SwitchName in $global:OZOTestState.Switches) { [PSCustomObject]@{ Name = $SwitchName } } }
    Mock -CommandName Get-VM -MockWith { $global:OZOTestState.VMs.ToArray() }
    # Mock New-VM; it records the VM and creates the OS disk file
    Mock -CommandName New-VM -MockWith {
        # Determine if the path is outside the TestDrive
        If ([System.IO.Path]::GetFullPath($NewVHDPath).StartsWith($global:OZOTestState.TestDriveRoot, [System.StringComparison]::OrdinalIgnoreCase) -eq $false) {
            # Path is outside the TestDrive; throw instead of creating a file in a real folder
            throw ("Fake New-VM refused a path outside the TestDrive: " + $NewVHDPath)
        }
        # Create the OS disk file, record the VM and return it
        $null = New-Item -ItemType File -Path $NewVHDPath -Force
        $VM = [PSCustomObject]@{ Name = $Name }
        $global:OZOTestState.VMs.Add($VM)
        $VM
    }
    # Mock New-VHD; it creates the disk file
    Mock -CommandName New-VHD -MockWith {
        # Determine if the path is outside the TestDrive
        If ([System.IO.Path]::GetFullPath($Path).StartsWith($global:OZOTestState.TestDriveRoot, [System.StringComparison]::OrdinalIgnoreCase) -eq $false) {
            # Path is outside the TestDrive; throw instead of creating a file in a real folder
            throw ("Fake New-VHD refused a path outside the TestDrive: " + $Path)
        }
        # Create the disk file and return an object for it
        $null = New-Item -ItemType File -Path $Path -Force
        [PSCustomObject]@{ Path = $Path }
    }
    # Mock Remove-VM; it removes the VM from the list (the real command doesn't delete VHDX files either)
    Mock -CommandName Remove-VM -MockWith {
        ForEach ($VM in @($global:OZOTestState.VMs | Where-Object { $_.Name -eq $Name })) { $null = $global:OZOTestState.VMs.Remove($VM) }
    }
    # Mock the configuration commands
    Mock -CommandName Set-VM -MockWith { }
    Mock -CommandName Set-VMMemory -MockWith { }
    Mock -CommandName Set-VMProcessor -MockWith { }
    Mock -CommandName Add-VMHardDiskDrive -MockWith { }
    Mock -CommandName Add-VMDvdDrive -MockWith { [PSCustomObject]@{ DvdDriveName = "DVD Drive"; DvdVMName = $VMName; DvdPath = $Path } }
    Mock -CommandName Set-VMFirmware -RemoveParameterType FirstBootDevice -MockWith { }
    Mock -CommandName Set-VMNetworkAdapter -MockWith { }
    Mock -CommandName Get-VMIntegrationService -MockWith {
        ForEach ($ServiceName in @("Guest Service Interface", "Heartbeat", "Key-Value Pair Exchange", "Shutdown", "Time Synchronization", "VSS")) {
            [PSCustomObject]@{ ServiceName = $ServiceName; ServiceVMName = $VMName; Enabled = $false }
        }
    }
    Mock -CommandName Enable-VMIntegrationService -RemoveParameterType VMIntegrationService -MockWith { }
}

# Add-OZOTestFailClosedMock function
Function Add-OZOTestFailClosedMock {
    <#
        .SYNOPSIS
        Mocks every Hyper-V command, Start-VM included, to throw, so a command without a specific mock fails closed.
        .DESCRIPTION
        Call it in a BeforeAll block. The specific mocks from Add-OZOTestMock, defined later in BeforeEach, take precedence over these. Any other Hyper-V command the script reaches throws "Unmocked Hyper-V command" instead of changing the host.
        .EXAMPLE
        BeforeAll { Add-OZOTestFailClosedMock }
        Makes every unmocked Hyper-V command throw.
    #>

    # Parameters
    [CmdletBinding()]
    Param ()
    # Get every Hyper-V command, plus the stubs (which stand in for Hyper-V when it isn't installed)
    $CommandNames = @(Get-Command -Module Hyper-V -ErrorAction SilentlyContinue | ForEach-Object { $_.Name }) + @($script:OZOTestStubParameters.Keys | Where-Object { $_ -like "*-VM*" -or $_ -like "*-VHD*" })
    # Iterate over the commands to mock each one to throw
    ForEach ($CommandName in ($CommandNames | Sort-Object -Unique)) {
        # Set the parameter types to remove; the first mock of a command fixes its parameters, so these match the specific mocks in Add-OZOTestMock
        $RemoveParameterType = @{ "Set-VMFirmware" = @("FirstBootDevice"); "Enable-VMIntegrationService" = @("VMIntegrationService") }[$CommandName]
        # Determine if parameter types must be removed
        If ($null -ne $RemoveParameterType) {
            # Parameter types must be removed; mock the command without them
            Mock -CommandName $CommandName -RemoveParameterType $RemoveParameterType -MockWith { throw "Unmocked Hyper-V command; the unit tests must never reach the real Hyper-V." }
        } Else {
            # No parameter types to remove; mock the command
            Mock -CommandName $CommandName -MockWith { throw "Unmocked Hyper-V command; the unit tests must never reach the real Hyper-V." }
        }
    }
}

# Assert-OZOTestMockReach function
Function Assert-OZOTestMockReach {
    <#
        .SYNOPSIS
        Checks that the mocks reach the script's class methods, and throws if they don't.
        .DESCRIPTION
        Runs the script copy with the fake Hyper-V feature disabled, so the script stops after its environment checks and can't reach any command that creates something, even if the mocks fail. Call it in a BeforeAll block after Add-OZOTestMock.
        .PARAMETER Path
        Specifies the path of the script copy from New-OZOScriptUnderTest.
        .EXAMPLE
        Assert-OZOTestMockReach -Path $script:ScriptUnderTest
        Throws if the class methods don't see the mocks.
    #>

    # Parameters
    [CmdletBinding()]
    Param (
        [Parameter(Mandatory = $true)][String]$Path
    )
    # Run the script with the feature disabled, a random switch name and a VHDX folder that doesn't exist, so even the real commands would stop it after the environment checks
    $global:OZOTestState.FeatureState = "Disabled"
    $Parameters = New-OZOTestEnvironment
    $Parameters.HyperVSwitch = "OZO Canary " + [Guid]::NewGuid().Guid
    $Parameters.VHDXDir = Join-Path -Path $Parameters.VHDXDir -ChildPath ([Guid]::NewGuid().Guid)
    $null = & $Path @Parameters
    # Determine if the mock was not reached
    If ($global:OZOTestState.FeatureQueried -ne $true) {
        # Mock was not reached; throw to stop before any test can call the real Hyper-V commands
        throw "The mocks don't reach the script's class methods. Run the tests in a new session."
    }
}

# Get-OZOTestState function
Function Get-OZOTestState {
    <#
        .SYNOPSIS
        Returns the fake environment that the mocks read and change.
        .EXAMPLE
        (Get-OZOTestState).FeatureState = "Disabled"
        Makes the fake Hyper-V feature disabled.
    #>

    # Parameters
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    Param ()
    # Return the fake environment
    return $global:OZOTestState
}

# Remove-OZOTestState function
Function Remove-OZOTestState {
    <#
        .SYNOPSIS
        Removes the global fake environment.
        .EXAMPLE
        AfterAll { Remove-OZOTestState }
        Removes the fake environment after the tests in a file.
    #>

    # Parameters
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test helper; it removes a test variable only.')]
    [CmdletBinding()]
    Param ()
    # Remove the global variable
    Remove-Variable -Name OZOTestState -Scope Global -ErrorAction SilentlyContinue
    # Determine if stubs were defined
    If ($null -ne (Get-Variable -Name OZOTestStubNames -Scope Global -ErrorAction SilentlyContinue)) {
        # Stubs were defined; iterate over them to remove each one
        ForEach ($CommandName in $global:OZOTestStubNames) {
            Remove-Item -Path ("Function:\global:" + $CommandName) -ErrorAction SilentlyContinue
        }
        # Remove the list of stub names
        Remove-Variable -Name OZOTestStubNames -Scope Global -ErrorAction SilentlyContinue
    }
}

# Get-OZOTestLogMessage function
Function Get-OZOTestLogMessage {
    <#
        .SYNOPSIS
        Returns the messages that the fake logger recorded, optionally only those of one level.
        .PARAMETER Level
        Specifies the level to return: Information, Warning or Error. By default, messages of every level are returned.
        .EXAMPLE
        Get-OZOTestLogMessage -Level Error
        Returns the error messages.
    #>

    # Parameters
    [CmdletBinding()]
    [OutputType([String])]
    Param (
        [Parameter(Mandatory = $false)][ValidateSet("Information", "Warning", "Error")][String]$Level
    )
    # Return the matching messages
    $global:OZOTestState.Logger.Messages | Where-Object { [String]::IsNullOrEmpty($Level) -or $_.Level -eq $Level } | ForEach-Object { $_.Message }
}
