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

`MANIFEST.sha256` in the ZIP records the bytes of packaged files for integrity checking. Its checksums are not a signature, vendor authorization, or evidence of runtime compatibility.
