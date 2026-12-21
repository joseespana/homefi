// "Go to artist" / "Go to album" for the song being heard (player header, buttons, context menu).
// Tidal songs open their Tidal page, library files their library view; a song that only has its
// Tidal id (restored queue, ride) asks Tidal once and remembers the answer.
import { api } from "./api";
import { linkTarget, type GoLinks, type LinkKind } from "./links";
import { albumKey, app } from "./state.svelte";

const OFFLINE = "You need a connection to open this on TIDAL";

class GoTo {
  /** The link whose button shows the spinner. */
  busy = $state<LinkKind | null>(null);

  private target(kind: LinkKind) {
    const t = app.current;
    if (!t) return null;
    return linkTarget(kind, app.currentLinks, app.currentTidalId, app.byPath.has(t.path));
  }

  /** Can this link be offered? (Views hide it while the player is someone else's room.) */
  can(kind: LinkKind): boolean {
    return !!app.current && this.target(kind) !== null;
  }

  /** The names in the player open their pages (Settings → Listening room). */
  get namesOpen(): boolean {
    return app.settings?.player_links ?? true;
  }

  private openTidal(kind: LinkKind, id: string) {
    app.view = { name: "tidal-item", kind, id, back: app.view };
  }

  async go(kind: LinkKind) {
    const track = app.current;
    const target = this.target(kind);
    if (!track || !target || this.busy) return;
    if (target.where === "tidal") return this.openTidal(kind, target.id);
    if (target.where === "library") {
      app.view = kind === "artist" ? { name: "artist", name_: (track.albumArtist || track.artist).trim() } : { name: "album", key: albumKey(track) };
      return;
    }
    const path = track.path;
    this.busy = kind;
    try {
      const links = await api.tidalTrackLinks(target.trackId);
      // the song changed while Tidal answered: the answer is for another one
      if (app.current?.path !== path) return;
      app.tidalByPath[path] = { id: target.trackId, artist_id: links.artist_id ?? undefined, album_id: links.album_id ?? undefined };
      const id = kind === "artist" ? links.artist_id : links.album_id;
      if (id) this.openTidal(kind, id);
      else app.notify(`Tidal doesn't list the ${kind} of this song`, true);
    } catch {
      if (app.current?.path === path) app.notify(OFFLINE, true);
    } finally {
      this.busy = null;
    }
  }

  /** Right-click menu of the player: only "Go to…" entries. */
  openMenu(e: MouseEvent) {
    if (!app.current) return;
    const go: GoLinks = {};
    if (this.can("artist")) go.artist = () => this.go("artist");
    if (this.can("album")) go.album = () => this.go("album");
    if (go.artist || go.album) app.openQueueMenu(e, app.current.title, null, undefined, undefined, go);
  }
}

export const goto = new GoTo();
