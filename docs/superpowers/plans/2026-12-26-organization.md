# Personal organization implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal** Track deadlines and reduce repetitive filing and backup work in the unlocked Windows app.

**Architecture** Rust validates atomic batch updates, checks original bytes for duplicates, and creates verified snapshots. Reminder records travel with the encrypted catalog. Backup destinations and notification preferences stay in an encrypted sidecar so restored copies cannot write to old destinations. Flutter polls only during unlocked sessions.

**Tech stack** Flutter, Rust, Windows Shell.

- [x] Verify duplicate, batch, reminder and schedule invariants with native/tests/organization.rs.
- [x] Implement native operations, safe retention and bridge requests.
- [x] Exercise due dates, snooze, completed and trashed states, selection and import decisions in Flutter tests.
- [x] Add dashboard reminders, batch toolbar, duplicate prompts and automatic backup controls.
- [x] Verify native and Flutter suites, packaged bridge and Windows ZIP.
