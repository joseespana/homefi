//! An artist page and track links against a mock Tidal server.

use std::sync::Arc;

use homefi_core::album_versions::{Lang, VersionPrefs};
use homefi_core::api::{TidalApi, TidalClient};
use homefi_core::catalog::{self, AlbumOrder};
use serde_json::{json, Value};
use wiremock::matchers::{method, path, query_param};
use wiremock::{Mock, MockServer, ResponseTemplate};

fn api(server: &MockServer) -> TidalApi {
    let base = server.uri();
    let client = TidalClient::new("token").with_base_urls(format!("{base}/v1"), format!("{base}/v2"));
    TidalApi::new(Arc::new(client), "1", "US")
}

fn album(id: i64, title: &str, date: &str) -> Value {
    json!({"id": id, "title": title, "releaseDate": date, "numberOfTracks": 10,
           "artist": {"id": 42, "name": "Band"}, "artists": [{"id": 42, "name": "Band"}]})
}

async fn mount(server: &MockServer, route: &str, filter: Option<&str>, items: Vec<Value>) {
    let mut mock = Mock::given(method("GET")).and(path(route));
    if let Some(f) = filter {
        mock = mock.and(query_param("filter", f));
    }
    mock.respond_with(ResponseTemplate::new(200).set_body_json(json!({
        "limit": 100, "offset": 0, "totalNumberOfItems": items.len(), "items": items
    })))
    .mount(server)
    .await;
}

#[tokio::test]
async fn artist_view_has_four_sections_in_order() {
    let server = MockServer::start().await;
    Mock::given(method("GET"))
        .and(path("/v1/artists/42"))
        .respond_with(ResponseTemplate::new(200).set_body_json(json!({"id": 42, "name": "Band", "picture": "abc"})))
        .mount(&server)
        .await;
    let track = json!({"id": 1, "title": "Hit", "artist": {"id": 42, "name": "Band"},
                       "album": {"id": 10, "title": "Old"}});
    mount(&server, "/v1/artists/42/toptracks", None, vec![track]).await;
    mount(
        &server,
        "/v1/artists/42/albums",
        Some("ALBUMS"),
        vec![album(10, "Old", "1990-01-01"), album(11, "New", "2020-05-05"), album(12, "Mid", "2005-03-03")],
    )
    .await;
    mount(&server, "/v1/artists/42/albums", Some("EPSANDSINGLES"), vec![album(20, "EP", "2021-01-01")]).await;
    mount(&server, "/v1/artists/42/albums", Some("COMPILATIONS"), vec![album(30, "Various", "2019-01-01")]).await;

    let api = api(&server);
    let prefs = VersionPrefs::default();
    let view = catalog::artist_view(&api, "42", AlbumOrder::NewestFirst, &prefs, Lang::En).await.unwrap();
    assert_eq!(view.header.title, "Band");
    assert_eq!(view.top_tracks.len(), 1);
    assert_eq!(view.top_tracks[0].artist_id.as_deref(), Some("42"));
    assert_eq!(view.top_tracks[0].album_id.as_deref(), Some("10"));
    let years: Vec<_> = view.albums.iter().map(|a| a.year).collect();
    assert_eq!(years, [Some(2020), Some(2005), Some(1990)]);
    assert_eq!(view.eps_and_singles.len(), 1);
    assert_eq!(view.compilations[0].title, "Various");

    let oldest = catalog::artist_view(&api, "42", AlbumOrder::OldestFirst, &prefs, Lang::En).await.unwrap();
    assert_eq!(oldest.albums[0].year, Some(1990));
    let tidal = catalog::artist_view(&api, "42", AlbumOrder::Tidal, &prefs, Lang::En).await.unwrap();
    assert_eq!(tidal.albums[0].id, "10");
}

#[tokio::test]
async fn track_links_come_from_the_track() {
    let server = MockServer::start().await;
    Mock::given(method("GET"))
        .and(path("/v1/tracks/5"))
        .respond_with(ResponseTemplate::new(200).set_body_json(json!({
            "id": 5, "title": "Song", "artists": [{"id": 42, "name": "Band"}],
            "album": {"id": 10, "title": "Old"}
        })))
        .mount(&server)
        .await;
    let links = catalog::track_links(&api(&server), "5").await.unwrap();
    assert_eq!(
        (links.artist_id.as_deref(), links.artist.as_str(), links.album_id.as_deref(), links.album.as_str()),
        (Some("42"), "Band", Some("10"), "Old")
    );
}
