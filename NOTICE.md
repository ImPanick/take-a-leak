# Take a Leak — notices and license scope

Copyright for original project code, tests, documentation and artwork: **ImPanick**, under [MIT](LICENSE). That license applies only to original material and does not relicense third-party code, data, assets or trademarks. This is an independently developed, unofficial offline single-player project. It is not affiliated with or endorsed by Rockstar Games or Take-Two. Their respective rights remain theirs.

## External SDK, not a bundled runtime

ViceHook is independently installed; no ViceHook binary, loader, import library, SDK header, generated native table, Lua interpreter or game file is included in our approved packages. The portable `main` branch needs no SDK to run its authored mocks. The separate experimental Lua branch targets ViceHook **0.16.0**, **Lua API 2**, documented Lua **5.4.7**, public commit `b0992801087c635fb814ad86db1603e0095e791e`. Its gameplay profile remains disabled. Version **0.31.0**, commit `d6e64257c222e4eeddc9bcbf4688bb62fdeec48a`, was assessed as documentation only and is not an accepted runtime version here.

ViceHook's own code is MIT, copyright (c) 2026 Ethan Aldrich. See its [0.16.0 LICENSE](https://github.com/0x000NULL/vicehook/blob/v0.16.0/LICENSE) and scoped upstream notices for [0.16.0](https://github.com/0x000NULL/vicehook/blob/v0.16.0/NOTICE.md) and [0.31.0](https://github.com/0x000NULL/vicehook/blob/v0.31.0/NOTICE.md). Our original adapter calls documented interfaces; it does not vendor SDK implementation code. If approved future source/compiled plugins incorporate substantial SDK code, retain that SDK's actual MIT copyright, permission notice and disclaimer in their source and distribution, alongside this notice. Do not replace its copyright with ImPanick.

## NativeDB attribution and limits

Upstream credits the **GTA VI NativeDB contributors**, originally published with ScriptHook VI at `github.com/modpapi/scripthook-vi` (now unavailable), `nativedb/db/1794606036/native_table_full.json`, commit `505c54a`, under [Creative Commons Attribution 4.0 International](https://creativecommons.org/licenses/by/4.0/) ([legal code](https://creativecommons.org/licenses/by/4.0/legalcode)). ViceHook's [data license](https://github.com/0x000NULL/vicehook/blob/v0.16.0/data/LICENSE-nativedb) and upstream NOTICE identify that provenance.

ViceHook's `sdk/inc/natives.h`, console/tracer table, `menu/luanatives.h` and `tools/natives.lua` are generated/adapted from that database. **No NativeDB dataset, generated wrappers/tables, native ID catalogue or adapted database records are distributed by Take a Leak.** Documentation references and our generic symbolic-call helper are not a bundled native database. Our test identifiers are synthetic. There are no NativeDB modifications in this package to declare.

If a future approved contribution actually derives material from that database, its inventory must identify the records/source, credit the contributors and license, link the source and CC BY 4.0, state modifications/derivation, and retain the applicable attribution in source and compiled distributions. CC BY covers only rights held by the database contributors; it grants no rights over Rockstar/Take-Two code, game content or trademarks. Do not infer permission to distribute game material from the database's license.

## Distribution boundary

No Rockstar/proprietary code or assets, game binaries, leaked files, standalone runtimes/loaders, DRM bypasses, anti-cheat circumvention tools or online features are approved for distribution. Original artwork stays original; future audio/other contributions require documented provenance and license review. Third-party runtimes keep their own notices; because we do not distribute them, irrelevant upstream dependency notices are not copied wholesale into this project.

Keep this `NOTICE.md` and the original-project `LICENSE` in every approved package, including nested Lua ZIPs. Applicable additional third-party notices must travel with any approved derived source or compiled plugin, not just remain in the repository. See [release policy](docs/RELEASE_POLICY.md) and the tracked [license inventory](distribution/licenses.json). This review found no obvious direct redistribution of Rockstar intellectual property in the inspected material; it is not a finding of legal immunity or a guarantee against claims.
