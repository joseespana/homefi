package com.perseusoft.homefi.data

import android.content.Context
import com.perseusoft.homefi.core.clearStreamCache
import com.perseusoft.homefi.core.streamCacheUsage
import com.perseusoft.homefi.core.trimStreamCache
import com.perseusoft.homefi.homefi
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import java.io.File

/** How long songs played from Tidal stay cached. The default matches `homefi_core::stream_cache`. */
object StreamCacheDefaults {
    const val DEFAULT_DAYS = 7
    /** What the phone and the TV offer, in days after the last play; 0 = until the cache is full. */
    val STEPS_DAYS = listOf(1, 3, 7, 30, 0)
    /** The phone's size limit (the TV sets its own in its settings). */
    const val PHONE_MAX_MB = 2048
}

/**
 * Songs played from Tidal without downloading them (the core's stream cache, apart from downloads and
 * the library): trimmed by age and size, measured and cleared for the settings screens. Phone and TV share it.
 */
class StreamCache(private val context: Context, private val settings: SettingsStore, scope: CoroutineScope) {
    /** Folder of the cache (inside the app's cache dir) the player and the DJ decks fetch into. */
    val dir: File = File(context.cacheDir, STREAM_DIR).also { it.mkdirs() }

    private val _usedBytes = MutableStateFlow<Long?>(null)
    /** Bytes on disk now; null until measured. */
    val usedBytes: StateFlow<Long?> = _usedBytes.asStateFlow()

    /** What the player holds now (playing, fetched ahead): a trim or a clear never deletes it. */
    @Volatile
    var inUse: List<String> = emptyList()

    private val busy = Mutex()

    init {
        // at start (songs not heard for the set days go, even on a day nothing plays) and on each new limit
        scope.launch {
            settings.settings.map { it.streamCacheDays to it.tv.streamCacheMb }.distinctUntilChanged().collect { trim() }
        }
    }

    /** Deletes the songs past their days, then the oldest beyond the size limit. */
    suspend fun trim() = busy.withLock {
        val s = settings.current
        val maxMb = if (context.homefi.deviceForm == DeviceForm.TV) s.tv.streamCacheMb else StreamCacheDefaults.PHONE_MAX_MB
        withContext(Dispatchers.IO) {
            runCatching { trimStreamCache(dir.absolutePath, maxMb.toULong() * MB, inUse, s.streamCacheDays.coerceAtLeast(0).toUInt()) }
        }
        measureLocked()
    }

    /** Measures again (a settings screen opens). */
    suspend fun refresh() = busy.withLock { measureLocked() }

    /** Deletes every cached song but the ones playing; false when it failed. */
    suspend fun clear(): Boolean = busy.withLock {
        val cleared = withContext(Dispatchers.IO) { runCatching { clearStreamCache(dir.absolutePath, inUse) }.isSuccess }
        measureLocked()
        cleared
    }

    private suspend fun measureLocked() {
        _usedBytes.value = withContext(Dispatchers.IO) { runCatching { streamCacheUsage(dir.absolutePath).toLong() }.getOrNull() }
    }

    companion object {
        const val STREAM_DIR = "stream"
        private const val MB = 1_048_576UL
    }
}
