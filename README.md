# Take a Leak

An MIT single-player gameplay prototype with a portable state machine and an experimental **ViceHook 0.16.0 / Lua API 2 readiness script**.

**Not playable or validated in a game.** The SDK script reports missing capabilities; it does not execute the JavaScript core, animate a ped, emit particles, or play sound. No game, runner, SDK binary, native IDs or media is bundled.

## Controls

There are **no active gameplay hotkeys** in the SDK package. P/Escape and LB + right-stick-click / L1 + R3 remain proposed, simulated bindings. The 0.16 SDK cannot documentably consume that controller chord safely. CLI demos run automatically without keyboard/controller interaction.

## Test, package and load offline

Requires Node.js 22+, Python 3.10+, and stock Lua 5.4.x for SDK checks. Use `python` or `py -3` on Windows. From the repository root:

```sh
python3 tools/vicehook_sdk.py all --lua /path/to/lua --output .build/readiness.zip
python3 tools/vicehook_sdk.py fixture --root .build/sdk-sandbox --mock
python3 tools/vicehook_sdk.py install --archive .build/readiness.zip --root .build/sdk-sandbox --mock
python3 tools/vicehook_sdk.py test --lua /path/to/lua --mod-root .build/sdk-sandbox/mods/scripts/take-a-leak
```

These run the full offline tests, create a scripts-only ZIP, stage a synthetic installation, and load the exact `main.lua` in a fake SDK. Use fresh output/sandbox paths on another run. Real game installation is unsupported and refused. Do not copy a mock marker into a real installation.

To remove the staged owned files while preserving user data:

```sh
python3 tools/vicehook_sdk.py install --archive .build/readiness.zip --root .build/sdk-sandbox --mock --action uninstall
```

The SDK documents automatic loading from `scripts/take-a-leak/main.lua` under ViceMenu/ViceLua. This is untested in an actual host; another menu's version does not prove compatibility. No playable release is provided.

[SDK compatibility and build details](adapters/vicehook016/README.md) · [Portable core and proposed behavior](docs/USER_GUIDE.md) · [Presentation contract](docs/PRESENTATION.md) · [MIT license](LICENSE)
