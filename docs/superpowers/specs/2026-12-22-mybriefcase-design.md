# MyBriefcase | Product and technical design

Approved · 22 December 2026

## Product

Help an individual turn a pile of mixed paperwork into a searchable private library. Someone who remembers only a phrase on a scanned invoice should be able to find it, check the original and export it without a network connection. Small business use is a secondary audience. Version 1 has no accounts, telemetry, sync, collaboration, paid services, external editing or generative AI.

## Approaches

We chose managed copies over indexing external paths or mixing storage modes. This costs disk space and keeps originals untouched. Each vault has separate credentials and data. A unified profile would simplify switching but couple recovery across vaults. Catalogs give documents a familiar home while tags, entities and saved filters provide other routes without extra copies. Assisted filing reduces typing while keeping every classification subject to approval.

Flutter and Rust were chosen for shared screen code and a separately testable native core. The bridge adds packaging work. Tauri would introduce a web UI and MAUI would require a separate Linux strategy. Deliver working increments starting on Windows, with a sample UI in the first milestone. A standalone visual prototype would defer testing the actual application shell.

## Experience

Use the [Home](../../../mockups/home.png) and [library and review](../../../mockups/library.png) concepts as visual references. Navy navigation, ivory surfaces, emerald actions and restrained gold accents. Support light and dark themes, keyboard navigation, scalable text, English and Polish. Desktop uses resizable navigation, results and preview panes. Mobile opens details separately and offers Home, Inbox, Search and Settings with import on Home.

1. Create or open a vault. Confirm the recovery key has been saved separately. Unlock into Smart Home with global search, pending reviews, pinned catalogs and recent documents. Lock before switching vaults. An empty vault offers import.
2. Select or drop multiple files. Copy originals into encrypted storage. Show per-file progress, failures and retry. A committed copy appears in Inbox immediately. Extraction runs in the background. Search partial results while work continues.
3. Review proposed title, type, catalog, keywords and fields alongside the original. Correct, approve individually or in a selected batch, or defer. Uncertain fields stay blank. Never silently file a suggestion. Search includes unreviewed items.
4. Search the unlocked vault with Ctrl/Cmd+K. Rank title and exact identifier hits above body matches. Show highlighted snippets. Support prefixes, bounded typo matching and Polish normalization including Ł/ł. Combine catalog, tag, type, entity, format, date and numeric filters. Save queries as live collections.
5. Preview read-only. Export original bytes only on explicit request with a warning that exported files leave vault protection. Trash hides items from normal search and reminders. Restore to Inbox if the original catalog is gone. Confirm permanent deletion. Retention is configurable and older backups may still contain deleted items.

## Data and processing

Use stable IDs scoped to a vault. A document has one original, optional catalog, review and processing states, title, notes, favorite flag, timestamps and tags. Catalogs form an acyclic tree. Deleting a catalog must preserve documents. Entity links are optional and many-to-many. Entity types and document templates support text, numbers, dates, currency, booleans, choices and entity references. Archive removed fields to preserve values. Seed invoice, receipt, contract, insurance, warranty, certificate, identity, medical, bank statement, tax and generic templates. Custom fields are manual initially.

| Input | Read-only preview and indexing |
|---|---|
| PDF | Render pages, extract native text and OCR scanned pages |
| JPEG, PNG, TIFF | Preview and run Polish and English OCR, including multipage TIFF |
| TXT, CSV | Text or table with delimiter selection and searchable contents |
| DOCX | Paragraphs, headings and tables in reading order |
| XLSX | Sheet tabs and cell values including available cached results |
| Other, protected or unreadable files | Preserve bytes, search metadata and explain limitations |

Never execute macros, recalculate formulas or fetch remote resources. Bound archive expansion, dimensions, memory and parser time. Extraction failure must leave the original exportable. Suggest classifications with local rules, keywords and template-specific parsers. Keep extracted text separate from confirmed values.

## Technical boundaries

Flutter owns navigation, accessibility, localization and transient view state. Rust owns vault sessions, imports, queries, jobs, cryptography and backup. A typed bridge exposes session-scoped operations, paged results, progress, cancellation and structured errors. Platform adapters handle pickers, lifecycle, notifications and scheduling. Use one writer per vault. Reject stale session results after lock. Persist job checkpoints and reconcile staged encrypted objects with committed metadata after interruption.

Candidates pending compatibility, licensing and packaging tests include Riverpod, flutter_rust_bridge, SQLCipher with FTS5, PDFium and Tesseract with bundled language data. Validate on all five targets before committing to dependencies. Use normalized search columns and a bounded fuzzy candidate index in the encrypted database. Keep binary originals separately encrypted. The index is rebuildable. Version vault formats and verify backups before migrations.

Desktop users can open a live vault on a writable local or removable volume that supports exclusive locking and durable writes. Refuse unsafe volumes. On disconnection, stop writes, lock and check consistency before reopening. Mobile uses app-private live storage and portable backup import and export. Never open the same vault concurrently from multiple devices.

### Security and recovery

Protect against disclosure from copied locked vaults and backups. An unlocked compromised device, source files and explicit exports are outside this boundary. Use reviewed libraries and formats. Proposed design uses a random vault key wrapped independently by a password-derived key (Argon2id) and a high-entropy recovery key. Use authenticated streaming encryption for files, with XChaCha20-Poly1305 as a candidate. Authenticate format and object identity. Store only necessary format and key-unlocking parameters outside encryption. Use opaque filenames. File counts and sizes may remain visible.

Encrypt metadata, thumbnails, OCR, indexes and journals. Avoid plaintext temporary files, logs and persistent UI caches. Manual lock, inactivity and background lock stop sensitive jobs, clear previews, close storage and release keys. Recovery rewraps the vault key under a new password. Losing both credentials makes recovery unavailable. Historical backups retain their original unlock credentials.

Manual and automatic backups use consistent full snapshots, written to a separate selected location. Verify integrity before publishing or pruning. Never prune the last verified copy. Restore into a fresh vault directory and validate before opening. If the destination is missing, show overdue status and retry. Run due jobs while unlocked and catch up on next unlock when scheduling is restricted. No background password storage.

Local reminders support multiple offsets, snooze, dismissal and completion. Default notifications are generic. Detailed alerts require opt-in. Open sensitive details only after unlock. Reconcile scheduled alerts after edits, trash and restore.

## Roadmap and acceptance

1. **Essential Briefcase.** Start with a clearly labeled sample-only Flutter Home, library and Inbox review using synthetic documents. Verify compact and wide navigation and a Rust bridge smoke test. Then implement vault creation, lock, recovery, managed import, format previews, catalogs, tags, OCR, search, trash, export and manual backup. Gate on offline Polish scan retrieval, interrupted import recovery, wrong-key rejection and byte-identical export after restore.
2. **Intelligent Briefcase.** Connect Smart Home to real data, add suggestions, review, templates, entities, advanced filters and live collections. Verify correction survives reindexing and one document is reachable through multiple entities.
3. **Personal organization.** Add reminders, automatic backups, batch actions, duplicate warnings and search tuning. Test missed schedules, denied notifications, unavailable drives and corrupted backups. Never discard duplicates automatically.
4. **Cross-platform release.** Validate Windows, Linux, macOS, Android and iOS on target hardware. Add camera capture and optional biometric unlock where supported. Test accessibility, mobile suspension, large libraries, restore across platforms and security boundaries before release. Earlier phases remain development builds.

Builder decisions include package versions, storage layout, parser selection, measured resource limits and test tooling. Keep real documents, vaults, credentials and signing material outside Git. Only synthetic fixtures belong in tests.

