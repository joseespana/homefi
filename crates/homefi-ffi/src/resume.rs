//! "Resume where you left off" for the apps (see `homefi_core::resume`): the queue that was playing, saved and given
//! back as it can play now.

use std::path::Path;

use homefi_core::resume::{self, ResumeEntry, ResumeState};

use crate::Result;

/// One song of the saved queue: its file, else the TIDAL song it came from.
#[derive(Debug, Clone, uniffi::Record)]
pub struct ResumeSong {
    pub path: Option<String>,
    pub tidal_id: Option<String>,
    pub title: String,
    pub artist: String,
    pub album: String,
    pub cover_url: Option<String>,
    pub duration_ms: Option<u64>,
}

/// What was playing: the queue, the song (`index`) and where in it.
#[derive(Debug, Clone, uniffi::Record)]
pub struct ResumeQueue {
    pub songs: Vec<ResumeSong>,
    pub index: u32,
    pub position_ms: u64,
    pub shuffle: bool,
    /// `off`, `all` or `one`.
    pub repeat: String,
}

impl From<ResumeQueue> for ResumeState {
    fn from(q: ResumeQueue) -> Self {
        Self {
            entries: q
                .songs
                .into_iter()
                .map(|s| ResumeEntry {
                    path: s.path,
                    tidal_id: s.tidal_id,
                    title: s.title,
                    artist: s.artist,
                    album: s.album,
                    cover_url: s.cover_url,
                    duration_ms: s.duration_ms,
                })
                .collect(),
            index: q.index as usize,
            position_ms: q.position_ms,
            shuffle: q.shuffle,
            repeat: q.repeat,
        }
    }
}

impl From<ResumeState> for ResumeQueue {
    fn from(s: ResumeState) -> Self {
        Self {
            songs: s
                .entries
                .into_iter()
                .map(|e| ResumeSong {
                    path: e.path,
                    tidal_id: e.tidal_id,
                    title: e.title,
                    artist: e.artist,
                    album: e.album,
                    cover_url: e.cover_url,
                    duration_ms: e.duration_ms,
                })
                .collect(),
            index: u32::try_from(s.index).unwrap_or(u32::MAX),
            position_ms: s.position_ms,
            shuffle: s.shuffle,
            repeat: s.repeat,
        }
    }
}

/// Saves what is playing to `file` (an empty queue forgets it).
#[uniffi::export]
pub fn save_resume_queue(file: String, queue: ResumeQueue) -> Result<()> {
    Ok(resume::save(Path::new(&file), &queue.into())?)
}

/// What was playing, as it can play now; `None` when there is nothing to resume.
#[uniffi::export]
pub fn load_resume_queue(file: String) -> Option<ResumeQueue> {
    resume::load(Path::new(&file)).map(Into::into)
}

/// Forgets what was playing.
#[uniffi::export]
pub fn clear_resume_queue(file: String) -> Result<()> {
    Ok(resume::clear(Path::new(&file))?)
}
