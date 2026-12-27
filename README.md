# MyBriefcase document preview

Windows x64 supports creating, unlocking, locking and recovering local vaults. Use test credentials only. This experimental format has no security audit or migration guarantee. Import copies originals into the active vault. Keep your original files and separate backups. Other platforms still open the sample library.

## Interface preview

Use the sliders icon on the unlock screen or library toolbar to choose English or Polish and System, Light or Dark appearance. On first launch the app follows the device theme and selects Polish for a Polish system locale, otherwise English. Windows saves these two choices in `%LOCALAPPDATA%\MyBriefcase\preferences.json` outside the vault. Changing language keeps your document titles, catalogs and saved data intact.

[Polish unlock screen](mockups/pl-unlock.png) / [Polish library in dark mode](mockups/pl-library.png) / [Compact Polish library](mockups/pl-mobile.png)

[Unlock screen](mockups/vault-unlock.png) / [Document library](mockups/vault-home.png) / [Compact library](mockups/vault-compact.png)

These Flutter screenshots use synthetic data. On Windows, run `flutter test tool/brand_preview.dart` to refresh them. The full-resolution logo is in `assets/mybriefcase.png`.

## Try it
Extract the Windows ZIP into its own folder and launch my_briefcase.exe. Choose Create, use a new local folder under an existing writable parent and enter a test password of at least 12 characters. Save the recovery key separately before continuing. Anyone holding it can reset the password. Lock the vault and use Recover with the same folder and key to set a new password. The key stays valid after recovery.

By default, the unlocked vault stays available while the application is running, including when minimized. Anyone using the computer can access it until you use Lock vault or exit. Reopening the app requires the password. Open the gear and use Vault settings to select an inactivity timeout (1, 5, 15, 30, 60 or 240 minutes, or Never) and optionally enable Lock when minimized. Keyboard input, clicks, touch, drags and scrolling reset the timer. Minimized time counts toward the timeout. Preferences are stored in the encrypted settings of that vault.

The recovery key screen still locks after five minutes of inactivity or when minimized. If the key screen closes before saving, the password can still unlock the vault but the key cannot be displayed again. Keep the entire folder together. Avoid network shares and removable media for this preview.

## Manage documents
After unlocking, use Import to select one or more local files. The preview accepts files up to 64 MiB each, reads one whole file at a time and stores encrypted copies under random IDs. Filenames, sizes, catalog assignments and Trash state live in an encrypted library.bin (4 MiB metadata limit). Keep this file together with vault.bin and all encrypted objects. An interrupted import can leave an unlisted encrypted object. No orphan cleanup is implemented yet.

Search matches filenames, catalog names and indexed text within the current view. Trash uses filenames only. Select a document to preview it, assign a catalog, export an unencrypted copy to a new filename outside the vault or move it to Trash. Trash retains files until restored. Deleting a catalog keeps the documents in Unfiled. Catalogs are single-level in this preview.

PDF pages are rendered in memory on Windows. JPEG, PNG and WebP support zoom. Text and CSV previews show the first 64 KiB as UTF-8. Other formats are stored and exportable without previews. The OS file picker may retain recent filenames.

Explore sample library opens synthetic documents. Demo edits reset on restart and never enter a vault.

## Smart organization
Review suggestions uses approved, active documents in this vault. A matching issuer, document type, filename and keywords contribute to the catalog proposal. The explanation is a rule-based estimate. Close scores leave the catalog undecided. Changing approved details or moving a filed document affects future proposals. A recognized issuer can preselect a uniquely matching existing entity. Review the selection before approval. Use Filters to browse by issuer, or More from on a filed document.

In a wide window, drag a document from a list or grid onto a sidebar catalog or Unfiled. To file multiple documents, select them first and drag one of the checked items. Undo restores the previous catalogs until another library change. Compact layouts retain the catalog menu and batch actions.

Open a document to see a possible match and use Compare or link to find another file. Matching considers filename versions, approved issuer and reference, and overlapping phrases in the first 450 words (up to 6,000 characters) of indexed text. Candidates are suggestions. Repeated forms can look similar. Comparison shows filenames, sizes, approved metadata, available thumbnails and up to 4,000 characters per document. Exact byte matches still prompt during import.

- Skip closes comparison without a change. Keep both records that the documents are separate.
- Link documents creates a two-way connection for related files, such as a receipt and warranty.
- Mark as newer version treats the open document as newer. Confirm the order to keep both accessible.
- Replace other moves the earlier file to Trash after confirmation. The current file inherits its catalog if unfiled and retains any favorite mark. Approved details and reminders remain with their original file. Restore the earlier file from Trash to access both versions again.

Links are stored in the encrypted library and included in new backups. Earlier builds can discard relationship data if they write to this library. Make a backup before trying this preview.

## Grid and list views
Use Grid view beside the search box to browse cards. List view remains the default on unlock. Switching views keeps the current search, filters and batch selection. Click a card to open its document, or select the star to update favorites.

Grid view requests small first-page PDF and image previews as rows come into view. Word, Excel and plain text cards show an excerpt when indexing finishes. Unsupported files use icons. Trash hides document previews. The app keeps up to 32 thumbnail results in memory per unlocked session and writes no thumbnail files to disk. A thumbnail failure does not change the original.

## Word and Excel
Import or drop DOCX and XLSX files as usual. Open a document and click the preview or Full preview to zoom. In Excel, choose a sheet and click a cell in full preview to see its complete value. Nonempty rows retain their original row numbers. Search and Review suggestions use locally extracted text, including sheet names. Reopening an existing vault queues Office files for indexing automatically.

These are read-only content previews. Word shows body text, headings, common inline formatting, tables and supported embedded images. Page layout, floating objects, headers and footers may differ or be omitted. Excel shows saved values, including cached formula results when available, and otherwise shows the formula text. Charts, custom number formatting and merged layouts are not reproduced. Hidden sheets and rows may also appear in previews and search. Macros, external links and calculations never run. No Office installation is needed.

Password-protected files and legacy DOC/XLS files can still be stored and exported. Preview limits include 12 MiB per XML part, 32 MiB of expanded parts, 100,000 populated cells and 512 KiB of indexed text per file. Images inside Word documents are not OCR-indexed. Use the original application for exact rendering.

## Personal organization on Windows
Import and drag and drop compare exact bytes against same-size documents, including Trash. Choose Skip or Keep both for each match. The checklist beside search lets you move, star, unstar, trash or restore selected results. Select all applies to the displayed list, so open View all documents first to include more than the recent six on Home. Search favors titles beginning with the query term.

Open a document and choose Set reminder. Approved due or expiry dates prefill the form. Confirm the date and choose one or more advance alerts. Home lists active deadlines in date order. Use the bell to snooze until tomorrow, complete, dismiss or remove a reminder. Reopen the document to reactivate it. Trash hides reminders. An existing reminder has its own date, so update it separately if you change the document fields.

Open the settings gear to choose generic, detailed or disabled Windows alerts. Windows may suppress notifications. Detailed alerts can leave titles in notification history. Check Home for all deadlines. Automatic encrypted backups are off by default. Choose a folder outside the vault, an interval of 1, 7 or 30 days and how many recent automatic copies to keep. The first check creates a snapshot. Later successful runs prune tracked older copies in that folder. Manual snapshots are separate. Changing folders leaves previous copies in place.

Checks run at unlock and roughly every minute while unlocked and idle. Missed intervals catch up once. Reconnect unavailable drives to retry. No background service runs while locked or closed. The encrypted preferences.bin holds local settings and backup history. Restored vaults retain reminders and start with default settings.

## Drag and drop on Windows
Unlock a vault and drag one or more files from File Explorer onto the MyBriefcase library window. Release when the drop overlay appears. Files follow the same encrypted copy, Inbox and local indexing flow as Import. Originals stay where they are. Folders are skipped and the limit is 64 MiB per file. Drops are disabled while locked, busy, reviewing a document or in the full viewer.

## Smart Home and saved searches
Home shows pending reviews, pinned catalogs and the six most recently imported documents outside Trash. Search from Home covers the whole active library. Press Ctrl+K to focus search. Wide windows have a persistent sidebar. In narrow windows use the folder and bookmark menus.

Star a document in the list to add it to Favorites. Select a catalog and click the pin button to show it on Home. Choose Filters to combine catalog, type, filename extension, keyword, entity, pending or favorite state, dates and monetary amounts. Dates and amounts use approved metadata. Date endpoints are inclusive. Monetary filters use Amount, Premium or Balance. Set a currency to avoid mixing units. There is no currency conversion.

Click the bookmark button alongside search to save a query or filters as a smart collection. Opening it reevaluates the rules against current records and available indexed text. Removing the collection keeps the documents. Deleting a catalog removes its pin and dependent saved searches after confirmation and returns its documents to Unfiled. These settings are stored in the encrypted vault and travel with new backups.

## Inbox and assisted filing
Make a manual snapshot before trying a new build. This build reads earlier libraries and backups. Keep using this version or newer after saving reviews. Earlier previews can drop new metadata when writing a library.

Import a file, wait for local indexing, then open Inbox and select the file. Review suggestions opens an editable draft with the original next to it on wider screens. On small screens expand Original document. Click the preview to inspect it at full size. Later discards the draft and keeps the file pending. Approve & file commits the draft. Earlier documents stay filed and support Edit details. A display title never changes the original export filename.

Title suggestions look for labeled titles, Word headings, distinctive opening lines and subjects in English or Polish. A generic heading can be supplemented with a description, reference, issuer or issue date. If there is no useful evidence the filename is kept. Use the sparkle button beside Title to check the latest indexed text after OCR finishes or to update a previously filed document. Use title changes the draft only. Check it before saving.

English and Polish rules suggest document types, titles, keywords, a matching existing catalog, labeled dates, references, issuers and totals. Rules inspect the beginning of extracted text and can be wrong or incomplete. Opening review before OCR finishes uses just the information currently available. Reopen review to see newly extracted suggestions. Processing never replaces approved fields.

New template and Add field customize the current vault. Removing a field preserves populated values under Other saved values. Save the review to persist changes. New entity creates a reusable person, vehicle, property or another user-defined type. Select multiple entity chips to connect documents. Filter by Related entities or search confirmed titles, original filenames, tags, field values and linked names. Definitions and links are stored with the encrypted catalog and backed up with it. The 4 MiB catalog limit includes metadata.

## Encrypted snapshots
In the unlocked library, select the backup icon next to the lock. Save a new .mbb file outside the active vault, preferably on another drive. Wait for the verification message. Existing files are never replaced. Snapshots contain the vault header, an encrypted catalog and every referenced encrypted original, including Trash. Temporary files, lock files and rebuildable OCR caches are excluded.

To restore, lock the app, select Restore backup and choose the snapshot. Choose a parent folder or type a fresh absolute folder path. Use the password in effect when the snapshot was made. Alternatively, select Use recovery key and supply the original recovery key and a new password. Keep a record of the destination path for later unlocks. The restored copy retains the same recovery key. Changes to the restored copy do not update the source vault.

Keep earlier working copies and test a restore before relying on an archive. A snapshot can require as much free space as the vault. Backup verification rereads all encrypted objects. An interrupted restore may leave a temporary staging folder. This preview has no independent security audit.

## Local text search
Opening a vault queues supported existing files. New imports are indexed automatically. Search works as results arrive. Select a document to inspect up to 8,000 characters in Searchable text or retry failed extraction. Filename matches rank first. Search ignores Polish diacritics and allows one insertion, deletion or substitution for alphabetic body queries of 5–40 characters.

Text is stored in encrypted per-document .idx files. Missing or damaged entries are rebuilt from the original on unlock. The unlocked app holds text in memory and scans it for matches. Large collections may slow down typing. Locking stops the extraction worker. File bytes travel over local pipes.

The Windows preview includes English and Polish Tesseract models. PDF pages with alphanumeric embedded text use that layer. Other pages use OCR. Image input includes JPEG, PNG, BMP, WebP and the first TIFF frame. TXT and CSV require UTF-8. Limits per file are 100 PDF pages, 512 KiB of extracted UTF-8 text and two minutes for processing. Failed extraction leaves the original accessible. OCR can be inaccurate. Only use trusted test files.

## Development
Install Flutter 3.32.8, Windows C++ desktop tools and stable Rust for MSVC. Cargo must be on PATH. The Python preparation script downloads hash-pinned OCR assets once. The optional OCR check requires Pillow and Arial. Windows CMake builds and bundles the release DLL.

    python tool/prepare_ocr.py
    flutter pub get
    flutter test
    dart analyze lib test tool
    cargo test --locked --release --manifest-path native/Cargo.toml
    flutter build windows --release
    python tool/ocr_check.py build/windows/x64/runner/Release/ocr/extract.exe
    dart -DBRIEFCASE_TEST_DLL=build/windows/x64/runner/Release/briefcase_core.dll tool/vault_probe.dart

The Rust session holds an exclusive file lock. The fixed MBVAULT1 header wraps a random key independently with a password-derived key and a random recovery key. Argon2id uses 64 MiB, three passes and one lane. XChaCha20-Poly1305 protects the envelopes. The in-memory record helper is for tests, not a document format. Dart strings and OS clipboard data cannot be reliably erased by this preview.

See [the approved design](docs/superpowers/specs/2026-12-22-mybriefcase-design.md).
