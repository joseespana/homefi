//! "Resume where you left off": the queue, the song and the second that were playing when the app closed,
//! saved as one small JSON file and given back the next time the app opens (paused, never playing by itself).
//!
//! One rule for every app (desktop, Android, iPhone): an entry plays its own file while it is there, else the
//! TIDAL song it came from (fetched again); an entry with neither is dropped. If the song that was playing is
//! dropped, the next one that survives takes its place, from its start.

use std::path::Path;

use serde::{Deserialize, Serialize};

/// The most entries a saved queue keeps (a few around the song playing and the rest after it).
pub const MAX_ENTRIES: usize = 500;
/// Songs already heard that are kept before the one playing when the queue is cut to [`MAX_ENTRIES`].
const KEEP_BEHIND: usize = 50;

/// One song of the saved queue.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
pub struct ResumeEntry {
    /// The file it plays (a library file, or the stream cache's copy of a TIDAL song).
    pub path: Option<String>,
    /// The TIDAL song it came from, to fetch it again when the file is gone.
    pub tidal_id: Option<String>,
    pub title: String,
    pub artist: String,
    pub album: String,
    pub cover_url: Option<String>,
    pub duration_ms: Option<u64>,
}

/// What was playing.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
pub struct ResumeState {
    pub entries: Vec<ResumeEntry>,
    /// The entry that was playing.
    pub index: usize,
    /// Where in it.
    pub position_ms: u64,
    pub shuffle: bool,
    /// `off`, `all` or `one`.
    pub repeat: String,
}

impl ResumeState {
    /// At most [`MAX_ENTRIES`] entries, keeping the one playing.
    pub fn bounded(mut self) -> Self {
        if self.entries.len() > MAX_ENTRIES {
            let from = self.index.saturating_sub(KEEP_BEHIND).min(self.entries.len() - MAX_ENTRIES);
            self.entries = self.entries.drain(from..from + MAX_ENTRIES).collect();
            self.index -= from;
        }
        self
    }

    /// What can still play: entries whose file is gone keep their TIDAL song (the file is forgotten), entries with
    /// neither are dropped. `None` when nothing is left.
    pub fn playable(mut self, has_file: impl Fn(&str) -> bool) -> Option<Self> {
        let mut kept = Vec::with_capacity(self.entries.len());
        let mut index = None;
        let mut same_song = false;
        for (i, mut entry) in std::mem::take(&mut self.entries).into_iter().enumerate() {
            if entry.path.as_deref().is_some_and(|p| !has_file(p)) {
                entry.path = None;
            }
            if entry.path.is_none() && entry.tidal_id.as_deref().is_none_or(str::is_empty) {
                continue;
            }
            if index.is_none() && i >= self.index {
                index = Some(kept.len());
                same_song = i == self.index;
            }
            kept.push(entry);
        }
        if kept.is_empty() {
            return None;
        }
        // the song playing and everything after it are gone: the last one left
        self.index = index.unwrap_or(kept.len() - 1);
        if !same_song {
            self.position_ms = 0;
        }
        self.entries = kept;
        Some(self)
    }
}

/// Saves `state` (an empty queue removes the file: nothing to resume).
pub fn save(path: &Path, state: &ResumeState) -> crate::Result<()> {
    if state.entries.is_empty() {
        return clear(path);
    }
    let state = state.clone().bounded();
    crate::paths::write_atomic(path, &serde_json::to_vec(&state)?)?;
    Ok(())
}

/// The saved state as it can play now ([`ResumeState::playable`]); `None` when there is none, it can't be read,
/// or nothing of it is left.
pub fn load(path: &Path) -> Option<ResumeState> {
    let saved: ResumeState = serde_json::from_slice(&std::fs::read(path).ok()?).ok()?;
    saved.playable(|p| Path::new(p).is_file())
}

/// Forgets what was playing.
pub fn clear(path: &Path) -> crate::Result<()> {
    match std::fs::remove_file(path) {
        Err(e) if e.kind() != std::io::ErrorKind::NotFound => Err(e.into()),
        _ => Ok(()),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn file(path: &str) -> ResumeEntry {
        ResumeEntry { path: Some(path.into()), title: path.into(), ..Default::default() }
    }

    fn tidal(id: &str, path: Option<&str>) -> ResumeEntry {
        ResumeEntry { path: path.map(Into::into), tidal_id: Some(id.into()), title: id.into(), ..Default::default() }
    }

    fn state(entries: Vec<ResumeEntry>, index: usize) -> ResumeState {
        ResumeState { entries, index, position_ms: 42_000, repeat: "off".into(), ..Default::default() }
    }

    #[test]
    fn a_gone_cache_file_falls_back_to_its_tidal_song_and_keeps_the_second() {
        let s = state(vec![file("/a"), tidal("7", Some("/cache/7.flac"))], 1);
        let back = s.playable(|p| p == "/a").unwrap();
        assert_eq!(back.index, 1);
        assert_eq!(back.position_ms, 42_000);
        assert_eq!(back.entries[1], tidal("7", None));
    }

    #[test]
    fn a_deleted_library_file_is_dropped_and_the_next_song_starts_from_zero() {
        let s = state(vec![file("/a"), file("/gone"), file("/c")], 1);
        let back = s.playable(|p| p != "/gone").unwrap();
        assert_eq!(back.entries, vec![file("/a"), file("/c")]);
        assert_eq!(back.index, 1);
        assert_eq!(back.position_ms, 0);
    }

    #[test]
    fn when_the_rest_is_gone_the_last_song_left_is_the_one() {
        let s = state(vec![file("/a"), file("/b"), file("/gone")], 2);
        let back = s.playable(|p| p != "/gone").unwrap();
        assert_eq!(back.index, 1);
        assert_eq!(back.position_ms, 0);
        assert!(state(vec![file("/gone")], 0).playable(|_| false).is_none());
    }

    #[test]
    fn a_long_queue_keeps_the_song_playing() {
        let entries: Vec<_> = (0..1200).map(|i| file(&format!("/{i}"))).collect();
        let back = state(entries, 700).bounded();
        assert_eq!(back.entries.len(), MAX_ENTRIES);
        assert_eq!(back.entries[back.index].title, "/700");
        assert_eq!(back.index, KEEP_BEHIND);
        let near_end = state((0..1200).map(|i| file(&format!("/{i}"))).collect(), 1190).bounded();
        assert_eq!(near_end.entries[near_end.index].title, "/1190");
    }

    #[test]
    fn saves_loads_and_an_empty_queue_forgets() {
        let dir = tempfile::tempdir().unwrap();
        let song = dir.path().join("song.flac");
        std::fs::write(&song, b"x").unwrap();
        let path = dir.path().join("resume.json");
        let s = state(vec![file(song.to_str().unwrap()), tidal("9", None)], 0);
        save(&path, &s).unwrap();
        assert_eq!(load(&path), Some(s));
        save(&path, &ResumeState::default()).unwrap();
        assert!(!path.exists());
        assert!(load(&path).is_none());
        clear(&path).unwrap();
    }
}
