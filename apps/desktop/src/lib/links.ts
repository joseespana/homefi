// Where "Go to artist" / "Go to album" leads for the song being heard. Pure, so it can be tested.

export type LinkKind = "artist" | "album";

/** The Tidal ids a played item carried (a `StreamItem`'s). */
export interface ItemLinks {
  artist_id?: string;
  album_id?: string;
}

export type LinkTarget =
  /** The item knows its Tidal page. */
  | { where: "tidal"; id: string }
  /** A file of the library: its own artist / album view. */
  | { where: "library" }
  /** Only the track's Tidal id is known (restored queue, ride): ask Tidal for the artist / album. */
  | { where: "resolve"; trackId: string };

export function linkTarget(kind: LinkKind, links: ItemLinks | undefined, tidalTrackId: string | null, inLibrary: boolean): LinkTarget | null {
  const id = kind === "artist" ? links?.artist_id : links?.album_id;
  if (id) return { where: "tidal", id };
  if (inLibrary) return { where: "library" };
  if (tidalTrackId) return { where: "resolve", trackId: tidalTrackId };
  return null;
}

/** What a context menu offers: a missing entry isn't shown. */
export interface GoLinks {
  artist?: () => void;
  album?: () => void;
}
