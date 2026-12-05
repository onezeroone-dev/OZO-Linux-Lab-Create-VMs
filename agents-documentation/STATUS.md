# Status: resume here

Last handoff: 2026-12-04

Version 1.0.0 is written, reviewed and documented, but not yet released. Contesta's final audit verdict on 2026-12-04 was **"Green and sound"**: 102/102 unit tests pass on PowerShell 7.6.10 and 5.1, PSScriptAnalyzer reports 0 findings, and all 22 of her mutations were caught. After that audit, the AlmaLinux default changed to the boot ISO (D7), checked by a single unit-runner run. The human confirmed both ISO file names and Pshelly's checkpoint and MAC-spoofing choices (D4). The human skips the Live tests: they will commit, push and run the script for real on `ZA-XPS-8940`, and report any issues (D8). No news means the run went fine.

## Blocker

None.

## Next steps

1. **If the human reports a problem from the real run:** reproduce it from their output. The result objects' `Status` and `Messages` and the OZOLogger entries say which step failed. Fix it with Pshelly, add a unit test that fails on the old code, and then run the Live set (command in KNOWLEDGE.md, elevated, with the human's go-ahead) before shipping the fix. The first things to suspect, since they were never verified live: `Set-VMFirmware -FirstBootDevice` with the DVD drive object, and an unexpected default vTPM.
2. **If no problem is reported:** the human publishes to the Gallery: `Publish-Script -Path .\ozo-linux-lab-create-vms.ps1 -NuGetApiKey <key>`. The README's "is published to the PowerShell Gallery" is then true.
3. Hand the VMs to Linny per the lab plan's to-do list (`~/Git/Orchestrator/claude/labs/ozo-linux-lab.md`): install the OSes, then test nested KVM and checkpoints.

## Done but unverified

- All Hyper-V behaviour is verified only against mocks until the human's real run.
- The elevation refusals were verified only by flipping the condition in a copy, not in a real elevated session.
- The stubs used when the Hyper-V module is missing are untested on a machine without Hyper-V.

## Open questions

- **For PaulBlart:** MAC spoofing on the AlmaLinux VM's port of the shared `OZO AD Lab NAT` switch, which the AD lab DC also uses. Review it as part of the Linux lab's planned security review.
- **Family-wide (not this repo):** the inconsistent `.COPYRIGHT` wording across OZO scripts and modules, and the copied Sonic Healthcare "work product" line in sibling READMEs. Lawra offered to write one family LICENSING decision. Details are in KNOWLEDGE.md.
