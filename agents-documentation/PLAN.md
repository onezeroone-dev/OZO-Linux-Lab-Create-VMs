# Plan

## Goal

A PowerShell Gallery script that rebuilds the OZO Linux Lab VMs reproducibly from the build sheet, like the AD lab, documented to the house standard and covered by a Pester suite that runs safely on any workstation.

## Milestones

Legend: `[x]` done · `[~]` in progress · `[ ]` pending · `[-]` dropped

- [x] **M1: Requirements and decisions.** Read the build sheet and the AD sibling; the human chose the switch, VM names and ISO defaults. Done 2026-12-04 (DECISIONS D1-D3).
- [x] **M2: Script and unit suite.** Pshelly, 2026-12-04. 102 unit tests, PSScriptAnalyzer clean on 5.1 and 7.
- [x] **M3: Comments and docs.** Commela, 2026-12-04: house-style comments, help, README, CHANGELOG.
- [x] **M4: Test audit.** Contesta, 2026-12-04: audited twice, final verdict "Green and sound" (102/102 on both editions, 22/22 mutations caught).
- [x] **M5: Licensing review.** Lawra, 2026-12-04; the human's decisions are D5 and D6.
- [-] **M6: Live verification.** Dropped 2026-12-04 by the human in favour of the real run (D8). Run the Live set only if the real run shows a problem.
- [x] **M7: Release 1.0.0.** ISO names and Pshelly's choices confirmed 2026-12-04 (D4, D7); the real run succeeded and the human is merging and publishing 1.0.0 (2026-12-04).
- [x] **M8: Create the lab VMs.** The human ran the script on `ZA-XPS-8940` on 2026-12-04; both VMs were created to the build sheet (verified with `Get-VM`). OS installs continue in the lab plan.
