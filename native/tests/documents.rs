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
