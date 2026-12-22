# Take a Leak

A small noncommercial single-player gameplay prototype. The intended gag is a quick, fully clothed animation and a cartoon stream, followed by shocked witnesses.

**Status: portable logic and offline mocks only; not yet runtime tested.** This repository does not produce an animation, graphics, audio, or a playable GTA VI mod by itself. A real integration needs a legitimate compatible offline runtime and a reviewed adapter. No production runtime is supported by the installer today. No game, runner, native libraries, animation assets, or audio are included.

## Run the offline prototype

Requirements: Node.js 22 or newer and Python 3.10 or newer. No package downloads or `npm install` are needed.

```sh
node examples/mock-demo.mjs
node examples/input-mapping-demo.mjs
node --test
python3 -m unittest discover -s test -p "*_test.py" -v
python3 tools/validate.py
```

On Windows, use `python` or `py -3` where these examples say `python3`. The demo prints state changes and mock API calls; it is a diagnostic, not a game runner. `tools/validate.py` runs both suites and the demo, checks production-install refusal, and writes the results under `validation/`. Generated logs and machine-specific reports are excluded from version control.

## Intended behavior

- Activate while Jason is safely on foot; press activate again or cancel to stop. Proposed configurable controls are P / Escape and the unverified LB + right-stick-click controller candidate, described below. A future adapter must bind them; this project installs no global inputs.
- Preserve clothing and use a reviewed in-game native animation. The core requests a yellow cartoon arc without anatomical geometry or persistent decals.
- Start quickly: 150 ms of warmup after the native animation starts, then a 2.5-second stream. Activation has 200 ms debounce and a 2-second cooldown after cleanup.
- Check nearby witnesses within a configurable 10-meter 3D radius. A visible civilian tries to record and says “What the fuck!?” once. Unsupported recording falls back to an offended gesture; unsupported speech falls back to a caption, when available.
- A visible cop requests a wanted level of **at least one star**, once per act. Existing higher ratings remain higher. Civilian throttling does not delay this request.
- Check witnesses on the first stream frame and then every 100 ms. Civilian batches are capped at six with a 300 ms batch cooldown; the same NPC has a 15-second cooldown across acts and cannot repeat during one act.
- Optional confrontation and police-warning hooks are disabled by default. Native recording, speech, captions, gestures, and wanted changes each depend on adapter capabilities.

The core blocks online/unknown modes, unavailable worlds, pause, cutscenes, mission locks, captured controls, other characters, death, vehicles, ragdoll, falling, swimming, climbing, combat, aiming, sprinting, and arrest. Missing safety facts block activation. Changing player/world identity, animation interruption, a long tick gap, or cancellation ends the session. There is no geographic whitelist.

## Structure

| File | Purpose |
| --- | --- |
| `src/core.mjs` | Engine-independent gameplay state machine; no engine imports |
| `src/input-mapper.mjs` | Configurable keyboard/controller mapping, fresh-press detection, and safe-consumption gate |
| `src/game-api.d.ts` | Typed input, world, animation, particle, witness, and wanted API contract |
| `adapters/runtime-adapter-template.mjs` | Host tick/unload integration seam |
| `adapters/mock-game-api.mjs` | In-memory diagnostic fake; no rendering or game access |
| `tools/installer.py` | Scoped discovery, dry-run, install/update/uninstall prototype |
| `test/` | Offline gameplay and mock-installation tests |
| `docs/ADAPTER_CONTRACT.md` | Resource ownership, timing, lifecycle, and capability requirements |
| `docs/COMPATIBILITY.md` | Public API/template research and identifier evidence |
| `docs/INSTALLER.md` | Installer limits and mock-folder examples |
| `validation/` | Instructions for regenerating local evidence; generated logs/reports are not tracked |

The state path is `idle → preparing → warmup → streaming → cooldown → idle`. Failed cleanup blocks new sessions and retries idempotently. Invalid clocks latch a fault. Hosts must also implement native effect lifetimes and unload/watchdog cleanup because a stopped script cannot clean itself up.

Configuration is validated and immutable per controller:

```js
import { UrinationController } from './src/core.mjs';
const mod = new UrinationController(documentedGameApi, {
  reactionRadiusMeters: 12,
  civilianRecordingEnabled: true,
  civilianSpeechEnabled: true,
  policeWitnessWantedEnabled: true,
});
// Host script tick: mod.tick(monotonicElapsedMilliseconds)
// Host unload:      mod.dispose(monotonicElapsedMilliseconds)
```

The API argument above is an integration requirement, not an object supplied by a GTA VI runtime in this release. JavaScript hosts can reuse the core directly; other hosts need an equivalent implementation of the behavior and contract.

## Proposed controls: adapter required

The default keyboard mapping is **P** to start/stop and **Escape** to cancel. The configurable controller candidate is **hold LB, then click the right stick** (PlayStation: **hold L1, then click R3**). Press the chord again to stop. There is no dedicated controller cancel button by default; one can be configured. LB+Y / L1+Triangle is not used as the default.

**The controller candidate is unverified in a real game.** Both mappings exist only as runtime-independent logic and mock tests. No physical keyboard or controller is polled by this repository. The mock input demo simulates presses automatically, so pressing P while running it will not control a game.

Holding the modifier alone, releasing either button, pressing both buttons simultaneously, or holding the complete chord cannot repeat activation. The modifier must already be held before a fresh stick click. Held inputs at startup, reconnect, or context reenable require release before use. Safety gating uses the same offline/on-foot context as the gameplay core.

An adapter must positively report input support and safe conflict consumption, then synchronously confirm consumption of the complete candidate input set before the mapper emits an activation. Unsupported modes, menus, captured controls, unknown capabilities, and failed/uncertain consumption produce no activation. The adapter must verify loadout-wheel and other game-input conflicts before enabling the candidate.

```js
import { createMappedInputReader } from './adapters/runtime-adapter-template.mjs';
// verifiedInputProvider implements InputProvider from src/game-api.d.ts.
const readInput = createMappedInputReader(verifiedInputProvider, {
  keyboardActivate: 'KeyP',
  keyboardCancel: 'Escape',
  controllerModifier: 'leftShoulder',
  controllerActivate: 'rightStickPress',
  controllerCancel: null,
});
// Supply readInput as GameApi.readInput in the existing host adapter.
```

## Compatibility and installation

As checked on 2026-12-22, Rockstar's [GTA VI platform support page](https://support.rockstargames.com/articles/4QfG4FmZCf5W1gS8jy4UVT/grand-theft-auto-vi-platform-editions-and-versions) lists PlayStation 5 and Xbox Series X|S. A supported GTA VI PC release/mod API was not independently verified for this project. Public GTA V animation references do not establish GTA VI compatibility; see [the research notes](docs/COMPATIBILITY.md).

No unofficial runner has verified adapter or installer support here. The production manifest allowlist is deliberately empty, and normal installation fails without changing files. `--mock` is only for explicitly marked disposable test folders. The installer does not download or install runners or game files, inspect game assets, patch executables, or alter access controls. See [installer usage](docs/INSTALLER.md).

## License and assets

All original source, tests, and documentation in this repository are open source under the standard [MIT license](LICENSE), copyright ImPanick. MIT permits commercial reuse; the current project intent is noncommercial. No third-party source is vendored. Linked documentation and game-related names retain their respective owners' rights. This is an independent prototype with no Rockstar affiliation or endorsement.

Any future speech must use an original authorized voice or text captions. No Rockstar voice performances are included or reused. A native animation identifier must be verified against the actual legitimate target runtime and visually reviewed for the fully clothed, non-explicit presentation before an adapter advertises support.
