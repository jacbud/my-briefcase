//! MBB1: magic, vault header, length-prefixed authenticated catalog, then
//! immutable encrypted objects in catalog order. No archive paths are accepted.
use crate::{
    documents::{bounded, Library, INDEX, MAX},
    vault::{Vault, END},
};
use std::{
    collections::HashSet,
    fs::{self, File},
    io::{self, Read, Seek, Write},
    path::Path,
};
use tempfile::{Builder, NamedTempFile};
const MAGIC: &[u8; 8] = b"MBBAK001";
fn invalid() -> io::Error {
    io::Error::new(io::ErrorKind::InvalidData, "Invalid snapshot")
}
fn absent(dest: &Path) -> io::Result<&Path> {
    if !dest.is_absolute() || dest.try_exists()? {
        return Err(io::ErrorKind::AlreadyExists.into());
    }
    dest.parent().ok_or_else(invalid)
}
fn prefix(file: &mut File) -> io::Result<[u8; END]> {
    let mut magic = [0; 8];
    file.read_exact(&mut magic)?;
    if &magic != MAGIC {
        return Err(invalid());
    }
    let mut header = [0; END];
    file.read_exact(&mut header)?;
    Ok(header)
}
fn write_new(path: &Path, data: &[u8]) -> io::Result<()> {
    let mut f = File::create_new(path)?;
    f.write_all(data)?;
    f.sync_all()
}
fn validate(lib: &Library) -> io::Result<()> {
    let mut ids = HashSet::new();
    for doc in &lib.docs {
        if doc.size > MAX
            || doc.id.len() != 32
            || !doc.id.bytes().all(|c| c.is_ascii_hexdigit())
            || !ids.insert(&doc.id)
        {
            return Err(invalid());
        }
    }
    Ok(())
}
impl Vault {
    fn read_snapshot(&self, file: &mut File, header: &[u8; END], restore: bool) -> io::Result<()> {
        let mut len = [0; 4];
        file.read_exact(&mut len)?;
        let n = u32::from_le_bytes(len) as u64;
        if !(40..=INDEX + 40).contains(&n) {
            return Err(invalid());
        }
        let mut encrypted = vec![0; n as usize];
        file.read_exact(&mut encrypted)?;
        let meta = self.unbind(&[MAGIC.as_slice(), header].concat(), &encrypted)?;
        let lib: Library = serde_json::from_slice(&meta)?;
        validate(&lib)?;
        for doc in &lib.docs {
            let mut blob = vec![0; doc.size as usize + 40];
            file.read_exact(&mut blob)?;
            // The AEAD tag binds each object to the ID in the authenticated catalog.
            self.unbind(doc.id.as_bytes(), &blob)?;
            if restore {
                write_new(&self.root.join(&doc.id), &blob)?;
            }
        }
        if file.read(&mut [0])? != 0 {
            return Err(invalid());
        }
        if restore {
            self.save_library(&lib)?;
        }
        Ok(())
    }
    pub(crate) fn snapshot_id(&self, path: &Path) -> io::Result<String> {
        let mut file = File::open(path)?;
        let header = prefix(&mut file)?;
        let mut tag = [0; 28];
        file.read_exact(&mut tag)?;
        file.rewind()?;
        prefix(&mut file)?;
        self.read_snapshot(&mut file, &header, false)?;
        Ok(hex::encode(tag))
    }
    pub fn backup(&self, dest: &Path) -> io::Result<()> {
        let parent = absent(dest)?;
        if parent.canonicalize()?.starts_with(&self.root) {
            return Err(invalid());
        }
        let lib = self.library()?;
        validate(&lib)?;
        let meta = zeroize::Zeroizing::new(serde_json::to_vec(&lib)?);
        if meta.len() as u64 > INDEX {
            return Err(invalid());
        }
        let catalog = self.bind(&[MAGIC.as_slice(), &self.header].concat(), &meta)?;
        let mut tmp = NamedTempFile::new_in(parent)?;
        tmp.write_all(MAGIC)?;
        tmp.write_all(&self.header)?;
        tmp.write_all(&(catalog.len() as u32).to_le_bytes())?;
        tmp.write_all(&catalog)?;
        for doc in &lib.docs {
            let blob = bounded(&self.root.join(&doc.id), doc.size + 40)?;
            if blob.len() as u64 != doc.size + 40 {
                return Err(invalid());
            }
            tmp.write_all(&blob)?;
        }
        tmp.as_file().sync_all()?;
        tmp.rewind()?;
        let header = prefix(tmp.as_file_mut())?;
        if header != self.header {
            return Err(invalid());
        }
        self.read_snapshot(tmp.as_file_mut(), &header, false)?;
        tmp.persist_noclobber(dest)?;
        Ok(())
    }
    pub fn restore(
        archive: &Path,
        dest: &Path,
        password: &str,
        recovery: Option<&str>,
    ) -> io::Result<Self> {
        let parent = absent(dest)?;
        let mut file = File::open(archive)?;
        let header = prefix(&mut file)?;
        let staging = Builder::new()
            .prefix(".mybriefcase-restore-")
            .tempdir_in(parent)?;
        let root = staging.path();
        write_new(&root.join("vault.bin"), &header)?;
        let vault = match recovery {
            Some(key) => Self::recover(root, key, password)?,
            None => Self::unlock(root, password)?,
        };
        vault.read_snapshot(&mut file, &header, true)?;
        vault.lock();
        // On Windows a rename to an existing directory fails. Keep staging on
        // the same volume and never copy into an existing vault.
        absent(dest)?;
        fs::rename(root, dest)?;
        let _ = staging.keep();
        Self::unlock(dest, password)
    }
}
