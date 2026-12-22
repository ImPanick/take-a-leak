# Offline installer prototype

`tools/installer.py` is a dependency-free Python 3.10+ CLI designed for Windows, macOS, and Linux path handling. It has been executed on Linux only. It installs no runner, game, native library, or game asset. No production game runtime is currently supported or automatically detected.

## Supported modes

The production registry, `adapters/verified-runtime-manifests.json`, is empty. Normal commands refuse unsupported runtimes before changing files. An unregistered adapter ID, arbitrary game folder, or user-supplied claim of support cannot enable installation. There is no external-manifest CLI bypass.

The only executable installer fixture is `adapters/mock-runtime.manifest.json`, enabled explicitly by `--mock`. Its marker identifies a disposable mock folder, not a real game or runner. A marker is local matching data, not proof of game ownership, vendor endorsement, or legal permission. Runtime safety must still be enforced by a real adapter.

Discovery checks only paths the user selects and their direct children, with bounded candidate counts. It reads known marker files rather than game assets or executables. It returns candidate paths for review and never silently picks an installation. A missing mods directory is not created speculatively.

## Dry-run and operations

For a future reviewed production adapter, the shape is:

```sh
python3 tools/installer.py discover --candidate-root "USER_SELECTED_PARENT"
python3 tools/installer.py plan --runtime-dir "VERIFIED_RUNTIME_ROOT"
python3 tools/installer.py install --runtime-dir "VERIFIED_RUNTIME_ROOT" --dry-run
python3 tools/installer.py install --runtime-dir "VERIFIED_RUNTIME_ROOT"
python3 tools/installer.py update --runtime-dir "VERIFIED_RUNTIME_ROOT" --dry-run
python3 tools/installer.py uninstall --runtime-dir "VERIFIED_RUNTIME_ROOT" --dry-run
```

These production commands currently refuse because no reviewed production manifest exists. `--install-dir` can explicitly name the destination, but it must exactly match the manifest's mods directory plus `take-a-leak`. `--adapter` selects a specific reviewed ID if multiple are available.

Every mutation command prints a JSON plan with exact paths before writing. `plan` and `--dry-run` perform no writes. The installer copies only the six whitelisted original source/license files and creates `.take-a-leak-install.json` as its ownership receipt. The current template payload is diagnostic source, not a runnable game mod.

- `install` exclusively creates the owned directory and refuses any existing destination, including an unrelated empty folder.
- `update` verifies the ownership receipt and every installed digest before replacing owned files. Unrelated extra files remain untouched. Edited/missing owned files require manual resolution.
- `uninstall` verifies ownership and current digests, removes only listed owned files and the receipt, and removes directories only if empty. Unrelated content and neighboring mods remain.
- All operations revalidate the plan immediately before changes. Source or ownership changes invalidate it. Basic I/O failures attempt rollback of earlier owned changes.

Relative traversal, absolute/drive paths, alternate separators, Windows device names, symlinks/junctions within the runtime-controlled paths, and hardlinked files are refused. SHA-256 is used only for file-integrity and ownership-change checks; it is not a vendor signature. This portable prototype assumes the runtime is stopped and no other process is concurrently modifying the selected mod directory. It does not claim adversarial filesystem-race or crash-safe multi-file transaction guarantees. On a permission or storage failure that prevents rollback, retain the receipt and resolve the owned files manually.

## Disposable mock folder

The Python installer suite creates and removes its own temporary fixtures automatically:

```sh
python3 -m unittest discover -s test -p '*_test.py' -v
```

To inspect a plan manually, create a disposable folder with an existing `mods/` child and the following `.take-a-leak-mock-runtime.json` marker:

```json
{
  "runtimeId": "take-a-leak.mock.v1",
  "offline": true,
  "mockOnly": true
}
```

Then use `--mock` with that exact folder:

```sh
python3 tools/installer.py discover --mock --candidate-root "TEMPORARY_PARENT"
python3 tools/installer.py install --mock --runtime-dir "TEMPORARY_MOCK_ROOT" --dry-run
python3 tools/installer.py install --mock --runtime-dir "TEMPORARY_MOCK_ROOT"
python3 tools/installer.py update --mock --runtime-dir "TEMPORARY_MOCK_ROOT"
python3 tools/installer.py uninstall --mock --runtime-dir "TEMPORARY_MOCK_ROOT"
```

Do not place mock markers into a game directory to imply compatibility. The mock mode does not support any real runner.

## Adding a legitimate runtime later

First implement and runtime-test the adapter contract against a legitimate, public, supported offline interface. Record the documentation URL, reviewed runtime/version, capability marker, exact mods path, and installation entrypoint. The manifest must have `schemaVersion: 1`, a unique adapter ID, `verification.status: "verified"`, and an HTTPS `documentationUrl`. Register its path and SHA-256 checksum in the reviewed registry. The checksum protects reviewed local manifest bytes; documentation and compatibility still require human verification.

This prototype release accepts only its fixed six-file payload. A real executable adapter will require an explicitly reviewed payload/release update and installation tests before production support is enabled. Do not merely relabel the mock manifest or invent game identifiers.

Version 0.2 adds the presentation module to the mock payload. Older mock installations with a different receipt/payload are safely refused by the current updater. Use the matching old prototype to uninstall its owned files before installing the new mock fixture. No production game installation is affected.
