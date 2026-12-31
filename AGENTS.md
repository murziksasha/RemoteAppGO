# AGENTS.md

> **Кратко по-русски:** это правила для ИИ-агентов и разработчиков проекта RemoteAppGO. Главное: сначала документация, потом код, потом тесты; исходники RustDesk не коммитим и не правим вручную, только патчами; секреты не коммитим; каждое изменение отражается в документации и в истории проекта (`docs/history/`). Документация проекта написана по-русски.

## Project

RemoteAppGO is a personal-use, fully rebranded remote-desktop solution built on RustDesk (AGPL-3.0): a self-hosted server plus a branded client. This repository is a **wrapper**: it holds documentation, small patches, own branding assets, build scripts and server configuration. It does **not** vendor RustDesk sources.

Current phase (2026-12-31): **stage 1, home server**. Follow the roadmap sequentially; do not start client prototyping or client build scripts until the home server stage is done.

## Project facts (owner decisions, 2026-12-31)

- Brand: **RemoteAppGO**.
- Hosting: hbbs + hbbr run on the owner's **home Windows 11 laptop**, behind a Keenetic router. The repository and client builds live on a separate PC, **SashaDesktopPC** (`F:\SSD PROJECT\RemoteAppGO`). SashaDesktopPC runs a Tailscale client in the same tailnet for testing. Keep `scripts/server/` self-contained: the laptop gets a copy by git clone, USB or network share and has no build tooling. ISP: Tenet (Ukraine), with a grey IP (CGNAT/private). No VPS and no public IP for now.
- Network: mesh VPN. Recommended default: **Tailscale** (pending owner confirmation); alternative: **ZeroTier**. See ADR 0005 and ADR 0006.
- Clients are installed **only on the owner's own devices**. If builds are ever given to third parties, apply the AGPL distribution requirements first.
- KeenDNS cannot carry RustDesk ports; it may later expose an optional HTTPS web panel only. Do not add router port forwarding.
- The embedded server address must be a **stable DNS name**, never a hardcoded IP address. Use the full MagicDNS name, e.g. `remoteappgo-srv.<tailnet>.ts.net`.
- Stability: Tailscale IP addresses (100.x) stay the same while the node remains registered, unless an admin changes them; do not assume the same address is kept when a device is removed and added again. MagicDNS names change if the machine or tailnet is renamed. Fix the name before the first build, never change it afterwards without rebuilding and reinstalling clients, and keep the real tailnet name in local `.env`, out of public commits.
- Tailscale on Windows needs unattended mode to work before user sign-in. Expose server ports only on the VPN interface.

## Home server scripts

- Operating instructions: `docs/11-stage1-home-server-runbook.md`.
- Server script tests and static analysis: see `tests/README.md`.
- Scripts live in `scripts/server/`; pinned versions, URLs and SHA256 hashes live in `scripts/server/server.config.psd1`.
- Download server binaries and the WinSW service wrapper only from official GitHub releases and verify SHA256. Never commit downloaded binaries.
- PowerShell scripts must remain compatible with Windows PowerShell 5.1 and PowerShell 7. Keep script text ASCII so Windows PowerShell 5.1 reads it correctly.

## Golden rule: documentation first, then code, then testing

1. Before writing or changing code, update or create the relevant document in `docs/` and get the approach agreed.
2. Implement the smallest change that matches the documented approach.
3. Test it (see `docs/09-testing-and-release-checklist.md`) and record the result.
4. Record the change in the project history (see below).

## Every change updates the docs and the history

For **every** change, however small:

- add a dated entry to `docs/history/journal.md` (newest entries at the top; date, what changed, why, links to files/ADRs);
- if a decision was made or reversed, add or supersede an ADR in `docs/history/decisions/` (`NNNN-short-title.md`, numbered sequentially, never renumber);
- update `docs/history/roadmap-status.md` and the checkboxes in `docs/10-roadmap.md` when a step starts or finishes;
- update every affected document in `docs/` (and this file, if rules or structure change);
- if a factual claim about a third-party project changes, update `docs/sources.md` with the link and check date.

Docs and this file evolve together with the project. Outdated docs are a bug.

## Upstream and patching rules

- Pin upstream by tag (currently `1.5.5`). Record the exact tag and commit in `docs/04-repo-structure-and-patching.md`.
- Fetch upstream into `upstream/` (gitignored) via a script, or use a git submodule. Never commit upstream sources, and never commit a modified copy of them.
- Keep changes as small `.patch` files in `patches/`, applied in a documented order by `scripts/`. Prefer patches that fail loudly when upstream context changes.
- Branding assets live in `branding/` and must be our own work. Never include RustDesk logos or icons.
- Secrets (server key, API credentials, signing certificates, passwords) come from `.env` or a secure store at build time. Never hard-code them, never commit them, never print them in logs.
- Never hard-code a bare server IP in the client; use a stable DNS name (currently the full Tailscale MagicDNS name).

## Copyright and licensing rules

- Do not copy upstream source code or third-party documentation text into this repository. Link to it and paraphrase.
- Short quotations needed to anchor a patch (diff context lines) are acceptable inside `.patch` files.
- Distributed builds are modified AGPL-3.0 works: the corresponding source (pinned upstream tag + our patches + build scripts) must be offered to recipients. See `docs/01-legal-agpl.md`.
- Respect third-party licenses of tools we use (e.g. generators under GPL-3.0): use them as tools, do not copy their code into this repo without checking compatibility and attribution.

## Branding rules

- Rename app name, binary name, bundle identifier, icons, company metadata and URLs completely.
- In localization files change only string values; never change keys, placeholders (`{}`) or escape sequences (`\n`, `\"`).
- Android (later): never rename the `ffi` package (`Java_ffi_FFI_*` exports); mark Kotlin methods called from Rust with `@Keep`.

## Security and privacy

- The solution is for the owner's own machines and consenting users only. Remote access always requires the remote user's knowledge/consent.
- Keep server private keys, the API database and code-signing keys in protected storage with backups.

## Git conventions

- Default branch: `main`. Feature branches use the `feat/` prefix.
- Commit messages in English, imperative mood, concise.
- Never push, publish releases or change repository visibility without the owner's explicit request.

## Language

- Documentation (`docs/`, `README.md`): Russian.
- `AGENTS.md`, code, identifiers, commit messages: English.
