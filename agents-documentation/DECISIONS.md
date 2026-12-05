# Decisions

Append-only. Newest at the bottom. To change a decision, add a new entry that
supersedes the old one, and note that in the old entry.

## D1: Default switch `OZO AD Lab NAT` (2026-12-04)

- **Decision:** `-HyperVSwitch` defaults to `OZO AD Lab NAT`.
- **Alternatives:** a separate NAT switch for the Linux lab.
- **Why:** Decided by the human. The AD Lab Part III prerequisites already create it (no extra setup), Windows usually allows only one NAT network, and it makes later domain-join tests possible (Linny's preference).
- **Revisit if:** the Linux lab needs isolation from the AD lab.

## D2: Version-free VM names (2026-12-04)

- **Decision:** `OZO Linux Lab AlmaLinux` and `OZO Linux Lab Debian`.
- **Alternatives:** Linny's names with versions (`... AlmaLinux 10`, `... Debian 13`).
- **Why:** Decided by the human, so the names survive major upgrades.
- **Revisit if:** two versions of one distribution must coexist.

## D3: ISO defaults are vendor file names in Downloads (2026-12-04)

- **Decision:** `AlmaLinux-10.3-x86_64-minimal.iso` and `debian-13.8.0-amd64-netinst.iso`.
- **Alternatives:** renamed files (`OZO-Linux-Lab-*.iso`), like the AD lab.
- **Why:** Decided by the human: no renaming step. The cost is that the defaults go stale with each point release.
- **Revisit if:** customised kickstart or preseed ISOs are introduced.
- **Amended by D7** (AlmaLinux boot ISO instead of minimal).

## D4: Design choices made by Pshelly (2026-12-04)

- **Decision:**
  - require admin (`#Requires -RunAsAdministrator`) and drop the AD script's Hyper-V Administrators path and interactive-session check;
  - automatic checkpoints off;
  - MAC spoofing on for AlmaLinux only;
  - output objects per VM;
  - OZOFiles plus OZOLogger instead of the OZO module.
- **Why:**
  - `Get-WindowsOptionalFeature -Online` needs elevation anyway;
  - the lab wants one deliberate baseline checkpoint;
  - Microsoft's nested-virtualization page says MAC spoofing is needed for nested guests' routing;
  - `Test-OZOPath` lives in OZOFiles.
- **Revisit if:** PaulBlart's lab security review objects to MAC spoofing.
- **Confirmed** by the human 2026-12-04: automatic checkpoints off and MAC spoofing on AlmaLinux are sound; no need to ask Linny.

## D5: GPL-2.0-only, copyright Andy Lievertz (2026-12-04)

- **Decision:** `.COPYRIGHT Copyright (c) 2026 Andy Lievertz. Released under the GNU General Public License, version 2 only (GPL-2.0-only).`, plus a GPL notice in `.NOTES`. The README has matching License and Trademarks sections.
- **Alternatives:** GPL-2.0-or-later; One Zero One as holder.
- **Why:** Decided by the human, on Lawra's review. One Zero One isn't the holder, and a Gallery install doesn't include LICENSE, so the notice goes in the script.
- **Revisit if:** a family-wide licensing decision is made.

## D6: No Sonic Healthcare USA line in this README (2026-12-04)

- **Decision:** Remove the family's "work product" thanks.
- **Why:** The human wrote this script on their own time. Lawra flagged that the line implies employer work product and so muddies copyright ownership.
- **Revisit if:** employer time or resources are ever used on this project.

## D7: AlmaLinux boot ISO; ISO names confirmed (2026-12-04)

- **Decision:** `-AlmaLinuxISOPath` defaults to `AlmaLinux-10.3-x86_64-boot.iso`; Debian stays `debian-13.8.0-amd64-netinst.iso`. The human verified both file names.
- **Alternatives:** the minimal ISO (D3's original choice).
- **Why:** Decided by the human. The boot ISO is about 66% of the minimal ISO's size. It installs over the network, which the NAT switch provides.
- **Revisit if:** installs must work offline.

## D8: Skip the Live tests; first real run is the verification (2026-12-04)

- **Decision:** The human skips `Tests/Live` and runs the script for real on `ZA-XPS-8940` after committing. They'll report any issues ("no news is good news"). The boot-ISO edit got a single unit-runner run, not a full audit.
- **Why:** Decided by the human. The change was minor, and a real run on the lab host exercises the same Hyper-V calls.
- **Revisit if:** the real run shows a problem. Then run the Live set before the fix ships.
