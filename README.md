# OZO Linux Lab Create VMs

> [!WARNING]
> **Deprecated.** This script is replaced by [OZO-Lab-Create-VMs](https://github.com/onezeroone-dev/OZO-Lab-Create-VMs) , which creates the VMs for both the AD lab (`-AD`) and the Linux lab (`-Linux`); see that repository for installation. This repository is archived and won't be updated.

## Description
This script creates the two Hyper-V virtual machines (VMs) for the One Zero One Linux Lab: `OZO Linux Lab AlmaLinux` and `OZO Linux Lab Debian`. The lab is a disposable place to build, package and test Linux software, including ZFS backup tools, RPM and Debian packages, and kickstart installations. The script is for anyone who has already built the One Zero One [Active Directory lab series](https://onezeroone.dev/active-directory-lab-part-i-introduction/) environment on a Windows Hyper-V host and wants the Linux machines next to it.

The script checks the host first, then creates each VM with its disks, its installation ISO and the settings below. It doesn't start the VMs or install an operating system; you do that from each VM's console. A VM that already exists is skipped. If a step fails part-way, the script removes that VM and deletes only the virtual hard disk (VHDX) files that it created in that run.

## Virtual machines
| Setting | OZO Linux Lab AlmaLinux | OZO Linux Lab Debian |
|---------|-------------------------|----------------------|
| Operating system to install | AlmaLinux 10 (boot ISO) | Debian 13 "trixie" (netinst ISO) |
| Generation | 2 | 2 |
| Virtual processors | 4 | 2 |
| Memory | 12 GB, static | 4 GB, static |
| OS disk | 80 GB, dynamically expanding | 40 GB, dynamically expanding |
| Data disks (SCSI, for ZFS pools) | 4 × 10 GB, dynamically expanding | 2 × 10 GB, dynamically expanding |
| Nested virtualization | On | Off |
| MAC address spoofing | On | Off |
| Processor compatibility for migration | Off | Off |
| Secure Boot | Off | Off |
| First boot device | DVD drive with the ISO | DVD drive with the ISO |
| Checkpoint type | Standard | Standard |
| Automatic checkpoints | Off | Off |
| Automatic start action | Nothing | Nothing |
| Automatic stop action | Shut down | Shut down |
| Integration services | All on | All on |

Both VMs connect to the `OZO AD Lab NAT` switch by default. The disk files are named after the VM: `<VM name>.vhdx` for the OS disk and `<VM name> Data <N>.vhdx` for each data disk.

The reasons for these settings:

- **Static memory.** Nested hypervisors and the ZFS adaptive replacement cache (ARC) both work badly with dynamic memory.
- **Nested virtualization (AlmaLinux only).** The AlmaLinux VM runs KVM guests, for example to test virtual-machine installs and kickstart files. [Microsoft's nested virtualization documentation](https://learn.microsoft.com/en-us/windows-server/virtualization/hyper-v/nested-virtualization) says that "Virtualization applications other than Hyper-V aren't supported in Hyper-V virtual machines, and are likely to fail", and that "Microsoft doesn't test this scenario". Running KVM this way is therefore unsupported, and it hasn't been tested on the lab host yet.
- **MAC address spoofing (AlmaLinux only).** The nested KVM guests are bridged to the VM's network adapter and send traffic from their own MAC addresses. Hyper-V drops that traffic unless MAC address spoofing is on. Spoofing lets a VM send traffic from MAC addresses other than its own, so it's on only for the AlmaLinux VM; the Debian VM doesn't run nested guests.
- **Processor compatibility off.** Compatibility mode hides the x86-64-v3 processor instructions that AlmaLinux 10 needs.
- **Secure Boot off.** The distributions don't sign the OpenZFS kernel modules, so Secure Boot would need a Machine Owner Key enrolled at each VM's console. This is a deliberate trade-off for a disposable lab.
- **Automatic checkpoints off.** The plan is one deliberate "clean baseline" checkpoint, taken with the VM shut down right after setup, and a rollback to it after destructive tests. Automatic checkpoints would add others that nobody asked for.
- **Version-free names.** The VM names don't include the release number, so they still fit after a major upgrade.

These settings suit an isolated, disposable lab. Don't use them for VMs that hold real data or connect to networks you don't trust.

With both VMs running, they use 16 GB of the host's memory. If every new disk grows to its full size, the two VMs use 180 GB of disk space. The script logs a warning if that would leave less than 50 GB free on the VHDX drive, but it still creates the VMs.

## Prerequisites
- A Windows Hyper-V host prepared as described in [Active Directory Lab Part III: Installation Prerequisites](https://onezeroone.dev/active-directory-lab-part-iii-installation-prerequisites/): the Hyper-V feature installed and the host restarted, and the `OZO AD Lab NAT` virtual switch created. The script checks both before it creates anything. You don't need to build the Active Directory lab VMs themselves.
- Windows PowerShell 5.1 or PowerShell 7, run as Administrator.
- The [OZOFiles](https://github.com/onezeroone-dev/OZOFiles-PowerShell-Module) module, version 1.1.0 or later.
- The [OZOLogger](https://github.com/onezeroone-dev/OZOLogger-PowerShell-Module) module, version 1.1.0 or later.
- The installation ISO files, which you download from each vendor:
  - the AlmaLinux 10 boot ISO for x86_64, from [the AlmaLinux download page](https://almalinux.org/get-almalinux/);
  - the Debian 13 netinst ISO for amd64, from [the Debian network install page](https://www.debian.org/distrib/netinst).

The default ISO paths expect the vendor file names in your *Downloads* folder: `AlmaLinux-10.3-x86_64-boot.iso` and `debian-13.8.0-amd64-netinst.iso`. If your files have other names or are somewhere else, pass their paths with `-AlmaLinuxISOPath` and `-DebianISOPath`.

The AlmaLinux boot ISO installs over the network, so the VM needs internet access through its switch during installation; the `OZO AD Lab NAT` switch provides it.

## Installation
This script is published to the [PowerShell Gallery](https://learn.microsoft.com/powershell/gallery/overview). In an Administrator PowerShell session, run:

```powershell
Install-Module -Name OZOFiles, OZOLogger
Install-Script -Name ozo-linux-lab-create-vms
```

## Usage
```powershell
ozo-linux-lab-create-vms
    [-AlmaLinuxISOPath <String>]
    [-DebianISOPath <String>]
    [-HyperVSwitch <String>]
    [-VHDXDir <String>]
    [-WhatIf]
    [-Confirm]
    [<CommonParameters>]
```

## Parameters
|Parameter|Description|Default|
|---------|-----------|-------|
|`AlmaLinuxISOPath`|Specifies the path to the AlmaLinux 10 installation ISO.|`$Env:UserProfile\Downloads\AlmaLinux-10.3-x86_64-boot.iso`|
|`DebianISOPath`|Specifies the path to the Debian 13 netinst ISO.|`$Env:UserProfile\Downloads\debian-13.8.0-amd64-netinst.iso`|
|`HyperVSwitch`|Specifies the name of the Hyper-V switch to connect the VMs to.|`OZO AD Lab NAT`|
|`VHDXDir`|Specifies the folder for the VHDX files.|`$Env:ProgramData\Microsoft\Windows\Virtual Hard Disks`|
|`WhatIf`|Shows what would happen if the script runs. The checks still run, including the VHDX folder writability check, which creates and deletes a temporary file; no VM or VHDX file is created.|Off|
|`Confirm`|Prompts you for confirmation before creating each VM.|Off|

## Examples
### Example 1: Create both VMs with the defaults
```powershell
ozo-linux-lab-create-vms
```

When both ISOs are in your *Downloads* folder under their vendor file names, this command creates both VMs on the `OZO AD Lab NAT` switch, with their disks in the default Hyper-V folder.

### Example 2: Use ISOs from another folder
```powershell
ozo-linux-lab-create-vms -AlmaLinuxISOPath "D:\ISO\AlmaLinux-10.3-x86_64-boot.iso" -DebianISOPath "D:\ISO\debian-13.8.0-amd64-netinst.iso"
```

This command creates both VMs from ISOs in `D:\ISO`.

### Example 3: Check the host without creating anything
```powershell
ozo-linux-lab-create-vms -WhatIf
```

This command runs every check and shows which VMs would be created. Each VM that passed its checks is reported with the status `Declined`.

### Example 4: Show the status of each VM
```powershell
ozo-linux-lab-create-vms | Format-Table -Property VMName, Status
```

This command creates both VMs and shows a table of each VM's name and status.

## Outputs
The script writes one `OZOLinuxLabVMResult` object (a `PSCustomObject`) to the pipeline for each VM, in the order AlmaLinux, then Debian.

|Property|Description|
|--------|-----------|
|`VMName`|The VM's name.|
|`Status`|The outcome for this VM; see the next table.|
|`ProcessorCount`|The number of virtual processors.|
|`MemoryBytes`|The static memory, in bytes.|
|`NestedVirtualization`|`True` if nested virtualization (and MAC address spoofing) is on.|
|`HyperVSwitch`|The switch the VM is connected to.|
|`ISOPath`|The ISO in the VM's DVD drive.|
|`OSDiskPath`|The path of the OS disk.|
|`DataDiskPaths`|The paths of the data disks.|
|`Messages`|What happened, including the reason for any status other than `Created`.|

|Status|Meaning|
|------|-------|
|`Created`|The VM was created and configured.|
|`Skipped`|A VM with this name already exists, so it wasn't changed.|
|`Invalid`|A check failed (for example, the ISO is missing or one of the VM's VHDX files already exists), so nothing was created for this VM. If a host check fails, both VMs are `Invalid`.|
|`Declined`|The VM passed its checks but wasn't created, because `-WhatIf` was used or you answered no at the `-Confirm` prompt.|
|`Failed`|A step failed part-way. The script removed the VM and deleted the VHDX files it had created in this run.|
|`RollbackFailed`|A step failed and the clean-up didn't finish. The VM, or some of its VHDX files, may be left; `Messages` lists what to remove by hand.|

The script also writes its progress, warnings and errors through OZOLogger.

## Notes
- Run the script in an Administrator PowerShell session. It declares `#Requires -RunAsAdministrator`, so it won't start in a session that isn't elevated.
- The host checks run first: the Hyper-V feature is enabled, the switch exists and the VHDX folder is writable. Every problem is reported at once, and if any check fails, nothing is created. Each VM is then checked on its own: its ISO must exist, and none of its VHDX files may exist yet. The script never overwrites or deletes a VHDX file that it didn't create in that run.
- The writability check creates and deletes a temporary file in the VHDX folder. It does this even with `-WhatIf`, so `-WhatIf` can report a folder that can't be written to.
- With `-Confirm`, the script asks once for each VM that passed its checks.
- The script doesn't start the VMs.

### Known limitations
- The live tests, which create a VM on a real Hyper-V host, haven't been run yet, so no setting has yet been checked on a real host. The unit tests, which replace Hyper-V with test doubles, check every setting above except the disk type that Hyper-V actually creates: they check that the data disks are requested as dynamic, but only the live tests read back the real disk types.
- KVM nested inside Hyper-V isn't supported by Microsoft (see the nested virtualization reason above) and hasn't been tested on the lab host yet.

## Running the tests
The unit tests are in the `Tests` folder and use [Pester](https://pester.dev) 5.5 or later. They replace Hyper-V, OZOFiles and OZOLogger with test doubles, so they don't need the OZO modules, and they never create, change or start a VM. They must not be run in an elevated session. Three safeguards keep them away from the real Hyper-V: the test script refuses to run elevated, any Hyper-V command without a specific mock throws, and the fake disks are created only under the Pester test drive (`TestDrive`). From the repository root, in a session that isn't elevated, run them in both PowerShell 7 and Windows PowerShell 5.1:

```powershell
pwsh -NoProfile -File .\Tests\Invoke-UnitTests.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Tests\Invoke-UnitTests.ps1
```

The test script exits with `0` only when the whole run passed. Otherwise it exits with the number of failed tests, test files and setup blocks (at least `1`), so a test file that fails to load also fails the run. In an elevated session, it refuses to run and exits with `1`. The suite has 102 tests. Add `-Output Detailed` to list every test. To install Pester, run `Install-Module -Name Pester -Scope CurrentUser -SkipPublisherCheck`.

To check the code with [PSScriptAnalyzer](https://learn.microsoft.com/powershell/utility-modules/psscriptanalyzer/overview), run:

```powershell
Invoke-ScriptAnalyzer -Path . -Recurse -Settings .\PSScriptAnalyzerSettings.psd1
```

### Live tests
The live tests in `Tests\Live` create, check and remove a **real Hyper-V VM**. Run them only on a disposable Hyper-V host, in an elevated session, with the OZOFiles and OZOLogger modules installed. You opt in by setting the `OZO_LIVE_TESTS` environment variable to `1`; without it, or without an ISO, the tests stop before anything is created. Replace `<real iso>` with the path of a real ISO file:

```powershell
$Env:OZO_LIVE_TESTS = "1"
Invoke-Pester -Container (New-PesterContainer -Path .\Tests\Live -Data @{ ISOPath = '<real iso>' }) -Tag Live
```

The tests create one VM named `OZO Linux Lab Test <random>`, with its VHDX files in a new folder under `$Env:TEMP`, and never touch the real lab VM names. They connect it to the `OZO AD Lab NAT` switch unless you add `HyperVSwitch = '<switch name>'` to the `-Data` table. Besides the settings that the unit tests cover, they check that the disks are dynamic and the right size, that they're attached to the SCSI controller, and that the VM is on the expected switch. The VM is never started, and the tests remove it and its folder when they finish.

## Changelog
See [the OZO Linux Lab Create VMs change log](CHANGELOG.md).

## License
Copyright (c) 2026 Andy Lievertz.

This script is free software, released under the [GNU General Public License, version 2](LICENSE) only (SPDX: `GPL-2.0-only`). It comes with no warranty, to the extent permitted by law; see sections 11 and 12 of the licence.

## Trademarks
AlmaLinux is a trademark of the AlmaLinux OS Foundation. Debian is a registered trademark owned by Software in the Public Interest, Inc. Linux® is the registered trademark of Linus Torvalds in the U.S. and other countries. Hyper-V, PowerShell and Windows are trademarks of the Microsoft group of companies. Claude and Claude Code are trademarks of Anthropic. This project isn't affiliated with, sponsored by or endorsed by any of these organisations; their names are used only to identify the software that the script works with or was built with.

## Acknowledgements
This project was developed with Claude (Anthropic) through Claude Code, working as a consultant alongside the agents Pshelly (PowerShell code and tests), Commela (comments and documentation), Contesta (test audit) and Lawra (licensing review). The consultant and the agents are all Claude, run with different instructions. The maintainer, Andy Lievertz, directed and reviewed all of this work and remains responsible for it.
