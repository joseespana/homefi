package com.perseusoft.homefi.tv

import com.perseusoft.homefi.ui.tidal.TidalRoute
import android.widget.Toast
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Album
import androidx.compose.material.icons.rounded.Person
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import com.perseusoft.homefi.R
import com.perseusoft.homefi.homefi
import com.perseusoft.homefi.library.albumKey
import com.perseusoft.homefi.player.NowPlaying
import com.perseusoft.homefi.player.tidalId
import com.perseusoft.homefi.ui.Busy
import kotlinx.coroutines.Job
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

/**
 * Where the player's "Artist" / "Album" pills send the user: a TIDAL page or a library page, waiting
 * for the screen that draws it (Search or Library) to start. Main thread only; each screen takes
 * what is meant for it once, so a later visit never replays an old jump.
 */
internal object TvLinkHandoff {
    private var tidal: TidalRoute? = null
    private var libraryArtist: String? = null
    private var libraryAlbumKey: String? = null

    fun toTidal(route: TidalRoute) { tidal = route }

    fun toLibraryArtist(name: String) { libraryArtist = name; libraryAlbumKey = null }

    fun toLibraryAlbum(key: String) { libraryAlbumKey = key; libraryArtist = null }

    fun takeTidal(): TidalRoute? = tidal.also { tidal = null }

    fun takeLibraryArtist(): String? = libraryArtist.also { libraryArtist = null }

    fun takeLibraryAlbum(): String? = libraryAlbumKey.also { libraryAlbumKey = null }
}

private const val LINK_PILL_WIDTH_DP = 52
private const val LINK_PILL_HEIGHT_DP = 40

private enum class LinkAsk { ARTIST, ALBUM }

/**
 * The player's "Artist" and "Album" pills. A TIDAL track opens its page in Search (the ids come with the
 * item, or from the engine when it has none: a spinner shows meanwhile); a library file opens its artist or
 * album in the Library. [onGo] closes the player and switches section.
 */
@Composable
internal fun TvLinkPills(current: NowPlaying, onGo: (TvSection) -> Unit) {
    val app = LocalContext.current.homefi
    val scope = rememberCoroutineScope()
    val offline = stringResource(R.string.player_links_offline)
    val context = LocalContext.current
    var asked by remember(current.mediaId) { mutableStateOf<LinkAsk?>(null) }
    var job by remember(current.mediaId) { mutableStateOf<Job?>(null) }

    // a song change drops an answer that is still on its way
    DisposableEffect(current.mediaId) { onDispose { job?.cancel() } }

    fun openTidal(ask: LinkAsk, artistId: String?, albumId: String?) {
        val route = when (ask) {
            LinkAsk.ARTIST -> artistId?.let { TidalRoute.Artist(it) }
            LinkAsk.ALBUM -> albumId?.let { TidalRoute.Album(it) }
        } ?: return
        TvLinkHandoff.toTidal(route)
        onGo(TvSection.SEARCH)
    }

    fun go(ask: LinkAsk) {
        val tidal = tidalId(current.mediaId)
        if (tidal == null) {
            // a library file: its artist or album page in the Library
            val track = app.library.find(current.mediaId) ?: return
            when (ask) {
                LinkAsk.ARTIST -> TvLinkHandoff.toLibraryArtist(track.albumArtist.ifBlank { track.artist }.trim())
                LinkAsk.ALBUM -> TvLinkHandoff.toLibraryAlbum(albumKey(track))
            }
            onGo(TvSection.LIBRARY)
            return
        }
        val known = if (ask == LinkAsk.ARTIST) current.artistId else current.albumId
        if (known != null) return openTidal(ask, current.artistId, current.albumId)
        // no ids on the item (a restored queue, a ride, a HomeFi playlist): ask the engine once
        asked = ask
        job?.cancel()
        job = scope.launch {
            val links = runCatching { Busy.track { app.engine.trackLinks(tidal) } }.getOrNull()
            asked = null
            if (!isActive) return@launch
            val id = if (ask == LinkAsk.ARTIST) links?.artistId else links?.albumId
            if (id == null) Toast.makeText(context, offline, Toast.LENGTH_SHORT).show() else openTidal(ask, links?.artistId, links?.albumId)
        }
    }

    TvPill("", { go(LinkAsk.ARTIST) }, icon = Icons.Rounded.Person, height = LINK_PILL_HEIGHT_DP.dp, modifier = Modifier.width(LINK_PILL_WIDTH_DP.dp), description = stringResource(R.string.player_go_to_artist), busy = asked == LinkAsk.ARTIST)
    TvPill("", { go(LinkAsk.ALBUM) }, icon = Icons.Rounded.Album, height = LINK_PILL_HEIGHT_DP.dp, modifier = Modifier.width(LINK_PILL_WIDTH_DP.dp), description = stringResource(R.string.player_go_to_album), busy = asked == LinkAsk.ALBUM)
}
