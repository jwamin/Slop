//! What the explorers show, and where: everything but the widgets.
pub mod icon;
pub mod map;
pub mod pictures;
pub mod speakers;
pub mod text;
pub mod ui;

use std::path::{Path, PathBuf};

/// Also accepts the folder that holds the app.
pub fn app_in(path: &Path) -> PathBuf {
    if path.join("Contents").is_dir() {
        return path.to_path_buf();
    }
    std::fs::read_dir(path)
        .ok()
        .into_iter()
        .flatten()
        .filter_map(|e| Some(e.ok()?.path()))
        .find(|p| p.extension().is_some_and(|x| x == "app") && p.join("Contents").is_dir())
        .unwrap_or_else(|| path.to_path_buf())
}
