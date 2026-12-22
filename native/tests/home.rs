use briefcase_core::vault::Vault;
use std::fs;
#[test]
fn vault_preferences_are_private_portable_and_cleaned_up() {
    let root = tempfile::tempdir().unwrap();
    let p = |n: &str| root.path().join(n);
    let pw = "personal test password";
    let (v, _) = Vault::create(&p("vault"), pw).unwrap();
    let (other, _) = Vault::create(&p("other"), pw).unwrap();
    fs::write(p("new.txt"), b"example").unwrap();
    let id = v.import(&p("new.txt")).unwrap();
    v.edit("favorite", &id, "").unwrap();
    assert!(v.edit("pin", "", "Work").is_err());
    v.edit("create", "", "Work").unwrap();
    v.edit("pin", "", "Work").unwrap();
    let filter = r#"{"catalog":"Work","query":"secret search","format":"txt"}"#;
    v.edit("saveSearch", "Quarterly", filter).unwrap();
    assert!(v.edit("saveSearch", "Quarterly", filter).is_err());
    assert!(v
        .edit("saveSearch", "Invalid", r#"{"unknown":"test"}"#)
        .is_err());
    assert!(other.library().unwrap().searches.is_empty());
    assert!(
        !String::from_utf8_lossy(&fs::read(p("vault/library.bin")).unwrap())
            .contains("secret search")
    );
    v.backup(&p("backup")).unwrap();
    v.lock();
    for vault in [
        Vault::unlock(&p("vault"), pw).unwrap(),
        Vault::restore(&p("backup"), &p("copy"), pw, None).unwrap(),
    ] {
        let lib = vault.library().unwrap();
        assert!(lib.docs[0].favorite);
        assert_eq!(lib.pins, ["Work"]);
        assert_eq!(lib.searches["Quarterly"]["format"], "txt");
        vault.edit("deleteCatalog", "", "Work").unwrap();
        assert!(vault.library().unwrap().pins.is_empty());
        assert!(vault.library().unwrap().searches.is_empty());
        vault.edit("favorite", &id, "").unwrap();
        assert!(!vault.library().unwrap().docs[0].favorite);
        vault
            .edit("saveSearch", "Text", r#"{"format":"txt"}"#)
            .unwrap();
        vault.edit("removeSearch", "Text", "").unwrap();
        assert!(vault.library().unwrap().searches.is_empty());
    }
}
