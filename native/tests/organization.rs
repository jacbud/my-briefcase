use briefcase_core::vault::Vault;
use serde_json::json;
use std::fs;
#[test]
fn duplicates_batch_and_deadlines() {
    let root = tempfile::tempdir().unwrap();
    let p = |s: &str| root.path().join(s);
    let pw = "organization test";
    let (v, _) = Vault::create(&p("vault"), pw).unwrap();
    fs::write(p("one"), b"abc").unwrap();
    fs::write(p("two"), b"xyz").unwrap();
    let a = v.import(&p("one")).unwrap();
    assert!(v.duplicate(&p("two")).unwrap().is_none());
    let b = v.import(&p("two")).unwrap();
    fs::write(p("copy"), b"abc").unwrap();
    assert_eq!(v.duplicate(&p("copy")).unwrap().unwrap().name, "one");
    let batch = |ids: Vec<&str>, op: &str| {
        v.edit(
            "batch",
            "",
            &json!({"ids":ids,"op":op,"catalog":"Bills"}).to_string(),
        )
    };
    assert!(batch(vec![&a, "missing"], "trash").is_err());
    assert!(v.contents(&a).is_ok());
    v.edit("create", "", "Bills").unwrap();
    batch(vec![&a, &b], "move").unwrap();
    batch(vec![&a, &b], "star").unwrap();
    v.edit(
        "reminder",
        &a,
        r#"{"date":"2027-03-01","offsets":[1,7],"state":"active"}"#,
    )
    .unwrap();
    batch(vec![&a, &b], "trash").unwrap();
    assert!(v.duplicate(&p("one")).unwrap().unwrap().trash);
    batch(vec![&a, &b], "restore").unwrap();
    v.backup(&p("snapshot")).unwrap();
    let copy = Vault::restore(&p("snapshot"), &p("copy-vault"), pw, None).unwrap();
    let lib = copy.library().unwrap();
    assert!(lib
        .docs
        .iter()
        .all(|d| d.favorite && !d.trash && d.catalog == "Bills"));
    assert_eq!(lib.docs[1].reminder.as_ref().unwrap().offsets, vec![1, 7]);
}
#[test]
fn automatic_backups_are_verified_and_scoped() {
    let root = tempfile::tempdir().unwrap();
    let p = |s: &str| root.path().join(s);
    let pw = "organization test";
    let (v, _) = Vault::create(&p("vault"), pw).unwrap();
    fs::create_dir(p("backups")).unwrap();
    v.backup(&p("backups/manual.mbb")).unwrap();
    let config = json!({"folder":p("backups"),"days":1,"keep":2,"privacy":"private"});
    v.configure(&config.to_string()).unwrap();
    assert!(v.run_due(1000).unwrap());
    assert!(!v.run_due(1001).unwrap());
    assert!(v.run_due(87400).unwrap());
    assert!(v.run_due(173800).unwrap());
    assert_eq!(fs::read_dir(p("backups")).unwrap().count(), 3);
    assert!(p("backups/manual.mbb").exists());
    let restored = Vault::restore(&p("backups/manual.mbb"), &p("copy"), pw, None).unwrap();
    assert!(!restored.run_due(300000).unwrap());
    fs::rename(p("backups"), p("unavailable")).unwrap();
    assert!(v.run_due(300000).is_err());
    let mut changed = config.clone();
    changed["idle_minutes"] = json!(15);
    changed["lock_hidden"] = json!(false);
    v.configure(&changed.to_string()).unwrap();
    changed["idle_minutes"] = json!(2);
    assert!(v.configure(&changed.to_string()).is_err());
    fs::rename(p("unavailable"), p("backups")).unwrap();
    let replaced = fs::read_dir(p("backups"))
        .unwrap()
        .flatten()
        .map(|e| e.path())
        .find(|path| {
            path.file_name()
                .unwrap()
                .to_string_lossy()
                .starts_with("MyBriefcase-87400-")
        })
        .unwrap();
    fs::copy(p("backups/manual.mbb"), &replaced).unwrap();
    v.lock();
    assert!(Vault::unlock(&p("vault"), pw)
        .unwrap()
        .run_due(300000)
        .unwrap());
    assert!(replaced.exists());
}
