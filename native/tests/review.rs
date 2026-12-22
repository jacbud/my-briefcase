use briefcase_core::{documents::Library, vault::Vault};
use serde_json::json;
use std::fs;

#[test]
fn legacy_files_stay_filed() {
    let lib:Library=serde_json::from_value(json!({"catalogs":[],"docs":[{"id":"a","name":"old.pdf","size":12,"catalog":"","trash":false}]})).unwrap();
    assert!(!lib.docs[0].pending);
    assert!(lib.docs[0].details.is_none());
}

#[test]
fn approval_is_atomic_and_survives_reindex_and_restore() {
    let tmp = tempfile::tempdir().unwrap();
    let p = |n: &str| tmp.path().join(n);
    let pw = "review test password";
    let (vault, _) = Vault::create(&p("vault"), pw).unwrap();
    fs::write(p("scan.txt"), "test").unwrap();
    let id = vault.import(&p("scan.txt")).unwrap();
    assert!(vault.library().unwrap().docs[0].pending);
    let mut payload = json!({"catalog":"Bills","details":{"title":"Private correction","kind":"Service","tags":["car"],"fields":{"Mileage":"120"},"links":["car-a","garage"]},"templates":{"Service":{"Mileage":"Number"}},"entities":{"car-a":{"name":"Toyota","kind":"Vehicle","notes":"private notes"}}});
    vault.edit("create", "", "Bills").unwrap();
    assert!(vault.edit("approve", &id, &payload.to_string()).is_err());
    assert!(vault.library().unwrap().templates.is_empty());
    payload["entities"]["garage"] = json!({"name":"Garage","kind":"Organization","notes":""});
    vault.edit("approve", &id, &payload.to_string()).unwrap();
    vault.cache_text(&id, "changed OCR").unwrap();
    let bytes = fs::read(p("vault/library.bin")).unwrap();
    assert!(!String::from_utf8_lossy(&bytes).contains("Private correction"));
    vault.backup(&p("snapshot")).unwrap();
    vault.lock();
    for v in [
        Vault::unlock(&p("vault"), pw).unwrap(),
        Vault::restore(&p("snapshot"), &p("copy"), pw, None).unwrap(),
    ] {
        let lib = v.library().unwrap();
        let d = &lib.docs[0];
        assert!(!d.pending);
        assert_eq!(d.name, "scan.txt");
        assert_eq!(d.catalog, "Bills");
        let details = d.details.as_ref().unwrap();
        assert_eq!(details.title, "Private correction");
        assert_eq!(details.links.len(), 2);
        assert_eq!(lib.entities["car-a"].name, "Toyota");
        assert_eq!(lib.templates["Service"]["Mileage"], "Number");
    }
}
