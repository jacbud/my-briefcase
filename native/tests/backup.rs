use briefcase_core::vault::Vault;
use std::fs;
const PW: &str = "backup test password";
#[test]
fn roundtrip_and_failures() {
    let root = tempfile::tempdir().unwrap();
    let p = |name: &str| root.path().join(name);
    let (v, key) = Vault::create(&p("original"), PW).unwrap();
    let source = p("private-report.txt");
    fs::write(&source, b"private invoice details").unwrap();
    let id = v.import(&source).unwrap();
    v.edit("create", "", "Secret bills").unwrap();
    v.edit("move", &id, "Secret bills").unwrap();
    let trash = v.import(&source).unwrap();
    v.edit("trash", &trash, "").unwrap();
    let archive = p("backup.mbb");
    assert!(v.backup(&p("original/inside.mbb")).is_err());
    v.backup(&archive).unwrap();
    let raw = fs::read(&archive).unwrap();
    for needle in [
        "private-report",
        "private invoice",
        "Secret bills",
        PW,
        &key,
    ] {
        assert!(!String::from_utf8_lossy(&raw).contains(needle));
    }
    assert!(v.backup(&archive).is_err());
    assert_eq!(fs::read(&archive).unwrap(), raw);
    assert!(Vault::restore(&archive, &p("original"), PW, None).is_err());
    assert!(Vault::restore(&archive, &p("wrong"), "incorrect", None).is_err());
    assert!(!p("wrong").exists());
    let restored = Vault::restore(&archive, &p("copy"), PW, None).unwrap();
    assert_eq!(restored.library().unwrap().docs[1].catalog, "Secret bills");
    assert!(restored.contents(&trash).is_err());
    restored.edit("restore", &trash, "").unwrap();
    restored.export(&trash, &p("export")).unwrap();
    assert_eq!(fs::read(p("export")).unwrap(), fs::read(&source).unwrap());
    assert!(v.contents(&trash).is_err());
    restored.lock();
    Vault::unlock(&p("copy"), PW).unwrap().lock();
    let recovered =
        Vault::restore(&archive, &p("recovered"), "new test password", Some(&key)).unwrap();
    assert_eq!(
        &*recovered.contents(&id).unwrap(),
        b"private invoice details"
    );
    recovered.lock();
    Vault::unlock(&p("recovered"), "new test password")
        .unwrap()
        .lock();
    for n in [10, 180, raw.len() - 1, raw.len(), raw.len() + 1] {
        let mut data = raw.clone();
        if n == raw.len() {
            data.pop();
        } else if n > raw.len() {
            data.push(0);
        } else {
            data[n] ^= 1;
        }
        fs::write(p("bad"), data).unwrap();
        assert!(Vault::restore(&p("bad"), &p("partial"), PW, None).is_err());
        assert!(!p("partial").exists());
    }
    fs::remove_file(p("original").join(trash)).unwrap();
    assert!(v.backup(&p("missing")).is_err());
    assert!(!p("missing").exists());
}
#[test]
fn empty_vault() {
    let dir = tempfile::tempdir().unwrap();
    let p = |n: &str| dir.path().join(n);
    let (v, _) = Vault::create(&p("empty"), PW).unwrap();
    v.backup(&p("safe")).unwrap();
    assert!(Vault::restore(&p("safe"), &p("new"), PW, None)
        .unwrap()
        .library()
        .unwrap()
        .docs
        .is_empty());
}
