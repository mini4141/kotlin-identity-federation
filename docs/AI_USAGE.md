# AI usage

Claude Code (an AI coding agent) wrote most of this repository from `CLAUDE.md` and `SPECS.md`: the Kotlin hub and sample app, the Go CLI, the OpenAM, OpenDJ and OpenIDM configuration, the Helm chart, the Terraform and the scripts.

How the output was checked:
- Every feature has a test that runs against real components: Testcontainers (PostgreSQL, OpenDJ), the SCIM smoke script, Playwright through OpenAM and the hub, and the joiner-leaver script on Docker Compose, kind and AKS.
- Decisions and swaps are in `docs/DECISIONS.md`. Real failures found while building are recorded there too: the OpenAM DN cache, the order of the OpenAM install and the OpenDJ seed, and the wrong `ssoadm` certificate flag.
- Trivy and Dependency-Check scan the dependencies; findings are triaged in `docs/threat-model.md`.
- The proof files under `proof/` come from scripts, not hand edits.
