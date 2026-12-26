#[allow(dead_code)]
fn pointer_width() -> usize {
    cfg_if::cfg_if! {
        if #[cfg(target_pointer_width = "64")] {
            64
        } else {
            32
        }
    }
}
