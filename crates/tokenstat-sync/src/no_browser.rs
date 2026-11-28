// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
//

use std::path::{Path, PathBuf};
use std::sync::OnceLock;

#[cfg(unix)]
const OPENERS: &[&str] = &[
    "open",
    "xdg-open",
    "x-www-browser",
    "www-browser",
    "sensible-browser",
    "gnome-open",
    "kde-open",
    "wslview",
];

#[cfg(unix)]
const STAND_IN: &str = "#!/bin/sh\nexit 1\n";

fn folder() -> Option<&'static Path> {
    static FOLDER: OnceLock<Option<PathBuf>> = OnceLock::new();
    FOLDER
        .get_or_init(|| {
            let dir = tokenstat_paths::data_dir()?.join("no-browser");
            prepare(&dir).then_some(dir)
        })
        .as_deref()
}

#[cfg(unix)]
fn prepare(dir: &Path) -> bool {
    use std::os::unix::fs::PermissionsExt;
    if std::fs::create_dir_all(dir).is_err() {
        return false;
    }
    OPENERS.iter().all(|name| {
        let path = dir.join(name);
        let current = std::fs::read_to_string(&path).ok();
        if current.as_deref() != Some(STAND_IN) {
            let staged = dir.join(format!(".{name}.{}", std::process::id()));
            if std::fs::write(&staged, STAND_IN).is_err()
                || std::fs::rename(&staged, &path).is_err()
            {
                let _ = std::fs::remove_file(&staged);
                return false;
            }
        }
        std::fs::set_permissions(&path, std::fs::Permissions::from_mode(0o755)).is_ok()
    })
}

#[cfg(not(unix))]
fn prepare(_dir: &Path) -> bool {
    false
}

pub fn path_var(path: &str) -> String {
    let Some(dir) = folder() else {
        return path.to_string();
    };
    let mut dirs = vec![dir.to_path_buf()];
    dirs.extend(std::env::split_paths(path).filter(|part| part != dir));
    std::env::join_paths(dirs)
        .ok()
        .and_then(|value| value.into_string().ok())
        .unwrap_or_else(|| path.to_string())
}

pub fn environment() -> Vec<(String, String)> {
    #[cfg(unix)]
    let browser = folder()
        .map(|dir| dir.join("open").to_string_lossy().into_owned())
        .unwrap_or_else(|| "/usr/bin/false".to_string());
    #[cfg(not(unix))]
    let browser = String::new();
    vec![("BROWSER".to_string(), browser)]
}

#[cfg(all(test, unix))]
mod tests {
    use super::*;

    #[test]
    fn stand_ins_open_nothing_and_fail() {
        let dir = std::env::temp_dir().join(format!("tokenstat-no-browser-{}", std::process::id()));
        assert!(prepare(&dir));
        assert!(prepare(&dir), "a second run keeps the same files");
        for name in OPENERS {
            let status = std::process::Command::new(dir.join(name))
                .arg("https://example.invalid/")
                .status()
                .expect("stand-in runs");
            assert!(!status.success(), "{name} must fail");
        }
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn open_resolves_to_the_stand_in_first() {
        let dir =
            std::env::temp_dir().join(format!("tokenstat-no-browser-path-{}", std::process::id()));
        assert!(prepare(&dir));
        let path = std::env::join_paths([dir.clone(), PathBuf::from("/usr/bin")])
            .expect("joins")
            .into_string()
            .expect("utf8");
        let found = std::env::split_paths(&path)
            .map(|part| part.join("open"))
            .find(|candidate| candidate.is_file())
            .expect("an open exists");
        assert_eq!(found, dir.join("open"));
        let _ = std::fs::remove_dir_all(&dir);
    }
}
