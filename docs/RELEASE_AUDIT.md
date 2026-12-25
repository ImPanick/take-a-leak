# Scoped distribution review baseline

Reviewed the current source/packaging paths and all reachable public branch tips, plus the seven existing Take a Leak Actions ZIPs and their nested script ZIPs. No standalone game/runner/SDK binary, native catalogue or game asset was found in those ZIPs. They carry original-project MIT licenses, but **all seven lack `NOTICE.md`** and do not meet the new notice-carrying release policy. They were not deleted or replaced. This is a packaging/provenance finding, not a finding of legal immunity or a conclusion that every earlier package infringed rights.

| Legacy Actions artifact ID | Downloaded wrapper SHA-256 | NOTICE | Runtime/game binary files |
| --- | --- | --- | --- |
| `17704354617` | `d093798d51a572c3dbcb6fdf4749468b317233e2d644538889c90189c8c42227` | Missing | None found |
| `17697704027` | `5e18ec27da62675cb847506a8e64f98a7fc3d5021361751815e68fc3b6e3bb7c` | Missing | None found |
| `17684655148` | `9cd2de31472416c947f61f26d38d17f2e175a9fe4732d58ba033dfdc9157c404` | Missing | None found |
| `17642193597` | `2c34d86efc8f508ac9c9a827a80ba1342f4bb7d59fa5dfd9373a4896065bba57` | Missing | None found |
| `17640075826` | `014454dd553dbbbbdb39b207c94ab5a5b1b3c2a32926038aa8734590aa1a8819` | Missing | None found |
| `17638865373` | `73f74e26fc1d87279ef014bae99af0a34ca3aac73940787435c9713bff6df5db` | Missing | None found |
| `17630226770` | `31d7eee5f85900874b9f743467f35487305cb403596789188aa4db864e85dd2f` | Missing | None found |

The complete recursive file/digest evidence is retained locally for this review; the IDs and wrapper hashes above identify the unchanged server downloads. New CI uses exact checked-in inventories, preserves notices in source and nested Lua archives, records per-file digests/licenses, and runs verification before upload. Inspect/download the actual new CI artifacts and compare them against the exact producing checkout; do not treat an artifact name or green job alone as a content audit. GitHub artifact wrappers are transport containers; the verified project ZIP and manifest are inside.

`main` remains the portable authored mock core. `review/vicehook-0.16-sdk-readiness` remains a separate original Lua gameplay implementation with an unsupported target profile. No branch gameplay merge, real runtime access, proprietary-file inspection or loader installation was used. Original code/artwork remains MIT under ImPanick. Active SDK evidence is ViceHook 0.16.0 / Lua API 2; 0.31.0 is a documentation-only comparison. No NativeDB table/generated SDK header is bundled.

Both original gameplay implementations remain testable through their authored mocks. Production authorization readers are unapproved; SDK/profile confirmation is not proof of an authorized offline story-mode installation. The production Lua module therefore denies effects until a reviewed documented host authorizer exists. Source modification is not a supported way to assert authorization. Real-game appearance, licensing/ownership proof, Windows ABI and runtime cleanup guarantees remain unverified. See [release policy](RELEASE_POLICY.md) and [NOTICE](../NOTICE.md).
