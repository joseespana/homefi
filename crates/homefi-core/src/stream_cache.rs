//! Single Tidal tracks fetched for playback ("streaming") into a cache folder.
//!
//! Each track is downloaded with the regular engine (same quality handling,
//! tags and cover as a download) to `<dir>/<id>.<ext>`, so players get a plain
//! local file and playback stays bit-perfect and gapless. Used by the desktop
//! app and the Android bindings; the front end decides how big the cache may
//! grow and calls [`trim`].

use std::collections::HashMap;
use std::path::{Path, PathBuf};
use std::sync::{Arc, LazyLock, Mutex};

use crate::api::TidalApi;
use crate::config::Config;
use crate::download::{DownloadOptions, Downloader, Event};
use crate::error::{Error, Result};
use crate::quality::TrackQuality;
use crate::resource::{Resource, ResourceKind};

type Locks = Mutex<HashMap<PathBuf, Arc<tokio::sync::Mutex<()>>>>;

/// One fetch per track and folder at a time: two plays of the same track
/// (double tap, a new play while the previous one is still fetching) would
/// write the same temporary file, and the second would lose it.
static FETCHING: LazyLock<Locks> = LazyLock::new(Default::default);

/// Download options used for cached tracks: `<dir>/<id>.<ext>` with the cover
/// embedded, no lyrics, no side files, existing files reused.
pub fn options(config: &Config, dir: &Path, quality: TrackQuality) -> DownloadOptions {
    let mut opts = DownloadOptions::from_config(config);
    opts.download_dir = dir.to_path_buf();
    opts.scan_dir = dir.to_path_buf();
    opts.template_override = Some("{item.id}".into());
    opts.track_quality = quality;
    opts.skip_existing = true;
    opts.write_lrc_file = false;
    opts.fail_fast = false;
    opts.metadata.cover = true;
    opts.metadata.lyrics = false;
    opts.cover.save = false;
    opts.m3u.save = false;
    opts
}

/// Fetches track `id` into `dir` (or finds it there) and returns its path.
/// Concurrent calls for the same track and folder wait for each other.
pub async fn fetch(api: TidalApi, config: &Config, dir: &Path, id: &str, quality: TrackQuality) -> Result<PathBuf> {
    let resource = Resource::parse(&format!("track/{id}"))?;
    if resource.kind != ResourceKind::Track {
        return Err(Error::Stream(format!("`{id}` is not a track id")));
    }

    let entry = FetchEntry::new(dir.join(&resource.id));
    let lock = entry.lock();
    let _guard = lock.lock().await;
    let path = download(api, options(config, dir, quality), &resource).await?;
    touch(&path);
    Ok(path)
}

/// Marks a cached file as just played: age limits count from the last play, not the first fetch.
fn touch(path: &Path) {
    let now = std::time::SystemTime::now();
    if let Err(e) = std::fs::File::options().write(true).open(path).and_then(|f| f.set_modified(now)) {
        tracing::debug!("could not touch {}: {e}", path.display());
    }
}

/// Days a cached song is kept after its last play by default.
pub const DEFAULT_MAX_AGE_DAYS: u32 = 7;

/// `days` as an age limit; 0 means no limit (only the size bounds the cache).
pub fn max_age(days: u32) -> Option<std::time::Duration> {
    (days > 0).then(|| std::time::Duration::from_secs(u64::from(days) * 86_400))
}

/// Bytes the cache folder takes now.
pub fn usage(dir: &Path) -> u64 {
    cached_files(dir).iter().map(|f| f.1).sum()
}

/// Deletes every cached song except the ones in `keep` (playing, queued).
/// Returns the number of bytes freed.
pub fn clear(dir: &Path, keep: &[PathBuf]) -> u64 {
    trim_files(cached_files(dir), 0, None, keep)
}

fn cached_files(dir: &Path) -> Vec<(PathBuf, u64, std::time::SystemTime)> {
    let Ok(entries) = std::fs::read_dir(dir) else { return Vec::new() };
    entries
        .flatten()
        .filter_map(|e| {
            let meta = e.metadata().ok()?;
            meta.is_file().then(|| (e.path(), meta.len(), meta.modified().unwrap_or(std::time::UNIX_EPOCH)))
        })
        .collect()
}

/// This call's share of a track's lock in [`FETCHING`]. Dropping it (the fetch
/// finished, failed or was cancelled mid-way) forgets locks nobody waits on.
struct FetchEntry(Option<Arc<tokio::sync::Mutex<()>>>);

impl FetchEntry {
    fn new(key: PathBuf) -> Self {
        Self(Some(FETCHING.lock().unwrap_or_else(|e| e.into_inner()).entry(key).or_default().clone()))
    }

    fn lock(&self) -> Arc<tokio::sync::Mutex<()>> {
        self.0.clone().unwrap_or_default()
    }
}

impl Drop for FetchEntry {
    fn drop(&mut self) {
        drop(self.0.take());
        FETCHING.lock().unwrap_or_else(|e| e.into_inner()).retain(|_, l| Arc::strong_count(l) > 1);
    }
}

async fn download(api: TidalApi, opts: DownloadOptions, resource: &Resource) -> Result<PathBuf> {
    let found: Arc<Mutex<std::result::Result<PathBuf, String>>> =
        Arc::new(Mutex::new(Err("track not available".into())));
    let sink = found.clone();
    let observer = Arc::new(move |event: Event| {
        let result = match event {
            Event::Finished { path, .. } | Event::Exists { path, .. } => Ok(path),
            Event::Skipped { reason, .. } => Err(reason),
            Event::Failed { message, .. } => Err(message),
            _ => return,
        };
        *sink.lock().unwrap_or_else(|e| e.into_inner()) = result;
    });
    Downloader::new(api, opts, observer).run(std::slice::from_ref(resource)).await?;
    let result = found.lock().unwrap_or_else(|e| e.into_inner()).clone();
    result.map_err(Error::Stream)
}

/// Deletes the songs not played for `max_age` (when set), then the oldest ones
/// until `dir` fits in `limit` bytes, never touching the files in `keep` (e.g.
/// what the player has queued). Returns the number of bytes freed.
pub fn trim(dir: &Path, limit: u64, max_age: Option<std::time::Duration>, keep: &[PathBuf]) -> u64 {
    trim_files(cached_files(dir), limit, max_age, keep)
}

fn trim_files(
    mut files: Vec<(PathBuf, u64, std::time::SystemTime)>,
    limit: u64,
    max_age: Option<std::time::Duration>,
    keep: &[PathBuf],
) -> u64 {
    let oldest = max_age.and_then(|age| std::time::SystemTime::now().checked_sub(age));
    let mut total: u64 = files.iter().map(|f| f.1).sum();
    let mut freed = 0;
    files.sort_by_key(|f| f.2);
    for (path, size, modified) in files {
        let expired = oldest.is_some_and(|o| modified < o);
        if total <= limit && !expired {
            continue;
        }
        if keep.contains(&path) {
            continue;
        }
        if std::fs::remove_file(&path).is_ok() {
            total -= size;
            freed += size;
        }
    }
    freed
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::Duration;

    #[test]
    fn trim_keeps_queued_and_newest() {
        let dir = tempfile::tempdir().unwrap();
        let paths: Vec<PathBuf> = (0..4).map(|i| dir.path().join(format!("{i}.flac"))).collect();
        for p in &paths {
            std::fs::write(p, vec![0u8; 100]).unwrap();
            std::thread::sleep(Duration::from_millis(20));
        }
        assert_eq!(trim(dir.path(), 300, None, &paths[..1]), 100);
        assert!(paths[0].exists(), "queued file is kept");
        assert!(!paths[1].exists() && paths[2].exists() && paths[3].exists());
        assert_eq!(trim(&dir.path().join("missing"), 0, None, &[]), 0);
    }

    #[test]
    fn songs_not_played_for_the_age_limit_go_even_when_the_cache_fits() {
        let dir = tempfile::tempdir().unwrap();
        let old = dir.path().join("1.flac");
        let kept_old = dir.path().join("2.flac");
        let fresh = dir.path().join("3.flac");
        let eight_days_ago = std::time::SystemTime::now() - Duration::from_secs(8 * 86_400);
        for p in [&old, &kept_old, &fresh] {
            std::fs::write(p, vec![0u8; 100]).unwrap();
        }
        for p in [&old, &kept_old] {
            std::fs::File::options().write(true).open(p).unwrap().set_modified(eight_days_ago).unwrap();
        }
        assert_eq!(trim(dir.path(), u64::MAX, max_age(7), std::slice::from_ref(&kept_old)), 100);
        assert!(!old.exists() && kept_old.exists() && fresh.exists());
        assert_eq!(max_age(0), None, "0 days: no age limit");
        assert_eq!(usage(dir.path()), 200);
        assert_eq!(clear(dir.path(), std::slice::from_ref(&fresh)), 100);
        assert!(fresh.exists() && !kept_old.exists());
    }

    #[tokio::test]
    async fn cancelled_fetches_leave_no_lock_behind() {
        let key = PathBuf::from("/cache-test/42");
        let held = FetchEntry::new(key.clone());
        let lock = held.lock();
        let guard = lock.lock().await;
        // a second fetch waits on the lock, then is cancelled (dropped)
        let waiting = async {
            let entry = FetchEntry::new(key.clone());
            let lock = entry.lock();
            let _g = lock.lock().await;
        };
        assert!(tokio::time::timeout(std::time::Duration::from_millis(20), waiting).await.is_err());
        assert!(FETCHING.lock().unwrap().contains_key(&key));
        drop(guard);
        drop(lock);
        drop(held);
        assert!(!FETCHING.lock().unwrap().contains_key(&key));
    }

    #[test]
    fn options_write_one_file_per_id() {
        let opts = options(&Config::default(), Path::new("/cache"), TrackQuality::Max);
        assert_eq!(opts.template_override.as_deref(), Some("{item.id}"));
        assert_eq!(opts.track_quality, TrackQuality::Max);
        assert!(opts.skip_existing && !opts.m3u.save && !opts.cover.save && !opts.metadata.lyrics);
        assert_eq!(opts.download_dir, Path::new("/cache"));
    }
}
