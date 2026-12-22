# MyBriefcase 0.1.0 preview

This is an offline sample UI. No document storage, encryption or real import is available. All changes reset on restart.

Open Home, review the suggested invoice, change its title, approve it and search for lodz to find the sample for Łódź. Use the sidebar or the mobile drawer to browse catalogs.

## Flutter
With Flutter 3.32.8 and matching desktop tools installed, run the following from the repository root.

    flutter pub get
    flutter test
    dart analyze lib test tool
    flutter run -d windows

## Standalone native smoke test
The demo does not load native code. To test the proposed ABI with Rust installed on Windows, run

    cargo test --manifest-path native/Cargo.toml
    cargo build --manifest-path native/Cargo.toml
    dart tool/probe.dart native/target/debug/briefcase_core.dll

See [the approved design](docs/superpowers/specs/2026-12-22-mybriefcase-design.md).
