use std::{
    ffi::{c_char, c_int, c_void, CStr},
    io::{self, Read, Write},
};
type Result<T> = std::result::Result<T, Box<dyn std::error::Error>>;

fn ocr(data: &[u8]) -> Result<String> {
    let mut reader = image::ImageReader::new(io::Cursor::new(data)).with_guessed_format()?;
    let mut limits = image::Limits::default();
    limits.max_image_width = Some(12000);
    limits.max_image_height = Some(12000);
    limits.max_alloc = Some(192 * 1024 * 1024);
    reader.limits(limits);
    let pixels = reader.decode()?.into_luma8();
    let (w, h) = pixels.dimensions();
    let root = std::env::current_exe()?
        .parent()
        .ok_or("missing directory")?
        .to_owned();
    std::env::set_current_dir(&root)?;
    // Only load the bundled DLLs. The C API copies the input and owns its result until TessDeleteText.
    unsafe {
        type Api = *mut c_void;
        let _lept = libloading::Library::new(root.join("leptonica-1.82.0.dll"))?;
        let lib = libloading::Library::new(root.join("tesseract50.dll"))?;
        let create = lib.get::<unsafe extern "C" fn() -> Api>(b"TessBaseAPICreate")?;
        let init = lib.get::<unsafe extern "C" fn(Api, *const c_char, *const c_char) -> c_int>(
            b"TessBaseAPIInit3",
        )?;
        let set = lib.get::<unsafe extern "C" fn(Api, *const u8, c_int, c_int, c_int, c_int)>(
            b"TessBaseAPISetImage",
        )?;
        let get = lib.get::<unsafe extern "C" fn(Api) -> *mut c_char>(b"TessBaseAPIGetUTF8Text")?;
        let release = lib.get::<unsafe extern "C" fn(*mut c_char)>(b"TessDeleteText")?;
        let delete = lib.get::<unsafe extern "C" fn(Api)>(b"TessBaseAPIDelete")?;
        let api = create();
        if api.is_null() {
            return Err("OCR unavailable".into());
        }
        if init(api, c"tessdata".as_ptr(), c"pol+eng".as_ptr()) != 0 {
            delete(api);
            return Err("models unavailable".into());
        }
        set(api, pixels.as_ptr(), w as i32, h as i32, 1, w as i32);
        let text = get(api);
        if text.is_null() {
            delete(api);
            return Err("recognition failed".into());
        }
        let output = CStr::from_ptr(text).to_string_lossy().into_owned();
        release(text);
        delete(api);
        Ok(output)
    }
}

#[cfg(windows)]
fn pdf(data: &[u8]) -> Result<String> {
    let doc = lopdf::Document::load_mem(data).ok();
    let mut text = String::new();
    let mut count = doc.as_ref().map(|d| d.get_pages().len()).unwrap_or(0);
    let mut page = 0;
    loop {
        if page >= 100 || text.len() > 524288 {
            return Err("document limit".into());
        }
        let embedded = doc
            .as_ref()
            .and_then(|d| d.extract_text(&[page + 1]).ok())
            .unwrap_or_default();
        if embedded.chars().any(|c| c.is_alphanumeric()) {
            text.push_str(&embedded);
        } else {
            let rendered = briefcase_core::render(data, page)?;
            count = u32::from_le_bytes(rendered[..4].try_into()?) as usize;
            text.push_str(&ocr(&rendered[4..])?);
        }
        text.push('\n');
        page += 1;
        if page as usize >= count {
            break;
        }
    }
    Ok(text)
}
fn main() -> Result<()> {
    let mut bytes = Vec::new();
    io::stdin().take(67108865).read_to_end(&mut bytes)?;
    if bytes.len() > 67108864 {
        return Err("file limit".into());
    }
    let output = match std::env::args().nth(1).as_deref() {
        Some("txt" | "csv") => String::from_utf8(bytes)?,
        #[cfg(windows)]
        Some("pdf") => pdf(&bytes)?,
        Some("jpg" | "jpeg" | "png" | "webp" | "tif" | "tiff" | "bmp") => ocr(&bytes)?,
        _ => return Err("unsupported".into()),
    };
    if output.len() > 524288 {
        return Err("text limit".into());
    }
    io::stdout().write_all(output.trim().as_bytes())?;
    Ok(())
}
