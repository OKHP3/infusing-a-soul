# ASUS Glee-fully Gateway Runbook

> Addresses, host names and the network name appear as placeholders such as `<MAC_TAILNET_IP>` and `<MAC_LAN_IP>`. Keep the real values in your own private copy. The scripts read them from the `OKH_MAC_TAILNET_IP` and `OKH_MAC_LAN_IP` user environment variables; see [`scripts/night-shift/README.md`](../scripts/night-shift/README.md#addresses).

Last verified: 2026-09-26

This runbook records the verified operating path for Glee-fully on GJS-LAPTOP, the ASUS Windows system. It is an operational companion to the persona source files. It does not contain credentials or replace the external OpenClaw configuration.

## Inference outage and reroute (2026-11-30)

**Symptom.** "OpenClaw requires working inference: Nothing is listening at http://<MAC_TAILNET_IP>:1234." The gateway, Companion, GitHub and secrets all looked healthy, but no model answered.

**Root cause.** On 2026-11-06 the Mac Studio's LM Studio was hardened: Serve on Local Network turned **off** (loopback only) and Require Authentication turned **on**, with tokens only for the Mac's own OpenClaw and Open WebUI (see `mac-studio-local-ai-workbench/docs/22-lm-studio-tuning-and-remote-access-2026-09.md`). The laptop's primary model (`lmstudio/mistral-small-3.2-24b-instruct-2506-mlx` at `<MAC_TAILNET_IP>:1234`) was never repointed and has been unreachable since. The "fetch failed" lines on 2026-11-25 were this.

**Fix.** `scripts/fix-gateway-inference.ps1` (probe, then apply; `-ProbeOnly` is read-only) adds provider `ollama-mac` (`http://<MAC_TAILNET_IP>:11434/v1`, the Mac's Ollama, which Tailscale Serve publishes tailnet-only) and sets the default primary to **`ollama-mac/gpt-oss:20b`**, the Mac's tested tool-calling agent model that Larry also uses, so the Mac holds one 20B-class model. Fallback and utility stay `ollama-local/granite4.1:3b` on the laptop GPU, and `ollama-mac/mistral-small3.1:24b` is allowed as an alternative. Then `scripts/fix-ollama-mac-credential.ps1` gives `ollama-mac` its own store-backed placeholder key, `OLLAMA_MAC_API_KEY`, limited to the Mac's address. The clone had copied `ollama-local`'s 12-character marker key, which doesn't resolve for another provider ("The configured credential could not be resolved"). The secrets audit is still clean.

**Verified.** A fresh Companion session answered "pong, ollama-mac/gpt-oss:20b" with no fallback (about a minute, cold load). Probe pitfall: `gpt-oss` is a reasoning model, so a tiny `num_predict` returns an empty `response` while it is still "thinking". Allow 300 or more tokens and treat `thinking` as a valid output.

**Still open.**
- Sessions created before the switch keep their pinned model (the main session still shows Mistral Small 3.2 on LM Studio). Change the model chip in those sessions to gpt-oss 20B.
- The Companion's **gateway web chat** reports "Web Chat Unavailable: Open Connection settings to finish pairing with a gateway", although the gateway connection itself is healthy. Its HTTP credential handoff is refused by the managed-gateway port-ownership check (`ManagedLocalGatewayPortProvenanceService`), and the exact reason is only in the Companion log. Workaround applied: Settings > General > "Use gateway's web chat interface" is **off**, so the native chat is used. Possibly related to the 2026-11-25 `Delegate=yes` unit change; unconfirmed.
- To use LM Studio's MLX models from the laptop again, either set up LM Link on Windows or publish `:1234` with `tailscale serve` plus a laptop-specific token. Both are Mac-side decisions.

## Updating the gateway (procedure added 2026-11-25)

The Companion app and the gateway update on separate tracks. Companion updates itself. The gateway inside the `OpenClawGateway` WSL distro does not, so it drifts behind until someone updates it by hand.

### Observed state, 2026-11-25

| Component | Installed | Latest stable | How it was read |
|---|---|---|---|
| OpenClaw Companion (Windows app) | 2026.11.3 | v2026.11.3 | Account menu > Help & about > About OpenClaw |
| OpenClaw gateway (core, in WSL) | 2026.9.4 | v2026.11.10 | Settings > Systems > gateway details > Version, and the account-menu gateway row (`Connected · v2026.9.4`) |

Upstream versions come from the stable tags on `openclaw/openclaw-windows-node` and `openclaw/openclaw`. Two more things were seen in Systems on the same day: **Windows Node (GJS-LAPTOP)** shows *Needs re-approval*, and a pending **This PC wants to join** request is waiting. Both appeared after Companion moved to 2026.11.3. Approve them only after confirming they came from this PC.

### How to read the version badges

The `v…` next to the gateway in the Companion account menu is the **gateway** version (`WorkspaceShell_AccountGatewayVersionFormat`), not the app version. The app version is under Help & about.

### Procedure

Run it from Windows PowerShell 7 in the repo root. Start with the dry run.

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\scripts\update-openclaw-gateway.ps1 -DryRun
pwsh -NoProfile -ExecutionPolicy Bypass -File .\scripts\update-openclaw-gateway.ps1
```

`scripts/update-openclaw-gateway.ps1` records the version and `openclaw update status` before the update, tars `~/.openclaw` to `%USERPROFILE%\OKH-Local\openclaw-backups\`, runs `openclaw update` (with `--yes` when the build supports it), then records the version, update status and `agents.defaults` afterward. A full transcript goes to the gitignored `.local/gateway-updates/`. The upstream updater prepares the new release beside the running one and rolls back on its own if the candidate can't start.

After the script finishes:

1. In the Companion account menu, open the gateway row and click **Reconnect**. Confirm the badge shows the new version.
2. Run `openclaw doctor` interactively in a gateway terminal and deal with anything new. The plaintext `gateway.auth.token` finding is still open.
3. Send a test chat and confirm it gets an answer on the expected model, from the CLI's live config and not from the Config editor (rule 3 above).
4. Update the `companion` entry in `docs/technology-versions.json` and add a separate gateway entry.

The backup archive contains gateway credentials. It stays on this PC and is never committed or uploaded.

### Dashboard update attempt, 2026-11-25 (failed safely)

The Control UI has its own path: Settings > **Updates** > **Update now**, which runs `update.run`. On 2026-11-25 it was tried for 2026.9.4 to v2026.11.10, and it failed with reason code `global-install-failed` (record `5616e00a-eadf-4393-ad21-8e6d78c97a1e`). The candidate passed config validation, plugin resolution, migration rehearsal and the gateway canary. Only the final **global install swap** exited 1 ("inspect the installation and backups in `~/.openclaw/tools/node-v24.19.0/lib/node_modules` before restarting"). The service kept running 2026.9.4 and nothing was activated. The gateway file log (`/tmp/openclaw/openclaw-2026-11-25.log`) records only `update.run ... status=skipped`, so the real cause has to be read from a shell. Don't retry until it's diagnosed:

```bash
# inside the distro: wsl -d OpenClawGateway -u openclaw
openclaw update status --json
ls -la ~/.openclaw/tools/node-v24.19.0/lib/node_modules/ | head -40
ls -ld ~/.openclaw/tools/node-v24.19.0/lib/node_modules/openclaw*
openclaw triage    # upstream's local repair agent, if the cause isn't obvious
```

`scripts/diagnose-gateway-update.ps1` (read-only, output in `.local/gateway-updates/`) found the following the same day: the staged `npm` global install of 2026.11.10 finished with `exit 0`, although npm 11.17 reported `allow-scripts` skips for `@google/genai`, `esbuild` and `protobufjs`. `node_modules/openclaw` is intact (dated Sep 12), owned by `openclaw`, and not immutable. Disk is 1% used, no staged or backup copy was left behind, and the failure reports under `~/.openclaw/logs/support/` record `serviceRestartSafe: true`. The swap step's `stderrTail` is truncated in those reports, so the root cause is still unknown. Next step: run `scripts/update-openclaw-gateway.ps1`, which takes a backup and then runs the CLI updater with full stderr in the transcript, instead of retrying from the Dashboard.

**Root cause found (13:10).** The full swap stderr, recovered from `/tmp/openclaw-update-run-handoff-*/handoff.log`, reads "Package rollback verification timed out / Package rollback verification failed: retained package tree changed". Nothing in the installed package changed after install (0 of 35,648 files are newer than install time), so the running gateway isn't touching the tree. This is upstream bug openclaw/openclaw#161257: the 2026.9.3/2026.9.4 updater gives its rollback fingerprint a fixed budget of about 30 s and fails the swap when a large tree takes longer to hash. Three attempts (11:21, 11:46, 12:59) all failed the same way, and retrying the 9.4 updater doesn't help. The fix is to bypass the old updater for this one hop:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\scripts\update-openclaw-gateway.ps1 -Manual -TargetVersion 2026.11.10
```

`-Manual` refuses to start while another update run is active, takes the full `~/.openclaw` backup, stops `openclaw-gateway.service`, runs `npm install -g openclaw@<version> --allow-scripts=openclaw` with the gateway's own Node (`~/.openclaw/tools/node`), runs `openclaw doctor --lint` (read-only, so it doesn't apply `--fix` to the Glee-fully workspace), starts the service, and checks `openclaw gateway status --deep`. Use the normal updater again next time, and watch the first run. Whether the fix (PR #161774) shipped in 2026.11.x is not yet confirmed.

**Correction and outcome (13:27).** The "nothing changed" reading above was wrong. npm sets its own mtimes on package files, so a `-newer` check can't detect a partial swap. The three failed swaps had left the 2026.9.4 tree half-replaced (`dist/fs-safe-*.mjs` importing a missing `@openclaw/fs-safe/advanced`). The old process kept running from memory, and the damage only showed once the service was stopped, when every restart failed with `ERR_MODULE_NOT_FOUND` and systemd hit its start limit. That also means the 13:15 and 13:22 backups hold the broken package tree, although config, workspace and state in them are intact.

Two more script bugs surfaced. Passing a command to `wsl.exe` as an argument lets it re-parse the line, which lost quoting, `$HOME`, PATH and the service start. PowerShell also appends `\r\n` to piped text. The scripts now feed commands on stdin with a trailing `#` line. The Companion distro doesn't mount `C:` at `/mnt/c` and isn't reachable at `\\wsl.localhost\OpenClawGateway`, so backups stay in `~/openclaw-backups/`.

The recovery was `update-openclaw-gateway.ps1 -Manual -TargetVersion 2026.11.10`: `npm install -g` replaced 486 packages in 22 s, the CLI and service report **2026.11.10 (6ea542f)**, the service is `active`, and after a few minutes of offline SQLite maintenance at first boot the Dashboard came back on `127.0.0.1:18789`. GitHub: the shared agent account and `main` both show **Verified @OKHP3** via the fine-grained PAT `openclaw-gjs-laptop-system`, which expires 2027-02-23.

**Doctor repair, 13:48.** The first interactive `openclaw doctor --fix` session ended abruptly at the "Chat history" step (cause unknown; the Companion was quit before the second run). The second run completed: agent DB schema 42/42, state 40/40, credential store created, `TOOLS.md` merged into `AGENTS.md` (original archived), the obsolete Control UI asset cache removed, the gateway restarted and verified. `openclaw gateway status --deep` reports **Gateway version 2026.11.10, Connectivity ok, Listening 127.0.0.1:18789**. Doctor couldn't rewrite the systemd unit because it would discard the operator-set `Environment.TMPDIR`, so the unit was preserved as-is.

Follow-ups doctor raised, none applied yet:
- `heartbeat-main` automation (`1a1a4e52-95c7-4c79-ae7c-f8e88ad4f44e`) loses unscoped `automations` and `sessions_yield` access at its next run. Re-grant with `openclaw automations edit <id> --tools ...` or recreate it.
- Plaintext secrets in `openclaw.json`: `memory.search.remote.apiKey`, `gateway.auth.token`, `models.providers.lmstudio.apiKey`. Fix with `openclaw secrets configure`, then `openclaw secrets audit --check`, then `openclaw security audit --deep`.
- No successful OpenClaw backup is recorded. Run `openclaw backup create`, then consider `openclaw backup enable --repository <dir>`.
- "Remember across conversations" is on, but the Active Memory plugin is disabled. Enable `plugins.entries.active-memory` or turn the setting off.
- Saved `maxTokens` caps match the old onboarding defaults (Mistral 8192, Granite 4096). Remove them to get the new defaults, or keep them deliberately.
- The systemd unit is missing `Delegate=yes`/`DelegateSubgroup=gateway` (no cgroup isolation for agent exec). Host `TimeoutStopSec` for `user@1000` is 5 s, and doctor recommends 90 s or more.
- Repo drift, resolved 2026-11-25: the live workspace still runs OpenClaw's **default** `SOUL.md`/`AGENTS.md`, so Glee-fully's persona has never been deployed there, only its tool notes. Doctor merged a **stale** `TOOLS.md` (old `lfm2-24b` model, stray `<<<END>>>`) into the live `AGENTS.md`. Following the Larry precedent, the repo's Glee-fully `TOOLS.md` is folded into `AGENTS.md` section 9 "Tools and Connected Services", `TOOLS.md` is now a retirement stub, and the deploy command above copies only `SOUL.md` and `AGENTS.md`. `scripts/apply-gateway-followups.ps1` replaces the stale block in the live `AGENTS.md` with section 9. Deploying the full Glee-fully persona is still a separate, pending decision.

**Follow-ups closed, 2026-11-25, 14:41 to 15:32.** The process: `scripts/collect-gateway-followups.ps1` (read-only snapshot), then `scripts/apply-gateway-followups.ps1`, then `scripts/finish-gateway-followups.ps1`, then the secrets steps below by hand. Every item doctor raised is now resolved:

| # | Item | Outcome |
|---|---|---|
| 1 | `heartbeat-main` tool scope | Left as is on purpose. 11.10 narrows it to its own automation, which is enough for a scratch-checklist heartbeat. Open separately: it has never delivered ("owner delivery unavailable, no route"). |
| 2 | Plaintext secrets | `secrets audit --check`: **clean, plaintext=0, storeResidue=0**. Store entries `GATEWAY_AUTH_TOKEN`, `MEMORY_SEARCH_REMOTE_API_KEY`, `LMSTUDIO_API_KEY` (write-only, no allowed hosts). The gateway token value didn't change, so the Companion kept its connection. |
| 3 | Backup | `openclaw backup create --verify` archive in `~/openclaw-backups/` (2026-11-25T14-47). |
| 4 | Glee-fully tool notes | The live `AGENTS.md` carries repo section 9 (workspace git `6685aa2` and a follow-up commit); the stale `lfm2`/`<<<END>>>` block is removed. |
| 5 | Node runtime | Service runs **Node 24.22.1** (`ExecStart` and `tools/node` both point to `node-v24.22.1`). `node-v24.19.0` is kept for rollback. |
| 6 | Hardening and behavior | Active Memory enabled. `maxTokens` caps kept (Mistral 8192, Granite 4096). Unit now has `Delegate=yes`/`DelegateSubgroup=gateway`, and the redundant `TMPDIR` is removed. Host drop-in `/etc/systemd/system/user@1000.service.d/zz-openclaw-stop-timeout.conf` sets `TimeoutStopSec=330`. |

Lessons for reuse:
- `openclaw secrets configure` with source **store** only **links** a field to an existing entry. Create the entries first, piping each value from config so it never reaches the screen or history: `openclaw secrets store set NAME --kind secret --value-file -`. Store IDs must be `UPPER_SNAKE_CASE`. Don't pick **env** unless the service actually exports that variable.
- A plan that touches the state database (`files=2`, e.g. a provider key that also has an auth profile) fails with "state database is busy" while the gateway runs. Quit the Companion, `systemctl --user stop openclaw-gateway.service`, apply, then start. `secrets reload` only works while the gateway is running.
- The official installer (`install-cli.sh --version <v> --node-version 24.22.1`) installs Node beside the old runtime and refreshes the unit, but the refreshed unit kept the old Node binary. `openclaw gateway install --force --runtime-path ~/.openclaw/tools/node-v24.22.1/bin/node` finishes the switch.
- In `bash -l -s` scripts fed from PowerShell, avoid `exit` (a false exit 1 triggered an unnecessary rollback) and end the piped text with a `#` line, because PowerShell appends `\r\n`.

Status before the follow-ups (kept for history):
- `openclaw doctor --fix` is required. The `main` agent database is at schema 19 and needs 42, and "Client credential migration is incomplete or stale" blocks channel inspection. `--fix` also merges `TOOLS.md` into `AGENTS.md` in the Glee-fully workspace.
- The service runs Node 24.19.0, below the 24.22.1 security floor (eMudhra certificate incident, October 2026).
- `openclaw update status` reports that the systemd unit drifts from installer values (StartLimitBurst 10, StartLimitIntervalSec 300, Delegate yes, DelegateSubgroup gateway).

`gh` 2.105.0 was installed into the distro on 2026-11-25 with `scripts/install-gateway-gh.ps1`. The first run failed with "Unable to locate package gh" because a quiet `apt-get update` hid the cause. The script now prints apt output, shows `apt-cache policy gh`, and falls back to the official `.deb`.

The same log shows the `lmstudio` provider at `<MAC_TAILNET_IP>:1234` failing with `fetch failed`. While the Mac Studio's LM Studio is down, chat (and the built-in "Ask OpenClaw" diagnosis) falls back to the laptop model or stalls.

### GitHub connections need `gh` inside the distro (2026-11-25)

Dashboard > GitHub connections > **Continue with GitHub** failed with "GitHub CLI (`gh`) is required on the Gateway host." The gateway host is the `OpenClawGateway` WSL distro, so the Windows `gh` install doesn't count. Fix:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\scripts\install-gateway-gh.ps1
```

The script installs `gh` from GitHub's official apt repository as root and checks it from the `openclaw` user's PATH. It doesn't log in. Then go to Dashboard > GitHub connections > Connect GitHub > **For the system** > **Continue with GitHub**, enter the one-time code at github.com/login/device, and click **Verify**. The gateway writes its own private `gh` profile and doesn't touch any global `gh` login. Choose **For me** only when you want PR publishing under your personal account.

Choose the credential deliberately. System GitHub hands its token to every agent `gh` command, and the Discord exposure items under "Security decisions" are still open. A fine-grained PAT ("Use a PAT instead") limited to the OKHP3 repos is the safer default.

### Do not

- Don't use **Remove Local Gateway** or **Set up or reconfigure Local Gateway** to "update". The first deletes the distro and the Ollama install inside it, and the second re-runs provider setup.
- Don't ask the Companion chat agent to run the update. On 2026-11-25, Mistral Small 3.2 (with a Granite fallback partway through) printed tool calls as plain text instead of running them, and invented the command output, including a Windows `cmd` error that can't come from a Linux shell. Rule 7 above applies to command output as well as config.
- Don't rely on Claude's computer use for this step. Terminal and PowerShell windows are click-only for it, so a person has to start the script.

## Session Update (2026-09-26)

This supersedes the sections below wherever they conflict.

### Findings

| # | Finding | Evidence | Status |
|---|---|---|---|
| 1 | Tailscale is healthy end to end. Mac Studio `<MAC_HOST>` = `<MAC_TAILNET_IP>`, GJS-LAPTOP = `<LAPTOP_TAILNET_IP>`. MagicDNS resolves the short name. | Live HTTP 200 from GJS-LAPTOP to `<MAC_TAILNET_IP>` on 1234, 11434, 3000, 6333, 8888 | Working |
| 2 | Tailscale was never the Companion's problem. The Companion talks to its own gateway on loopback (`127.0.0.1:18789`); only the gateway's *model provider* URLs reach the Mac, and those still pointed at the LAN address `<MAC_LAN_IP>`, which works at home only. | Companion Config editor | Fixed by `ns-tailnet`, verified 2026-09-26 |
| 3 | The Companion Config editor shows a **stale snapshot**, not the live file. It displayed the pre-2026-09-23-evening state (LFM2 primary, Ministral utility, no fallback). The CLI showed the live config was already correct: Mistral primary, Granite fallback and utility. This stale snapshot is also why every editor save fails. | `openclaw config get agents.defaults` via `ns-tailnet`, 2026-09-26 | Rule: trust the CLI, never the editor |
| 4 | LM Studio renamed the LFM2 key to `liquid/lfm2-24b-a2b`; the stale `lfm2-24b-a2b-mlx` entry was still registered. Mistral Small 3.2 kept its key. | `GET <MAC_TAILNET_IP>:1234/v1/models` | LFM2 removed from the provider (it also fabricates tool results) |
| 5 | The Companion Config editor cannot save: every save returns "config changed since last load; re-run config.get and retry", even after Refresh or a page reload (see row 3). Use the CLI helpers. | Five attempts, 2026-09-26 | Open (Companion bug) |
| 6 | Companion "Local AI" (native llama-server on `127.0.0.1:18803`) is unavailable because the NVIDIA driver does not provide CUDA 13. A CUDA Toolkit is not needed, only a newer driver. | Local AI > See why | Needs an NVIDIA driver update (R580 branch or newer) |
| 7 | Asked through Companion chat to report `config.get`, Mistral Small 3.2 returned an invented config (a `llama2-uncensored` provider, a made-up hash) with no tool card. Never accept config state from model prose. | Companion chat | Rule |
| 8 | The Mac's own gateway (Larry) is loopback on 18789 **by design**: it is published over Tailscale Serve at `https://<host>.<tailnet>.ts.net` (`gateway.tailscale.mode=serve`, `gateway.bind=loopback`), which is how the iPhone and iPad pair with Full access. A plain HTTP check of `<MAC_TAILNET_IP>:18789` failing is expected. | `mac-studio-local-ai-workbench/docs/19-reference-stack-2026-09.md`, "Mobile pairing" | Working as designed |
| 9 | Larry's "LLM request failed (model not found, HTTP 404)" on `gpt-oss:20b` has the exact shape of Ollama's not-found error, and Ollama only accepts the exact tag `gpt-oss:20b` (`ollama/…`, `gpt-oss`, `gpt-oss:latest` all 404). On 2026-09-27 the Mac's Ollama lists `gpt-oss:20b` and `/api/show` succeeds, so the tag was missing at the time of the error, not now. Most likely cause: Ollama started before the `OKH-Local` volume mounted (empty model directory), the race `ollama-env.sh` exists to prevent. Unconfirmed. | Live checks from GJS-LAPTOP over Tailscale | Retest Larry; confirm with the Mac-side log check |
| 10 | Two gateways, one 36 GB Mac: the laptop agent's primary (Mistral Small 3.2 24B, LM Studio) and Larry's primary (`gpt-oss:20b`, Ollama) together sit at the Mac's roughly 28 GB GPU ceiling. The Mac's own memory-budget rule says not to run two 20B-class models at once. Whichever loads second can be refused. | `mac-studio-local-ai-workbench/docs/22-lm-studio-tuning-and-remote-access-2026-09.md` | Decision needed: converge both agents on one Mac model |

### Verified result (2026-09-26, `ns-tailnet` then `ns-gpu-tune`)

| Item | Before | After |
|---|---|---|
| `models.providers.lmstudio.baseUrl` | `http://<MAC_LAN_IP>:1234/v1` (LAN only) | `http://<MAC_TAILNET_IP>:1234/v1` (Tailscale) |
| `lmstudio` models | LFM2 (dead key), Mistral, Nomic | Mistral, Nomic |
| `memory.search.remote.baseUrl` | LAN address | Tailscale address (needs a gateway restart to apply) |
| Primary / fallback / utility | Mistral / Granite / Granite (already correct) | unchanged |
| Laptop Granite context | 16,384, 3.0 GB, 100% GPU | 32,768, 3.6 GB, 100% GPU |
| Ollama service | 16K, keep-alive 5m | 32K, keep-alive 30m, one model loaded at a time |

Leftover: `agents.defaults.models` still lists `ollama-local/ministral-3:8b` in its model allowlist. Harmless (the provider no longer offers it), remove when convenient.

The stray `[30;1R` ParserError after the run is a terminal cursor-position report echoed into the prompt, not a script error.

### Fix, from Windows PowerShell 7

```powershell
. "$env:USERPROFILE\OKH-Local\04_GitHub_Mirrors\infusing-a-soul\scripts\night-shift\night-shift.ps1"
ns-tailnet     # Mac primary over Tailscale, Granite fallback + utility on the laptop GPU (backs up openclaw.json first)
ns-gpu         # read-only: GPU seen in WSL, Ollama settings, and `ollama ps` (want 100% GPU)
ns-gpu-tune    # optional: 32K context on the laptop, 30 min keep-alive; re-registers the matching window
```

`ns-tailnet` stops before touching anything if LM Studio is not reachable over the tailnet from inside the distro. After `ns-gpu-tune`, run `ns-gpu`: if `ollama ps` shows anything below `100% GPU`, back off with `ns-gpu-tune 24576` or `ns-gpu-tune 16384`.

### Target routing

| Role | Model | Host | Path |
|---|---|---|---|
| Primary | Mistral Small 3.2 24B | Mac Studio | `http://<MAC_TAILNET_IP>:1234/v1` (Tailscale; works at home and away) |
| Fallback | Granite 4.1 3B | Laptop RTX 3050 | `http://127.0.0.1:11434/v1` inside the gateway distro |
| Utility (titles, progress notes) | Granite 4.1 3B | Laptop RTX 3050 | same |
| Embeddings | nomic-embed-text v1.5 | Mac Studio | Tailscale address, only if `memory.search.remote.baseUrl` exists |

### Why Ollama, not the Companion's Local AI, carries the laptop lane for now

Both would compete for the same 6 GB of VRAM. Ollama is installed, has verified tool calls with Granite, and needs no driver change. Update the NVIDIA driver anyway (it is the only Local AI blocker), then decide whether Local AI replaces Ollama. Run one or the other, not both.

## Session Update (2026-09-23 evening to 2026-09-24)

This supersedes parts of the 2026-09-23 section below. Where they conflict, this section wins.

### Current model and policy state

| Setting | Value | Changed from |
|---|---|---|
| `agents.defaults.model.primary` | `lmstudio/mistral-small-3.2-24b-instruct-2506-mlx` | `lmstudio/lfm2-24b-a2b-mlx` (fabricated tool results) |
| `agents.defaults.model.fallbacks` | `["ollama-local/granite4.1:3b"]` | none |
| `agents.defaults.utilityModel` | `ollama-local/granite4.1:3b` | unset |
| `models.providers.ollama-local` | `http://127.0.0.1:11434/v1`, `openai-completions`, model `granite4.1:3b` (16K context) | new |
| `tools.exec.mode` | `allowlist` | `ask` (blocks every tool in scheduled runs, openclaw/openclaw#138853) |

LFM2 and Mistral Small are both still registered under `lmstudio`. The Mac cannot hold both 24B models at once; LM Studio refuses the second with an insufficient-resources error.

### Laptop fallback model

- Ollama installed inside the `OpenClawGateway` distro (not Windows). Install needed `zstd` first.
- One model: `granite4.1:3b` (IBM, 2.1 GB). Direct tool calls verified on both `/v1/chat/completions` and `/api/chat`.
- Removed after testing: `ministral-3:8b` (half on CPU at 16K, ignored tools inside the agent) and `ministral-3:3b` (failed a one-word instruction check).
- systemd override at `/etc/systemd/system/ollama.service.d/override.conf`: `OLLAMA_CONTEXT_LENGTH=16384`, `OLLAMA_FLASH_ATTENTION=1`, `OLLAMA_KV_CACHE_TYPE=q8_0`, `OLLAMA_KEEP_ALIVE=5m`.
- Warning: Companion's "Remove Local Gateway" deletes the distro and this install with it.

### Night Shift

- Scheduled job `night-shift`: `0 1 * * *` America/Chicago, isolated session, `toolsAllow: read, write, edit`, delivery none.
- Procedure: `~/.openclaw/workspace/NIGHT-SHIFT.md`. Queue and results: `~/.openclaw/workspace/night-shift/` (the distro does not mount `C:`, so the queue lives inside the workspace).
- Operated from Windows with the helpers in `scripts/night-shift/` (`ns-add`, `ns-queue`, `ns-run`, `ns-status`, `ns-brief`, `ns-read`). Story: `docs/story/03-night-shift.md`.
- Smoke test 2026-09-24: passed in 83 seconds on Mistral Small 3.2. Result file written, queue line marked, brief written. Input size about 39K tokens, which exceeds the Granite fallback's 16K window.
- Laptop power: `powercfg /change standby-timeout-ac 0` so the gateway stays up overnight on AC.

### Built-in scheduled jobs found

| Job | Schedule | Tools | Planned change |
|---|---|---|---|
| `heartbeat-main` | every 30 minutes | default | slow to every 2 hours |
| `Memory Dreaming Promotion` | 03:00 daily | `*` | limit to file tools |
| `skill-collection-review-main` | weekly | includes `exec` | limit to file tools |

### Items from the 2026-09-23 section now resolved or changed

- `tools.exec.mode ask` is replaced by `allowlist` for the reason above.
- The Mistral fallback note is moot; Mistral is now primary.
- Workspace deployment of Glee-fully's SOUL.md and AGENTS.md is still pending; TOOLS.md still carries the stray `<<<END>>>` line.

## Session Update (2026-09-23)

Read this before the 2026-09-12 closeout below. It supersedes that section wherever they conflict.

### Outage root cause: Virtual Machine Platform

The Companion showed "Gateway connection failed / Transport error" with 452 consecutive refused connections to `ws://127.0.0.1:18789`. Starting the WSL gateway failed with `Wsl/Service/CreateInstance/CreateVm/HCS/HCS_E_SERVICE_NOT_AVAILABLE`, and the `vmcompute` service did not exist.

Cause: item 1 of the 2026-09-12 closeout disabled the `VirtualMachinePlatform` optional feature while removing standalone WSL. The Companion's own gateway distro (`OpenClawGateway`) is still WSL2 and needs that feature. The disable took effect at the next reboot, which was the KB5124010 install reboot at 2026-09-23 01:33. KB5124010 was the trigger, not the cause.

Fix, run by Jamie in admin PowerShell: `bcdedit /set hypervisorlaunchtype auto` and `dism /online /enable-feature /featurename:VirtualMachinePlatform /all /norestart`, then a reboot. Verified afterward: `vmcompute` RUNNING, VirtualMachinePlatform Enabled, `OpenClawGateway` Running (WSL 2), and TCP 18789 open.

Rule: never disable VirtualMachinePlatform on this host. The Companion's local gateway depends on it.

### Configuration applied through the Companion Config editor

Current `openclaw.json` evidence on 2026-09-23 showed only `gateway`, `plugins`, `meta`, and an empty `agents.entries.main`. The 2026-09-12 `memory.search.enabled=false` change and any other doctor-era edits were not present. The following was applied and saved, and the gateway reloaded and reconnected cleanly:

| Key | Value |
| --- | --- |
| `models.providers.lmstudio` | `baseUrl http://<MAC_LAN_IP>:1234/v1`, `api openai-completions`, placeholder apiKey `lmstudio`, models `lfm2-24b-a2b-mlx` (128K), `mistral-small-3.2-24b-instruct-2506-mlx` (131K), `text-embedding-nomic-embed-text-v1.5` |
| `agents.defaults.model` | `lmstudio/lfm2-24b-a2b-mlx` |
| `memory.search` | enabled, provider `lmstudio`, model `text-embedding-nomic-embed-text-v1.5`, remote baseUrl `http://<MAC_LAN_IP>:1234/v1`, fallback `none` (local-only, never silently falls back to OpenAI) |
| `tools.exec.mode` | `ask` (commands outside the safe list need owner approval) |

LM Studio at `<MAC_LAN_IP>:1234` was reachable from GJS-LAPTOP. Companion chat returned replies from the Mac Studio. Model provider blocker 1 below is resolved.

### Findings that need a decision

1. **LFM2-24B-A2B fabricates tool results.** Asked to run `sha256sum`, it once returned an invented hash with no tool call, and twice claimed an edit or cleanup that the tool cards show never happened. It does call tools sometimes, and the tool cards are accurate, so trust tool cards, not its prose. It is a weak brain for an agent that holds `exec`. This is why `tools.exec.mode` is now `ask`.
2. **The Mistral Small 3.2 fallback cannot load while LFM2 is resident.** LM Studio refused with "insufficient system resources" on the 36 GB Mac Studio. Only one roughly 24B model fits alongside the embedding model.
3. **`\\wsl.localhost\OpenClawGateway` is not accessible from Explorer** ("Attempt to access invalid address"). This is likely the same Plan9/virtiofs breakage recorded on 2026-09-12. Windows-side file copies into the gateway are blocked until that is fixed.

### Workspace deployment status

- Gateway workspace: `/home/openclaw/.openclaw/workspace` (git-tracked; OpenClaw defaults AGENTS.md, SOUL.md, IDENTITY.md, USER.md, DREAMS.md).
- `TOOLS.md`: written by the agent. Content matches the repo copy plus one stray trailing line `<<<END>>>` (1,988 bytes against 1,979 expected). Needs the last line removed.
- `SOUL.md` and `AGENTS.md`: **not deployed**. OpenClaw defaults are still active, so Glee-fully's voice is not live.

Deterministic deploy from a Windows PowerShell prompt, with the expected SHA-256 prefixes TOOLS `c5e03b8b05426b49` (Tailscale endpoints, 2026-09-27), SOUL `71992e07c6115596`, AGENTS `5af5d3a1bfe8ac27`:

```powershell
wsl -d OpenClawGateway -u openclaw -- bash -lc "cd ~/.openclaw/workspace && git -c user.name=okhp3 -c user.email=okhp3@localhost commit -qam 'snapshot before glee-fully soul' ; cp /mnt/c/Users/<you>/OKH-Local/04_GitHub_Mirrors/infusing-a-soul/souls/glee-fully/workspace/{SOUL,AGENTS}.md . && sed -i 's/<MAC_TAILNET_IP>/$env:OKH_MAC_TAILNET_IP/g' AGENTS.md && sha256sum SOUL.md AGENTS.md"
```

### Still open, owner action required

- Discord channel: no `channels` block exists in the current config. Adding it needs the bot token, which is owner-only.
- `commands.ownerAllowFrom`: needs Jamie's Discord user id once the channel exists.
- `gateway.auth.token` is still plaintext. Run `openclaw secrets configure`, then `openclaw secrets audit --check`.
- `openclaw security audit --deep` and `openclaw backup create` have still not been run.
- Ollama, Qdrant, and SearXNG reachability from inside the gateway distro is unverified.

## Thread Closeout (2026-09-12)

This update was produced during a 2026-09-12 session that began as a WSL troubleshooting request and ended in an architecture change. Read this section before touching anything else on this host.

**What changed since the 2026-08-02 verification:**

1. WSL2 is fully removed from GJS-LAPTOP. The `Ubuntu` distro was unregistered and uninstalled, the `Microsoft-Windows-Subsystem-Linux` and `VirtualMachinePlatform` optional features were disabled, and Appx/registry/file residue was cleared. There is no WSL-hosted gateway on this machine anymore, and this runbook no longer documents the old WSL-based operating path.
2. Glee-fully's gateway now runs as a native Windows service through **OpenClaw Windows Companion** (the "Hub" app), installed fresh from `docs.openclaw.ai/install`. This was a deliberate decision: OpenClaw had never actually been exercised end-to-end on this host, so rather than repair a broken WSL install, Jamie chose to remove WSL entirely and adopt the native Windows path.
3. During the Companion setup wizard, the only two gateway options offered were "Install a local gateway (WSL)" [recommended by the installer] or "Connect to an existing gateway." There is currently no true no-WSL local-gateway option in this build. Jamie was asked directly and chose **local gateway (WSL) anyway**, accepting that the installer provisions its own internal WSL layer even though the standalone WSL install was just removed. This is expected and not a regression: the Companion app manages that internal layer itself: it is not the same as the old manually-configured Ubuntu distro.
4. Gateway pairing succeeded. Diagnostics confirm **Connected, OpenClaw is connected to `ws://127.0.0.1:18789`** (loopback). Node mode is set to **Standard** tier with Canvas, Screen capture, TTS, STT, Device info, and System access active; Browser control, Camera, Location, Share, and Windows Ollama are inactive. Native Windows startup persistence is enabled through the Companion app itself, which resolves the original persistence blocker for good, there's no scheduled-task workaround to maintain anymore.
5. **Model provider routing to the Mac Studio is not yet configured, and this is the open item.** See "Current blockers" below.
6. `device_bash` (the direct shell bridge from Claude's side to this host) was broken for the entire 2026-09-12 session, root-caused to a September 8 Windows update breaking a Plan9/virtiofs mount. No shell commands could be run against this host from that channel; all work this session was either GUI computer-use through the Companion app, File Explorer, and WSL Settings, or done by Jamie directly at the keyboard.

## Current blockers

1. **Model provider is unconfigured — a clean slate, not a broken reference.** The overnight `add-model-provider` chat attempt errored, and the model tag `gpt-5.6-sol` shown in the Companion chat panel looked like an existing-but-broken provider reference. It wasn't. `openclaw config get agents` on 2026-09-12 (from a real shell, after `openclaw doctor` confirmed lingering was already enabled from the prior run, proving it's the same persistent environment) shows `agents.defaults` has no `model` key at all and `agents.entries.main` is an empty object. `openclaw config get models` confirms no provider is registered anywhere. This is a clean, unconfigured slate, not a broken existing reference to fix. `gpt-5.6-sol` was most likely a placeholder/fallback label the UI shows when nothing real is wired up.
2. **Mac Studio LAN reachability — likely improved on the Mac side, not yet re-verified from GJS-LAPTOP.** From the gateway's own WSL shell (`curl -v http://<MAC_LAN_IP>:1234/v1/models`), LM Studio's port 1234 came back **"Connection refused,"** not a timeout, from source `<WSL_IP>` (the WSL instance's own NAT address). Refused, rather than timed out, meant the packet reached the Mac Studio's network stack fine and nothing was listening on port 1234 — a Mac-side service state, not a WSL-networking or LAN-routing problem. Jamie opened a separate Claude session directly on the Mac Studio (`cse_01KXJjW1ADrndwxjPpBRgWo1`) to investigate that side, and per "Mac Studio Recovery — Completed 2026-09-12" below, LM Studio's "Serve on Local Network" toggle was found off and has since been enabled, with reachability confirmed by a live curl from off-host. **This has not yet been re-confirmed from GJS-LAPTOP itself** — re-run `curl -v http://<MAC_LAN_IP>:1234/v1/models` from the WSL shell before treating it as resolved and before attempting the `add-model-provider` config. Ollama (11434) and the Mac's own OpenClaw Gateway (18789) remain confirmed unreachable per that same section and still need Jamie's hands-on fix on the Mac; Qdrant (6333) and SearXNG (8888) are confirmed fixed on the Mac side but likewise unverified from GJS-LAPTOP specifically.
3. OpenClaw's security audit item from 2026-08-02 (browser/web tools enabled without a sandbox on a model that could serve untrusted input) has not been re-evaluated against the new native install. Treat it as still open until reviewed.

## Configuring a model provider on GJS-LAPTOP — step-by-step playbook

This is the concrete next step for blocker 1 above. Run all of this from a real terminal in the Companion app's internal WSL layer (Claude cannot type into terminals — this is Jamie's to run by hand, same as `openclaw doctor` above).

**1. Re-verify Mac Studio reachability from GJS-LAPTOP itself, not just from the Mac's own network path:**

```zsh
curl -v http://<MAC_LAN_IP>:1234/v1/models
```

Blocker 2 above left this unconfirmed from GJS-LAPTOP specifically. LM Studio's LAN exposure was fixed and verified from a separate network path on 2026-09-12/13 — this step just closes the loop from the actual client machine before spending time on model config. Expect an HTTP 200 with a JSON model list. A "Connection refused" here means something changed back on the Mac side; a timeout means a routing/firewall problem between the two machines that's new information, not yet documented anywhere.

**2. Confirm the model config is still a clean slate (it was as of 2026-09-12):**

```zsh
openclaw config get agents
openclaw config get models
```

Expect `agents.defaults` with no `model` key and `models` with no providers registered, per the "Current blockers" note above. If a provider now shows up here that nobody added, stop and figure out why before continuing — that would mean either Jamie already did this by hand, or something else configured it.

**3. Register LM Studio as a provider via `openclaw config set`, not through the chat-based `add-model-provider` skill.** The chat-based path is the normally-recommended, credential-free one, but it needs a working default model to run the agent turn that processes the request — the exact chicken-and-egg problem that produced the original `gpt-5.6-sol` error. CLI config first breaks that loop.

The exact config key paths for registering a provider are **not yet confirmed** by this runbook — `openclaw config get models` in step 2 shows the current (empty) shape, and `docs.openclaw.ai` or `openclaw config schema` (if that subcommand exists) should confirm the exact keys before typing anything blind. Based on the dot-path pattern already confirmed elsewhere in this config (`gateway.auth.token`, `commands.ownerAllowFrom`, `memory.search.enabled`), the shape is likely something close to:

```zsh
openclaw config set models.providers.lmstudio.type openai
openclaw config set models.providers.lmstudio.baseUrl http://<MAC_LAN_IP>:1234/v1
openclaw config set models.providers.lmstudio.apiKey lmstudio
```

`lmstudio` as the API key value is LM Studio's own documented placeholder for its local server, not a real secret — consistent with the original `add-model-provider` chat attempt from 2026-09-12, which used the same placeholder. Verify the actual key names against `openclaw config get models` output structure or the docs site before running these.

**4. Point a default agent at the new provider:**

```zsh
openclaw config set agents.defaults.model lmstudio:<model-id>
```

`<model-id>` should be whatever LM Studio reports as loaded in step 1's `/v1/models` response — likely one of the persona-relevant local models already documented in `mac-studio-local-ai-workbench`.

**5. Restart the gateway and verify:**

```zsh
openclaw doctor
```

then send a simple message in the Companion Chat tab. A response (not another "Agent error") confirms the provider is live.

**6. Once basic chat works, retry the richer `add-model-provider` skill from Chat if a second provider (Ollama, once its own LAN exposure is fixed) needs adding** — that path works fine once there's already a working default model to run it.

## `openclaw doctor` findings (2026-09-12)

Jamie ran `openclaw doctor` from a real terminal after waking up (Claude cannot type into terminals; this had to be done by hand). It runs inside the Companion app's internal WSL layer, per item 3 in Thread Closeout above. Findings, most actionable first:

| Finding | Detail | Action |
| --- | --- | --- |
| Plaintext secret in config | `openclaw.json` has a plaintext token at `gateway.auth.token`. Doctor does not print the value. | Run `openclaw secrets configure` or `openclaw secrets apply` to move it to a SecretRef, then confirm with `openclaw secrets audit --check`. This is the concrete instance of security-decision item 4 below. |
| No command owner configured | No account is set as the human operator allowed to run owner-only commands (`/diagnostics`, `/export-session`, `/export-trajectory`, `/config`) or approve dangerous actions. | Set `commands.ownerAllowFrom` to your channel user id, e.g. `openclaw config set commands.ownerAllowFrom '["telegram:123456789"]'`, then restart the gateway. Worth doing before broadening access past just you. |
| Systemd lingering | The internal WSL layer runs the gateway as a systemd user service. Without lingering, systemd can stop the user session (and kill the gateway) on logout or idle. | **Done.** Jamie answered Yes; doctor confirmed "Enabled systemd lingering for openclaw." Same class of fix as the old `WSL Boot` scheduled-task workaround, just inside the new internal layer. |
| 30 allowed skills unusable in this environment | Missing binaries/env vars/config for things like `github`, `gh-issues`, `obsidian`, `spotify-player`, `trello`, `1password`, `camsnap`. Doctor asked whether to disable them in config (default: No). | Left at **No**. They're inert either way; disabling now just means remembering to re-enable each one later if/when its credential gets configured. Revisit with `openclaw skills check --agent <id>` once any of these are actually wanted. |
| Not a git checkout | This OpenClaw install can't self-update via `git pull`. | Run `openclaw update` to update via npm/pnpm, then re-run doctor. |
| No successful backup recorded | No backup has ever completed. | Run `openclaw backup create` now; consider `openclaw backup enable --repository <dir>` for scheduled versioned backups. |
| Legacy Browser Relay Authentication enabled | `browser.extensionRelay.allowLegacyAuth=true`. | Update paired Chrome extensions / external CDP clients to Relay Auth v2, then set `allowLegacyAuth=false`. |
| Host desktop lab disabled | `desktop.host.enabled=false`. | Informational only, no action unless you want that feature. |
| GitHub project search is public-only | No `gateway.controlUi.github.token` or `GH_TOKEN`/`GITHUB_TOKEN` set. | Only matters if you want private-repo project search from the gateway. |

| Memory search has no API key | `memory.search.enabled` provider is `openai`, no `OPENAI_API_KEY` found. Semantic recall will not work without one. This is separate from the chat-completion model behind the `gpt-5.6-sol` error above; doctor does not appear to validate that path directly. | **Done.** Ran `openclaw config set memory.search.enabled false`. Jamie has ChatGPT Pro, not separate OpenAI API billing, and doesn't want to open that billing relationship just for this. Revisit later by pointing memory search at a local embedding model on the Mac Studio via LM Studio or Ollama instead of OpenAI, once that endpoint is reachable. |

Doctor completed cleanly after these. Its own recommendation to also run `openclaw security audit --deep` has not been done yet.

**Next step to actually unblock the model provider:** with LM Studio reachability re-confirmed from GJS-LAPTOP (see "Current blockers" item 2), register it as a model provider from a live shell (`openclaw@GJs-Laptop:~$`) via `openclaw config set models ...` pointed at `http://<MAC_LAN_IP>:1234/v1` with `apiKey: "lmstudio"` (LM Studio's own non-secret placeholder), rather than continuing to fight the Companion GUI's chat-based `add-model-provider` path.

**Operational note:** clicking "Run gateway doctor" from the Companion Diagnostics page more than once opens a new interactive terminal each time, and each one independently blocks on the same Yes/No prompts. Multiple stuck PowerShell windows asking the identical question is expected if doctor was launched more than once; answer one, then close the rest rather than answering each separately.

## Readiness check

Run the PowerShell checker from the repository root:

```powershell
.\scripts\check-asus-gateway-readiness.ps1
```

It was rewritten on 2026-09-12 for the native Companion-app architecture. It reports, without reading or printing secrets:

- Whether the OpenClaw Windows Companion process is running.
- Whether the gateway is listening on loopback port `18789`.
- Whether the Companion diagnostics log exists and was updated recently.
- Whether native startup persistence is registered (Run key, Startup folder, or a scheduled task).
- TCP reachability from Windows to the four documented Mac Studio services.

The script exits nonzero when any required check fails. It is a readiness check, not a repair tool. The Companion app's own **Diagnostics** page (Connected/Disconnected banner, "Run gateway doctor", "Create diagnostics bundle") is the other source of truth for gateway health, and is the better tool for digging into *why* a check failed.

## Mac Studio recovery status

The Mac Studio side of this runbook used to list four required services to verify. That verification pass has now been run — see "Mac Studio Recovery — Completed 2026-09-12" immediately below for the full before/after table, what was fixed, and what still needs Jamie. In short: LM Studio, Qdrant, and SearXNG are now confirmed reachable from off-host; Ollama and the Mac's own OpenClaw Gateway are still loopback-only and need a real terminal session on the Mac. Re-run `.\scripts\check-asus-gateway-readiness.ps1` from GJS-LAPTOP (or the manual `curl -v` checks in "Current blockers" above) to confirm the Windows side sees the same result before treating any of this as done end to end.

## Mac Studio Recovery — Completed 2026-09-12

An authorized operator (Claude, working directly on the Mac Studio via screen control, with Jamie's approval to execute needed changes) ran the recovery pass this section asks for. Verified end to end with live HTTP checks made from a separate network path to the Mac Studio's LAN address, not just from the Mac itself.

**Mac Studio's current LAN address: `<MAC_LAN_IP>`** (Wi-Fi network `<WIFI_NAME>`, subnet `255.255.255.0`, router `<ROUTER_IP>`). This is almost certainly what had drifted and broken Glee-fully's old `mac-studio.local` / cached-IP assumptions — confirm `mac-studio.local` still resolves correctly from GJS-LAPTOP, and if not, use the raw IP above until mDNS is confirmed reliable on the home network.

| Service | Port | Result before | Fix applied | Result after (verified by live curl from off-host) |
| --- | ---: | --- | --- | --- |
| LM Studio | 1234 | Bound to `127.0.0.1` only ("Serve on Local Network" was OFF) | Enabled Serve on Local Network in LM Studio's server settings | Reachable at `http://<MAC_LAN_IP>:1234` — HTTP 200 |
| Open WebUI | 3000 | Docker port binding was `127.0.0.1:3000->8080` (explicit loopback-only bind) | Recreated the `open-webui` container from the same image (`ghcr.io/open-webui/open-webui:v0.11.0`) and the same named volume (`open-webui:/app/backend/data`, so all data/users/chats persisted), this time with an all-interfaces port publish | Reachable at `http://<MAC_LAN_IP>:3000` — HTTP 200 |
| Ollama | 11434 | Bound to `127.0.0.1` only | **Fixed by Jamie, 2026-09-13**, via `launchctl setenv OLLAMA_HOST "0.0.0.0"` + `brew services restart ollama` run directly in Terminal. See "Ollama LAN exposure" below for a follow-up item this surfaced. | Reachable at `http://<MAC_LAN_IP>:11434` — HTTP 200 |
| Qdrant | 6333 (+6334 gRPC) | Docker port binding was `127.0.0.1` only on both ports. **Also found and fixed a stale bind mount**: the running container's storage bind pointed at `/Volumes/DKH-Local/07_Local_LLMs/qdrant`, a path that no longer exists on this Mac (the drive is now named `OKH-Local`). The container had been running since before the rename and never lost its open file handle, so this was invisible until a restart was attempted. | Recreated the container against the correct current path `/Volumes/OKH-Local/07_Local_LLMs/qdrant` (same data — collections and raft state — confirmed intact), with all-interfaces port publish on 6333 and 6334 | Reachable at `http://<MAC_LAN_IP>:6333` — HTTP 200 |
| SearXNG | 8888 | Docker port binding was `127.0.0.1:8888->8080` | Recreated the `searxng` container from the same image with the same two host bind mounts (`~/searxng/config`, `~/searxng/data`), all-interfaces port publish | Reachable at `http://<MAC_LAN_IP>:8888` — HTTP 200 |
| OpenClaw Gateway | 18789 | Not checked in the 2026-08-02 or earlier 2026-09-12 passes | Investigated but **not fixed — needs Jamie**. See "OpenClaw Gateway LAN exposure" below. | Still unreachable — HTTP connect failure from off-host, despite the Control UI's own "Gateway Host" card cosmetically showing `<MAC_LAN_IP>:18789` (that field is just the host's self-reported LAN address for display, not proof the gateway is listening on it) |

### Ollama LAN exposure — fixed 2026-09-13

Ollama on this Mac was installed and is managed through `brew services` (per `mac-studio-local-ai-workbench/mac-studio-setup/LOCAL_WORKBENCH_STATUS.md`), with no Ollama.app / menu-bar presence to toggle network exposure from a GUI, and no terminal-typing access available to the automation that did the rest of this pass. Ollama defaults to binding `127.0.0.1:11434` unless `OLLAMA_HOST` says otherwise. From a real Terminal on the Mac Studio:

```zsh
launchctl setenv OLLAMA_HOST "0.0.0.0"
brew services restart ollama
```

Then re-verify with `curl http://<MAC_LAN_IP>:11434/api/tags` from another machine on the home network. If `launchctl setenv` doesn't survive a reboot in practice, the more durable fix is adding `Environment="OLLAMA_HOST=0.0.0.0"` to the Homebrew-managed launchd plist for the ollama service (`brew services info ollama --json` will show its plist path) and restarting the service.

**Update 2026-09-13:** Jamie ran the two commands above directly in Terminal on the Mac Studio. Both succeeded (`Successfully stopped ollama` / `Successfully started ollama`), and a live off-host curl confirms `http://<MAC_LAN_IP>:11434/api/tags` now returns HTTP 200 — Ollama is reachable on the LAN.

**Follow-up — resolved 2026-09-13:** confirmed exactly as suspected. `launchctl getenv OLLAMA_MODELS` came back empty right after the `OLLAMA_HOST` fix, and `ollama list` showed zero models — the `brew services` launchd daemon wasn't inheriting `OLLAMA_MODELS` the way a Terminal session does. Fix: `launchctl setenv OLLAMA_MODELS "/Volumes/OKH-Local/07_Local_LLMs/ollama/models"` followed by another `brew services restart ollama`. `ollama list` now shows all 10 models (ministral-3:8b, command-r7b, llama3.2:3b, nomic-embed-text, llama3.1:8b, mistral-small3.1:24b, codestral:22b, gemma3:27b, gemma3:12b, phi4:14b), and a live off-host curl to `http://<MAC_LAN_IP>:11434/api/tags` confirms the full model list is visible on the LAN, not just locally. Ollama is fully resolved — reachable and populated.

### OpenClaw Gateway LAN exposure — needs Jamie

This is the important one for the SHOAL ("local AI server for Windows/iPhone/iPad") goal: the Mac Studio's own OpenClaw Gateway is listening on `127.0.0.1:18789` only, confirmed by a failed connection from off-host while every other service above succeeded. OpenClaw Control's own Gateway settings page (Connections → Gateway) only exposes the *client-side* connect target (`ws://127.0.0.1:18789`, i.e. where this Control UI itself connects to, since it runs on the same Mac) — it has no visible toggle for the gateway's own listen/bind address. That setting most likely lives in the gateway's own config (`openclaw.json` or equivalent, referenced elsewhere in this repo's security-decisions list) as something like a `gateway.host` / `gateway.bindHost` key, or an environment variable read at gateway startup. This needs Jamie (or a session with real terminal access to the Mac Studio) to locate that key, set it to `0.0.0.0`, and restart the gateway — then re-verify with a WebSocket/HTTP check against `<MAC_LAN_IP>:18789` from another device on the home network.

#### Locate-and-fix playbook (run in a real Terminal on the Mac Studio)

This is the same class of problem Ollama had, one layer deeper: nothing in the GUI exposes the setting, so this is a locate-then-fix job rather than a single command. Six steps:

**1. Try the OpenClaw CLI first.** It is already used elsewhere in this project for `config get`, `doctor`, and `secrets` — try it before touching any file directly:

```zsh
openclaw config list
openclaw config get gateway
```

If that reports a `gateway.host` / `gateway.bindHost` / `gateway.listen` key (name TBD until this is actually run), the fast path is:

```zsh
openclaw config set gateway.host 0.0.0.0
```

(swap in whatever key name `config get gateway` actually reports)

**2. If the CLI doesn't expose it, find the raw config file.** `~/.openclaw/` is the confirmed convention — it's the deployment target for GJS-LAPTOP's workspace files and a folder that also exists on this Mac. `openclaw.json` is confirmed to hold a `gateway.auth.token` key on the Windows side (see the plaintext-secret item elsewhere in this runbook), so the Mac's own copy almost certainly has a parallel `gateway.*` block:

```zsh
find ~/.openclaw -maxdepth 4 -type f \( -iname "*.json" -o -iname "*.yaml" -o -iname "*.yml" -o -iname "*.toml" \) 2>/dev/null
find ~/Library/Application\ Support -maxdepth 2 -iname "*openclaw*" 2>/dev/null
```

**3. Grep whatever config file step 2 finds, for the bind setting:**

```zsh
grep -n "gateway" ~/.openclaw/openclaw.json
grep -in "host\|bind\|listen\|18789\|127.0.0.1\|0.0.0.0" ~/.openclaw/openclaw.json
```

(adjust the path once step 2 confirms where the real file lives)

**4. Confirm how the gateway process is managed, so you know how to restart it after the edit:**

```zsh
ps aux | grep -i openclaw
launchctl list | grep -i openclaw
brew services list | grep -i openclaw
```

This tells you whether the gateway is a child process of the OpenClaw Control app itself (most likely, since Control is Electron/PWA-based) versus a standalone `brew services` or `launchd` daemon the way Ollama is.

**5. Make the edit and restart:**
- CLI-settable key: `openclaw config set <key> 0.0.0.0`, then quit and reopen OpenClaw Control (or `openclaw gateway restart` if that subcommand exists).
- Raw file edit: back up first (`cp openclaw.json openclaw.json.bak`), edit the value with a script rather than by hand to avoid breaking JSON formatting, then restart per whatever step 4 revealed.

**6. Verify from off the Mac:**

```zsh
curl -v --max-time 5 http://<MAC_LAN_IP>:18789
```

Any response, even an error page or a WebSocket-upgrade rejection, beats a connection failure. HTTP `000` / connection refused still means loopback-only.

Also worth noting while in there: Devices (OpenClaw Control → Devices) currently lists only this Mac Studio itself and its own `openclaw-control-ui` — no Windows, iPhone, or iPad device has been paired to this gateway yet. Once the bind address is fixed, GJS-LAPTOP (or a phone/tablet OpenClaw client) still needs to actually pair to it — that's a separate, deliberate step on each client device, not something that follows automatically from the gateway being reachable.

### Architecture note for the Windows side

Per this runbook's own "Thread Closeout (2026-09-12)" section above: GJS-LAPTOP's OpenClaw Companion runs its **own** local gateway (`ws://127.0.0.1:18789`, internal to the Companion app's managed WSL layer) — it is not, today, a client of this Mac Studio's gateway. That means the fastest path to "Glee-fully talks to the Mac's models" is almost certainly **not** pairing GJS-LAPTOP to the Mac's Gateway at all, but adding LM Studio (and/or Ollama, once its LAN exposure is fixed) as a model provider inside GJS-LAPTOP's own OpenClaw, pointed at `http://<MAC_LAN_IP>:1234/v1` (LM Studio) — exactly the `add-model-provider` attempt blocker 1 already describes, which is a Windows-side problem (broken `gpt-5.6-sol` model reference blocking the agent chat) unrelated to anything fixed in this update. The Mac-side reachability blocker that attempt was waiting on is now cleared for LM Studio; Ollama needs the fix above first if Glee-fully is meant to use it too.

If the actual intent is closer to the SHOAL vision — one shared Mac-hosted OpenClaw Gateway that GJS-LAPTOP, an iPhone, and an iPad all pair into as clients, rather than each device running its own local OpenClaw — then the Gateway LAN exposure fix above is the blocking item, and device pairing from each client is the step after that.

## Security decisions before broadening access

The active configuration needs owner-approved remediation before the Discord bot serves anyone beyond its trusted owner. Re-verify each of these against the new native install; only item 4 has been confirmed since 2026-08-02, via `openclaw doctor` on 2026-09-12 (see the findings table above):

1. Enable OpenClaw sandboxing for the 24B model, or deny browser and web tool groups for that model.
2. Disable `gateway.controlUi.allowInsecureAuth` unless there is a current, documented debugging need.
3. Restrict the OpenClaw state directory to the account that runs the gateway.
4. **Confirmed 2026-09-12:** `openclaw.json` has a plaintext secret at `gateway.auth.token`. Migrate it (and any other plaintext provider keys) into OpenClaw's secret store with `openclaw secrets configure` / `openclaw secrets apply`, then verify with `openclaw secrets audit --check`.
5. Pin non-bundled plugin versions and set an explicit `plugins.allow` list.
6. **New from doctor:** set a command owner (`commands.ownerAllowFrom`) before broadening access past Jamie.
7. **New from doctor:** move off Legacy Browser Relay Authentication (`browser.extensionRelay.allowLegacyAuth=false` once clients support v2).

These are intentional configuration decisions because they can alter model capabilities and deployment behavior. They are not applied automatically.

## Status vocabulary

Use these labels consistently in future repository and Notion updates:

- `authored`: persona workspace artifacts are complete and versioned.
- `runtime unverified`: the deployment is documented but lacks a dated successful host and dependency check.
- `active`: the gateway, primary model endpoint, and authorized channel smoke test all passed on the same dated check.

The verified status on 2026-09-12 is: `authored / runtime unverified`. The gateway itself is confirmed reachable for the first time on this host (an improvement over 2026-08-02, where it depended on a since-removed WSL workaround). Three of the four Mac Studio services (LM Studio, Qdrant, SearXNG) are now confirmed reachable from off-host, though not yet re-checked specifically from GJS-LAPTOP; Ollama and the Mac's own OpenClaw Gateway remain loopback-only. The primary model endpoint is still unconfigured on the Windows side and the end-to-end channel smoke test remains unverified.

## Cross-repo program tracker

A standing readiness/blocker tracker across all three SHOAL repos (this one, mac-studio-local-ai-workbench, shoal-ai-server) lives at `shoal-ai-server/docs/program-status.md`. Check it first in a new thread before re-deriving status from scratch.
