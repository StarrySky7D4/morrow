# Morrow · 明隙

[简体中文（默认）](../../README.md) · **English** · [Русский](../../docs/readme/README.ru.md) · [Français](../../docs/readme/README.fr.md) · [Deutsch](../../docs/readme/README.de.md) · [Español](../../docs/readme/README.es.md) · [日本語](../../docs/readme/README.ja.md) · [한국어](../../docs/readme/README.ko.md) · [Português](../../docs/readme/README.pt.md)

Leave a little room for tomorrow’s ideas.

Morrow (明隙) is a local-first, card-based workspace for ideas, evolving toward a cross-platform plugin architecture. Formerly daemon, its code package is `morrow_studio`. Windows uses Flutter for the interface and a Rust host with sandboxed Wasm plugins for workbench logic. Web runs Rust/Wasm locally in the browser; Android offers a preview with an isolated service. Full plugin and product parity across platforms remains unqualified.

## Current development checkpoint

This development update includes C08–C10. The separate fs-directory-request-v1 profile reuses the original approved directory selection and owner. Bounded Windows checks passed: 34 new Rust methods, 191 existing regression methods and 5 frame methods; 33 Python tests and two native C/C++ consumers are counted separately. The new Rust Wasm only compiled; actual new Rust guest execution, C/C++ Wasm, Workbench product/GUI, protected Session and other platforms remain unqualified. Legacy Core IO FileList is Unsupported; SDK26/G04 is OPEN. No new Release. [C10](../../reports/reconstruction-2026-10-05/directory-request-sdk.md)

## Development status (2026-10-05)

The application source checkpoint is **0.1.9-test.58+62**. The target development line is `codex/windows-sdk-convergence-20261005`, based on cloud `468ef2e` plus C02–C07 changes. See [Project status](../../docs/PROJECT_STATUS.md) for the canonical status and next steps, and the [bounded C07 qualification report](../../reports/reconstruction-2026-10-05/directory-owner-sdk.md) for actual Windows evidence.

Historical C07 qualification: Local synthetic Windows qualification passed 115 methods on the original owner path, including directory cancellation 7, directory owner 14 and native directory 16; 42 original regression methods; and 100 network methods across 11 programs. The 42-method run retains 14 frozen-region filters and one remote-reader filter. Child helpers are not additional passing methods. These counts do not establish complete SDK or product acceptance.

Trusted directory capture/page/finish uses the original IoWorker queue, Manager, runtime, instance, IoBinding and FileList approval. Clock sampling and authorization checks use short atomic steps; quota is released after native resources actually drop. Unknown outcomes do not replay automatically and cursors do not wrap. Independently versioned typed WebSocket/SSE payload libraries provide Rust, C and C++ codecs with bounded guest validation; directory/blob codecs and bounded state also have local qualification.

## Historical C08/C09 bounded records

**SDK26/G04 remains OPEN; the complete SDK is not frozen.** Protected production owners, workspace task product acceptance/GUI, picker and ancestor provenance, production trusted selection and secret lifecycle, new directory request/import/feature/helper-profile negotiation, blob durable history, complete inbound-service product qualification, real TLS/API and other platforms remain pending or NOT_RUN. The C08 stage added a bounded native worker secret factory: 14 methods passed, with 69 unselected methods filtered; owner115, original42 and network100 each passed fresh regressions. See the [C08 record](../../reports/reconstruction-2026-10-05/directory-secret-factory.md). C08 additions are local and uncommitted/unpushed; the earlier documentation commit772466 remains. This qualification publishes no new installer and is not a stable SDK.

C09’s local trusted relative directory selection passed bounded Windows validation; the new20 methods and original regressions are in the [C09 report](../../reports/reconstruction-2026-10-05/directory-selection-owner.md), covering only held handles from the opened root to relative descendants, not picker, above-root provenance or production qualification. The Workbench host entry passed compile checks only; workspace task product acceptance/GUI remain unrun, with public guest FileList and conditional Replace Unsupported and SDK26/G04 OPEN. The pushed checkpoint is772466; C08/C09 changes remain local, uncommitted, unpushed and unreleased.

## Download and compatibility

Latest published app preview: **0.1.9-test.58+62**, a **Windows x64 testing preview**, not a stable release. Download the Windows ZIP, corresponding source ZIP and SHA-256 list. Extract the entire archive and run `morrow_studio.exe`; keep all DLLs, the host, `data`, `plugins` and license files.

[Download test.58](https://github.com/StarrySky7D4/morrow/releases/tag/v0.1.9-test.58-windows-prebuild.1) · [Compatible test.1 preview](https://github.com/StarrySky7D4/morrow/releases/tag/v0.1.9-test.1)

`test.1` is the last `0.1.x` preview compatible with the original data types. Later test releases advance a rewrite and may introduce breaking changes. `0.2.0` follows architecture and data-model stabilization and acceptance. Old test.1 data is not imported or overwritten automatically. Back up the library and its original protection file before upgrading. Protection is bound to the Windows user; copying the database alone does not migrate it between accounts.

## Features

- Cards and content: ideas, projects, experiments, favorites, search, checklists and undo after deletion; Markdown editing and previews, with independent attachment copies.
- Rich capture: text, screenshots, files, Office rich text and tables. Complex or proprietary formats may fall back to previews or attachments; full fidelity to the source application is not guaranteed.
- Appearance: frosted, ultra-clear and liquid glass; default, solid, textured and transparent canvases; a theme color wheel and individual component/card settings, with reduced-motion support.
- Media: image, GIF and video backgrounds, local music, lyrics and floating tips. Format support depends on the platform and decoder. Web transparency reveals the host page, not the desktop.
- Layout and languages: responsive content and separate settings pages; Chinese, English, Russian, French, German, Spanish, Japanese, Korean and Portuguese.
- Windows content protection: unified Rust storage, sealed audit records, library snapshots, original-identity backup and recovery, and limits on concurrent use of the same identity.

## Published test.56 update and validation

test.56 adds context actions, card ordering and dragging, per-item tips editing, and standalone theme plugins. It improves masonry layout, filtered updates, and shutdown. This Windows preview is not a stable release; full autosave and cross-platform parity remain open.

### Historical test.55 update

test.55 adds seven appearance styles and depth adjustment, improves control animations and spacing between components, fixes settings persistence and font application, improves safe background shutdown, and provides the groundwork for draft recovery. Autosave in the main UI is still unfinished.

### Historical test.54 optimization and validation

test.54 removes repeated full checks during library opening, decodes evidence with bounded parallelism and reuses verified evidence sizes and archive digests within one verification transaction. Every open still performs full verification. The storage format and bundled plugin are unchanged; verification results are not cached across launches.

The final read optimization was compared with the preceding parallel version using four alternating launches each. On the same machine with a roughly 100 MB library copy, median loading-overlay removal fell from 2.222 s to 1.299 s from Dart entry. Registering the copy may warm the file cache; this is not a cleared-cache cold-start guarantee. Core: 568 passing tests; Audit: 97; real-host integration: 2; one existing Core test ignored. See the [test.54 release notes](../../reports/0.1.9-test.54-release.md) for conditions and limitations.

## Run from source

Requires Flutter 3.50.0 / Dart 3.14.0. Windows also needs Visual Studio C++ desktop build tools, the Windows SDK, Rust and the Cap’n Proto compiler on PATH.

Full Windows Rust workbench build, integration checks and packaging:

```powershell
flutter pub get
rustup target add wasm32-unknown-unknown
pwsh -File tool/build_rust_workbench_windows.ps1
```

Artifacts are immutable: use a new version or a fresh output directory. `-RefreshArtifact` no longer permits overwriting. Distribute the complete runtime directory. Platform documents define Web/Android build and acceptance scope; a Windows build does not qualify those platforms.

Development and basic checks:

```powershell
flutter run -d windows
flutter run -d chrome
flutter analyze
flutter test
flutter build web --no-web-resources-cdn
```

## Architecture, SDK and next steps

The target architecture combines Flutter/Dart UI, a portable Rust core and replaceable plugin execution backends. Runtime boundaries use fixed contracts; persistence and application-owned exchanges use Protobuf + LZ4. C/C++/Rust SDKs and declarative plugin UI are in development. TS/JS plugins are not supported; dynamic Dart plugins are not required.

The complete SDK is not frozen. Managed HTTP/HTTPS requests, limited API service nodes and TLS identity management are connected. Cross-restart reconciliation of Unknown outcomes, the full filesystem, actual guest and product qualification for the new directory profile and cross-platform qualification remain open. Library opening still scans all history; a full read/compute pipeline, historical tiers and automatic cleanup are not implemented.

## Documentation

- [Current project status](../../docs/PROJECT_STATUS.md)
- [Release notes and validation](../../reports/0.1.9-test.56-release.md)
- [Development board and next tasks](../../docs/DEVELOPMENT_BOARD.md)
- [Architecture roadmap](../../docs/FUTURE_ROADMAP.md)
- [Feature migration and capacity limits](../../docs/TEST1_RUST_PARITY.md)
- [C/C++/Rust SDK](../../sdk/README.md)
- [Plugin UI design](../../docs/PLUGIN_SDK_AND_UI.md)
- [Rich capture and format support](../../docs/RICH_CAPTURE.md)
- [Android builds](../../docs/ANDROID.md)
- [Rename compatibility](../../docs/RENAMING.md)
- [Historical README and milestones](../../docs/history/README-before-test54.md)

Detailed designs and validation reports are currently mostly in Chinese. Each README provides the same current-version entry point; translations have not yet received comprehensive native-speaker review.

## License

From `0.1.9-test.2`, first-party code, SDKs, documentation, configuration and assets use **AGPL-3.0-only**. test.1 and earlier releases retain Apache-2.0; third-party content retains its own licenses. Prebuilt packages include licenses, copyright notices and access to corresponding source.

[AGPL-3.0-only](../../LICENSE) · [NOTICE](../../NOTICE) · [Third-party licenses](../../packaging/THIRD_PARTY_NOTICES.txt)
