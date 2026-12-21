//! "Resume where you left off" on the computer (the rule is `homefi_core::resume`): what plays is saved a few seconds
//! after it changes (and every 10 s of listening, and on quit); opening the app loads it back, paused at that second.
//! TIDAL songs still to come wait for Play before they are fetched.

use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;
use std::time::Duration;

use homefi_core::resume::{self, ResumeEntry, ResumeState};
use homefi_player::{RepeatMode, Snapshot, Status};
use tauri::{AppHandle, Manager};

use crate::commands::AppState;
use crate::stream::{self, StreamItem};

const FILE: &str = "resume.json";
/// How often the saver looks at the player.
const LOOK_EVERY: Duration = Duration::from_secs(3);
/// While playing, the second is saved this often (a crash loses at most this much).
const POSITION_EVERY_MS: u64 = 10_000;

/// The saver's switch: off until the saved queue is back, so it never overwrites it with the empty player of a start.
#[derive(Default)]
pub struct Resume {
    ready: AtomicBool,
}

fn file(app_dir: &Path) -> PathBuf {
    app_dir.join(FILE)
}

fn enabled(state: &AppState) -> bool {
    state.settings.lock().unwrap().resume_playback
}

/// The files of the saved queue: the start-up cache cleanup keeps them, however long ago they played.
pub fn files_to_keep(app_dir: &Path) -> Vec<PathBuf> {
    resume::load(&file(app_dir))
        .map(|s| s.entries.into_iter().filter_map(|e| e.path.map(PathBuf::from)).collect())
        .unwrap_or_default()
}

/// At start: brings back what was playing (when the setting is on), then starts saving.
pub fn start(app: &AppHandle) {
    app.manage(Resume::default());
    let state = app.state::<AppState>();
    let dir = app_dir(&state);
    let saved = if enabled(&state) { resume::load(&file(&dir)) } else { None };
    let Some(saved) = saved else {
        ready(app);
        return;
    };
    let app = app.clone();
    tauri::async_runtime::spawn(async move {
        restore(&app, saved).await;
        ready(&app);
    });
}

fn app_dir(state: &AppState) -> PathBuf {
    state.settings_path.parent().map(Path::to_path_buf).unwrap_or_default()
}

fn ready(app: &AppHandle) {
    app.state::<Resume>().ready.store(true, Ordering::SeqCst);
    tauri::async_runtime::spawn(saver(app.clone()));
}

fn item_of(entry: &ResumeEntry) -> StreamItem {
    StreamItem {
        id: entry.tidal_id.clone().unwrap_or_default(),
        title: entry.title.clone(),
        local: entry.path.clone(),
        artist: entry.artist.clone(),
        album: entry.album.clone(),
        cover_url: entry.cover_url.clone(),
        duration_ms: entry.duration_ms,
        explicit: false,
        artist_id: None,
        album_id: None,
        source: None,
    }
}

/// The queue goes back into the player, paused: the songs heard before that are still files, the one that was
/// playing, and the files right after it; from the first song that has to be fetched on, the rest waits for Play.
async fn restore(app: &AppHandle, saved: ResumeState) {
    let state = app.state::<AppState>();
    let ResumeState { mut entries, index, mut position_ms, shuffle, repeat } = saved;
    let tail_from = (index + 1..entries.len()).find(|&i| entries[i].path.is_none()).unwrap_or(entries.len());
    let tail: Vec<StreamItem> = entries.drain(tail_from..).map(|e| item_of(&e)).collect();
    let mut paths = Vec::with_capacity(entries.len());
    let mut at = 0;
    for (i, entry) in entries.iter().enumerate() {
        if i == index {
            at = paths.len();
        }
        let path = match &entry.path {
            Some(path) => PathBuf::from(path),
            // the song that was playing lost its file (the cache was cleared): fetched again, from its start
            None if i == index => match stream::resolve(app, &item_of(entry)).await {
                Ok(path) => {
                    position_ms = 0;
                    path
                }
                Err(e) => {
                    tracing::warn!("resume {}: {e}", entry.title);
                    position_ms = 0;
                    continue;
                }
            },
            // a song already heard that is gone: not worth fetching
            None => continue,
        };
        if let Some(id) = entry.tidal_id.clone() {
            crate::sound::remember(app, &path, None, Some(id));
        }
        paths.push(path);
    }
    if paths.is_empty() {
        return;
    }
    state.player.set_shuffle(shuffle);
    state.player.set_repeat(match repeat.as_str() {
        "all" => RepeatMode::All,
        "one" => RepeatMode::One,
        _ => RepeatMode::Off,
    });
    let at = at.min(paths.len() - 1);
    state.player.load(paths, at, position_ms, false);
    stream::resume_tail(app.clone(), tail);
}

/// What `snapshot` and the songs still to come are, as a saved queue.
fn state_of(app_state: &AppState, snapshot: &Snapshot) -> ResumeState {
    let cache = stream::cache_dir(app_state);
    let mut entries: Vec<ResumeEntry> = snapshot
        .queue
        .iter()
        .map(|path| {
            let track = app_state.track(path);
            ResumeEntry {
                path: Some(path.to_string_lossy().into_owned()),
                tidal_id: stream::tidal_id_of(&cache, path),
                title: track.as_ref().map(|t| t.title.clone()).unwrap_or_default(),
                artist: track.as_ref().map(|t| t.artist.clone()).unwrap_or_default(),
                album: track.as_ref().map(|t| t.album.clone()).unwrap_or_default(),
                cover_url: None,
                duration_ms: track.map(|t| t.duration_ms),
            }
        })
        .collect();
    if !entries.is_empty() {
        entries.extend(app_state.upcoming.lock().unwrap().iter().map(|u| ResumeEntry {
            tidal_id: Some(u.id.clone()),
            title: u.title.clone(),
            artist: u.artist.clone(),
            duration_ms: u.duration_ms,
            ..Default::default()
        }));
    }
    ResumeState {
        entries,
        index: snapshot.current.unwrap_or(0),
        position_ms: snapshot.position_ms,
        shuffle: snapshot.shuffle,
        repeat: match snapshot.repeat {
            RepeatMode::Off => "off",
            RepeatMode::All => "all",
            RepeatMode::One => "one",
        }
        .into(),
    }
}

/// What a saved queue is told apart by: a new queue, another song, play / pause, or more songs to come.
#[derive(PartialEq)]
struct Mark {
    queue: usize,
    current: Option<usize>,
    status: Status,
    upcoming: usize,
    enabled: bool,
}

async fn saver(app: AppHandle) {
    let mut last: Option<(Mark, u64)> = None;
    loop {
        tokio::time::sleep(LOOK_EVERY).await;
        let state = app.state::<AppState>();
        let snapshot = state.player.snapshot();
        let mark = Mark {
            // the queue is shared: a new one is a new pointer
            queue: Arc::as_ptr(&snapshot.queue).cast::<()>() as usize,
            current: snapshot.current,
            status: snapshot.status,
            upcoming: state.upcoming.lock().unwrap().len(),
            enabled: enabled(&state),
        };
        let moved =
            |at: u64| snapshot.status == Status::Playing && snapshot.position_ms.abs_diff(at) >= POSITION_EVERY_MS;
        if last.as_ref().is_some_and(|(m, at)| *m == mark && !moved(*at)) {
            continue;
        }
        let position = snapshot.position_ms;
        last = Some((mark, position));
        let app = app.clone();
        let _ = tauri::async_runtime::spawn_blocking(move || save(&app, &snapshot)).await;
    }
}

fn save(app: &AppHandle, snapshot: &Snapshot) {
    let state = app.state::<AppState>();
    let path = file(&app_dir(&state));
    let result = if enabled(&state) { resume::save(&path, &state_of(&state, snapshot)) } else { resume::clear(&path) };
    if let Err(e) = result {
        tracing::warn!("saving what plays: {e}");
    }
}

/// On quit: the exact second (once the saved queue was back; before that, the file is left as it was).
pub fn shutdown(app: &AppHandle) {
    let (Some(resume), Some(state)) = (app.try_state::<Resume>(), app.try_state::<AppState>()) else { return };
    if resume.ready.load(Ordering::SeqCst) {
        save(app, &state.player.snapshot());
    }
}
