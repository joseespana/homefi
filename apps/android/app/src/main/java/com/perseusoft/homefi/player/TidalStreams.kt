package com.perseusoft.homefi.player

import android.content.Context
import android.net.Uri
import androidx.annotation.OptIn
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.ResolvingDataSource
import com.perseusoft.homefi.core.HomefiException
import com.perseusoft.homefi.data.userMessage
import com.perseusoft.homefi.homefi
import com.perseusoft.homefi.ui.Busy
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import java.io.File
import java.io.IOException

/**
 * Tidal playback: `tidal://track/<id>` is fetched into the stream cache (the
 * whole file, like the desktop app) and played from there. The next tracks of
 * the queue are fetched ahead so they start without a wait.
 */
@OptIn(UnstableApi::class)
class TidalStreams(private val context: Context, private val scope: CoroutineScope) : ResolvingDataSource.Resolver {
    private val cache = context.homefi.streamCache
    private val dir = cache.dir

    private suspend fun fetch(id: String): String = context.homefi.engine.fetchStream(id, dir.absolutePath)

    /** Runs on ExoPlayer's loading thread, so blocking until the file is there is fine. */
    override fun resolveDataSpec(dataSpec: DataSpec): DataSpec {
        val uri = dataSpec.uri
        if (uri.scheme != "tidal") return dataSpec
        val id = uri.lastPathSegment ?: return dataSpec
        val path = try {
            Busy.trackBlocking { runBlocking(Dispatchers.IO) { fetch(id) } }
        } catch (e: HomefiException.Unplayable) {
            throw UnplayableStream(e.userMessage(), e) // the player skips it (PlaybackService.SkipUnplayable)
        } catch (e: Exception) {
            throw IOException(e.userMessage(), e) // shows in the player as a playback error
        }
        context.homefi.sound.streamReady(id, path)
        return dataSpec.withUri(Uri.fromFile(File(path)))
    }

    /**
     * The item can start at once: a local file, or a Tidal track already in the stream cache.
     * A crossfade only starts the next song when it is (else a normal transition).
     */
    fun ready(mediaId: String): Boolean {
        val id = tidalId(mediaId) ?: return true
        return dir.listFiles()?.any { it.nameWithoutExtension == id && it.length() > 0 } == true
    }

    /** Fetches the next [AHEAD] Tidal tracks and trims the cache (by age and size, as the settings say). */
    fun prefetch(player: Player) {
        val ids = (1..AHEAD).mapNotNull { offset ->
            val i = player.currentMediaItemIndex + offset
            if (i < player.mediaItemCount) tidalId(player.getMediaItemAt(i).mediaId) else null
        }
        val current = player.currentMediaItem?.mediaId?.let(::tidalId)
        scope.launch(Dispatchers.IO) {
            val kept = ids.mapNotNull { id -> runCatching { fetch(id) }.getOrNull()?.also { context.homefi.sound.streamReady(id, it) } }
            val playing = dir.listFiles()?.filter { current != null && it.nameWithoutExtension == current }?.map { it.absolutePath }.orEmpty()
            cache.inUse = kept + playing
            cache.trim()
        }
    }

    companion object {
        private const val AHEAD = 2
    }
}

/** A Tidal song this app can't play (Tidal won't stream it, or only as Dolby Atmos): skipped, not an error. */
class UnplayableStream(message: String, cause: Throwable) : IOException(message, cause)
