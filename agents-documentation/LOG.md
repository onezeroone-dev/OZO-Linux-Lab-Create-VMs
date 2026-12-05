# Session log

Newest first. Use 3–6 lines per session.

## 2026-12-04

- Agents: consultant, Pshelly, Commela, Lawra, Contesta
- Created the project: the human chose the switch, VM names and ISO defaults (D1-D3). Pshelly wrote the script and Pester suite; Commela wrote comments, help, README and CHANGELOG.
- Contesta's first audit was "green but hollow": test fakes could write to the real VHDX folder (it happened during her mutation run and was cleaned up), the canary was fail-safe only unelevated, the runner exited 0 on a broken test file, and the Live switch was shadowed. Pshelly fixed all 14 findings, giving 102 tests and 28 mutations caught.
- Lawra's review led to D5 (GPL-2.0-only, Andy Lievertz) and D6 (Sonic line removed), plus a Trademarks section and a GPL notice in `.NOTES`.
- Contesta's re-audit: "Green and sound", 102/102 on 5.1 and 7, 22/22 mutations caught. No VM was created or changed; the Live set has not been run.
- Later the same day: AlmaLinux default switched to the boot ISO (D7). The human confirmed the ISO names and D4, and chose a real run over the Live set (D8). The real run worked; both VMs verified; 1.0.0 being merged and published.
