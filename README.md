# MyBriefcase vault preview

Windows x64 supports creating, unlocking, locking and recovering empty local vaults. Use test credentials only. This experimental format has no security audit or migration guarantee. Document import and storage are not connected. Other platforms still open the sample library.

## Try it
Extract the Windows ZIP into its own folder and launch my_briefcase.exe. Choose Create, use a new local folder under an existing writable parent and enter a test password of at least 12 characters. Save the recovery key separately before continuing. Anyone holding it can reset the password. Lock the vault and use Recover with the same folder and key to set a new password. The key stays valid after recovery.

The preview locks five minutes after opening or when hidden. If the key screen closes before saving, the password can still unlock the vault but the key cannot be displayed again. Keep the entire folder together. Avoid network shares and removable media for this preview.

Explore sample library opens synthetic documents. Demo edits reset on restart and never enter a vault.

## Development
Install Flutter 3.32.8, Windows C++ desktop tools and stable Rust for MSVC. Cargo must be on PATH. Windows CMake builds and bundles the release DLL.

    flutter pub get
    flutter test
    dart analyze lib test tool
    cargo test --locked --release --manifest-path native/Cargo.toml
    flutter build windows --release
    dart -DBRIEFCASE_TEST_DLL=build/windows/x64/runner/Release/briefcase_core.dll tool/vault_probe.dart

The Rust session holds an exclusive file lock. The fixed MBVAULT1 header wraps a random key independently with a password-derived key and a random recovery key. Argon2id uses 64 MiB, three passes and one lane. XChaCha20-Poly1305 protects the envelopes. The in-memory record helper is for tests, not a document format. Dart strings and OS clipboard data cannot be reliably erased by this preview.

See [the approved design](docs/superpowers/specs/2026-12-22-mybriefcase-design.md).
