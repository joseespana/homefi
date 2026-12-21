//! Playing from Tidal without adding tracks to the library.
//!
//! Each track is fetched just ahead of the player (same quality, tags and cover
//! as a download) into `<app dir>/stream-cache`, then appended to the player's
//! queue, so playback stays bit-perfect and gapless. Tracks that are already in
//! the library play from there. The cache is trimmed to [`CACHE_LIMIT`].

use std::path::{Path, PathBuf};
use std::sync::atomic::Ordering;
use std::time::Duration;

use homefi_core::stream_cache;
use serde::{Deserialize, Serialize};
use tauri::{AppHandle, Emitter, Manager, Runtime};

use crate::commands::AppState;

/// Tracks fetched ahead of the one playing. The next one is in the queue
/// while the current one plays, so a crossfade finds it ready when the
/// engine reads the end of the current track ahead (~16 s before it is
/// heard); if it isn't there yet, the transition is a normal one.
const AHEAD: usize = 2;
pub(crate) const CACHE_LIMIT: u64 = 3 * 1024 * 1024 * 1024;

/// A track to play: its Tidal id, or a local copy when the library has it.
/// The rest is what guests see of it while sharing (optional).
#[derive(Debug, Clone, Deserialize)]
pub struct StreamItem {
    pub id: String,
    pub title: String,
    pub local: Option<String>,
    #[serde(default)]
    pub artist: String,
    #[serde(default)]
    pub album: String,
    #[serde(default)]
    pub cover_url: Option<String>,
    #[serde(default)]
    pub duration_ms: Option<u64>,
    #[serde(default)]
    pub explicit: bool,
    /// Tidal ids of its artist and album (to open their pages). The frontend
    /// sends the item whole; the engine itself doesn't read them yet.
    #[serde(default)]
    #[allow(dead_code)]
    pub artist_id: Option<String>,
    #[serde(default)]
    #[allow(dead_code)]
    pub album_id: Option<String>,
    /// Where it was played from (album, playlist...), for taste layers.
    #[serde(default)]
    pub source: Option<homefi_core::dsp::SourceContext>,
}

/// A Tidal track of the stream that is not in the player's queue yet.
#[derive(Debug, Clone, Serialize)]
pub struct Upcoming {
    pub id: String,
    pub title: String,
    pub artist: String,
    pub duration_ms: Option<u64>,
}

/// Nothing left to fetch (a local play replaced the stream).
pub fn clear_upcoming(app: &AppHandle) {
    set_upcoming(app, &[]);
}

/// Publishes what is left to fetch (`stream-upcoming` event).
fn set_upcoming(app: &AppHandle, items: &[StreamItem]) {
    let list: Vec<Upcoming> = items
        .iter()
        .map(|i| Upcoming {
            id: i.id.clone(),
            title: i.title.clone(),
            artist: i.artist.clone(),
            duration_ms: i.duration_ms,
        })
        .collect();
    let state = app.state::<AppState>();
    *state.upcoming.lock().unwrap() = list.clone();
    let _ = app.emit("stream-upcoming", list);
}

#[derive(Debug, Clone, Serialize)]
#[serde(tag = "status", rename_all = "camelCase")]
pub enum StreamEvent {
    Loading { title: String },
    Ready,
    Failed { title: String, message: String },
}

pub fn cache_dir(state: &AppState) -> PathBuf {
    state.settings_path.with_file_name(CACHE_DIR)
}

/// The stream cache inside the app folder `app_dir` (before the state exists).
pub fn cache_dir_in(app_dir: &Path) -> PathBuf {
    app_dir.join(CACHE_DIR)
}

const CACHE_DIR: &str = "stream-cache";

/// What the stream cache keeps through a trim or a clear: the player's queue (the song playing included).
fn in_use(state: &AppState) -> Vec<PathBuf> {
    state.player.snapshot().queue.to_vec()
}

/// Bytes the songs played from Tidal take in the cache now.
#[tauri::command]
pub async fn stream_cache_usage(state: tauri::State<'_, AppState>) -> Result<u64, String> {
    let dir = cache_dir(&state);
    tokio::task::spawn_blocking(move || stream_cache::usage(&dir)).await.map_err(crate::commands::err)
}

/// Deletes the songs played from Tidal from the cache, except what is playing or queued.
/// Downloads and the library are elsewhere and never touched.
#[tauri::command]
pub async fn clear_stream_cache(state: tauri::State<'_, AppState>) -> Result<u64, String> {
    let (dir, keep) = (cache_dir(&state), in_use(&state));
    tokio::task::spawn_blocking(move || stream_cache::clear(&dir, &keep)).await.map_err(crate::commands::err)
}

/// Plays `items` in order, fetching from Tidal as the queue advances. Any
/// other `play` (local or Tidal) stops this one. Once this computer shares its
/// music, what is left goes to the shared queue instead.
pub fn play(app: AppHandle, items: Vec<StreamItem>) {
    let state = app.state::<AppState>();
    let generation = state.stream_generation.fetch_add(1, Ordering::SeqCst) + 1;
    tauri::async_runtime::spawn(async move {
        let state = app.state::<AppState>();
        let alive = || state.stream_generation.load(Ordering::SeqCst) == generation;
        // everything after the first is still to come
        set_upcoming(&app, items.get(1..).unwrap_or_default());
        let mut next = 0;
        while next < items.len() && alive() {
            if next > 0 && crate::share::host_takes_stream(&app, &items[next..]) {
                set_upcoming(&app, &[]);
                return;
            }
            // the player's queue holds exactly the tracks fetched so far
            let snapshot = state.player.snapshot();
            let (queued, current) = (snapshot.queue.len(), snapshot.current.unwrap_or(0));
            if next > 0 && (queued < next || next > current + AHEAD) {
                tokio::time::sleep(Duration::from_millis(500)).await;
                continue;
            }
            let item = &items[next];
            if next == 0 {
                let _ = app.emit("stream", StreamEvent::Loading { title: item.title.clone() });
            }
            match resolve(&app, item).await {
                Ok(path) if alive() => {
                    if next == 0 {
                        state.player.load(vec![path], 0, 0, true);
                        let _ = app.emit("stream", StreamEvent::Ready);
                    } else {
                        state.player.append(vec![path]);
                    }
                }
                Ok(_) => return,
                // replaced by another play: its errors are no longer interesting
                Err(_) if !alive() => return,
                Err(message) => {
                    tracing::warn!("stream {}: {message}", item.id);
                    let _ = app.emit("stream", StreamEvent::Failed { title: item.title.clone(), message });
                    if next == 0 && items.len() == 1 {
                        return;
                    }
                }
            }
            next += 1;
            if alive() {
                set_upcoming(&app, &items[next.min(items.len())..]);
            }
            // let the engine take the new track before reading the queue again
            tokio::time::sleep(Duration::from_millis(50)).await;
        }
    });
}

/// Plays `item` alone from `from_ms` once it is fetched (a quick listen to a song), replacing the queue and any
/// stream still being fetched. Answers the stream generation it took (the caller can tell later whether it is still
/// the one playing); a later play that replaced it while fetching wins, and this one then plays nothing.
pub async fn preview(app: &AppHandle, item: &StreamItem, from_ms: u64) -> Result<u64, String> {
    let state = app.state::<AppState>();
    let generation = state.stream_generation.fetch_add(1, Ordering::SeqCst) + 1;
    clear_upcoming(app);
    crate::sound::forget_sources(app);
    let path = resolve(app, item).await?;
    if state.stream_generation.load(Ordering::SeqCst) == generation {
        state.player.set_shuffle(false);
        state.player.load(vec![path], 0, from_ms, true);
    }
    Ok(generation)
}

/// Replaces everything after the track being heard with `items` (it keeps playing), fetching from Tidal as
/// the queue advances like [`play`]. The first [`AHEAD`] songs are fetched before anything changes, so a
/// failure leaves the queue as it was (`Err`); `before_apply` then runs (the caller's own state follows the
/// queue) and, when it answers `false`, nothing is replaced (`Ok(false)`). The rest is fetched by a task of
/// its own, which an older feeder or a later `play` / `replace_upcoming` cancels (the stream generation).
pub async fn replace_upcoming(
    app: &AppHandle,
    items: Vec<StreamItem>,
    before_apply: impl FnOnce() -> bool,
) -> Result<bool, String> {
    let state = app.state::<AppState>();
    let mut head = Vec::with_capacity(AHEAD);
    let mut last_error = None;
    let mut taken = 0;
    while head.len() < AHEAD && taken < items.len() {
        match resolve(app, &items[taken]).await {
            Ok(path) => head.push(path),
            Err(message) => {
                tracing::warn!("queue {}: {message}", items[taken].id);
                last_error = Some(message);
            }
        }
        taken += 1;
    }
    if head.is_empty() {
        return Err(last_error.unwrap_or_default());
    }
    if !before_apply() {
        return Ok(false);
    }
    let generation = state.stream_generation.fetch_add(1, Ordering::SeqCst) + 1;
    state.player.set_upcoming(head);
    let tail: Vec<StreamItem> = items.into_iter().skip(taken).collect();
    set_upcoming(app, &tail);
    if !tail.is_empty() {
        feed_tail(app.clone(), tail, generation);
    }
    Ok(true)
}

/// Appends `items` to the queue one by one, keeping [`AHEAD`] songs ahead of the one heard, until done or
/// until another stream takes over (`generation` no longer current).
fn feed_tail(app: AppHandle, items: Vec<StreamItem>, generation: u64) {
    tauri::async_runtime::spawn(async move {
        let state = app.state::<AppState>();
        let alive = || state.stream_generation.load(Ordering::SeqCst) == generation;
        let mut next = 0;
        while next < items.len() && alive() {
            let snapshot = state.player.snapshot();
            let ahead = snapshot.queue.len().saturating_sub(snapshot.current.unwrap_or(0) + 1);
            if ahead >= AHEAD {
                tokio::time::sleep(Duration::from_millis(500)).await;
                continue;
            }
            let item = &items[next];
            match resolve(&app, item).await {
                Ok(path) if alive() => state.player.append(vec![path]),
                Ok(_) => return,
                Err(_) if !alive() => return,
                Err(message) => {
                    tracing::warn!("stream {}: {message}", item.id);
                    let _ = app.emit("stream", StreamEvent::Failed { title: item.title.clone(), message });
                }
            }
            next += 1;
            if alive() {
                set_upcoming(&app, &items[next.min(items.len())..]);
            }
            tokio::time::sleep(Duration::from_millis(50)).await;
        }
    });
}

/// The rest of a resumed stream (see `crate::resume`): shown as still to come, and fetched only once the player plays,
/// so opening the app with no internet doesn't fail them one by one.
pub(crate) fn resume_tail(app: AppHandle, items: Vec<StreamItem>) {
    if items.is_empty() {
        return;
    }
    let state = app.state::<AppState>();
    let generation = state.stream_generation.fetch_add(1, Ordering::SeqCst) + 1;
    set_upcoming(&app, &items);
    tauri::async_runtime::spawn(async move {
        let state = app.state::<AppState>();
        while state.stream_generation.load(Ordering::SeqCst) == generation {
            if state.player.snapshot().status == homefi_player::Status::Playing {
                feed_tail(app.clone(), items, generation);
                return;
            }
            tokio::time::sleep(Duration::from_secs(1)).await;
        }
    });
}

/// The TIDAL song a stream-cache file is the copy of (`<cache>/<id>.<ext>`).
pub(crate) fn tidal_id_of(cache: &Path, path: &Path) -> Option<String> {
    (path.parent() == Some(cache)).then(|| path.file_stem()?.to_str().map(str::to_owned)).flatten()
}

/// Adds tracks to the queue without interrupting what plays: at the end, or
/// right after the current track (`next`). Tidal tracks are fetched first, one
/// by one in order; an empty queue starts playing.
pub async fn enqueue<R: Runtime>(app: &AppHandle<R>, items: Vec<StreamItem>, next: bool) -> Result<usize, String> {
    let state = app.state::<AppState>();
    let mut added = 0;
    let mut last_error = None;
    for item in &items {
        match resolve(app, item).await {
            Ok(path) => {
                add_to_queue(&state.player, path, next, added);
                added += 1;
            }
            Err(message) => {
                tracing::warn!("queue {}: {message}", item.id);
                last_error = Some(message);
            }
        }
    }
    match (added, last_error) {
        (0, Some(message)) => Err(message),
        _ => Ok(added),
    }
}

/// Several files at once: one look at the queue, one append (not one of each per file).
pub fn add_all_to_queue(player: &homefi_player::Player, paths: Vec<PathBuf>, next: bool) {
    if paths.is_empty() {
        return;
    }
    let snapshot = player.snapshot();
    if snapshot.queue.is_empty() {
        player.load(paths, 0, 0, true);
        return;
    }
    let len = snapshot.queue.len();
    let n = paths.len();
    player.append(paths);
    if next {
        let to = (snapshot.current.unwrap_or(0) + 1).min(len);
        for i in 0..n {
            if to + i < len + i {
                player.move_track(len + i, to + i);
            }
        }
    }
}

/// `nth` is how many tracks this request added before, so "play next" keeps their order.
pub fn add_to_queue(player: &homefi_player::Player, path: PathBuf, next: bool, nth: usize) {
    let snapshot = player.snapshot();
    if snapshot.queue.is_empty() {
        player.load(vec![path], 0, 0, true);
        return;
    }
    let len = snapshot.queue.len();
    player.append(vec![path]);
    if next {
        let to = (snapshot.current.unwrap_or(0) + 1 + nth).min(len);
        if to < len {
            player.move_track(len, to);
        }
    }
}

pub(crate) async fn resolve<R: Runtime>(app: &AppHandle<R>, item: &StreamItem) -> Result<PathBuf, String> {
    let path = fetch_or_local(app, item).await?;
    crate::sound::remember(app, &path, item.source.clone(), Some(item.id.clone()).filter(|id| !id.is_empty()));
    Ok(path)
}

/// The file of `item`: its local copy, or the stream cache's (fetched now when missing).
pub(crate) async fn fetch_or_local<R: Runtime>(app: &AppHandle<R>, item: &StreamItem) -> Result<PathBuf, String> {
    if let Some(local) = item.local.as_ref().map(PathBuf::from).filter(|p| p.exists()) {
        return Ok(local);
    }
    let state = app.state::<AppState>();
    let dir = cache_dir(&state);
    let path = fetch(&state, &dir, &item.id).await.map_err(crate::commands::err)?;
    let keep = in_use(&state);
    let max_age = stream_cache::max_age(state.settings().stream_cache_days);
    tokio::task::spawn_blocking(move || stream_cache::trim(&dir, CACHE_LIMIT, max_age, &keep));
    Ok(path)
}

/// Same quality, tags and cover as a download, one track per id at a time
/// (see [`stream_cache::fetch`]).
async fn fetch(state: &AppState, dir: &Path, id: &str) -> homefi_core::Result<PathBuf> {
    state.session.refresh(600, false).await?;
    let api = state.api()?;
    stream_cache::fetch(api, state.session.config(), dir, id, state.settings().quality).await
}
