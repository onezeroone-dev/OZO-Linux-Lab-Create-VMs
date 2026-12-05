#Requires -Version 5.1
#Requires -Modules @{ModuleName="OZOFiles";ModuleVersion="1.1.0"},@{ModuleName="OZOLogger";ModuleVersion="1.1.0"}
#Requires -RunAsAdministrator

<#PSScriptInfo
    .VERSION 1.0.0
    .GUID 15911562-b8c2-4cdc-bd8c-cdbe3265f746
    .AUTHOR Andy Lievertz <alievertz@onezeroone.dev>
    .COMPANYNAME One Zero One
    .COPYRIGHT Copyright (c) 2026 Andy Lievertz. Released under the GNU General Public License, version 2 only (GPL-2.0-only).
    .TAGS Hyper-V Linux AlmaLinux Debian Lab
    .LICENSEURI https://github.com/onezeroone-dev/OZO-Linux-Lab-Create-VMs/blob/main/LICENSE
    .PROJECTURI https://github.com/onezeroone-dev/OZO-Linux-Lab-Create-VMs
    .ICONURI
    .EXTERNALMODULEDEPENDENCIES
    .REQUIREDSCRIPTS
    .EXTERNALSCRIPTDEPENDENCIES
    .RELEASENOTES https://github.com/onezeroone-dev/OZO-Linux-Lab-Create-VMs/blob/main/CHANGELOG.md
    .PRIVATEDATA
#>

<#
    .SYNOPSIS
    Creates the two Hyper-V virtual machines for the One Zero One Linux Lab.
    .DESCRIPTION
    The ozo-linux-lab-create-vms script creates the OZO Linux Lab AlmaLinux and OZO Linux Lab Debian virtual machines (VMs) in Hyper-V, with the settings from the OZO Linux Lab build sheet: Generation 2, static memory, Secure Boot off, processor compatibility off, a dynamic OS disk, dynamic data disks for ZFS pools, the installation ISO as the first boot device, standard checkpoints with automatic checkpoints off, and all integration services on. The AlmaLinux VM also gets nested virtualization and MAC address spoofing, so it can run KVM guests.

    The script assumes the environment from the One Zero One Active Directory (AD) Lab installation prerequisites: the Hyper-V feature is enabled and the "OZO AD Lab NAT" switch exists. For those steps, see Active Directory Lab Part III: Installation Prerequisites at https://onezeroone.dev/active-directory-lab-part-iii-installation-prerequisites/ .

    Before it creates anything, the script checks that the Hyper-V feature is enabled, that the switch exists and that the VHDX folder is writable. For each VM, it then checks that the ISO exists and that none of the VM's VHDX files exist yet. A VM that already exists is skipped. If a step fails part-way, the script removes that VM and deletes only the VHDX files that this run created. It warns if the VHDX drive would have less than 50 GB free once every new disk grows to its full size.

    The script writes one result object per VM to the pipeline, and writes its messages through OZOLogger.
    .PARAMETER AlmaLinuxISOPath
    Specifies the path to the AlmaLinux 10 installation ISO. The default is $Env:UserProfile\Downloads\AlmaLinux-10.3-x86_64-boot.iso.
    .PARAMETER DebianISOPath
    Specifies the path to the Debian 13 netinst ISO. The default is $Env:UserProfile\Downloads\debian-13.8.0-amd64-netinst.iso.
    .PARAMETER HyperVSwitch
    Specifies the name of the Hyper-V switch to connect the VMs to. The default is "OZO AD Lab NAT".
    .PARAMETER VHDXDir
    Specifies the folder for the VHDX files. The default is $Env:ProgramData\Microsoft\Windows\Virtual Hard Disks.
    .PARAMETER WhatIf
    Shows what would happen if the script runs. The checks still run, including the VHDX folder writability check, which creates and deletes a temporary file; no VM or VHDX file is created.
    .PARAMETER Confirm
    Prompts you for confirmation before creating each VM.
    .EXAMPLE
    ozo-linux-lab-create-vms
    Creates both VMs with the default ISO paths, switch and VHDX folder.
    .EXAMPLE
    ozo-linux-lab-create-vms -AlmaLinuxISOPath "D:\ISO\AlmaLinux-10.3-x86_64-boot.iso" -DebianISOPath "D:\ISO\debian-13.8.0-amd64-netinst.iso"
    Creates both VMs from ISOs in D:\ISO.
    .EXAMPLE
    ozo-linux-lab-create-vms -WhatIf
    Runs the checks and shows which VMs would be created, without creating anything.
    .EXAMPLE
    ozo-linux-lab-create-vms | Format-Table -Property VMName,Status
    Creates both VMs and shows the status of each.
    .INPUTS
    None. You can't pipe objects to this script.
    .OUTPUTS
    PSCustomObject. One OZOLinuxLabVMResult object per VM, with the properties VMName, Status, ProcessorCount, MemoryBytes, NestedVirtualization, HyperVSwitch, ISOPath, OSDiskPath, DataDiskPaths and Messages. Status is Created, Skipped (the VM already exists), Invalid (a check failed, so nothing was created), Declined (-WhatIf, or the confirmation was declined), Failed (a step failed and the VM and its new files were removed) or RollbackFailed (a step failed and the clean-up didn't finish; see Messages).
    .LINK
    https://github.com/onezeroone-dev/OZO-Linux-Lab-Create-VMs/blob/main/README.md
    .LINK
    https://onezeroone.dev/active-directory-lab-part-iii-installation-prerequisites/
    .NOTES
    Run this script in an Administrator PowerShell session (Windows PowerShell 5.1 or PowerShell 7). It requires the OZOFiles and OZOLogger modules. The VMs aren't started. The writability check creates and deletes a temporary file in the VHDX folder, even with -WhatIf.

    Copyright (c) 2026 Andy Lievertz. SPDX-License-Identifier: GPL-2.0-only. This program is free software; you can redistribute it and/or modify it under the terms of the GNU General Public License version 2 as published by the Free Software Foundation. It is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See https://www.gnu.org/licenses/old-licenses/gpl-2.0.html for details.
#>

# Parameters
[CmdletBinding(SupportsShouldProcess=$true,ConfirmImpact="Medium")]
[OutputType([PSCustomObject])]
Param (
    [Parameter(Mandatory=$false,HelpMessage="Specifies the path to the AlmaLinux 10 installation ISO.")][ValidateNotNullOrEmpty()][String]$AlmaLinuxISOPath = (Join-Path -Path $Env:UserProfile -ChildPath "Downloads\AlmaLinux-10.3-x86_64-boot.iso"),
    [Parameter(Mandatory=$false,HelpMessage="Specifies the path to the Debian 13 netinst ISO.")][ValidateNotNullOrEmpty()][String]$DebianISOPath = (Join-Path -Path $Env:UserProfile -ChildPath "Downloads\debian-13.8.0-amd64-netinst.iso"),
    [Parameter(Mandatory=$false,HelpMessage="Specifies the name of the Hyper-V switch to connect the VMs to.")][ValidateNotNullOrEmpty()][String]$HyperVSwitch = "OZO AD Lab NAT",
    [Parameter(Mandatory=$false,HelpMessage="Specifies the folder for the VHDX files.")][ValidateNotNullOrEmpty()][String]$VHDXDir = (Join-Path -Path $Env:ProgramData -ChildPath "Microsoft\Windows\Virtual Hard Disks")
)
# Use strict mode to catch uninitialized variables and missing properties
Set-StrictMode -Version Latest

# CLASSES
# Main class
Class Main {
    # PROPERTIES: Hidden Int64s
    Hidden [Int64] $MinimumFreeBytes = 50GB
    # PROPERTIES: Hidden PSCustomObjects
    Hidden [PSCustomObject] $ozoLogger = $null
    # PROPERTIES: Hidden Strings
    Hidden [String] $PrerequisitesURL = "https://onezeroone.dev/active-directory-lab-part-iii-installation-prerequisites/"
    # PROPERTIES: OZOLinuxLabVM Lists
    [System.Collections.Generic.List[OZOLinuxLabVM]] $ozoVMs = @()
    # PROPERTIES: PSCustomObject Lists
    [System.Collections.Generic.List[PSCustomObject]] $Results = @()
    # PROPERTIES: String Lists
    [System.Collections.Generic.List[String]] $EnvironmentMessages = @()
    # METHODS: Constructor method
    Main([String]$AlmaLinuxISOPath,[String]$DebianISOPath,[String]$HyperVSwitch,[String]$VHDXDir,[System.Management.Automation.PSCmdlet]$Cmdlet) {
        # Create a logger object and log a process start message
        $this.ozoLogger = (New-OZOLogger)
        $this.ozoLogger.Write("Process starting.","Information")
        # Create the VM objects from the build sheet
        $this.ozoVMs.Add([OZOLinuxLabVM]::new([PSCustomObject]@{
            VMName               = "OZO Linux Lab AlmaLinux"
            ProcessorCount       = 4
            MemoryBytes          = 12GB
            OSDiskBytes          = 80GB
            DataDiskCount        = 4
            DataDiskBytes        = 10GB
            NestedVirtualization = $true
            ISOPath              = $AlmaLinuxISOPath
        },$HyperVSwitch,$VHDXDir,$this.ozoLogger))
        $this.ozoVMs.Add([OZOLinuxLabVM]::new([PSCustomObject]@{
            VMName               = "OZO Linux Lab Debian"
            ProcessorCount       = 2
            MemoryBytes          = 4GB
            OSDiskBytes          = 40GB
            DataDiskCount        = 2
            DataDiskBytes        = 10GB
            NestedVirtualization = $false
            ISOPath              = $DebianISOPath
        },$HyperVSwitch,$VHDXDir,$this.ozoLogger))
        # Determine if the environment validates
        If ($this.ValidateEnvironment($HyperVSwitch,$VHDXDir) -eq $true) {
            # Environment validates; iterate over the VMs to validate each one
            ForEach ($ozoVM in $this.ozoVMs) {
                # Call Validate to set the VM's Status
                $null = $ozoVM.Validate()
            }
            # Call TestFreeSpace to warn if the new disks could leave too little free space
            $this.TestFreeSpace($VHDXDir)
            # Iterate over the VMs that validated; create each one that ShouldProcess confirms
            ForEach ($ozoVM in ($this.ozoVMs | Where-Object {$_.Status -eq "Pending"})) {
                # Determine if ShouldProcess confirms creating the VM
                If ($Cmdlet.ShouldProcess($ozoVM.VMName,"Create Hyper-V virtual machine")) {
                    # ShouldProcess confirms; create the VM
                    $ozoVM.Create()
                } Else {
                    # ShouldProcess does not confirm; record that the VM was not created
                    $ozoVM.Decline()
                }
            }
        } Else {
            # Environment does not validate; mark every VM invalid with the environment messages
            ForEach ($ozoVM in $this.ozoVMs) {
                $ozoVM.Invalidate($this.EnvironmentMessages)
            }
        }
        # Iterate over the VMs to log each outcome and collect the results
        ForEach ($ozoVM in $this.ozoVMs) {
            $ozoVM.LogOutcome()
            $this.Results.Add($ozoVM.GetResult())
        }
        # Log a process complete message
        $this.ozoLogger.Write("Process complete.","Information")
    }
    # METHODS: ValidateEnvironment method
    Hidden [Boolean] ValidateEnvironment([String]$HyperVSwitch,[String]$VHDXDir) {
        # Control variable
        [Boolean] $Return = $true
        # Try to get the Hyper-V feature
        Try {
            $Feature = Get-WindowsOptionalFeature -Online -FeatureName "Microsoft-Hyper-V" -ErrorAction Stop
            # Success; determine if the feature is missing or not enabled
            If ($null -eq $Feature -Or [String]$Feature.State -ne "Enabled") {
                # Feature is missing or not enabled; record an error
                $this.AddEnvironmentError("The Hyper-V feature is not enabled. See " + $this.PrerequisitesURL)
                $Return = $false
            }
        } Catch {
            # Failure; record an error
            $this.AddEnvironmentError("Unable to check the Hyper-V feature (" + $_.Exception.Message + "). See " + $this.PrerequisitesURL)
            $Return = $false
        }
        # Try to get the Hyper-V switches; filter with -eq, because Get-VMSwitch -Name treats the name as a wildcard pattern
        Try {
            $Switches = @(Get-VMSwitch -ErrorAction Stop | Where-Object {$_.Name -eq $HyperVSwitch})
            # Success; determine if the switch is missing
            If ($Switches.Count -eq 0) {
                # Switch is missing; record an error
                $this.AddEnvironmentError("The Hyper-V switch '" + $HyperVSwitch + "' was not found. See " + $this.PrerequisitesURL)
                $Return = $false
            }
        } Catch {
            # Failure; record an error (the Hyper-V PowerShell module may be missing)
            $this.AddEnvironmentError("Unable to list the Hyper-V switches (" + $_.Exception.Message + "). See " + $this.PrerequisitesURL)
            $Return = $false
        }
        # Determine if the VHDX folder is not writable; WhatIf is off so -WhatIf can't make the check fail, and the check only writes and deletes a temporary file
        If ((Test-OZOPath -Path $VHDXDir -Writable -WhatIf:$false -Confirm:$false) -eq $false) {
            # Folder is not writable; record an error
            $this.AddEnvironmentError("The VHDX folder '" + $VHDXDir + "' does not exist or is not writable.")
            $Return = $false
        }
        # Return
        return $Return
    }
    # METHODS: AddEnvironmentError method
    Hidden [Void] AddEnvironmentError([String]$Message) {
        # Record the message and log it
        $this.EnvironmentMessages.Add($Message)
        $this.ozoLogger.Write($Message,"Error")
    }
    # METHODS: TestFreeSpace method
    Hidden [Void] TestFreeSpace([String]$VHDXDir) {
        # Set the planned total to zero
        [Int64] $PlannedBytes = 0
        # Iterate over the VMs that validated; add the full size of every disk that will be created
        ForEach ($ozoVM in ($this.ozoVMs | Where-Object {$_.Status -eq "Pending"})) {
            $PlannedBytes += $ozoVM.FullSizeBytes()
        }
        # Determine if no disks will be created
        If ($PlannedBytes -eq 0) {
            # No disks will be created; return without checking
            return
        }
        # Try to get the free space on the VHDX drive; Split-Path fails for a UNC path, which has no drive letter to check
        Try {
            [String] $Qualifier = Split-Path -Path $VHDXDir -Qualifier -ErrorAction Stop
            $Drive = Get-PSDrive -Name $Qualifier.TrimEnd(":") -PSProvider FileSystem -ErrorAction Stop
            # Calculate the bytes left once every new disk grows to its full size
            [Int64] $RemainingBytes = [Int64]$Drive.Free - $PlannedBytes
            # Success; determine if the drive would drop below the minimum
            If ($RemainingBytes -lt $this.MinimumFreeBytes) {
                # Drive would drop below the minimum; log a warning
                $this.ozoLogger.Write(("Drive " + $Qualifier + " has " + [Math]::Round([Int64]$Drive.Free / 1GB) + " GB free. If every new disk grows to its full size (" + [Math]::Round($PlannedBytes / 1GB) + " GB), " + [Math]::Round($RemainingBytes / 1GB) + " GB will be left, below the recommended " + [Math]::Round($this.MinimumFreeBytes / 1GB) + " GB."),"Warning")
            }
        } Catch {
            # Failure; log that the check was skipped
            $this.ozoLogger.Write(("Unable to check the free space for '" + $VHDXDir + "' (" + $_.Exception.Message + ")."),"Information")
        }
    }
}
# OZOLinuxLabVM class
Class OZOLinuxLabVM {
    # PROPERTIES: Booleans
    [Boolean] $NestedVirtualization = $false
    # PROPERTIES: Int32s
    [Int32] $DataDiskCount  = 0
    [Int32] $ProcessorCount = 0
    # PROPERTIES: Int64s
    [Int64] $DataDiskBytes = 0
    [Int64] $MemoryBytes   = 0
    [Int64] $OSDiskBytes   = 0
    # PROPERTIES: Hidden PSCustomObjects
    Hidden [PSCustomObject] $ozoLogger = $null
    # PROPERTIES: Hidden String Lists
    Hidden [System.Collections.Generic.List[String]] $OwnedFiles = @()
    # PROPERTIES: Strings
    [String] $HyperVSwitch = $null
    [String] $ISOPath      = $null
    [String] $OSDiskPath   = $null
    [String] $Status       = "Pending"
    [String] $VMName       = $null
    # PROPERTIES: String Lists
    [System.Collections.Generic.List[String]] $DataDiskPaths = @()
    [System.Collections.Generic.List[String]] $Messages      = @()
    # METHODS: Constructor method
    OZOLinuxLabVM([PSCustomObject]$Definition,[String]$HyperVSwitch,[String]$VHDXDir,[PSCustomObject]$Logger) {
        # Set properties
        $this.VMName               = $Definition.VMName
        $this.ProcessorCount       = $Definition.ProcessorCount
        $this.MemoryBytes          = $Definition.MemoryBytes
        $this.OSDiskBytes          = $Definition.OSDiskBytes
        $this.DataDiskCount        = $Definition.DataDiskCount
        $this.DataDiskBytes        = $Definition.DataDiskBytes
        $this.NestedVirtualization = $Definition.NestedVirtualization
        $this.ISOPath              = $Definition.ISOPath
        $this.HyperVSwitch         = $HyperVSwitch
        $this.ozoLogger            = $Logger
        # Set the OS disk path; the OS disk is "<VMName>.vhdx" and the data disks are "<VMName> Data <N>.vhdx", so they can't collide
        $this.OSDiskPath = (Join-Path -Path $VHDXDir -ChildPath ($this.VMName + ".vhdx"))
        # Iterate over the data disk numbers to set each data disk path
        For ([Int32] $Disk = 1; $Disk -le $this.DataDiskCount; $Disk++) {
            $this.DataDiskPaths.Add((Join-Path -Path $VHDXDir -ChildPath ($this.VMName + " Data " + $Disk + ".vhdx")))
        }
    }
    # METHODS: FullSizeBytes method
    [Int64] FullSizeBytes() {
        # Return the total size of the VM's disks when each grows to its full size
        return ($this.OSDiskBytes + ($this.DataDiskCount * $this.DataDiskBytes))
    }
    # METHODS: Validate method
    [Boolean] Validate() {
        # Try to list the existing VMs; filter with -eq, because Get-VM -Name treats the name as a wildcard pattern and writes an error when nothing matches
        Try {
            # Determine if the VM already exists
            If (@(Get-VM -ErrorAction Stop | Where-Object {$_.Name -eq $this.VMName}).Count -gt 0) {
                # VM exists; skip it
                $this.Messages.Add("VM already exists; skipping.")
                $this.Status = "Skipped"
                # Return
                return $false
            }
            # Success
        } Catch {
            # Failure; mark the VM invalid
            $this.Messages.Add(("Unable to list the existing VMs (" + $_.Exception.Message + ")."))
            $this.Status = "Invalid"
            # Return
            return $false
        }
        # Determine if the ISO does not exist
        If ((Test-Path -LiteralPath $this.ISOPath -PathType Leaf) -eq $false) {
            # ISO does not exist; mark the VM invalid
            $this.Messages.Add(("Cannot find the ISO '" + $this.ISOPath + "'."))
            $this.Status = "Invalid"
        }
        # Iterate over the disk paths
        ForEach ($Path in $this.DiskPaths()) {
            # Determine if the path already exists; this guarantees that rollback only deletes files that this run created
            If ((Test-Path -LiteralPath $Path) -eq $true) {
                # Path exists; mark the VM invalid
                $this.Messages.Add(("The VHDX file '" + $Path + "' already exists; move or delete it, or use another -VHDXDir."))
                $this.Status = "Invalid"
            }
        }
        # Return
        return ($this.Status -eq "Pending")
    }
    # METHODS: DiskPaths method
    Hidden [String[]] DiskPaths() {
        # Return the OS disk path followed by the data disk paths
        return (@($this.OSDiskPath) + $this.DataDiskPaths.ToArray())
    }
    # METHODS: Invalidate method
    [Void] Invalidate([System.Collections.Generic.List[String]]$Reasons) {
        # Iterate over the reasons to record each one
        ForEach ($Reason in $Reasons) {
            $this.Messages.Add($Reason)
        }
        # Set the status
        $this.Status = "Invalid"
    }
    # METHODS: Decline method
    [Void] Decline() {
        # Record that the VM was not created
        $this.Messages.Add("Not created, because -WhatIf was used or the confirmation was declined.")
        $this.Status = "Declined"
    }
    # METHODS: Create method
    [Void] Create() {
        # Track the current step for the error message
        [String] $Step = $null
        # Try to create and configure the VM
        Try {
            # Claim the OS disk path, then create the VM with its OS disk and network adapter
            $Step = "create the VM and its OS disk"
            $this.ClaimFile($this.OSDiskPath)
            $null = New-VM -Name $this.VMName -Generation 2 -MemoryStartupBytes $this.MemoryBytes -SwitchName $this.HyperVSwitch -NewVHDPath $this.OSDiskPath -NewVHDSizeBytes $this.OSDiskBytes -ErrorAction Stop
            # Set the processor count, the automatic start and stop actions and standard checkpoints; turn off automatic checkpoints, so the only checkpoint is the deliberate clean baseline
            $Step = "configure the VM"
            Set-VM -Name $this.VMName -ProcessorCount $this.ProcessorCount -AutomaticStartAction "Nothing" -AutomaticStopAction "ShutDown" -CheckpointType "Standard" -AutomaticCheckpointsEnabled $false -ErrorAction Stop
            # Set static memory; nested hypervisors and the ZFS ARC both work badly with dynamic memory
            $Step = "configure the memory"
            Set-VMMemory -VMName $this.VMName -DynamicMemoryEnabled $false -StartupBytes $this.MemoryBytes -ErrorAction Stop
            # Set nested virtualization, which is only allowed while the VM is off; turn processor compatibility off, because it hides the x86-64-v3 instructions that AlmaLinux 10 needs
            $Step = "configure the processor"
            Set-VMProcessor -VMName $this.VMName -ExposeVirtualizationExtensions $this.NestedVirtualization -CompatibilityForMigrationEnabled $false -ErrorAction Stop
            # Iterate over the data disk paths to create and attach each data disk
            ForEach ($Path in $this.DataDiskPaths) {
                $Step = ("create the data disk '" + $Path + "'")
                $this.ClaimFile($Path)
                $null = New-VHD -Path $Path -SizeBytes $this.DataDiskBytes -Dynamic -ErrorAction Stop
                $Step = ("attach the data disk '" + $Path + "'")
                Add-VMHardDiskDrive -VMName $this.VMName -ControllerType SCSI -Path $Path -ErrorAction Stop
            }
            # Add a DVD drive with the ISO
            $Step = "add the DVD drive"
            $DvdDrive = Add-VMDvdDrive -VMName $this.VMName -Path $this.ISOPath -Passthru -ErrorAction Stop
            # Turn Secure Boot off, because the distributions don't sign the OpenZFS kernel modules, and make the DVD drive the first boot device
            $Step = "configure the firmware"
            Set-VMFirmware -VMName $this.VMName -EnableSecureBoot Off -FirstBootDevice $DvdDrive -ErrorAction Stop
            # Determine if nested virtualization is on
            If ($this.NestedVirtualization -eq $true) {
                # Nested virtualization is on; turn on MAC address spoofing, so nested guests bridged to this VM's adapter can reach the network
                $Step = "turn on MAC address spoofing"
                Set-VMNetworkAdapter -VMName $this.VMName -MacAddressSpoofing On -ErrorAction Stop
            }
            # Turn on every integration service; they're read from the VM because their display names are localized
            $Step = "turn on the integration services"
            Get-VMIntegrationService -VMName $this.VMName -ErrorAction Stop | Enable-VMIntegrationService -ErrorAction Stop
            # Success; record the Created status
            $this.Messages.Add("Created.")
            $this.Status = "Created"
        } Catch {
            # Failure; record the failed step and roll back
            $this.Messages.Add(("Failed to " + $Step + ": " + $_.Exception.Message))
            $this.RollBack()
        }
    }
    # METHODS: ClaimFile method
    Hidden [Void] ClaimFile([String]$Path) {
        # Determine if the file appeared after validation
        If ((Test-Path -LiteralPath $Path) -eq $true) {
            # File appeared after validation; it is not this run's, so stop without claiming it
            throw ("The VHDX file '" + $Path + "' appeared after validation.")
        }
        # Record the file as this run's, so rollback may delete it even if the step that creates it fails part-way
        $this.OwnedFiles.Add($Path)
    }
    # METHODS: RollBack method
    Hidden [Void] RollBack() {
        # Try to remove the VM
        Try {
            # Determine if the VM was created
            If (@(Get-VM -ErrorAction Stop | Where-Object {$_.Name -eq $this.VMName}).Count -gt 0) {
                # VM was created; remove it, which does not delete its VHDX files
                Remove-VM -Name $this.VMName -Force -ErrorAction Stop
            }
            # Success
        } Catch {
            # Failure; leave the VHDX files, because the VM may still use them
            $this.Messages.Add(("Unable to remove the VM (" + $_.Exception.Message + "); the VM and these VHDX files were left for manual clean-up: " + ($this.ExistingOwnedFiles() -join "; ")))
            $this.Status = "RollbackFailed"
            # Return
            return
        }
        # Control variable
        [Boolean] $Complete = $true
        # Iterate over the files that this run created
        ForEach ($Path in $this.ExistingOwnedFiles()) {
            # Try to delete the file
            Try {
                Remove-Item -LiteralPath $Path -Force -ErrorAction Stop
                # Success
            } Catch {
                # Failure; record the file for manual clean-up
                $this.Messages.Add(("Unable to delete '" + $Path + "' (" + $_.Exception.Message + "); delete it manually."))
                $Complete = $false
            }
        }
        # Determine if the rollback completed
        If ($Complete -eq $true) {
            # Rollback completed; set Failed, because the VM was not created
            $this.Messages.Add("Rolled back: removed the VM and the VHDX files this run created.")
            $this.Status = "Failed"
        } Else {
            # Rollback did not complete; set RollbackFailed
            $this.Status = "RollbackFailed"
        }
    }
    # METHODS: ExistingOwnedFiles method
    Hidden [String[]] ExistingOwnedFiles() {
        # Return the files that this run created and that still exist
        return @($this.OwnedFiles | Where-Object {(Test-Path -LiteralPath $_) -eq $true})
    }
    # METHODS: LogOutcome method
    [Void] LogOutcome() {
        # Default to the Information level
        [String] $Level = "Information"
        # Determine if the status is a failure
        If (@("Invalid","Failed","RollbackFailed") -Contains $this.Status) {
            # Status is a failure; use the Error level
            $Level = "Error"
        }
        # Log the outcome
        $this.ozoLogger.Write(($this.VMName + ": " + $this.Status + ". " + ($this.Messages -join " ")),$Level)
    }
    # METHODS: GetResult method
    [PSCustomObject] GetResult() {
        # Return a result object for the pipeline
        return [PSCustomObject]@{
            PSTypeName           = "OZOLinuxLabVMResult"
            VMName               = $this.VMName
            Status               = $this.Status
            ProcessorCount       = $this.ProcessorCount
            MemoryBytes          = $this.MemoryBytes
            NestedVirtualization = $this.NestedVirtualization
            HyperVSwitch         = $this.HyperVSwitch
            ISOPath              = $this.ISOPath
            OSDiskPath           = $this.OSDiskPath
            DataDiskPaths        = $this.DataDiskPaths.ToArray()
            Messages             = $this.Messages.ToArray()
        }
    }
}

# MAIN
# Determine if the script was run rather than dot-sourced; the tests dot-source it to load the classes without creating anything
If ($MyInvocation.InvocationName -ne ".") {
    # Script was run; create the VMs and write one result object per VM to the pipeline
    ([Main]::new($AlmaLinuxISOPath,$DebianISOPath,$HyperVSwitch,$VHDXDir,$PSCmdlet)).Results
}
