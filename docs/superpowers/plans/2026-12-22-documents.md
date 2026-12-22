# Document library implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal** Import local files into the unlocked Windows vault, organize them and retrieve unchanged originals.

**Architecture** Rust owns encrypted objects and an atomically replaced encrypted catalog. Flutter accesses the active session over FFI. Previews stay in memory.

**Tech stack** RustCrypto, serde, Windows file dialogs, Flutter.

- [x] Test persistence, catalog edits, tampering, export refusal, trash and restore in native/tests/documents.rs.
- [x] Implement bounded imports, authenticated object IDs, catalog updates and explicit export in native/src/documents.rs.
- [x] Connect session-scoped operations and Windows pickers to the Flutter library. Test the bridge and UI.
- [x] Run native and widget tests, analysis and a packaged Windows integration probe before publishing.
