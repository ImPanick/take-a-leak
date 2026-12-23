## What is it?

Take a Leak is an experimental, open-source single-player comedy mod prototype, licensed under MIT.

## What does it do?

The Lua gameplay prototype runs a clothed animation sequence, a stylized stream lasting 5.5–8 seconds, cancellation and cooldown. Optional civilian choices include recording, disgust, fleeing or hostility: 30% for witnesses and 60% for direct victims, capped at one hostile reaction per encounter. The supplied offline demo exercises the interaction in a mock host.

## How to use it in the game?

A verified target profile is still required. P toggles the interaction and Escape cancels in the mock tests; both are configurable. The proposed LB + R3 / L1 + R3 binding is disabled because the checked SDK cannot safely consume it. See the [gameplay guide](docs/LUA_GAMEPLAY.md) for integration and supported options.

## How to install it?

For the offline demo, use Python 3.10+ and stock Lua 5.4:

```sh
python3 tools/vicehook_sdk.py demo --lua /path/to/lua
```

For all tests and a script package, also install Node.js 22+:

```sh
python3 tools/vicehook_sdk.py all --lua /path/to/lua --output .build/gameplay.zip
```

Game deployment is not supported yet. [Synthetic install, loading and uninstall steps](docs/LUA_GAMEPLAY.md#offline-install-loading-and-uninstall) · [Compatibility](docs/COMPATIBILITY.md) · [License](LICENSE)
