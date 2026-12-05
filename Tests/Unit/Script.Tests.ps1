BeforeAll {
    # Get the script path; parse it and read its text
    $script:ScriptPath = (Resolve-Path -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath "..\..\ozo-linux-lab-create-vms.ps1")).ProviderPath
    $script:Tokens = $null
    $script:ParseErrors = $null
    $script:Ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$script:Tokens, [ref]$script:ParseErrors)
    $script:Text = Get-Content -LiteralPath $script:ScriptPath -Raw
    # Load the test doubles and write the script copy that runs unelevated
    . (Join-Path -Path $PSScriptRoot -ChildPath "..\Support\OZOTestDoubles.ps1")
    $script:ScriptUnderTest = New-OZOScriptUnderTest
}

AfterAll {
    # Remove the global fake environment
    Remove-OZOTestState
}

Describe "Script file" {
    It "parses without errors" {
        $script:ParseErrors | Should -BeNullOrEmpty
    }
    It "is ASCII" {
        $Bytes = [System.IO.File]::ReadAllBytes($script:ScriptPath)
        @($Bytes | Where-Object { $_ -gt 127 }).Count | Should -Be 0
    }
    It "has no trailing whitespace" {
        @(Get-Content -LiteralPath $script:ScriptPath | Where-Object { $_ -match '[ \t]+$' }).Count | Should -Be 0
    }
    It "spells every return keyword in lowercase" {
        @($script:Tokens | Where-Object { $_.Kind -eq [System.Management.Automation.Language.TokenKind]::Return -and $_.Text -cne "return" }).Count | Should -Be 0
    }
    It "requires elevation, Windows PowerShell 5.1 or later, and OZOFiles 1.1.0 and OZOLogger 1.1.0 or later" {
        $Requirements = $script:Ast.ScriptRequirements
        $Requirements.IsElevationRequired | Should -BeTrue
        $Requirements.RequiredPSVersion | Should -Be ([Version]"5.1")
        $Modules = @{}
        ForEach ($Module in $Requirements.RequiredModules) { $Modules[$Module.Name] = $Module.Version }
        $Modules["OZOFiles"] | Should -Be ([Version]"1.1.0")
        $Modules["OZOLogger"] | Should -Be ([Version]"1.1.0")
    }
    It "doesn't require the OZO module, which the script doesn't use" {
        @($script:Ast.ScriptRequirements.RequiredModules | Where-Object { $_.Name -eq "OZO" }).Count | Should -Be 0
    }
    It "sets strict mode" {
        $script:Text | Should -Match '(?m)^Set-StrictMode -Version Latest'
    }
    It "passes -WhatIf:`$false to Test-OZOPath, because -WhatIf run with powershell.exe -File otherwise reaches the module function and the writability check fails" {
        # A mock can't tell -WhatIf:$false from no -WhatIf, so check the call in the source
        $Calls = @($script:Ast.FindAll({ Param ($Node) $Node -is [System.Management.Automation.Language.CommandAst] -and $Node.GetCommandName() -eq "Test-OZOPath" }, $true))
        $Calls.Count | Should -Be 1
        $WhatIfArgument = $Calls[0].CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.CommandParameterAst] -and $_.ParameterName -eq "WhatIf" }
        $WhatIfArgument.Argument.Extent.Text | Should -Be '$false'
    }
    It "passes -ErrorAction Stop to every Hyper-V, Dism, PSDrive, Split-Path and Remove-Item call, so Try/Catch sees non-terminating errors" {
        $HyperVCommands = @("Get-VM", "New-VM", "Set-VM", "Set-VMMemory", "Set-VMProcessor", "New-VHD", "Add-VMHardDiskDrive", "Add-VMDvdDrive", "Set-VMFirmware", "Set-VMNetworkAdapter", "Get-VMIntegrationService", "Enable-VMIntegrationService", "Remove-VM", "Get-VMSwitch")
        $Checked = @($HyperVCommands + @("Get-WindowsOptionalFeature", "Get-PSDrive", "Split-Path", "Remove-Item"))
        $Calls = @($script:Ast.FindAll({ Param ($Node) $Node -is [System.Management.Automation.Language.CommandAst] -and $Checked -contains $Node.GetCommandName() }, $true))
        # Expect 19 calls: each listed command once, and Get-VM twice
        $Calls.Count | Should -Be 19
        ForEach ($Call in $Calls) {
            $ErrorAction = $Call.CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.CommandParameterAst] -and $_.ParameterName -eq "ErrorAction" }
            $Index = [Array]::IndexOf($Call.CommandElements, $ErrorAction)
            $Call.CommandElements[$Index + 1].Extent.Text | Should -Be "Stop" -Because $Call.Extent.Text
        }
    }
    It "calls Get-VM and Get-VMSwitch without -Name, which would treat the name as a wildcard pattern" {
        $Calls = @($script:Ast.FindAll({ Param ($Node) $Node -is [System.Management.Automation.Language.CommandAst] -and @("Get-VM", "Get-VMSwitch") -contains $Node.GetCommandName() }, $true))
        $Calls.Count | Should -Be 3
        ForEach ($Call in $Calls) {
            @($Call.CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.CommandParameterAst] -and $_.ParameterName -eq "Name" }).Count | Should -Be 0
        }
    }
    It "never uses Invoke-Expression" {
        $script:Text | Should -Not -Match 'Invoke-Expression|\biex\b'
    }
}

Describe "PSScriptInfo" {
    It "has version 1.0.0 and the project GUID" {
        $script:Text | Should -Match '\.VERSION 1\.0\.0'
        $script:Text | Should -Match '\.GUID 15911562-b8c2-4cdc-bd8c-cdbe3265f746'
    }
    It "points <_> at the OZO-Linux-Lab-Create-VMs repository" -ForEach @("LICENSEURI", "PROJECTURI", "RELEASENOTES") {
        $script:Text | Should -Match ("\." + $_ + " https://github\.com/onezeroone-dev/OZO-Linux-Lab-Create-VMs")
    }
    It "has the author, company and copyright lines" {
        $script:Text | Should -Match '\.AUTHOR Andy Lievertz <alievertz@onezeroone\.dev>'
        $script:Text | Should -Match '\.COMPANYNAME One Zero One'
        $script:Text | Should -Match ('(?m)^    \.COPYRIGHT ' + [Regex]::Escape('Copyright (c) 2026 Andy Lievertz. Released under the GNU General Public License, version 2 only (GPL-2.0-only).') + '\r?$')
    }
}

Describe "Parameters and help" {
    BeforeAll {
        $script:Help = Get-Help -Name $script:ScriptUnderTest -Full
        $script:ParamBlock = $script:Ast.ParamBlock
    }
    It "supports ShouldProcess with ConfirmImpact Medium" {
        $Binding = $script:ParamBlock.Attributes | Where-Object { $_.TypeName.Name -eq "CmdletBinding" }
        ($Binding.NamedArguments | Where-Object { $_.ArgumentName -eq "SupportsShouldProcess" }).Argument.Extent.Text | Should -Be '$true'
        ($Binding.NamedArguments | Where-Object { $_.ArgumentName -eq "ConfirmImpact" }).Argument.Value | Should -Be "Medium"
    }
    It "defaults <Name> to <Default>" -ForEach @(
        @{ Name = "AlmaLinuxISOPath"; Default = '(Join-Path -Path $Env:UserProfile -ChildPath "Downloads\AlmaLinux-10.3-x86_64-boot.iso")' }
        @{ Name = "DebianISOPath"; Default = '(Join-Path -Path $Env:UserProfile -ChildPath "Downloads\debian-13.8.0-amd64-netinst.iso")' }
        @{ Name = "HyperVSwitch"; Default = '"OZO AD Lab NAT"' }
        @{ Name = "VHDXDir"; Default = '(Join-Path -Path $Env:ProgramData -ChildPath "Microsoft\Windows\Virtual Hard Disks")' }
    ) {
        $Parameter = $script:ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq $Name }
        $Parameter.DefaultValue.Extent.Text | Should -Be $Default
    }
    It "has a synopsis, a description with the prerequisites URL, examples, inputs, outputs, links and notes" {
        $script:Help.Synopsis | Should -Not -BeNullOrEmpty
        ($script:Help.Description | Out-String) | Should -Match ([Regex]::Escape("https://onezeroone.dev/active-directory-lab-part-iii-installation-prerequisites/"))
        @($script:Help.Examples.Example).Count | Should -BeGreaterThan 2
        ($script:Help.inputTypes | Out-String) | Should -Not -BeNullOrEmpty
        ($script:Help.returnValues | Out-String) | Should -Match "OZOLinuxLabVMResult"
        ($script:Help.relatedLinks | Out-String) | Should -Match "github.com/onezeroone-dev/OZO-Linux-Lab-Create-VMs"
        ($script:Help.alertSet | Out-String) | Should -Match "Administrator"
    }
    It "has the copyright and GPL-2.0-only notice in .NOTES, and nothing after it" {
        $Notes = ($script:Help.alertSet | Out-String) -replace '\s+', ' '
        $Notes | Should -Match ([Regex]::Escape("Copyright (c) 2026 Andy Lievertz. SPDX-License-Identifier: GPL-2.0-only."))
        $Notes | Should -Match ([Regex]::Escape("WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See https://www.gnu.org/licenses/old-licenses/gpl-2.0.html for details."))
        # A comment directly after the help block leaks into .NOTES; a blank line must separate them
        $Notes.Trim() | Should -Match "for details\.$"
    }
    It "documents the <_> parameter" -ForEach @("AlmaLinuxISOPath", "DebianISOPath", "HyperVSwitch", "VHDXDir", "WhatIf", "Confirm") {
        $Name = $_
        $Parameter = $script:Help.parameters.parameter | Where-Object { $_.name -eq $Name }
        ($Parameter.description | Out-String).Trim() | Should -Not -BeNullOrEmpty
    }
    It "has a HelpMessage that matches the first sentence of the .PARAMETER help for <_>" -ForEach @("AlmaLinuxISOPath", "DebianISOPath", "HyperVSwitch", "VHDXDir") {
        $Name = $_
        $Parameter = $script:ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq $Name }
        $HelpMessage = (($Parameter.Attributes | Where-Object { $_.TypeName.Name -eq "Parameter" }).NamedArguments | Where-Object { $_.ArgumentName -eq "HelpMessage" }).Argument.Value
        $HelpText = (($script:Help.parameters.parameter | Where-Object { $_.name -eq $Name }).description | Out-String).Trim()
        $HelpText | Should -BeLike ($HelpMessage + "*")
    }
}

Describe "Test seam" {
    BeforeAll {
        # Make every unmocked Hyper-V command throw
        Add-OZOTestFailClosedMock
    }
    BeforeEach {
        # Reset the fake environment and create a fresh folder; the dot-sourced script gets its parameters, so a seam regression can only reach the TestDrive
        Add-OZOTestMock
        $script:Parameters = New-OZOTestEnvironment
    }
    It "loads the classes without creating anything when dot-sourced" {
        $Loaded = & {
            . $script:ScriptUnderTest @script:Parameters
            [Main] -as [Type]
            [OZOLinuxLabVM] -as [Type]
        }
        $Loaded.Count | Should -Be 2
        $Loaded | Should -Not -Contain $null
        Should -Invoke -CommandName New-OZOLogger -Times 0 -Exactly
        Should -Invoke -CommandName Get-WindowsOptionalFeature -Times 0 -Exactly
        Should -Invoke -CommandName New-VM -Times 0 -Exactly
    }
    It "names the data disks so they can't collide with the OS disk" {
        $VM = & {
            . $script:ScriptUnderTest @script:Parameters
            [OZOLinuxLabVM]::new([PSCustomObject]@{ VMName = "Example"; ProcessorCount = 1; MemoryBytes = 1GB; OSDiskBytes = 1GB; DataDiskCount = 2; DataDiskBytes = 1GB; NestedVirtualization = $false; ISOPath = "C:\Example.iso" }, "Switch", "C:\VHDX", (New-OZOTestLogger))
        }
        $VM.OSDiskPath | Should -Be "C:\VHDX\Example.vhdx"
        $VM.DataDiskPaths | Should -Be @("C:\VHDX\Example Data 1.vhdx", "C:\VHDX\Example Data 2.vhdx")
        $VM.FullSizeBytes() | Should -Be 3GB
    }
}
