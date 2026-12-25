# Authorization and release-policy validation

The portable entry-point pipeline passes **238 checks** (193 JavaScript and 45 Python), with no failures or skipped cases. Both automatic mock demos and unsupported-install refusal pass. No game or runner is loaded.

New cases reject self-declared authorization, online/unknown/transitioning/revoked host state and unsafe effect dispatch; cleanup waits for positive permission. Package checks enforce exact reviewed files, required notices/attribution and per-file manifests, and reject extra binaries, traversal, links and tampering. Run `python3 tools/validate.py`, then `python3 tools/package.py --output /path/to/fresh-source.zip` and `python3 tools/release_policy.py /path/to/fresh-source.zip --profile source`.

See [release policy](../docs/RELEASE_POLICY.md) and [legacy artifact review](../docs/RELEASE_AUDIT.md). Production authorizers remain unapproved. Earlier evidence below is historical.

# Validation evidence

Run `python3 tools/validate.py` from the project root to regenerate this folder's logs and `results.json`. No network access or game files are required.

Generated logs and the machine-specific JSON report are intentionally excluded from version control. This repository publishes original source, tests, and these reproduction instructions.

Last offline validation on 2026-12-22: **214 tests passed** (182 gameplay/input/presentation and 32 installer), with zero failures or skipped tests. Both synthetic demos and unsupported-production-install refusal also passed. Environment: Linux x86_64, Node.js v24.22.3, Python 3.12.14. No game/runtime integration was exercised.

The report records gameplay/input/presentation tests, mock-folder installation tests, diagnostic demos, and safe refusal of unsupported production installation. Gameplay tests include 2,000 deterministic mixed frames, lifecycle fault injection, witness deduplication, distance/visibility checks, and existing wanted ratings. Input tests cover configurable keyboard/controller controls, chord ordering, no held/release activation, reconnect/context changes, safe input consumption, and core integration. Presentation tests cover all 2,501 duration buckets, single sampling, staged animation/audio ordering, stale/protected/hidden contact rejection, budgets, finite watchdog lifetimes, wetness ownership, deduplicated contact reactions, and partial failures. Installer tests cover scoped discovery, no overwrites, edits, ownership, traversal, links, stale plans, and rollback after injected I/O failures.

Tests were executed on Linux using the Node/Python versions recorded in the report. Windows/macOS execution, native animation/effect appearance, voice playback, and all real game/runtime integration remain untested. A Windows reparse-point check is exercised through a platform-data fixture, not an actual Windows runtime.

`PACKAGE_MANIFEST.json` now records each approved file's digest, size, license and origin. The package verifier compares these bytes against the trusted producing checkout. Digests are integrity checks, not signatures, vendor authorization or evidence of runtime compatibility. The historical counts above predate the release-policy and authorization checks; run the validation entry point for current results.

> **Legal:** Independently developed, unofficial mod for authorized offline single-player use only. Original project code is [MIT-licensed](../LICENSE). ViceHook is a separately installed prerequisite; no game files, proprietary assets, loaders or circumvention tools are distributed. Rockstar Games and Take-Two retain their respective rights; no affiliation or endorsement. See [NOTICE.md](../NOTICE.md) for third-party attribution.
