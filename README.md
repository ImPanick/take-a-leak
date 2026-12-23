![Take a Leak — Small break. Big reactions. Original neon restroom sign in a coastal sunset alley.](assets/banner.svg)

`Experimental` [Offline CI checks](https://github.com/ImPanick/take-a-leak/actions/workflows/offline.yml?query=branch%3Areview%2Fvicehook-0.16-sdk-readiness) · `Runner: unverified (offline intended)` · `SDK: ViceHook 0.16.0 / Lua API 2`

## What is it?

An open-source, MIT-licensed single-player comedy prototype. Small break. Big reactions.

## What does it do?

**Current:** an automatic offline demo: a 5.5–8 second interaction, cancel/cooldown and civilian choices. Hostility rolls: 30% witness / 60% victim; at most one per encounter.

**Next:** a verified profile for clothed native animation, effects and reactions. [Feature details](docs/LUA_GAMEPLAY.md).

## How to use it in the game?

In-game use needs a verified target profile. Mock-tested: **P** toggle · **Esc** cancel (configurable, simulated automatically). **LB + R3 / L1 + R3:** disabled.

## How to install it?

No public binary release exists. Build the experimental scripts from source with Python 3.10+, stock Lua 5.4 and Node.js 22+:

```sh
python3 tools/vicehook_sdk.py demo --lua /path/to/lua
python3 tools/vicehook_sdk.py all --lua /path/to/lua --output .build/gameplay.zip
```

Documented host path: `<mods>/scripts/take-a-leak/main.lua`. The package has a disabled target profile; real-game deployment is not supported yet.

[CI artifacts](https://github.com/ImPanick/take-a-leak/actions/workflows/offline.yml) require GitHub sign-in and expire after 7 days. [Mock install / uninstall](docs/LUA_GAMEPLAY.md#offline-install-loading-and-uninstall) · [Compatibility](docs/COMPATIBILITY.md) · [MIT license](LICENSE)
