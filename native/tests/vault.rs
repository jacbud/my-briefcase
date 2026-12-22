use briefcase_core::vault::Vault;
use std::fs;

#[test]
fn independent_sessions_and_recovery() {
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("first");
    let other = dir.path().join("second");
    let old = "a long first password";
    let new = "a long second password";
    let (vault, recovery) = Vault::create(&path, old).unwrap();
    let (second, wrong_key) = Vault::create(&other, old).unwrap();
    assert_ne!(*recovery, *wrong_key);
    assert!(Vault::unlock(&path, old).is_err());
    assert!(Vault::create(&path, old).is_err());
    let protected = vault.seal(b"private invoice").unwrap();
    assert!(second.open(&protected).is_err());
    vault.lock();
    assert!(Vault::unlock(&path, "incorrect").is_err());
    let before = fs::read(path.join("vault.bin")).unwrap();
    assert!(Vault::recover(&path, &wrong_key, new).is_err());
    assert_eq!(fs::read(path.join("vault.bin")).unwrap(), before);
    let restored = Vault::recover(&path, &recovery, new).unwrap();
    assert_eq!(&*restored.open(&protected).unwrap(), b"private invoice");
    restored.lock();
    assert!(Vault::unlock(&path, old).is_err());
    let reopened = Vault::unlock(&path, new).unwrap();
    assert_eq!(&*reopened.open(&protected).unwrap(), b"private invoice");
    reopened.lock();
    let mut damaged = fs::read(path.join("vault.bin")).unwrap();
    damaged[40] ^= 1;
    fs::write(path.join("vault.bin"), damaged).unwrap();
    assert!(Vault::unlock(&path, new).is_err());
}
