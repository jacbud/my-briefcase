#[cfg(test)]
mod tests {
    #[test]
    fn supported_abi() {
        assert_eq!(super::briefcase_abi_version(), 1);
    }
}

#[no_mangle]
pub extern "C" fn briefcase_abi_version() -> u32 {
    1
}
mod bridge;
pub mod documents;
pub mod vault;
#[cfg(windows)]
pub use bridge::render;
mod backup;
pub mod review;

pub mod organization;
