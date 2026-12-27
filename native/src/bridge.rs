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
        4 => {
            #[derive(serde::Deserialize)]
            struct RestoreOptions {
                archive: String,
                key: Option<String>,
            }
            let Ok(options) = serde_json::from_str::<RestoreOptions>(recovery) else {
                return 4;
            };
            Vault::restore(
                Path::new(&options.archive),
                path,
                password,
                options.key.as_deref(),
            )
        }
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
#[cfg(windows)]
pub fn render(bytes: &[u8], page: u32) -> windows::core::Result<Vec<u8>> {
    render_at(bytes, page, 3200.0)
}
#[cfg(windows)]
fn render_at(bytes: &[u8], page: u32, limit: f32) -> windows::core::Result<Vec<u8>> {
    use windows::{
        Data::Pdf::{PdfDocument, PdfPageRenderOptions},
        Storage::Streams::{DataReader, DataWriter, InMemoryRandomAccessStream},
        Win32::System::WinRT::{RoInitialize, RoUninitialize, RO_INIT_MULTITHREADED},
    };
    struct Apartment;
    impl Drop for Apartment {
        fn drop(&mut self) {
            unsafe { RoUninitialize() }
        }
    }
    unsafe { RoInitialize(RO_INIT_MULTITHREADED)? };
    let _apartment = Apartment;
    let stream = InMemoryRandomAccessStream::new()?;
    let writer = DataWriter::CreateDataWriter(&stream)?;
    writer.WriteBytes(bytes)?;
    writer.StoreAsync()?.get()?;
    writer.DetachStream()?;
    stream.Seek(0)?;
    let pdf = PdfDocument::LoadFromStreamAsync(&stream)?.get()?;
    let item = pdf.GetPage(page)?;
    let options = PdfPageRenderOptions::new()?;
    let size = item.Size()?;
    let scale = limit / size.Width.max(size.Height).max(1.0);
    options.SetDestinationWidth((size.Width * scale).clamp(1.0, limit) as u32)?;
    options.SetDestinationHeight((size.Height * scale).clamp(1.0, limit) as u32)?;
    let out = InMemoryRandomAccessStream::new()?;
    item.RenderWithOptionsToStreamAsync(&out, &options)?.get()?;
    let len = out.Size()? as u32;
    out.Seek(0)?;
    let reader = DataReader::CreateDataReader(&out)?;
    reader.LoadAsync(len)?.get()?;
    let mut result = pdf.PageCount()?.to_le_bytes().to_vec();
    result.resize(4 + len as usize, 0);
    reader.ReadBytes(&mut result[4..])?;
    Ok(result)
}

#[cfg(windows)]
fn thumbnail(bytes: &[u8], pdf: bool) -> Option<Vec<u8>> {
    if pdf {
        let page = render_at(bytes, 0, 384.0).ok()?;
        return Some(page[4..].to_vec());
    }
    let mut reader = image::ImageReader::new(std::io::Cursor::new(bytes))
        .with_guessed_format()
        .ok()?;
    let mut limits = image::Limits::default();
    limits.max_image_width = Some(12000);
    limits.max_image_height = Some(12000);
    limits.max_alloc = Some(192 * 1024 * 1024);
    reader.limits(limits);
    let img = reader.decode().ok()?;
    let mut output = std::io::Cursor::new(Vec::new());
    img.thumbnail(384, 384)
        .write_to(&mut output, image::ImageFormat::Png)
        .ok()?;
    Some(output.into_inner())
}

#[derive(serde::Deserialize, Default)]
#[serde(default)]
struct Request {
    #[cfg(windows)]
    polish: bool,
    action: String,
    token: String,
    id: String,
    value: String,
    page: u32,
}
fn process(input: &[u8]) -> Option<Vec<u8>> {
    let q: Request = serde_json::from_slice(input).ok()?;
    #[cfg(windows)]
    match q.action.as_str() {
        "saveBackup" => {
            let time = std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .ok()?
                .as_secs();
            return serde_json::to_vec(
                &rfd::FileDialog::new()
                    .set_title(if q.polish {
                        "Utwórz zaszyfrowaną kopię poza sejfem"
                    } else {
                        "Create encrypted backup outside the vault"
                    })
                    .add_filter(
                        if q.polish {
                            "Kopia zapasowa MyBriefcase"
                        } else {
                            "MyBriefcase backup"
                        },
                        &["mbb"],
                    )
                    .set_file_name(format!("MyBriefcase-{time}.mbb"))
                    .save_file(),
            )
            .ok();
        }
        "pickBackup" => {
            return serde_json::to_vec(
                &rfd::FileDialog::new()
                    .set_title(if q.polish {
                        "Przywróć zaszyfrowaną kopię"
                    } else {
                        "Restore encrypted backup"
                    })
                    .add_filter(
                        if q.polish {
                            "Kopia zapasowa MyBriefcase"
                        } else {
                            "MyBriefcase backup"
                        },
                        &["mbb"],
                    )
                    .pick_file(),
            )
            .ok()
        }
        "pickSchedule" => {
            return serde_json::to_vec(
                &rfd::FileDialog::new()
                    .set_title(if q.polish {
                        "Wybierz folder automatycznych kopii zapasowych"
                    } else {
                        "Choose automatic backup folder"
                    })
                    .pick_folder(),
            )
            .ok()
        }
        "pickParent" => {
            return serde_json::to_vec(
                &rfd::FileDialog::new()
                    .set_title(if q.polish {
                        "Wybierz folder nadrzędny nowego sejfu"
                    } else {
                        "Choose parent folder for a new vault"
                    })
                    .pick_folder(),
            )
            .ok()
        }
        "pick" => {
            return serde_json::to_vec(&rfd::FileDialog::new().pick_files().unwrap_or_default())
                .ok()
        }
        "save" => {
            return serde_json::to_vec(
                &rfd::FileDialog::new()
                    .set_title(if q.polish {
                        "Eksportuj niezaszyfrowaną kopię"
                    } else {
                        "Export unencrypted copy"
                    })
                    .set_file_name(&q.value)
                    .save_file(),
            )
            .ok()
        }
        _ => (),
    }
    let session = SESSION.lock().ok()?;
    let v = session.as_ref()?;
    if q.action != "start" && q.token != v.token {
        return None;
    }
    match q.action.as_str() {
        "start" | "list" => (),
        "readText" => return serde_json::to_vec(&v.read_text(&q.id).ok()?).ok(),
        "cacheText" => {
            v.cache_text(&q.id, &q.value).ok()?;
            return Some(b"true".to_vec());
        }
        "configure" => v.configure(&q.value).ok()?,
        "runDue" => {
            let now = std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .ok()?
                .as_secs();
            return serde_json::to_vec(&v.run_due(now).ok()?).ok();
        }
        "import" | "importCopy" => {
            if q.action == "import" {
                if let Some(doc) = v.duplicate(Path::new(&q.value)).ok()? {
                    return serde_json::to_vec(&serde_json::json!({"duplicate":doc})).ok();
                }
            }
            v.import(Path::new(&q.value)).ok()?;
        }
        "backup" => {
            v.backup(Path::new(&q.value)).ok()?;
            return Some(b"true".to_vec());
        }
        "export" => v.export(&q.id, Path::new(&q.value)).ok()?,
        "preview" => return Some(v.contents(&q.id).ok()?.to_vec()),
        #[cfg(windows)]
        "thumbnail" => {
            let bytes = v.contents(&q.id).ok()?;
            drop(session);
            let pdf = q.value == "pdf";
            return std::thread::spawn(move || thumbnail(&bytes, pdf))
                .join()
                .ok()?;
        }
        #[cfg(windows)]
        "pdf" => {
            let bytes = v.contents(&q.id).ok()?;
            drop(session);
            return std::thread::spawn(move || render(&bytes, q.page).ok())
                .join()
                .ok()?;
        }
        _ => v.edit(&q.action, &q.id, &q.value).ok()?,
    }
    let lib = v.library().ok()?;
    serde_json::to_vec(
        &serde_json::json!({"settings":v.settings().ok().map(|s|s.options),"token":v.token,"catalogs":lib.catalogs,"docs":lib.docs,"relationships":lib.relationships,"templates":lib.templates,"entities":lib.entities,"pins":lib.pins,"searches":lib.searches}),
    )
    .ok()
}

/// # Safety
/// Caller provides a readable request and a writable usize. Release result once with briefcase_free.
#[no_mangle]
pub unsafe extern "C" fn briefcase_documents(
    input: *const u8,
    len: usize,
    size: *mut usize,
) -> *mut u8 {
    if len > 4194304 || input.is_null() || size.is_null() {
        return std::ptr::null_mut();
    }
    let bytes = unsafe { std::slice::from_raw_parts(input, len) };
    let Some(data) = process(bytes) else {
        return std::ptr::null_mut();
    };
    unsafe { *size = data.len() };
    Box::into_raw(data.into_boxed_slice()).cast()
}
/// # Safety
/// Only accepts an outstanding buffer and its exact length from briefcase_documents.
#[no_mangle]
pub unsafe extern "C" fn briefcase_free(data: *mut u8, len: usize) {
    use zeroize::Zeroize;
    if !data.is_null() {
        let mut buf = unsafe { Box::from_raw(std::ptr::slice_from_raw_parts_mut(data, len)) };
        buf.zeroize();
    }
}
