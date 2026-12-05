# Agent documentation: OZO Linux Lab Create VMs

A single PowerShell script, `ozo-linux-lab-create-vms.ps1`, to be published to the PowerShell Gallery. It creates the two Hyper-V Generation 2 VMs for the OZO Linux Lab, `OZO Linux Lab AlmaLinux` and `OZO Linux Lab Debian`, on the `OZO AD Lab NAT` switch, following the build sheet in `~/Git/Orchestrator/claude/labs/ozo-linux-lab.md`. It assumes the Hyper-V environment from the OZO AD Lab's [Part III: Installation Prerequisites](https://onezeroone.dev/active-directory-lab-part-iii-installation-prerequisites/). It's modelled on the sibling OZO-AD-Lab-Create-VMs, raised to the current standards.

These files carry project state between sessions. They're written for an
agent, but they're readable by the operator. They're maintained by the
`handoff` skill.

## Reading order for a new session

1. [STATUS.md](STATUS.md): where things stand and what to do next. Start here.
2. [PLAN.md](PLAN.md): goals and milestones, done and pending.
3. [KNOWLEDGE.md](KNOWLEDGE.md): facts, commands, pitfalls and expertise.
4. [DECISIONS.md](DECISIONS.md): why things are the way they are.
5. [SOURCES.md](SOURCES.md): research references.
6. [LOG.md](LOG.md): session history, if you need more context.

Approved plans are kept in [plans/](plans/), named
`<project>-<subject>-plan-<variant>.md`.

## Other project docs

- [../README.md](../README.md): user-facing description, VM settings, parameters, output, tests, licence and trademarks.
- [../CHANGELOG.md](../CHANGELOG.md): release history (1.0.0, unreleased).
- [../ozo-linux-lab-create-vms.ps1](../ozo-linux-lab-create-vms.ps1): the script, with comment-based help and `PSScriptInfo`.
- [../Tests/](../Tests/): Pester suite (`Unit/`, `Support/`, opt-in `Live/`) and the runner `Invoke-UnitTests.ps1`.
- Lab plan shared across projects: `~/Git/Orchestrator/claude/labs/ozo-linux-lab.md` (build sheet and decisions; private, don't link it from public docs).
- Sibling: `~/Git/Orchestrator/OZO-AD-Lab-Create-VMs` (the model for this script).

## Project handoff rules

- Never create, change or start a VM on `ZA-XPS-8940` from the unit tests. They must run **unelevated**; the runner refuses elevation. The Live set runs only with the human's go-ahead (see KNOWLEDGE.md).
- Keep `.COPYRIGHT`, the `.NOTES` licence notice, the README License and Trademarks sections and `Tests/Unit/Script.Tests.ps1` in agreement; the tests pin the copyright and notice text.
- After 1.0.0 is published, the output object shape, parameter names and defaults, and VM names are public: keep them backwards compatible.

## Contributors

Agents who have worked on this project, with their role. Each handoff adds
anyone new. Commela builds the credits in the repo's root README from this
list, so keep it accurate and don't remove past contributors.

- Claude (consultant): coordination, decisions with the human, handoff
- Pshelly: PowerShell script, Pester suite, mutation testing
- Commela: comments, comment-based help, README and CHANGELOG
- Contesta: test audit and independent runs
- Lawra: licensing, copyright and trademark review
- Linny: Linux VM settings review for the merge (2026-12-05)
- Dinny: operator-experience review for the merge (2026-12-05)
