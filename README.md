# MyBriefcase document preview

Windows x64 supports creating, unlocking, locking and recovering local vaults. Use test credentials only. This experimental format has no security audit or migration guarantee. Import copies originals into the active vault. Keep your original files and separate backups. Other platforms still open the sample library.

## Try it
Extract the Windows ZIP into its own folder and launch my_briefcase.exe. Choose Create, use a new local folder under an existing writable parent and enter a test password of at least 12 characters. Save the recovery key separately before continuing. Anyone holding it can reset the password. Lock the vault and use Recover with the same folder and key to set a new password. The key stays valid after recovery.

The preview locks five minutes after opening or when hidden. If the key screen closes before saving, the password can still unlock the vault but the key cannot be displayed again. Keep the entire folder together. Avoid network shares and removable media for this preview.

## Manage documents
After unlocking, use Import to select one or more local files. The preview accepts files up to 64 MiB each, reads one whole file at a time and stores encrypted copies under random IDs. Filenames, sizes, catalog assignments and Trash state live in an encrypted library.bin (4 MiB metadata limit). Keep this file together with vault.bin and all encrypted objects. An interrupted import can leave an unlisted encrypted object. No orphan cleanup is implemented yet.

Search filters filenames within the current view. Select a document to preview it, assign a catalog, export an unencrypted copy to a new filename outside the vault or move it to Trash. Trash retains files until restored. Deleting a catalog keeps the documents in Unfiled. Catalogs are single-level in this preview.

PDF pages are rendered in memory on Windows. JPEG, PNG and WebP support zoom. Text and CSV previews show the first 64 KiB as UTF-8. Other formats are stored and exportable without previews. OCR, Office previews, automated backups and full-text search are pending. The OS file picker may retain recent filenames.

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
