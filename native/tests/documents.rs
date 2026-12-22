use briefcase_core::vault::Vault;
use std::fs;

#[test]
fn encrypted_library_roundtrip() {
    let root = tempfile::tempdir().unwrap();
    let dir = root.path().join("vault");
    let source = root.path().join("private.txt");
    let bytes = b"confidential invoice";
    fs::write(&source, bytes).unwrap();
    let (v, key) = Vault::create(&dir, "test master password").unwrap();
    let id = v.import(&source).unwrap();
    assert_eq!(fs::read(&source).unwrap(), bytes);
    v.edit("create", "", "Bills").unwrap();
    v.edit("move", &id, "Bills").unwrap();
    v.edit("trash", &id, "").unwrap();
    assert!(v.library().unwrap().docs[0].trash);
    v.lock();
    for entry in fs::read_dir(&dir).unwrap() {
        let data = fs::read(entry.unwrap().path()).unwrap();
        for needle in ["private.txt", "confidential invoice", "Bills"] {
            assert!(!data.windows(needle.len()).any(|x| x == needle.as_bytes()));
        }
    }
    let v = Vault::recover(&dir, &key, "replacement password").unwrap();
    v.edit("restore", &id, "").unwrap();
    assert_eq!(v.library().unwrap().docs[0].catalog, "Bills");
    v.edit("deleteCatalog", "", "Bills").unwrap();
    assert_eq!(v.library().unwrap().docs[0].catalog, "");
    assert!(v.export(&id, &source).is_err());
    assert!(v.export(&id, &dir.join("leak")).is_err());
    let out = root.path().join("out");
    v.export(&id, &out).unwrap();
    assert_eq!(fs::read(out).unwrap(), bytes);
    let other = v.import(&source).unwrap();
    fs::copy(dir.join(&other), dir.join(&id)).unwrap();
    assert!(v.contents(&id).is_err());
    assert!(v.contents("../outside").is_err());
    fs::write(dir.join("library.bin"), b"corrupt").unwrap();
    assert!(v.import(&source).is_err());
    assert_eq!(fs::read(dir.join("library.bin")).unwrap(), b"corrupt");
}

#[test]
fn text_cache_is_private_and_bound_to_document() {
    let root = tempfile::tempdir().unwrap();
    let path = root.path().join("vault");
    let source = root.path().join("scan.jpg");
    fs::write(&source, b"sample").unwrap();
    let (v, _) = Vault::create(&path, "test password 123").unwrap();
    let id = v.import(&source).unwrap();
    let other = v.import(&source).unwrap();
    let text = "Faktura Łódź March 2026";
    v.cache_text(&id, text).unwrap();
    v.lock();
    let v = Vault::unlock(&path, "test password 123").unwrap();
    assert_eq!(v.read_text(&id).unwrap(), text);
    let cache = path.join(format!("{id}.idx"));
    assert!(!String::from_utf8_lossy(&fs::read(&cache).unwrap()).contains("Faktura"));
    fs::copy(cache, path.join(format!("{other}.idx"))).unwrap();
    assert!(v.read_text(&other).is_err());
    v.edit("trash", &id, "").unwrap();
    assert!(v.read_text(&id).is_err());
    v.edit("restore", &id, "").unwrap();
    assert_eq!(v.read_text(&id).unwrap(), text);
}
