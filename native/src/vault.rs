use argon2::{Algorithm, Argon2, Params, Version};
use chacha20poly1305::{
    aead::{rand_core::RngCore, Aead, OsRng, Payload},
    KeyInit, XChaCha20Poly1305, XNonce,
};
use std::{
    fs::{self, File},
    io::{self, Read, Write},
    path::Path,
};
use zeroize::Zeroizing;

type Secret = Zeroizing<[u8; 32]>;
const MAGIC: &[u8; 8] = b"MBVAULT1";
// magic | salt | recovery envelope | password envelope
pub(crate) const END: usize = 8 + 16 + 72 + 72;
const RECOVERY: &[u8] = b"MBVAULT1/recovery";
const DATA: &[u8] = b"MBVAULT1/record";

pub struct Vault {
    pub(crate) root: std::path::PathBuf,
    pub(crate) token: String,
    pub(crate) header: [u8; END],
    key: Secret,
    _lease: File,
}
fn invalid() -> io::Error {
    io::Error::new(
        io::ErrorKind::InvalidData,
        "Invalid credentials or damaged vault",
    )
}
pub(crate) fn random<const N: usize>() -> io::Result<Zeroizing<[u8; N]>> {
    let mut bytes = Zeroizing::new([0; N]);
    OsRng
        .try_fill_bytes(&mut *bytes)
        .map_err(|_| io::Error::other("Random source unavailable"))?;
    Ok(bytes)
}
fn derive(password: &str, salt: &[u8]) -> io::Result<Secret> {
    let params = Params::new(65536, 3, 1, Some(32)).map_err(|_| invalid())?;
    let mut key = Zeroizing::new([0; 32]);
    Argon2::new(Algorithm::Argon2id, Version::V0x13, params)
        .hash_password_into(password.as_bytes(), salt, &mut *key)
        .map_err(|_| invalid())?;
    Ok(key)
}
fn encrypt(key: &[u8; 32], aad: &[u8], msg: &[u8]) -> io::Result<Vec<u8>> {
    let nonce = random::<24>()?;
    let mut out = nonce.to_vec();
    out.extend(
        XChaCha20Poly1305::new(key.into())
            .encrypt(XNonce::from_slice(&*nonce), Payload { msg, aad })
            .map_err(|_| invalid())?,
    );
    Ok(out)
}
fn decrypt(key: &[u8; 32], aad: &[u8], data: &[u8]) -> io::Result<Zeroizing<Vec<u8>>> {
    if data.len() < 40 {
        return Err(invalid());
    }
    let (nonce, msg) = data.split_at(24);
    XChaCha20Poly1305::new(key.into())
        .decrypt(XNonce::from_slice(nonce), Payload { msg, aad })
        .map(Zeroizing::new)
        .map_err(|_| invalid())
}
fn unwrap_key(key: &[u8; 32], aad: &[u8], data: &[u8]) -> io::Result<Secret> {
    let plain = decrypt(key, aad, data)?;
    let mut result = Zeroizing::new([0; 32]);
    if plain.len() != 32 {
        return Err(invalid());
    }
    result.copy_from_slice(&plain);
    Ok(result)
}
fn lease(path: &Path) -> io::Result<File> {
    let file = File::options()
        .create(true)
        .truncate(false)
        .read(true)
        .write(true)
        .open(path.join("session.lock"))?;
    fs2::FileExt::try_lock_exclusive(&file)?;
    Ok(file)
}
fn read_header(path: &Path) -> io::Result<[u8; END]> {
    let mut file = File::open(path.join("vault.bin"))?;
    if file.metadata()?.len() != END as u64 {
        return Err(invalid());
    }
    let mut header = [0; END];
    file.read_exact(&mut header)?;
    if &header[..8] != MAGIC {
        return Err(invalid());
    }
    Ok(header)
}
fn save(path: &Path, key: &Secret, password: &str, recovery: &[u8], new: bool) -> io::Result<()> {
    if password.chars().count() < 12 {
        return Err(io::Error::new(
            io::ErrorKind::InvalidInput,
            "Use at least 12 characters",
        ));
    }
    let salt = random::<16>()?;
    let wrapping = derive(password, &*salt)?;
    let mut header = MAGIC.to_vec();
    header.extend_from_slice(&*salt);
    header.extend_from_slice(recovery);
    header.extend(encrypt(&wrapping, &header, &**key)?);
    let mut tmp = tempfile::NamedTempFile::new_in(path)?;
    tmp.write_all(&header)?;
    tmp.as_file().sync_all()?;
    let dest = path.join("vault.bin");
    if new {
        tmp.persist_noclobber(dest)?;
    } else {
        tmp.persist(dest)?;
    }
    #[cfg(unix)]
    File::open(path)?.sync_all()?;
    Ok(())
}
impl Vault {
    pub fn create(path: &Path, password: &str) -> io::Result<(Self, Zeroizing<String>)> {
        if password.chars().count() < 12 {
            return Err(io::Error::new(
                io::ErrorKind::InvalidInput,
                "Use at least 12 characters",
            ));
        }
        fs::create_dir(path)?;
        let guard = lease(path)?;
        let key = random::<32>()?;
        let recovery = random::<32>()?;
        let envelope = encrypt(&recovery, RECOVERY, &*key)?;
        save(path, &key, password, &envelope, true)?;
        Ok((
            Self {
                key,
                _lease: guard,
                root: path.canonicalize()?,
                header: read_header(path)?,
                token: hex::encode(*random::<16>()?),
            },
            Zeroizing::new(hex::encode(recovery.as_slice())),
        ))
    }
    pub fn unlock(path: &Path, password: &str) -> io::Result<Self> {
        let guard = lease(path)?;
        let h = read_header(path)?;
        let wrapping = derive(password, &h[8..24])?;
        let key = unwrap_key(&wrapping, &h[..96], &h[96..])?;
        Ok(Self {
            key,
            _lease: guard,
            root: path.canonicalize()?,
            header: read_header(path)?,
            token: hex::encode(*random::<16>()?),
        })
    }
    pub fn recover(path: &Path, code: &str, password: &str) -> io::Result<Self> {
        let guard = lease(path)?;
        let h = read_header(path)?;
        let mut recovery = Zeroizing::new([0; 32]);
        hex::decode_to_slice(code.trim(), &mut *recovery).map_err(|_| invalid())?;
        let key = unwrap_key(&recovery, RECOVERY, &h[24..96])?;
        save(path, &key, password, &h[24..96], false)?;
        Ok(Self {
            key,
            _lease: guard,
            root: path.canonicalize()?,
            header: read_header(path)?,
            token: hex::encode(*random::<16>()?),
        })
    }
    pub fn lock(self) {
        drop(self)
    }
    pub(crate) fn bind(&self, aad: &[u8], bytes: &[u8]) -> io::Result<Vec<u8>> {
        encrypt(&self.key, aad, bytes)
    }
    pub(crate) fn unbind(&self, aad: &[u8], bytes: &[u8]) -> io::Result<Zeroizing<Vec<u8>>> {
        decrypt(&self.key, aad, bytes)
    }
    pub fn seal(&self, bytes: &[u8]) -> io::Result<Vec<u8>> {
        encrypt(&self.key, DATA, bytes)
    }
    pub fn open(&self, bytes: &[u8]) -> io::Result<Zeroizing<Vec<u8>>> {
        decrypt(&self.key, DATA, bytes)
    }
}
