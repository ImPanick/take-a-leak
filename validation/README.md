# Validation evidence

Run `python3 tools/validate.py` from the project root to regenerate this folder's logs and `results.json`. No network access or game files are required.

Generated logs and the machine-specific JSON report are intentionally excluded from version control. This repository publishes original source, tests, and these reproduction instructions.

Last offline validation on 2026-12-22: **214 tests passed** (182 gameplay/input/presentation and 32 installer), with zero failures or skipped tests. Both synthetic demos and unsupported-production-install refusal also passed. Environment: Linux x86_64, Node.js v24.22.3, Python 3.12.14. No game/runtime integration was exercised.

The report records gameplay/input/presentation tests, mock-folder installation tests, diagnostic demos, and safe refusal of unsupported production installation. Gameplay tests include 2,000 deterministic mixed frames, lifecycle fault injection, witness deduplication, distance/visibility checks, and existing wanted ratings. Input tests cover configurable keyboard/controller controls, chord ordering, no held/release activation, reconnect/context changes, safe input consumption, and core integration. Presentation tests cover all 2,501 duration buckets, single sampling, staged animation/audio ordering, stale/protected/hidden contact rejection, budgets, finite watchdog lifetimes, wetness ownership, deduplicated contact reactions, and partial failures. Installer tests cover scoped discovery, no overwrites, edits, ownership, traversal, links, stale plans, and rollback after injected I/O failures.

Tests were executed on Linux using the Node/Python versions recorded in the report. Windows/macOS execution, native animation/effect appearance, voice playback, and all real game/runtime integration remain untested. A Windows reparse-point check is exercised through a platform-data fixture, not an actual Windows runtime.

`MANIFEST.sha256` in the ZIP records the bytes of packaged files for integrity checking. Its checksums are not a signature, vendor authorization, or evidence of runtime compatibility.
