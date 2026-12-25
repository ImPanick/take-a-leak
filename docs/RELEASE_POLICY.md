# Permanent contribution and release guardrails

These requirements apply to every branch, contribution, source package, CI artifact and future compiled release. Preserve the gameplay vision and modular implementation; gate unsupported unsafe operations rather than deleting portable gameplay or authored offline demos.

## Scope and provenance

- Develop original code, artwork and authorized media for independently developed, unofficial offline single-player use. Keep repository names and ImPanick attribution. The original-project MIT license remains unmodified; these project contribution/release rules do not relicense third-party material or add terms to MIT.
- Do not accept or distribute Rockstar/proprietary code or assets, game binaries, leaked content, runtime loaders, DRM bypasses, anti-cheat circumvention tools or online features. Do not inspect proprietary installs or reverse engineer to fill a missing mapping.
- Review inbound contributions and provenance before approval. Record origin, author/rightsholder, license, derivation, changes and distribution obligations in the license inventory. Reject unexplained binary blobs, generated native catalogues, copied game resources and unverifiable asset claims.
- ViceHook and other runtimes are external prerequisites, never bundled components. Use documented public interfaces only; no guessed native identifiers, private layouts or protection workarounds. Required SDK/NativeDB credits are scoped in `NOTICE.md`. Any actual SDK-derived source/compiled output must carry its applicable original notices and attribution with the artifact.

## Execution boundary

Before input consumption, gameplay-native calls, animation, effects, audio or NPC changes, require an approved live host authorizer that reports authorized offline story-mode and a matching world/session generation. Check again at dispatch; fail closed on online, unknown, missing/revoked capability and world transition. A user confirmation, profile checkbox, configuration value, filename or DLL version is not proof.

No production authorizer is approved in this repository. The documented ViceHook 0.16 interface does not establish the required authorization facts, and 0.31 documentation is not a substitute. Production SDK effects remain gated even if a profile is manually enabled. Authored mocks use an isolated test authority and do not load a game; they retain the complete gameplay implementation. Their test authority is not shipped in the Lua artifact. A future production authorizer needs public documentation, provenance and negative/transition tests before approval.

On loss, issue no new gameplay effects. Clean up only owned resources when the approved host says cleanup is safe for the original scope; otherwise retain cleanup state, block new sessions and rely on required finite native/provider lifetimes. Never clear arbitrary tasks or overwrite another owner's replacement. Treat this as an integration boundary and code-review policy, not cryptographic proof of ownership or a sandbox against someone modifying the source.

## Packaging and CI

- `distribution/allowlist.json` is the reviewed, exact inventory. Package only its approved paths and origins; never recursively sweep the workspace, ignored reports, private notes or caches. Changes to the allowlist and license inventory require review.
- Every package contains `LICENSE`, `NOTICE.md` and a deterministic per-file digest/license manifest. Sort paths and fix ZIP metadata. Reject missing/extra/duplicate/traversal paths, links, unexpected nested archives, missing notices and content mismatches against the trusted checkout.
- Standalone runtime/loader and game/proprietary/leaked file classes are forbidden. Current profiles contain original source/docs/art only. A future project-owned plugin binary is not automatically a forbidden loader: it needs its own explicit approved path, provenance/license entry, build evidence and applicable notices before a verifier accepts it. No such binary is approved today.
- CI runs offline entry-point and negative authorization tests, builds from the allowlist, verifies the exact output and uploads only audited archives. Audit the actual downloaded CI wrapper and nested ZIP too. Do not claim in-game/ABI validation from mocks or packaging checks.
- Do not delete older downloadable artifacts without approval. Older Take a Leak CI ZIPs lacked `NOTICE.md`; inventory them as legacy evidence, not as compliant current packages. Runtime absence does not cure a missing-notice gap.

## Status and legal limits

Keep the README short with its banner, placards and four headings; put developer detail here. Do not claim a playable release, verified runner, native identifiers or live testing that has not occurred. Record residual uncertainties and third-party rights accurately. No obvious direct redistribution found in a scoped review establishes neither immunity from claims nor a grant of Rockstar/Take-Two rights.
