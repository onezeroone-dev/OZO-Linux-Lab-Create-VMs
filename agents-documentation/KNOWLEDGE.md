# Knowledge

Labels: **Verified** (observed or tested, with evidence) · **Inferred**
(reasoned, not tested) · **Hypothesis** (to be tested)

## Environment and commands

- **Unit tests** (must be run **unelevated**; the runner refuses elevation with exit 1), from the repo root:
  - PowerShell 7: `pwsh -NoProfile -File .\Tests\Invoke-UnitTests.ps1`
  - Windows PowerShell 5.1: `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Tests\Invoke-UnitTests.ps1`
  - Exit 0 only when the whole run passed; otherwise max(1, failed tests + failed containers + failed blocks). **Verified** 2026-12-04 by Contesta: 102 passed on both editions, and a broken test file gives exit 1.
- **Lint:** `Invoke-ScriptAnalyzer -Path . -Recurse -Settings .\PSScriptAnalyzerSettings.psd1`: 0 findings, also at `-Severity Information`. **Verified** 2026-12-04 (PSScriptAnalyzer 1.25.0).
- **Live tests** (opt-in, **never run yet**): elevated, on a disposable Hyper-V host: `$Env:OZO_LIVE_TESTS = "1"; Invoke-Pester -Container (New-PesterContainer -Path .\Tests\Live -Data @{ ISOPath = '<real iso>' }) -Tag Live`. `HyperVSwitch` can also be passed in `-Data`. They create `OZO Linux Lab Test <8 hex>` in a temp folder, never start it, and remove only what they made (exact `-eq` name matches).
- Tooling on `ZA-XPS-8940`: Pester 6.2.0 (5.x untested), PSScriptAnalyzer 1.25.0, OZOFiles 1.1.0, OZOLogger 1.1.0, PowerShell 7.6.10 and 5.1.26100. **Verified** 2026-12-04.
- On `ZA-XPS-8940` the human's account is in **Hyper-V Administrators**, so an unmocked Hyper-V call works **without** elevation. The test safety layers below exist for that reason. **Verified** 2026-12-04 (Contesta).

## Architecture and key facts

- `#Requires -Version 5.1`, modules **OZOFiles 1.1.0** (for `Test-OZOPath`) and **OZOLogger 1.1.0**, and `-RunAsAdministrator`. Nothing comes from the OZO module. `[CmdletBinding(SupportsShouldProcess)]`, ConfirmImpact Medium, StrictMode. **Verified**.
- Parameters: `-AlmaLinuxISOPath` (`AlmaLinux-10.3-x86_64-boot.iso`, network install) and `-DebianISOPath` (`debian-13.8.0-amd64-netinst.iso`), both in Downloads, `-HyperVSwitch` (`OZO AD Lab NAT`), `-VHDXDir` (`%ProgramData%\Microsoft\Windows\Virtual Hard Disks`). All are `ValidateNotNullOrEmpty`.
- VMs: `Main` class validates the environment; the `OZOLinuxLabVM` class holds one VM each. AlmaLinux: 4 vCPU, 12 GB static memory, 80 GB OS disk, 4×10 GB data disks, nested virtualization and MAC spoofing on. Debian: 2 vCPU, 4 GB static, 40 GB OS disk, 2×10 GB data disks. Both: Gen 2, Secure Boot off, processor compatibility off, CheckpointType Standard, automatic checkpoints off, DVD first boot, all integration services (enabled by piping `Get-VMIntegrationService`, because names are localised), start Nothing, stop ShutDown, no vTPM. Disk files are `<VMName>.vhdx` and `<VMName> Data <N>.vhdx` on SCSI.
- Output: one `OZOLinuxLabVMResult` per VM. Properties, in order: VMName, Status, ProcessorCount, MemoryBytes, NestedVirtualization, HyperVSwitch, ISOPath, OSDiskPath, DataDiskPaths, Messages. Status is one of Created, Skipped, Invalid, Declined, Failed or RollbackFailed. The shape is pinned by a test.
- Rollback safety: validation refuses to run if any target VHDX already exists, and `ClaimFile` re-checks just before each disk is created. Rollback deletes only claimed files. If `Remove-VM` fails, the files are kept and the status is RollbackFailed.
- Test seam: the main block runs only when `$MyInvocation.InvocationName -ne "."`. The unit tests run a copy of the script, with the `#Requires` lines removed, under the TestDrive.
- **Test safety layers:**
  1. `Tests/Support/OZOTestDoubles.ps1` throws when elevated.
  2. The runner refuses to run elevated.
  3. `Add-OZOTestFailClosedMock` makes every `Get-Command -Module Hyper-V` command (245 on this host) and Start-VM throw unless a test mocks it specifically.
  4. The fake New-VM and New-VHD refuse paths outside the TestDrive.
  5. The canary uses a GUID switch name and a VHDX folder that doesn't exist.

  **Verified** by mutation, Contesta, 2026-12-04.

## Pitfalls and fixes

- **`-WhatIf` leaks into module functions:** running the script with `-WhatIf` passes WhatIf into `Test-OZOPath`, which then reports "not writable". The script calls it with `-WhatIf:$false`, so the writability probe creates and deletes a file even under -WhatIf (documented). **Verified** by Pshelly.
- **Comment right after `#>`:** Get-Help appends it to `.NOTES`. Keep a blank line between them. A test pins `.NOTES` ending with "for details.". **Verified**.
- **Pester mock parameter types:** the first mock of a command fixes its parameter types, so the fail-closed mocks remove the `FirstBootDevice` and `VMIntegrationService` types. **Verified** by Pshelly.
- **Dot-sourcing inside `& { }`** rebinds script parameters to their defaults and shadows variables of the same name, which broke the Live `-Data HyperVSwitch` option. Capture values in other variables first. **Verified** by Contesta.
- **`ForEach` variable shadowed by a mock parameter** (`$VMName -eq $VMName`) made a filter always pass. Use different names. **Verified** by Pshelly.
- **Terminating vs non-terminating injections:** `throw` ignores `-ErrorAction`, so failure injections use `Write-Error`. An AST test checks for `-ErrorAction Stop` on all 19 Hyper-V and file calls. **Verified**.
- **Untested:** a declined `-Confirm` prompt (it needs a custom PSHost). It shares the Decline branch with -WhatIf, which is tested. Accepted by Contesta.
- **Possibly fragile:** the UNC `-VHDXDir` test calls the real `Test-Path` on `\\ozo-unit-test.invalid\...`. It could be slow on some networks. **Hypothesis**.
- `New-VM` probably adds no vTPM by default. **Inferred**; the Live test checks it.
- Line endings: the files are LF in the working copy, and `core.autocrlf` is true. **Verified** 2026-12-04 by byte count. (A Git Bash `grep -c $'\r$'` check gave misleading results; count the bytes instead.)

## Developed expertise

- Microsoft doesn't support non-Hyper-V hypervisors nested in Hyper-V: "Virtualization applications other than Hyper-V aren't supported in Hyper-V virtual machines, and are likely to fail" and "Microsoft doesn't test this scenario". Microsoft also says MAC spoofing must be on at L1 for packets to route through two virtual switches. **Verified** 2026-12-04, nested virtualization page (SOURCES).
- Trademarks: nominative use of AlmaLinux and Debian in the VM names and README is fine. Debian (SPI) and AlmaLinux ask for an ownership line and non-affiliation, now in the README Trademarks section. **Verified** by Lawra 2026-12-04 against the policies. She isn't a lawyer.

## Out-of-scope defects found

- OZO-AD-Lab-Create-VMs calls `Test-OZOPath`, but its `#Requires` names only OZO; it works only because OZOFiles autoloads. **Verified** (Pshelly).
- OZOFiles 1.1.0 `Test-OZOPath`: `$isWritable = $Item.IsReadOnly` for files looks inverted, and an empty directory reads as not readable. **Inferred** (Contesta, by reading).
- Family licensing: "GNU Public License" in `ozo-ad-lab-create-vms.ps1:8` and `ozo-windows-installer-customizer.ps1:8`; holders are missing or inconsistent across OZO scripts and modules; "terms in" in `OZO.psd1:19` and `OZORegistry.psd1:19`; the Sonic "work product" line in sibling READMEs. **Verified** (Lawra survey).
