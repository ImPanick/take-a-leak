# Portable developer preview

These instructions describe the portable JavaScript demonstration on `main` (version 0.2.0). It prints simulated state changes and game API requests; it does not render an animation, stream or sound, poll real controls, or load a game. No playable release is available.

## Run from the repository root

Use Node.js 22+ and Python 3.10+. No package downloads or `npm install` are needed.

```sh
node examples/mock-demo.mjs
node examples/input-mapping-demo.mjs
node --test
python3 -m unittest discover -s test -p "*_test.py" -v
python3 tools/validate.py
```

On Windows, substitute `python` or `py -3` for `python3`. Both demos simulate their input automatically: pressing P while they run does not control a game. Validation writes ignored local logs/results under `validation/`.

## Integration and installation

- [Adapter contract](ADAPTER_CONTRACT.md): world/input safety, timing, scoped resource ownership and cleanup.
- [Presentation contract](PRESENTATION.md): reviewed clothed animation phases, audio, stream/contact lifetimes and preservation of existing wetness.
- [Compatibility research](COMPATIBILITY.md): primary sources and the boundary between verified identifiers and unknown mappings.
- [Synthetic installer](INSTALLER.md): mock folders, discovery, dry-run, update and uninstall. No production runtime is enabled; real deployment is refused.

The complete former technical README, including configuration examples, controls, behavior, file map and licensing context, remains available as the [archived portable technical reference](https://github.com/ImPanick/take-a-leak/blob/d9f4035c537df0785c1bb0a431674f5b0df8e5e0/README.md). It is a preserved ancestor of this documentation change.

## Separate Lua experiment

The [Lua SDK preview guide](https://github.com/ImPanick/take-a-leak/blob/review/vicehook-0.16-sdk-readiness/docs/LUA_GAMEPLAY.md) belongs to the separate `review/vicehook-0.16-sdk-readiness` branch. Its Lua implementation and seeded civilian choices have not been merged into `main`. Follow that branch's guide and source if you want to exercise its fake-host entry point. Its game profile remains disabled and its native game compatibility is unverified.

Both branches have offline CI and allowlist-verified source archives with `LICENSE` and `NOTICE.md`. The review branch also builds the separate Lua experiment. Expiring CI artifacts require GitHub sign-in and repository read access. Neither branch supplies a playable game package, SDK/runner binaries, game assets or third-party voices.
