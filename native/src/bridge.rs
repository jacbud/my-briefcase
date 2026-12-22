use crate::vault::Vault;
use std::{io, path::Path, sync::Mutex};

static SESSION: Mutex<Option<Vault>> = Mutex::new(None);

/// Input is three UTF-8 fields separated by NUL, output is a 64-byte recovery code.
/// # Safety
/// Caller provides readable input of length len and a distinct writable 64-byte output.
#[no_mangle]
pub unsafe extern "C" fn briefcase_session(
    op: u32,
    input: *const u8,
    len: usize,
    output: *mut u8,
) -> i32 {
    if input.is_null() || output.is_null() || len > 65536 {
        return 4;
    }
    let bytes = unsafe { std::slice::from_raw_parts(input, len) };
    let Ok(text) = std::str::from_utf8(bytes) else {
        return 4;
    };
    let fields: Vec<_> = text.split('\0').collect();
    let [directory, password, recovery] = fields.as_slice() else {
        return 4;
    };
    let Ok(mut session) = SESSION.lock() else {
        return 4;
    };
    if op == 0 {
        *session = None;
        return 0;
    }
    if session.is_some() {
        return 2;
    }
    let path = Path::new(directory);
    if !path.is_absolute() {
        return 4;
    }
    let result = match op {
        1 => Vault::create(path, password).map(|(vault, code)| {
            unsafe {
                std::ptr::copy_nonoverlapping(code.as_ptr(), output, 64);
            }
            vault
        }),
        2 => Vault::unlock(path, password),
        3 => Vault::recover(path, recovery, password),
        _ => return 4,
    };
    match result {
        Ok(vault) => {
            *session = Some(vault);
            0
        }
        Err(e) => match e.kind() {
            io::ErrorKind::InvalidData => 1,
            io::ErrorKind::AlreadyExists | io::ErrorKind::WouldBlock => 2,
            io::ErrorKind::NotFound => 3,
            _ => 4,
        },
    }
}
