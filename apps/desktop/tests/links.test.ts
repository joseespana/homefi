import assert from "node:assert/strict";
import { test } from "node:test";
import { linkTarget } from "../src/lib/links.ts";

test("a Tidal item opens its Tidal page, even when the file is in the library", () => {
  assert.deepEqual(linkTarget("artist", { artist_id: "8405" }, "1", true), { where: "tidal", id: "8405" });
  assert.deepEqual(linkTarget("album", { artist_id: "8405", album_id: "77" }, "1", true), { where: "tidal", id: "77" });
});

test("a library file without ids opens the library view", () => {
  assert.deepEqual(linkTarget("album", undefined, null, true), { where: "library" });
  assert.deepEqual(linkTarget("artist", { album_id: "77" }, "9", true), { where: "library" });
});

test("a streamed song without ids asks Tidal for them", () => {
  assert.deepEqual(linkTarget("artist", undefined, "42", false), { where: "resolve", trackId: "42" });
});

test("nothing is known: no link", () => {
  assert.equal(linkTarget("artist", undefined, null, false), null);
});
