use crate::{
    documents::{atomic, bounded, Document, Library, MAX},
    vault::{random, Vault},
};
use serde::{Deserialize, Serialize};
use std::{
    collections::HashSet,
    fs, io,
    path::{Path, PathBuf},
};
fn invalid() -> io::Error {
    io::Error::other("Invalid organization settings")
}
#[derive(Serialize, Deserialize)]
pub struct Reminder {
    pub date: String,
    pub offsets: Vec<u16>,
    pub state: String,
    #[serde(default)]
    pub snooze: String,
    #[serde(default)]
    pub notified: String,
}
#[derive(Deserialize)]
struct Batch {
    ids: HashSet<String>,
    op: String,
    #[serde(default)]
    catalog: String,
}
#[derive(Serialize, Deserialize)]
pub struct Relationship {
    pub from: String,
    pub to: String,
    pub kind: String,
}

#[derive(Deserialize)]
struct Filing {
    before: String,
    after: String,
}

impl Library {
    fn file_documents(&mut self, value: &str) -> io::Result<()> {
        let mut moves: std::collections::BTreeMap<String, Filing> = serde_json::from_str(value)?;
        if moves.is_empty() {
            return Err(invalid());
        }
        // The caller persists only a fully successful edit. Stale undo requests fail.
        for doc in &mut self.docs {
            if let Some(change) = moves.remove(&doc.id) {
                if doc.trash
                    || doc.catalog != change.before
                    || (!change.after.is_empty() && !self.catalogs.contains(&change.after))
                {
                    return Err(invalid());
                }
                doc.catalog = change.after;
            }
        }
        if !moves.is_empty() {
            return Err(invalid());
        }
        Ok(())
    }

    fn relate(&mut self, id: &str, value: &str) -> io::Result<()> {
        let edge: Relationship = serde_json::from_str(value)?;
        if edge.from != id
            || edge.from == edge.to
            || !matches!(
                edge.kind.as_str(),
                "related" | "version" | "replace" | "separate" | "unlink"
            )
        {
            return Err(invalid());
        }
        let index = |key: &str| {
            self.docs
                .iter()
                .position(|d| d.id == key && !d.trash)
                .ok_or_else(invalid)
        };
        let a = index(id)?;
        let b = index(&edge.to)?;
        let existing = self
            .relationships
            .iter()
            .position(|e| (e.from == id && e.to == edge.to) || (e.from == edge.to && e.to == id));
        if edge.kind == "unlink" {
            self.relationships.remove(existing.ok_or_else(invalid)?);
            return Ok(());
        }
        if existing.is_some() {
            return Err(invalid());
        }
        if matches!(edge.kind.as_str(), "version" | "replace") {
            // A document cannot be both an ancestor and a descendant.
            let mut older = std::collections::HashMap::<&str, Vec<&str>>::new();
            for link in self.relationships.iter().filter(|e| e.kind == "version") {
                older.entry(&link.from).or_default().push(&link.to);
            }
            let mut stack = vec![edge.to.as_str()];
            let mut visited = HashSet::new();
            while let Some(node) = stack.pop() {
                if node == id {
                    return Err(invalid());
                }
                if visited.insert(node) {
                    if let Some(next) = older.get(node) {
                        stack.extend(next.iter().copied());
                    }
                }
            }
        }
        if edge.kind == "replace" {
            if self.docs[a].catalog.is_empty() {
                self.docs[a].catalog = self.docs[b].catalog.clone();
            }
            self.docs[a].favorite |= self.docs[b].favorite;
            self.docs[b].trash = true;
            self.relationships.push(Relationship {
                kind: "version".into(),
                ..edge
            });
        } else {
            self.relationships.push(edge);
        }
        Ok(())
    }

    pub(crate) fn organize(&mut self, action: &str, id: &str, value: &str) -> io::Result<()> {
        if action == "file" {
            return self.file_documents(value);
        }
        if action == "relate" {
            return self.relate(id, value);
        }
        if action == "reminder" {
            let d = self
                .docs
                .iter_mut()
                .find(|d| d.id == id && !d.trash)
                .ok_or_else(invalid)?;
            d.reminder = if value.is_empty() {
                None
            } else {
                let r: Reminder = serde_json::from_str(value)?;
                if r.date.len() != 10
                    || r.offsets.is_empty()
                    || r.offsets.len() > 8
                    || r.offsets.iter().any(|n| *n > 365)
                    || !matches!(r.state.as_str(), "active" | "done" | "dismissed")
                {
                    return Err(invalid());
                }
                Some(r)
            };
            return Ok(());
        }
        let mut b: Batch = serde_json::from_str(value)?;
        if b.ids.is_empty()
            || (b.op == "move" && !b.catalog.is_empty() && !self.catalogs.contains(&b.catalog))
        {
            return Err(invalid());
        }
        for d in &mut self.docs {
            if !b.ids.remove(&d.id) {
                continue;
            }
            if d.trash != (b.op == "restore") {
                return Err(invalid());
            }
            match b.op.as_str() {
                "move" => d.catalog.clone_from(&b.catalog),
                "star" | "unstar" => d.favorite = b.op == "star",
                "trash" | "restore" => d.trash = b.op == "trash",
                _ => return Err(invalid()),
            }
        }
        if !b.ids.is_empty() {
            return Err(invalid());
        }
        Ok(())
    }
}
const DOMAIN: &[u8] = b"MBVAULT1/preferences/v1";
#[derive(Serialize, Deserialize)]
pub(crate) struct Options {
    folder: PathBuf,
    days: u64,
    keep: usize,
    privacy: String,
    #[serde(default)]
    idle_minutes: u16,
    #[serde(default)]
    lock_hidden: bool,
}
#[derive(Serialize, Deserialize)]
pub(crate) struct Settings {
    pub options: Options,
    last: u64,
    history: Vec<(String, String)>,
}
impl Vault {
    pub fn duplicate(&self, source: &Path) -> io::Result<Option<Document>> {
        if source.canonicalize()?.starts_with(&self.root) {
            return Err(invalid());
        }
        let bytes = bounded(source, MAX)?;
        for d in self.library()?.docs {
            if d.size == bytes.len() as u64
                && d.id.len() == 32
                && d.id.bytes().all(|c| c.is_ascii_hexdigit())
            {
                let original = bounded(&self.root.join(&d.id), MAX + 40)
                    .and_then(|b| self.unbind(d.id.as_bytes(), &b));
                if original.is_ok_and(|o| o == bytes) {
                    return Ok(Some(d));
                }
            }
        }
        Ok(None)
    }
    pub(crate) fn settings(&self) -> io::Result<Settings> {
        let path = self.root.join("preferences.bin");
        if !path.try_exists()? {
            return Ok(Settings {
                options: Options {
                    folder: PathBuf::new(),
                    days: 0,
                    keep: 5,
                    privacy: "private".into(),
                    idle_minutes: 0,
                    lock_hidden: false,
                },
                last: 0,
                history: vec![],
            });
        }
        Ok(serde_json::from_slice(
            &self.unbind(DOMAIN, &bounded(&path, 65536)?)?,
        )?)
    }
    fn save_settings(&self, s: &Settings) -> io::Result<()> {
        let raw = self.bind(DOMAIN, &serde_json::to_vec(s)?)?;
        if raw.len() > 65536 {
            return Err(invalid());
        }
        atomic(&self.root.join("preferences.bin"), &raw, true)
    }
    pub fn configure(&self, json: &str) -> io::Result<()> {
        let mut s = self.settings()?;
        let opt: Options = serde_json::from_str(json)?;
        if !matches!(opt.idle_minutes, 0 | 1 | 5 | 15 | 30 | 60 | 240)
            || !matches!(opt.days, 0 | 1 | 7 | 30)
            || !(2..=30).contains(&opt.keep)
            || !matches!(opt.privacy.as_str(), "private" | "detailed" | "off")
        {
            return Err(invalid());
        }
        if opt.days > 0
            && (s.options.folder != opt.folder || s.options.days == 0)
            && (!opt.folder.is_absolute()
                || !opt.folder.is_dir()
                || opt.folder.canonicalize()?.starts_with(&self.root))
        {
            return Err(invalid());
        }
        if s.options.folder != opt.folder {
            s.history.clear();
            s.last = 0
        }
        s.options = opt;
        self.save_settings(&s)
    }
    pub fn run_due(&self, now: u64) -> io::Result<bool> {
        let mut s = self.settings()?;
        let o = &s.options;
        if o.days == 0 || (s.last != 0 && now.saturating_sub(s.last) < o.days * 86400) {
            return Ok(false);
        }
        let name = format!("MyBriefcase-{now}-{}.mbb", hex::encode(*random::<12>()?));
        let dest = o.folder.join(&name);
        self.backup(&dest)?;
        s.history.push((name, self.snapshot_id(&dest)?));
        s.last = now;
        let expired = s
            .history
            .drain(..s.history.len().saturating_sub(o.keep))
            .collect::<Vec<_>>();
        self.save_settings(&s)?;
        for (name, tag) in expired {
            let path = o.folder.join(&name);
            if path.parent() == Some(&o.folder) && self.snapshot_id(&path).is_ok_and(|id| id == tag)
            {
                fs::remove_file(path)?;
            }
        }
        Ok(true)
    }
}
