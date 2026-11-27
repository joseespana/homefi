//! HomeFi core library.
//!
//! Shared by the `homefi` CLI and the Android app (through `homefi-ffi`):
//! Tidal authentication, the API client, stream parsing, path templating,
//! audio tagging and the concurrent download engine.

pub mod ai;
pub mod album_versions;
pub mod api;
pub mod artwork;
pub mod audio;
pub mod auth;
pub mod catalog;
pub mod concert;
pub mod config;
pub mod dj;
pub mod download;
pub mod dsp;
pub mod error;
pub mod exercise;
pub mod export;
pub mod ffmpeg;
pub mod flac_tags;
pub mod humane;
pub mod json_dir;
pub mod library;
pub mod lyrics;
pub mod m3u;
pub mod metadata;
pub mod models;
pub mod party;
pub mod paths;
pub mod playlist;
pub mod quality;
pub mod remux;
pub mod resource;
pub mod resume;
pub mod session;
pub mod share;
pub mod stream;
pub mod stream_cache;
pub mod template;
pub mod text;
pub mod update;

pub use error::{Error, Result};

/// Version of the core crate (shared by the whole workspace).
pub const VERSION: &str = env!("CARGO_PKG_VERSION");
