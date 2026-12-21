package com.perseusoft.homefi.player

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The Tidal ids a media item carries (the Bundle itself is plain Android; the mapping is what can break). */
class TidalLinkExtrasTest {
    private fun roundTrip(artistId: String?, albumId: String?): Pair<String?, String?> {
        val stored = tidalLinkEntries(artistId, albumId)
        return tidalLinkId(TIDAL_ARTIST_ID_KEY, stored::get) to tidalLinkId(TIDAL_ALBUM_ID_KEY, stored::get)
    }

    @Test
    fun bothIdsComeBack() = assertEquals("8992" to "1234", roundTrip("8992", "1234"))

    @Test
    fun aMissingIdStaysMissing() {
        assertEquals("8992" to null, roundTrip("8992", null))
        assertEquals(null to "1234", roundTrip(null, "1234"))
    }

    @Test
    fun noIdsStoreNothingAndBlankCountsAsMissing() {
        assertTrue(tidalLinkEntries(null, null).isEmpty())
        assertNull(tidalLinkId(TIDAL_ARTIST_ID_KEY) { "  " })
    }
}
