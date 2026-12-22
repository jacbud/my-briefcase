use crate::documents::Library;
use serde::{Deserialize, Serialize};
use std::{collections::BTreeMap, io};
pub type Templates = BTreeMap<String, BTreeMap<String, String>>;
pub type Entities = BTreeMap<String, Entity>;
#[derive(Serialize, Deserialize)]
pub struct Entity {
    pub name: String,
    pub kind: String,
    pub notes: String,
}
#[derive(Serialize, Deserialize)]
pub struct Details {
    pub title: String,
    pub kind: String,
    pub tags: Vec<String>,
    pub fields: BTreeMap<String, String>,
    pub links: Vec<String>,
}
#[derive(Deserialize)]
struct Approval {
    catalog: String,
    details: Details,
    templates: Templates,
    entities: Entities,
}
fn invalid() -> io::Error {
    io::Error::other("Invalid review")
}
fn label(s: &str) -> bool {
    !s.trim().is_empty() && s.chars().count() <= 256
}
impl Library {
    pub(crate) fn approve(&mut self, id: &str, value: &str) -> io::Result<()> {
        let Approval {
            catalog,
            details,
            templates,
            entities,
        } = serde_json::from_str(value)?;
        if !catalog.is_empty() && !self.catalogs.contains(&catalog) {
            return Err(invalid());
        }
        if !label(&details.title)
            || !label(&details.kind)
            || details.tags.iter().any(|t| !label(t))
            || details
                .fields
                .iter()
                .any(|(k, v)| !label(k) || v.len() > 16384)
            || details
                .links
                .iter()
                .any(|k| !entities.contains_key(k) && !self.entities.contains_key(k))
            || entities.iter().any(|(k, e)| {
                !label(k) || !label(&e.name) || !label(&e.kind) || e.notes.len() > 16384
            })
            || templates.iter().any(|(k, t)| {
                !label(k)
                    || t.iter().any(|(field, kind)| {
                        !label(field)
                            || !matches!(
                                kind.as_str(),
                                "Text"
                                    | "Date"
                                    | "Number"
                                    | "Currency"
                                    | "Checkbox"
                                    | "Long text"
                                    | "Choice"
                                    | "Entity"
                            ) && !kind.starts_with("Choice|")
                    })
            })
        {
            return Err(invalid());
        }
        let doc = self
            .docs
            .iter_mut()
            .find(|d| d.id == id && !d.trash)
            .ok_or_else(invalid)?;
        doc.details = Some(details);
        doc.pending = false;
        doc.catalog = catalog;
        self.templates.extend(templates);
        self.entities.extend(entities);
        Ok(())
    }
}
