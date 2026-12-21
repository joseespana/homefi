package com.perseusoft.homefi.ui.player

import android.content.Context
import android.widget.Toast
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.platform.LocalContext
import com.perseusoft.homefi.HomefiApplication
import com.perseusoft.homefi.R
import com.perseusoft.homefi.homefi
import com.perseusoft.homefi.library.albumKey
import com.perseusoft.homefi.player.NowPlaying
import com.perseusoft.homefi.player.isFilePath
import com.perseusoft.homefi.player.tidalId
import com.perseusoft.homefi.ui.library.LibraryTarget
import com.perseusoft.homefi.ui.tidal.TidalRoute
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

/** Which page of the song playing a "go to" action opens. */
enum class LinkKind { ARTIST, ALBUM }

/**
 * "Go to artist / album" for the song this phone plays: a Tidal song opens its Tidal page (asking the core for the
 * ids when the item doesn't carry them, e.g. a restored queue), a library file opens its library page.
 * One lookup at a time; its answer is dropped when the song changed meanwhile.
 */
@Stable
class PlayerLinks internal constructor(
    private val app: HomefiApplication,
    private val context: Context,
    private val scope: CoroutineScope,
    private val current: () -> NowPlaying?,
    private val onTidal: (TidalRoute) -> Unit,
    private val onLibrary: (LibraryTarget) -> Unit,
) {
    /** The kind being looked up (its button shows a spinner), null when idle. */
    var busy by mutableStateOf<LinkKind?>(null)
        private set

    private var job: Job? = null

    /** `true` when [kind] leads somewhere for the song playing (Tidal songs, files of the library). */
    fun available(song: NowPlaying?, kind: LinkKind): Boolean {
        song ?: return false
        return when {
            tidalId(song.mediaId) != null -> true
            isFilePath(song.mediaId) -> when (kind) {
                LinkKind.ARTIST -> libraryArtist(song).isNotBlank()
                LinkKind.ALBUM -> app.library.find(song.mediaId) != null
            }
            else -> false
        }
    }

    /** Opens the page; returns `true` when it has to ask the core first (a spinner shows meanwhile). */
    fun open(kind: LinkKind): Boolean {
        val song = current() ?: return false
        val trackId = tidalId(song.mediaId)
        if (trackId == null) {
            openLocal(song, kind)
            return false
        }
        val known = if (kind == LinkKind.ARTIST) song.artistId else song.albumId
        if (known != null) {
            onTidal(route(kind, known))
            return false
        }
        job?.cancel()
        busy = kind
        job = scope.launch {
            val id = try {
                val links = app.engine.trackLinks(trackId)
                if (kind == LinkKind.ARTIST) links.artistId else links.albumId
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                Toast.makeText(context, R.string.player_links_offline, Toast.LENGTH_SHORT).show()
                null
            } finally {
                busy = null
            }
            // the song changed while the core answered: the page would be for another song
            if (id != null && current()?.mediaId == song.mediaId) onTidal(route(kind, id))
        }
        return true
    }

    private fun route(kind: LinkKind, id: String): TidalRoute =
        if (kind == LinkKind.ARTIST) TidalRoute.Artist(id) else TidalRoute.Album(id)

    private fun libraryArtist(song: NowPlaying): String {
        val track = app.library.find(song.mediaId)
        return (track?.let { it.albumArtist.ifBlank { it.artist } } ?: song.artist).trim()
    }

    private fun openLocal(song: NowPlaying, kind: LinkKind) {
        when (kind) {
            LinkKind.ARTIST -> libraryArtist(song).takeIf { it.isNotBlank() }?.let { onLibrary(LibraryTarget.Artist(it)) }
            LinkKind.ALBUM -> app.library.find(song.mediaId)?.let { onLibrary(LibraryTarget.Album(albumKey(it))) }
        }
    }
}

/** The links of the player being drawn; null when it is a room's (the song isn't this phone's) or nothing handles them. */
val LocalPlayerLinks = staticCompositionLocalOf<PlayerLinks?> { null }

@Composable
internal fun rememberPlayerLinks(
    song: NowPlaying?,
    onOpenTidal: ((TidalRoute) -> Unit)?,
    onOpenLibrary: ((LibraryTarget) -> Unit)?,
): PlayerLinks? {
    if (onOpenTidal == null || onOpenLibrary == null) return null
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val latest = rememberUpdatedState(song)
    val tidal = rememberUpdatedState(onOpenTidal)
    val library = rememberUpdatedState(onOpenLibrary)
    return remember(scope) {
        PlayerLinks(context.homefi, context, scope, { latest.value }, { tidal.value(it) }, { library.value(it) })
    }
}
