# Authorization and release-policy validation

The full offline pipeline passes **299 JavaScript/Python checks** (233 JavaScript and 66 Python), plus **166 Lua entry-point cases**. The same Lua cases also pass from the extracted script package: **465 distinct cases**, with packaged repetitions counted separately and no skipped cases. Both automatic mock demos complete with zero resources. No game or runner is loaded.

The added checks reject profile/user claims as authorization, deny online/unknown/transitioning/revoked states before input consumption or new effects, test revocation between dispatches and permit only supported owned cleanup. Package tests reject missing attribution/notices, extra binaries/archives, traversal, links, changed content and forged manifests. Both deterministic profiles include `LICENSE`, `NOTICE.md` and per-file `PACKAGE_MANIFEST.json`; exact file inventories and licenses are reviewed under `distribution/`.

Reproduce with `python3 tools/vicehook_sdk.py all --lua /path/to/lua --output /path/to/fresh-gameplay.zip`, then `python3 tools/package.py --output /path/to/fresh-source.zip`. Verify each with `tools/release_policy.py` using `--profile lua` or `--profile source`. The production authorizer remains absent and the target profile disabled; these are offline checks, not runtime validation. See [release policy](../docs/RELEASE_POLICY.md) and [legacy artifact review](../docs/RELEASE_AUDIT.md).

Earlier evidence below is historical.

# Civilian agency validation (0.5.0)

The full offline pipeline passes **275 JavaScript/Python checks** (222 JavaScript and 53 Python), plus **154 Lua entry-point cases**. The same 154 Lua cases are repeated from the extracted package. That is **429 distinct cases**, with packaged repetitions reported separately. No cases are skipped.

The reaction addition covers exact 0%/100% probabilities, defaults of 30% witnessed / 60% direct-victim hostility, matching UTF-8 seeded vectors and 10,000-actor frequencies, one roll across witness/contact escalation, no repeated hostile dispatch, active/unknown task vetoes, mission and police separation, capability refusal, crowd caps, distinct alternatives, uncertain starts, finite watchdog expiry, cancellation and preserving another owner's replacement. New synthetic staging cases cover migrating the 0.4 script layout and refusing a foreign reaction module.

`python3 tools/vicehook_sdk.py all --lua /path/to/lua --output /path/to/fresh-gameplay.zip` runs the complete checks and mock demo through the same main.lua entry point. The demo includes one scoped hostile reaction and finishes with zero resources. Native hostility/fleeing capability remains disabled in the distributed profile; none of these results establishes live game compatibility. See [the reaction guide](../docs/NPC_REACTIONS.md) for the exact integration boundary.

Earlier validation below is historical.

# Current Lua gameplay validation (0.4.0)

The full offline pipeline passes **233 JavaScript/Python checks** (182 gameplay/input/presentation and 51 installation checks), plus **135 Lua entry-point cases**. The same 135 Lua cases are repeated from the extracted script package. This is **368 distinct test cases**; packaged repetitions are reported separately. No cases are skipped. The uniform-duration case tests every one of the 2,501 millisecond buckets, and a separate stress case runs 2,000 mixed frames.

The actual `main.lua` entry point runs in an original restricted fake SDK using stock Lua 5.4.7. Both the full automatic demo and synthetic installation/staged-entrypoint/uninstall workflow exercise that entry point. The demo reaches start/loop/end, three finite file-audio phases, deduplicated recording/caption fallback, one wanted increase, and zero remaining resources. No real SDK DLL, game, runner, native assets, Windows renderer or controller hardware is exercised.

Cases include protected/unknown states, exact SDK/API/language checks before profile loading, key consumption failures, controller ordering and reconnects, all duration buckets, asset loading and handoff races, actor reuse, interrupted clips at phase deadlines, stale NPCs, wanted monotonicity, optional-call failures, contact visibility/normal/distance/identity/ownership checks, finite budgets, partial cleanup failures and retry, and unload/export ownership. Python staging checks additionally cover migration from the old owned readiness layout, new-path collisions, rollback, edits, traversal, links and user-data preservation.

Reproduce with `python3 tools/vicehook_sdk.py all --lua /path/to/lua --output /path/to/fresh-gameplay.zip`. The build also checks that the shipped profile stays disabled. Generated logs and machine-specific reports remain ignored. CI runs the same pipeline, creates a clearly experimental script artifact, and never installs or executes a game. A passing job establishes offline behavior only. See [the gameplay guide](../docs/LUA_GAMEPLAY.md) for exact SDK evidence and remaining target integration work.

Earlier evidence below is historical; the missing JavaScript bridge no longer blocks the new, original Lua implementation.

# Validation evidence

## SDK-readiness addition (2026-12-23)

The full v0.3 offline pipeline passes **228 core/installer tests** (182 JavaScript and 46 Python) plus **41 Lua SDK-entrypoint cases**. The same 41 Lua cases are rerun against the extracted scripts-only artifact. This is 269 distinct test cases, with the packaged-entrypoint repetition reported separately. No tests were skipped.

The checked interface is ViceHook **0.16.0**, public commit `b0992801087c635fb814ad86db1603e0095e791e`, Lua API **2**. The offline interpreter is stock Lua **5.4.7**, built from checksum-pinned official source. No ViceHook, menu, runner or game binary is loaded or distributed. There is no JavaScript core bridge in the Lua host and gameplay stays disabled.

Reproduce with `python3 tools/vicehook_sdk.py all --lua /path/to/lua --output /path/to/fresh-readiness.zip`. The exact `main.lua` loaded by the documented script layout is exercised in an original restricted fake SDK. Synthetic install tests include the README CLI sequence, spaces in paths, refusal of real deployment, foreign files/receipts, links, edited files, rollback, and user-data preservation. See the [SDK report](../adapters/vicehook016/README.md) for the unsupported capabilities and scope limits.

CI automates the same source bootstrap and pipeline on a review branch. A passing job proves offline checks, not native ABI/Windows/game compatibility. Generated reports remain ignored.

## Portable-core baseline

Run `python3 tools/validate.py` from the project root to regenerate this folder's logs and `results.json`. No network access or game files are required.

Generated logs and the machine-specific JSON report are intentionally excluded from version control. This repository publishes original source, tests, and these reproduction instructions.

Last offline validation on 2026-12-22: **214 tests passed** (182 gameplay/input/presentation and 32 installer), with zero failures or skipped tests. Both synthetic demos and unsupported-production-install refusal also passed. Environment: Linux x86_64, Node.js v24.22.3, Python 3.12.14. No game/runtime integration was exercised.

The report records gameplay/input/presentation tests, mock-folder installation tests, diagnostic demos, and safe refusal of unsupported production installation. Gameplay tests include 2,000 deterministic mixed frames, lifecycle fault injection, witness deduplication, distance/visibility checks, and existing wanted ratings. Input tests cover configurable keyboard/controller controls, chord ordering, no held/release activation, reconnect/context changes, safe input consumption, and core integration. Presentation tests cover all 2,501 duration buckets, single sampling, staged animation/audio ordering, stale/protected/hidden contact rejection, budgets, finite watchdog lifetimes, wetness ownership, deduplicated contact reactions, and partial failures. Installer tests cover scoped discovery, no overwrites, edits, ownership, traversal, links, stale plans, and rollback after injected I/O failures.

Tests were executed on Linux using the Node/Python versions recorded in the report. Windows/macOS execution, native animation/effect appearance, voice playback, and all real game/runtime integration remain untested. A Windows reparse-point check is exercised through a platform-data fixture, not an actual Windows runtime.

`PACKAGE_MANIFEST.json` now records each approved file's digest, size, license and origin. The package verifier compares these bytes against the trusted producing checkout. Digests are integrity checks, not signatures, vendor authorization or evidence of runtime compatibility. The historical counts above predate the release-policy and authorization checks; run the validation entry point for current results.

> **Legal:** Independently developed, unofficial mod for authorized offline single-player use only. Original project code is [MIT-licensed](../LICENSE). ViceHook is a separately installed prerequisite; no game files, proprietary assets, loaders or circumvention tools are distributed. Rockstar Games and Take-Two retain their respective rights; no affiliation or endorsement. See [NOTICE.md](../NOTICE.md) for third-party attribution.
