# Status: resume here

Last handoff: 2026-12-04

Version 1.0.0 is done. Contesta's final audit verdict on 2026-12-04 was "Green and sound": 102/102 unit tests on PowerShell 7.6.10 and 5.1, with 22/22 mutations caught. On 2026-12-04 the human ran the script for real on `ZA-XPS-8940`, and it "worked great". Both VMs exist and match the build sheet (read-only `Get-VM` check by the consultant: Gen 2, 4 vCPU/12 GB static and 2 vCPU/4 GB static, Standard checkpoints, automatic checkpoints off, nested virtualization on AlmaLinux only). The human is merging and publishing 1.0.0 to the PowerShell Gallery.

## Blocker

None.

## Next steps

1. Nothing pending in this repo. If a bug is reported, fix it with Pshelly, add a unit test that fails on the old code, run the Live set (command in KNOWLEDGE.md, elevated, with the human's go-ahead), and bump the version and CHANGELOG while keeping backwards compatibility (see Project handoff rules in README.md).
2. The lab itself continues in `~/Git/Orchestrator/claude/labs/ozo-linux-lab.md`: OS installs, then Linny's setup.

## Done but unverified

- The `Tests/Live` set has never been run; the human's real run stood in for it (D8).
- The elevation refusals were verified only by flipping the condition in a copy.
- The stubs used when the Hyper-V module is missing are untested on a machine without Hyper-V.

## Open questions

- **For PaulBlart:** MAC spoofing on the AlmaLinux VM's port of the shared `OZO AD Lab NAT` switch, which the AD lab DC also uses. Review it as part of the Linux lab's planned security review.
- **Family-wide (not this repo):** the inconsistent `.COPYRIGHT` wording across OZO scripts and modules, and the copied Sonic Healthcare "work product" line in sibling READMEs. Lawra offered to write one family LICENSING decision. Details are in KNOWLEDGE.md.
