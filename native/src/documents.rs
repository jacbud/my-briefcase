use crate::vault::{random, Vault};
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;
use std::{
    fs::{self, File},
    io::{self, Read, Write},
    path::Path,
};
use zeroize::Zeroizing;
pub(crate) const MAX: u64 = 64 * 1024 * 1024;
pub(crate) const INDEX: u64 = 4 * 1024 * 1024;
const DOMAIN: &[u8] = b"MBVAULT1/library/v1";

#[derive(Serialize, Deserialize, Default)]
pub struct Library {
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub relationships: Vec<crate::organization::Relationship>,
    #[serde(default)]
    pub pins: Vec<String>,
    #[serde(default)]
    pub searches: BTreeMap<String, BTreeMap<String, String>>,
    #[serde(default)]
    pub templates: crate::review::Templates,
    #[serde(default)]
    pub entities: crate::review::Entities,
    pub catalogs: Vec<String>,
    pub docs: Vec<Document>,
}
#[derive(Serialize, Deserialize)]
pub struct Document {
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub favorite: bool,
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub pending: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub details: Option<crate::review::Details>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub reminder: Option<crate::organization::Reminder>,
    pub id: String,
    pub name: String,
    pub size: u64,
    pub catalog: String,
    pub trash: bool,
}

fn fail() -> io::Error {
    io::Error::other("Invalid library operation")
}
pub(crate) fn bounded(path: &Path, max: u64) -> io::Result<Zeroizing<Vec<u8>>> {
    let file = File::open(path)?;
    let meta = file.metadata()?;
    if !meta.is_file() || meta.len() > max {
        return Err(fail());
    }
    let mut bytes = Zeroizing::new(Vec::new());
    file.take(max + 1).read_to_end(&mut bytes)?;
    if bytes.len() as u64 != meta.len() {
        return Err(fail());
    }
    Ok(bytes)
}
pub(crate) fn atomic(path: &Path, data: &[u8], replace: bool) -> io::Result<()> {
    let mut file = tempfile::NamedTempFile::new_in(path.parent().ok_or_else(fail)?)?;
    file.write_all(data)?;
    file.as_file().sync_all()?;
    if replace {
        file.persist(path)?;
    } else {
        file.persist_noclobber(path)?;
    }
    Ok(())
}
impl Vault {
    pub fn library(&self) -> io::Result<Library> {
        let path = self.root.join("library.bin");
        if !path.try_exists()? {
            for entry in fs::read_dir(&self.root)? {
                let name = entry?.file_name();
                if name.len() == 32 {
                    return Err(fail());
                }
            }
            return Ok(Library::default());
        }
        let raw = bounded(&path, INDEX + 40)?;
        Ok(serde_json::from_slice(&self.unbind(DOMAIN, &raw)?)?)
    }
    pub(crate) fn save_library(&self, lib: &Library) -> io::Result<()> {
        let bytes = Zeroizing::new(serde_json::to_vec(lib)?);
        if bytes.len() as u64 > INDEX {
            return Err(fail());
        }
        atomic(
            &self.root.join("library.bin"),
            &self.bind(DOMAIN, &bytes)?,
            true,
        )
    }
    pub fn import(&self, source: &Path) -> io::Result<String> {
        let mut lib = self.library()?;
        if source.canonicalize()?.starts_with(&self.root) {
            return Err(fail());
        }
        let name = source
            .file_name()
            .and_then(|n| n.to_str())
            .ok_or_else(fail)?
            .to_owned();
        let bytes = bounded(source, MAX)?;
        let id = hex::encode(*random::<16>()?);
        let target = self.root.join(&id);
        let encrypted = self.bind(id.as_bytes(), &bytes)?;
        if !self.root.join("library.bin").try_exists()? {
            self.save_library(&lib)?;
        }
        atomic(&target, &encrypted, false)?;
        lib.docs.insert(
            0,
            Document {
                id: id.clone(),
                name,
                size: bytes.len() as u64,
                catalog: String::new(),
                trash: false,
                favorite: false,
                pending: true,
                details: None,
                reminder: None,
            },
        );
        if let Err(e) = self.save_library(&lib) {
            let _ = fs::remove_file(target);
            return Err(e);
        }
        Ok(id)
    }
    pub fn contents(&self, id: &str) -> io::Result<Zeroizing<Vec<u8>>> {
        if id.len() != 32
            || !id.bytes().all(|c| c.is_ascii_hexdigit())
            || !self.library()?.docs.iter().any(|d| d.id == id && !d.trash)
        {
            return Err(fail());
        }
        self.unbind(id.as_bytes(), &bounded(&self.root.join(id), MAX + 40)?)
    }
    pub fn export(&self, id: &str, path: &Path) -> io::Result<()> {
        if !path.is_absolute()
            || path
                .parent()
                .ok_or_else(fail)?
                .canonicalize()?
                .starts_with(&self.root)
        {
            return Err(fail());
        }
        atomic(path, &self.contents(id)?, false)
    }
    pub fn edit(&self, action: &str, id: &str, catalog: &str) -> io::Result<()> {
        let mut lib = self.library()?;
        let catalog = catalog.trim();
        let exists = lib.catalogs.iter().any(|c| c == catalog);
        match action {
            "file" | "relate" | "batch" | "reminder" => lib.organize(action, id, catalog)?,
            "favorite" => {
                let doc = lib
                    .docs
                    .iter_mut()
                    .find(|d| d.id == id && !d.trash)
                    .ok_or_else(fail)?;
                doc.favorite = !doc.favorite;
            }
            "pin" if exists => {
                if let Some(i) = lib.pins.iter().position(|p| p == catalog) {
                    lib.pins.remove(i);
                } else {
                    lib.pins.push(catalog.to_string());
                }
            }
            "removeSearch" => {
                lib.searches.remove(id).ok_or_else(fail)?;
            }
            "saveSearch" => {
                let spec: BTreeMap<String, String> = serde_json::from_str(catalog)?;
                if id.trim().is_empty()
                    || id.chars().count() > 80
                    || lib
                        .searches
                        .keys()
                        .any(|k| k.to_lowercase() == id.trim().to_lowercase())
                    || spec.is_empty()
                    || spec.iter().any(|(k, v)| {
                        v.len() > 2048
                            || !matches!(
                                k.as_str(),
                                "query"
                                    | "catalog"
                                    | "kind"
                                    | "tag"
                                    | "issuer"
                                    | "entity"
                                    | "format"
                                    | "from"
                                    | "until"
                                    | "dateField"
                                    | "min"
                                    | "max"
                                    | "currency"
                                    | "favorite"
                                    | "pending"
                            )
                    })
                    || spec
                        .get("catalog")
                        .is_some_and(|c| !c.is_empty() && !lib.catalogs.contains(c))
                    || spec
                        .get("entity")
                        .is_some_and(|k| !lib.entities.contains_key(k))
                {
                    return Err(fail());
                }
                lib.searches.insert(id.trim().to_owned(), spec);
            }
            "approve" => lib.approve(id, catalog)?,
            "create" if !exists && !catalog.is_empty() && catalog.chars().count() <= 80 => {
                lib.catalogs.push(catalog.into())
            }
            "deleteCatalog" if exists => {
                lib.pins.retain(|p| p != catalog);
                lib.searches
                    .retain(|_, q| !q.get("catalog").is_some_and(|c| c == catalog));
                lib.catalogs.retain(|c| c != catalog);
                for d in &mut lib.docs {
                    if d.catalog == catalog {
                        d.catalog.clear()
                    }
                }
            }
            _ => {
                let doc = lib.docs.iter_mut().find(|d| d.id == id).ok_or_else(fail)?;
                match action {
                    "move" if exists || catalog.is_empty() => doc.catalog = catalog.into(),
                    "trash" => doc.trash = true,
                    "restore" => doc.trash = false,
                    _ => return Err(fail()),
                }
            }
        }
        self.save_library(&lib)
    }
}

impl Vault {
    fn check_id(&self, id: &str) -> io::Result<()> {
        if id.len() != 32
            || !id.bytes().all(|c| c.is_ascii_hexdigit())
            || !self.library()?.docs.iter().any(|d| d.id == id && !d.trash)
        {
            return Err(fail());
        }
        Ok(())
    }
    pub fn cache_text(&self, id: &str, text: &str) -> io::Result<()> {
        self.check_id(id)?;
        if text.len() > 524288 {
            return Err(fail());
        }
        let aad = format!("search-v1/{id}");
        atomic(
            &self.root.join(format!("{id}.idx")),
            &self.bind(aad.as_bytes(), text.as_bytes())?,
            true,
        )
    }
    pub fn read_text(&self, id: &str) -> io::Result<String> {
        self.check_id(id)?;
        let blob = bounded(&self.root.join(format!("{id}.idx")), 524288 + 40)?;
        let aad = format!("search-v1/{id}");
        let plain = self.unbind(aad.as_bytes(), &blob)?;
        String::from_utf8(plain.to_vec()).map_err(|_| fail())
    }
}
