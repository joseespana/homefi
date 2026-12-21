package com.perseusoft.homefi.data

import android.content.Context
import com.perseusoft.homefi.core.AlbumEditionPref
import com.perseusoft.homefi.core.AlbumExplicitPref
import com.perseusoft.homefi.core.AlbumSpatialPref
import com.perseusoft.homefi.core.AlbumVersionPrefs
import com.perseusoft.homefi.core.ArtistAlbumOrder
import com.perseusoft.homefi.core.AudioQuality
import com.perseusoft.homefi.core.EqProfile
import com.perseusoft.homefi.core.EqSettings
import com.perseusoft.homefi.core.eqDefaultSettings
import com.perseusoft.homefi.core.eqSettingsFromJson
import com.perseusoft.homefi.core.eqSettingsToJson
import com.perseusoft.homefi.core.LoudnessSettings
import com.perseusoft.homefi.core.CrossfadeSettings
import com.perseusoft.homefi.core.DjSettings
import com.perseusoft.homefi.core.ExerciseSettings
import com.perseusoft.homefi.core.exerciseDefaultSettings
import com.perseusoft.homefi.core.exerciseSettingsClamped
import com.perseusoft.homefi.core.exerciseSettingsFromJson
import com.perseusoft.homefi.core.exerciseSettingsToJson
import com.perseusoft.homefi.core.DjSection
import com.perseusoft.homefi.core.DjSectionKind
import com.perseusoft.homefi.core.SfxKind
import com.perseusoft.homefi.core.djDefaultSettings
import com.perseusoft.homefi.core.djSettingsClamped
import com.perseusoft.homefi.core.djSettingsFromJson
import com.perseusoft.homefi.core.djSettingsToJson
import com.perseusoft.homefi.core.PlaylistSettings
import com.perseusoft.homefi.core.playlistDefaultSettings
import com.perseusoft.homefi.core.playlistSettingsClamped
import com.perseusoft.homefi.core.playlistSettingsFromJson
import com.perseusoft.homefi.core.playlistSettingsToJson
import com.perseusoft.homefi.core.crossfadeDefaultSettings
import com.perseusoft.homefi.core.crossfadeSettingsFromJson
import com.perseusoft.homefi.core.crossfadeSettingsToJson
import com.perseusoft.homefi.core.TasteSettings
import com.perseusoft.homefi.core.loudnessDefaultSettings
import com.perseusoft.homefi.core.loudnessSettingsFromJson
import com.perseusoft.homefi.core.loudnessSettingsToJson
import com.perseusoft.homefi.core.MigratedSound
import com.perseusoft.homefi.core.tasteDefaultSettings
import com.perseusoft.homefi.core.tasteMigrate
import com.perseusoft.homefi.core.tasteSettingsFromJson
import com.perseusoft.homefi.core.tasteSettingsToJson
import org.json.JSONObject
import com.perseusoft.homefi.core.ShareAddMode
import com.perseusoft.homefi.core.ShareEditMode
import com.perseusoft.homefi.core.SharePermissions
import com.perseusoft.homefi.core.ShareQueueOrder
import com.perseusoft.homefi.core.ShareSkipMode
import com.perseusoft.homefi.share.net.ShareNetworkMode
import com.perseusoft.homefi.ui.player.DanceId
import com.perseusoft.homefi.ui.player.HairStyle
import com.perseusoft.homefi.ui.player.Headbang
import com.perseusoft.homefi.ui.player.Mood
import com.perseusoft.homefi.ui.player.Specials
import com.perseusoft.homefi.ui.player.Temper
import com.perseusoft.homefi.ui.player.Turns
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

enum class ThemeMode { SYSTEM, LIGHT, DARK }

/**
 * How much the app moves (same values as the desktop). AUTO is FULL unless the system asks
 * for less ("Remove animations"), then SUBTLE; SUBTLE is short fades only; OFF none.
 */
enum class Motion { AUTO, FULL, SUBTLE, OFF }

/** How wide the Settings content column may grow: 640 dp, or 840 dp (same choice as the desktop). */
enum class SettingsWidth { COMFORTABLE, WIDE }

/** How the full-screen player is laid out. */
/** Look of the player's seek bar. */
enum class ProgressStyle { CLASSIC, WAVY, WAVEFORM, NEON, LED, MINIMAL }

enum class ProgressThickness { THIN, MEDIUM, THICK }

enum class PlayerLayout { CLASSIC, IMMERSIVE, VINYL, STUDIO, RETRO_AMP, LUNA, ALUMINUM, WEB2000 }

/** Shade under the title in the immersive layout; AUTO follows how light the cover is there. */
enum class ImmersiveShade { AUTO, STRONG, SOFT, OFF }

/** How the lyrics view shows a song: the whole text, or one big line filling as it's sung. */
enum class LyricsMode { NORMAL, KARAOKE }

enum class LyricsSize { SMALL, MEDIUM, LARGE }

/** How the player's signal chain reads: one line of nodes, or nodes with a caption above. */
enum class SignalStyle(val key: String) {
    COMPACT("compact"),
    DETAILED("detailed");

    companion object {
        fun of(key: String?): SignalStyle = entries.firstOrNull { it.key == key } ?: COMPACT
    }
}

/** Where the Sound button sits in the player: the top bar, or inline below the title. Keys match desktop `room.player_buttons`. */
enum class PlayerButtons(val key: String) {
    TOP("top"),
    BOTTOM("bottom");

    companion object {
        fun of(key: String?): PlayerButtons = entries.firstOrNull { it.key == key } ?: TOP
    }
}

/** Colour of the mascot's arms and legs; OFF draws none. */
enum class MascotLimbs { WHITE, NAVY, ACCENT, OFF }

/** What a long-press on the mascot does: open its actions (dances, wave, style), switch style, or nothing. */
enum class MascotHold { MENU, STYLE, OFF }

/** Shared control (car mode) and party mode: the hub's rules and this phone as a guest. */
data class ShareSettings(
    /** Blank uses "<name>'s music". */
    val sessionName: String = "",
    /** How others see you; blank uses the phone's model. */
    val name: String = "",
    /** `#RRGGBB` */
    val color: String = "#0891B2",
    val network: ShareNetworkMode = ShareNetworkMode.WIFI_DIRECT,
    /** Keep [code] instead of a random one each session. */
    val fixedCode: Boolean = false,
    val code: String = "",
    val port: Int = 47800,
    /** The share sheet starts on party mode (stream to speakers). */
    val partyDefault: Boolean = false,
    val add: ShareAddMode = ShareAddMode.FREE,
    val maxPerGuest: Int = 3,
    val order: ShareQueueOrder = ShareQueueOrder.TURNS,
    val skip: ShareSkipMode = ShareSkipMode.VOTE,
    val playback: Boolean = false,
    val edit: ShareEditMode = ShareEditMode.ALL,
    val allowExplicit: Boolean = true,
    val dropSongsOnLeave: Boolean = false,
    val noticeJoined: Boolean = true,
    val noticeLeft: Boolean = true,
    val noticeAdded: Boolean = true,
    val noticeApproval: Boolean = true,
    /** Seconds a notice stays on screen. */
    val noticeSeconds: Int = 4,
    /** Look for sessions nearby (Wi-Fi Direct and the home Wi-Fi) while the app is open. */
    val discover: Boolean = true,
    /** Offer a session found nearby on any screen, not only on Home. */
    val discoverEverywhere: Boolean = true,
    /** A Wi-Fi Direct hub also announces itself on the home Wi-Fi when this phone is on one. */
    val announceLan: Boolean = true,
    /** Announce and look for sessions over Bluetooth LE too (works without location / GPS on the hub). */
    val bluetooth: Boolean = true,
    /**
     * A Wi-Fi Direct hub keeps scanning (so new guests find it over Wi-Fi Direct) once guests
     * are in. Off by default: each scan takes the radio off the group's channel and the
     * guests' audio stutters; Bluetooth, the home Wi-Fi and the gateway still find it.
     */
    val visibleWithGuests: Boolean = false,
    /**
     * Wi-Fi Direct group name and password, the same every time so devices without a
     * camera (the SR35) join it once from the system Wi-Fi settings and remember it.
     * Blank: made up on the first party and kept. Android 10+ hubs only (older ones pick their own).
     */
    val groupName: String = "",
    val groupPass: String = "",
    /** As a guest, play the hub's stream on this phone when it streams. */
    val playAlong: Boolean = true,
    /** This phone's speaker latency (Bluetooth...), as hub and as guest; may be negative. */
    val speakerDelayMs: Int = 0,
    /** Playing along: close small gaps by playing a touch faster or slower; off, only jump. */
    val syncBySpeed: Boolean = true,
    /** Playing along: download the next and previous songs ahead and play them from this phone. */
    val preloadSongs: Boolean = true,
    /** As a guest, open on the full player with the hub's song; off, on the room (queue and controls). */
    val guestOpensPlayer: Boolean = true,
    /**
     * Party mode, as hub: at most this long (seconds) a new song waits for every guest to
     * have it loaded, so all start together. 0 starts at once.
     */
    val partyStartWaitSec: Int = 3,
    /** As hub: send the music's levels so guests' visualizers and VU meters move. */
    val sendLevels: Boolean = true,
) {
    fun permissions() = SharePermissions(
        add = add,
        maxPerGuest = maxPerGuest.coerceAtLeast(1).toUInt(),
        order = order,
        skip = skip,
        playback = playback,
        edit = edit,
        allowExplicit = allowExplicit,
        dropSongsOnLeave = dropSongsOnLeave,
    )
}

/**
 * Bring-your-own-key AI: the provider picked (its `aiProviders()` id, blank = none, the
 * guided wizard) and, per provider, the model and server address. Never the key: that
 * lives in [KeyVault].
 */
data class AiSettings(
    val provider: String = "",
    /** Provider id → model id; missing or blank = the provider's default. */
    val models: Map<String, String> = emptyMap(),
    /** Provider id → server address (Ollama, custom); missing = the provider's. */
    val baseUrls: Map<String, String> = emptyMap(),
)

/** Choices for the top songs an artist page shows; the last one is "all". */
const val ARTIST_TOP_SONGS_DEFAULT = 5
const val ARTIST_TOP_SONGS_ALL = 20
val ARTIST_TOP_SONGS_CHOICES = listOf(ARTIST_TOP_SONGS_DEFAULT, 10, ARTIST_TOP_SONGS_ALL)

data class AppSettings(
    val quality: AudioQuality = AudioQuality.HIGH,
    val embedCover: Boolean = true,
    val embedLyrics: Boolean = false,
    val includeVideos: Boolean = false,
    val skipExisting: Boolean = true,
    val threads: Int = 3,
    val template: String = "",
    /** Folder picked by the user (an SD card, say); blank means the default. */
    val downloadDir: String = "",
    val theme: ThemeMode = ThemeMode.SYSTEM,
    /** Transitions between screens, the player opening, lists arriving... */
    val motion: Motion = Motion.AUTO,
    /** A little buzz on the buttons worth feeling (play, skip, seek, options, downloads). */
    val haptics: Boolean = true,
    /** Max width of the Settings content column on tablets and landscape. */
    val settingsWidth: SettingsWidth = SettingsWidth.COMFORTABLE,
    /** Player stage: album cover, spectrum, VU meters or mascot. */
    val stage: Int = 0,
    val playerLayout: PlayerLayout = PlayerLayout.CLASSIC,
    /** The player layout skins the whole app (bars, lists, settings...), not only the player. */
    val layoutEverywhere: Boolean = true,
    val immersiveShade: ImmersiveShade = ImmersiveShade.AUTO,
    /** On wide screens (tablets, landscape) the player sits beside the app instead of over it;
     *  its width follows the screen. */
    val sidePlayer: Boolean = true,
    val progressStyle: ProgressStyle = ProgressStyle.WAVY,
    val progressThickness: ProgressThickness = ProgressThickness.MEDIUM,
    val progressAnimated: Boolean = true,
    /** Mascot look and groove; null follows the genre. */
    val mascotMood: Mood? = null,
    /** A famous dance kept going all the time; null mixes them in now and then. */
    val mascotDance: DanceId? = null,
    val mascotSpecials: Specials = Specials.SOMETIMES,
    val mascotLimbs: MascotLimbs = MascotLimbs.WHITE,
    val mascotTurns: Turns = Turns.ALL,
    /** Long hair: only in mosh mode (auto), always, or none. */
    val mascotHair: HairStyle = HairStyle.AUTO,
    /** Lock the dance to the beat the app hears; off keeps the free tempo. */
    val mascotFollowBeat: Boolean = true,
    val mascotHeadbang: Headbang = Headbang.NORMAL,
    /** What a long-press on the mascot does. */
    val mascotHold: MascotHold = MascotHold.MENU,
    /** A dances button next to the mascot in the player. */
    val mascotDanceButton: Boolean = true,
    /** How many quick taps make it angry. */
    val mascotTemper: Temper = Temper.NORMAL,
    /** Where the user dragged the mascot, as a fraction of its stage (0 = centred). */
    val mascotX: Float = 0f,
    val mascotY: Float = 0f,
    val mascotScale: Float = 1f,
    /** Tidal lists show their first page at once and load the rest while scrolling; off loads them whole. */
    val lazyLists: Boolean = true,
    /** Disk space for saved Tidal answers (the core's API cache), in MB; 0 keeps none. Same as the desktop's `api_cache_mb`. */
    val apiCacheMb: Int = ApiCacheDefaults.DEFAULT_MB,
    /** Days a song played from Tidal stays cached after its last play; 0 = until the cache is full. */
    val streamCacheDays: Int = StreamCacheDefaults.DEFAULT_DAYS,
    /** Opening the app brings back the queue and the song that were playing, paused where they were. */
    val resumePlayback: Boolean = true,
    /** One card per album on Tidal lists (explicit / clean, Atmos, remasters... behind a "versions" chip). */
    val albumVersionsGroup: Boolean = true,
    /** Which release the card shows, when both exist. */
    val albumExplicit: AlbumExplicitPref = AlbumExplicitPref.EXPLICIT,
    val albumSpatial: AlbumSpatialPref = AlbumSpatialPref.STEREO,
    val albumEdition: AlbumEditionPref = AlbumEditionPref.ORIGINAL,
    /** Order of the albums on a Tidal artist page. */
    val artistAlbumOrder: ArtistAlbumOrder = ArtistAlbumOrder.NEWEST_FIRST,
    /** Top songs an artist page shows before "Show all"; [ARTIST_TOP_SONGS_ALL] shows every one. */
    val artistTopSongs: Int = ARTIST_TOP_SONGS_DEFAULT,
    /** The artist and album names in the player open their pages. */
    val playerLinks: Boolean = true,
    /** An artist of the local library shows one section per album. */
    val libraryArtistByAlbum: Boolean = true,
    val lyricsMode: LyricsMode = LyricsMode.NORMAL,
    val lyricsSize: LyricsSize = LyricsSize.MEDIUM,
    /** Open the lyrics by themselves when the song has some. */
    val lyricsAutoOpen: Boolean = false,
    /** HomeFito sings along in karaoke. */
    val lyricsMascot: Boolean = true,
    /** Lyrics timing, −2000..2000 ms; positive shows them later (Bluetooth delay). */
    val lyricsOffsetMs: Int = 0,
    /** Leaving the app while music plays shrinks it into a picture-in-picture player. */
    val pipEnabled: Boolean = true,
    /** The picture-in-picture player shows the synced lyrics (karaoke) when the song has them. */
    val pipLyrics: Boolean = false,
    /** The picture-in-picture player shows HomeFito dancing. */
    val pipMascot: Boolean = false,
    /** Android Auto (and other media browsers) can browse HomeFi; each section can be hidden. */
    val carEnabled: Boolean = true,
    val carRecent: Boolean = true,
    val carPlaylists: Boolean = true,
    val carAlbums: Boolean = true,
    val carArtists: Boolean = true,
    val carSongs: Boolean = true,
    /** The line being sung shows in the car's player, under the title. */
    val carLyrics: Boolean = true,
    /** The DJ button in the top bar (DJ mode itself stays one tap away in Settings). */
    val djEntry: Boolean = true,
    /** The size the DJ top bar's Homifito button turns back on: the big stage (true) or the booth. */
    val djHomifitoBig: Boolean = false,
    /** Simple view: no tempo fader, hot cues, loops or trim, only Sync and Mix. */
    val djSimpleView: Boolean = true,
    /** The "Your first mix" card on the DJ screen. */
    val djShowTips: Boolean = true,
    /** A mix swaps the bass: the outgoing song's bass leaves as the incoming one's arrives. */
    val djBassSwap: Boolean = true,
    /** Tempo changes keep the pitch (otherwise faster = higher, like vinyl). */
    val djKeyLock: Boolean = true,
    /** The sound of every pad ([DJ_LAYOUT_PADS], like the core's layout); the phone plays the first [DJ_PADS]. */
    val djPads: List<SfxKind> = DEFAULT_DJ_PADS,
    /** DJ screen sections in screen order (hidden ones keep their place); the core's layout rules. */
    val djSections: List<DjSection> = emptyList(),
    val share: ShareSettings = ShareSettings(),
    val ai: AiSettings = AiSettings(),
    /** HomeFi on a TV (Android TV / Google TV); both forms keep it. */
    val tv: TvSettings = TvSettings(),
    /** "How does it sound?" button in the player (it stays in the player's menu either way). */
    val soundReactButton: Boolean = true,
    /** The signal badge names the active layers ("Warm and airy") instead of "Sound". */
    val soundLayerChip: Boolean = true,
    /** The player shows the signal chain (source → processing → output) instead of the badges. */
    val signalChain: Boolean = true,
    val signalStyle: SignalStyle = SignalStyle.COMPACT,
    /** The chain's links flow while playing (motion settings still win). */
    val signalAnimate: Boolean = true,
    /** The one Sound button in the player: tap opens Sound, long-press asks the AI (both stay in the player's menu). */
    val soundButton: Boolean = true,
    /** Where the Sound button sits (desktop: `room.player_buttons`). */
    val playerButtons: PlayerButtons = PlayerButtons.TOP,
    /** Bass / treble / clarity sliders inside Edit curve (desktop: `eq_ui.taste_sliders`). */
    val soundTiltSliders: Boolean = true,
    /** A taste suggestion card in the equalizer's taste rules. */
    val soundSuggestions: Boolean = true,
    /** How a taste rule's editor opens: `auto` (the curve when it has bands), `simple` or `advanced`. */
    val tasteEditor: String = "auto",
    /** Version of the personal-use notice accepted before connecting Tidal; 0 = never. */
    val tidalTermsAccepted: Int = 0,
    /** When it was accepted (epoch ms); 0 = never. */
    val tidalTermsAcceptedAt: Long = 0L,
    /** Look for a new HomeFi at most every 6 hours while the app is open (official build only). */
    val updateAutoCheck: Boolean = true,
    /** Offer beta versions too (GitHub pre-releases). */
    val updatePrereleases: Boolean = false,
    /** Show the CHANGELOG notes once per version, the first time HomeFi opens after updating. */
    val whatsNew: Boolean = true,
    /** Last version that ran (written by [WhatsNew]); null = never recorded. */
    val lastSeenVersion: String? = null,
) {
    /** How the core groups album lists (the same preferences as the desktop's). */
    val albumVersions: AlbumVersionPrefs
        get() = AlbumVersionPrefs(group = albumVersionsGroup, explicit = albumExplicit, spatial = albumSpatial, edition = albumEdition)

    /** The current personal-use notice ([TIDAL_TERMS_VERSION]) was accepted. */
    val termsAccepted: Boolean get() = tidalTermsAccepted >= TIDAL_TERMS_VERSION
}

/** Version of the personal-use notice (R.string.tidal_terms). Bump it when the text
 *  changes in substance: everyone is asked again. Same number as the desktop's. */
const val TIDAL_TERMS_VERSION = 1

/** Lyrics timing limits; moved in [LYRICS_OFFSET_STEP] steps. */
val LYRICS_OFFSET_RANGE = -2000..2000
const val LYRICS_OFFSET_STEP = 100

/** Pads on the Android DJ screen (the core has eight sounds; which four is a setting). */
const val DJ_PADS = 4

/** Pads a layout stores (the desktop shows eight; a phone plays the first [DJ_PADS]). */
const val DJ_LAYOUT_PADS = 8
val DEFAULT_DJ_PADS = listOf(
    SfxKind.AIR_HORN, SfxKind.SIREN, SfxKind.REWIND, SfxKind.DROP,
    SfxKind.LASER, SfxKind.SCRATCH, SfxKind.RISER, SfxKind.HIT,
)
private const val DJ_SETTINGS_KEY = "dj_settings"
private const val EXERCISE_SETTINGS_KEY = "exercise_settings"

/** SharedPreferences key of the TV settings JSON ([TvSettings]; lenient, so old data never breaks it). */
private const val TV_SETTINGS_KEY = "tv_settings"

/** SharedPreferences key of the playlist settings JSON (shared shape with the desktop). */
private const val PLAYLIST_SETTINGS_KEY = "playlist_settings"

class SettingsStore(context: Context) {
    private val prefs = context.getSharedPreferences("settings", Context.MODE_PRIVATE)
    private val _settings = MutableStateFlow(load())
    val settings: StateFlow<AppSettings> = _settings.asStateFlow()

    val current: AppSettings get() = _settings.value

    private fun load() = AppSettings(
        quality = prefs.getString("quality", null)
            ?.let { runCatching { AudioQuality.valueOf(it) }.getOrNull() }
            ?: AudioQuality.HIGH,
        embedCover = prefs.getBoolean("embed_cover", true),
        embedLyrics = prefs.getBoolean("embed_lyrics", false),
        includeVideos = prefs.getBoolean("include_videos", false),
        skipExisting = prefs.getBoolean("skip_existing", true),
        threads = prefs.getInt("threads", 3),
        lazyLists = prefs.getBoolean("lazy_lists", true),
        apiCacheMb = prefs.getInt("api_cache_mb", ApiCacheDefaults.DEFAULT_MB).coerceIn(0, ApiCacheDefaults.MAX_MB),
        streamCacheDays = prefs.getInt("stream_cache_days", StreamCacheDefaults.DEFAULT_DAYS).coerceAtLeast(0),
        resumePlayback = prefs.getBoolean("resume_playback", true),
        albumVersionsGroup = prefs.getBoolean("album_versions_group", true),
        albumExplicit = enumPref("album_explicit", AlbumExplicitPref.EXPLICIT),
        albumSpatial = enumPref("album_spatial", AlbumSpatialPref.STEREO),
        albumEdition = enumPref("album_edition", AlbumEditionPref.ORIGINAL),
        artistAlbumOrder = enumPref("artist_album_order", ArtistAlbumOrder.NEWEST_FIRST),
        artistTopSongs = prefs.getInt("artist_top_songs", ARTIST_TOP_SONGS_DEFAULT).takeIf { it in ARTIST_TOP_SONGS_CHOICES } ?: ARTIST_TOP_SONGS_DEFAULT,
        playerLinks = prefs.getBoolean("player_links", true),
        libraryArtistByAlbum = prefs.getBoolean("library_artist_by_album", true),
        template = prefs.getString("template", "") ?: "",
        downloadDir = prefs.getString("download_dir", "") ?: "",
        theme = prefs.getString("theme", null)
            ?.let { runCatching { ThemeMode.valueOf(it) }.getOrNull() }
            ?: ThemeMode.SYSTEM,
        motion = enumPref("motion", Motion.AUTO),
        haptics = prefs.getBoolean("haptics", true),
        settingsWidth = enumPref("settings_width", SettingsWidth.COMFORTABLE),
        stage = prefs.getInt("stage", 0),
        playerLayout = prefs.getString("player_layout", null)
            ?.let { runCatching { PlayerLayout.valueOf(it) }.getOrNull() }
            ?: PlayerLayout.CLASSIC,
        layoutEverywhere = prefs.getBoolean("layout_everywhere", true),
        immersiveShade = enumPref("immersive_shade", ImmersiveShade.AUTO),
        sidePlayer = prefs.getBoolean("side_player", true),
        progressStyle = prefs.getString("progress_style", null)
            ?.let { runCatching { ProgressStyle.valueOf(it) }.getOrNull() }
            ?: ProgressStyle.WAVY,
        progressThickness = prefs.getString("progress_thickness", null)
            ?.let { runCatching { ProgressThickness.valueOf(it) }.getOrNull() }
            ?: ProgressThickness.MEDIUM,
        progressAnimated = prefs.getBoolean("progress_animated", true),
        mascotMood = prefs.getString("mascot_mood", null)
            ?.let { runCatching { Mood.valueOf(it) }.getOrNull() },
        mascotDance = prefs.getString("mascot_dance", null)
            ?.let { runCatching { DanceId.valueOf(it) }.getOrNull() },
        mascotSpecials = prefs.getString("mascot_specials", null)
            ?.let { runCatching { Specials.valueOf(it) }.getOrNull() }
            ?: Specials.SOMETIMES,
        mascotTurns = prefs.getString("mascot_turns", null)
            ?.let { runCatching { Turns.valueOf(it) }.getOrNull() }
            ?: Turns.ALL,
        mascotHair = prefs.getString("mascot_hair", null)
            ?.let { runCatching { HairStyle.valueOf(it) }.getOrNull() }
            ?: HairStyle.AUTO,
        mascotFollowBeat = prefs.getBoolean("mascot_follow_beat", true),
        mascotHeadbang = prefs.getString("mascot_headbang", null)
            ?.let { runCatching { Headbang.valueOf(it) }.getOrNull() }
            ?: Headbang.NORMAL,
        mascotHold = prefs.getString("mascot_hold", null)
            ?.let { runCatching { MascotHold.valueOf(it) }.getOrNull() }
            // before the menu it was an on/off switch for "next style"
            ?: if (prefs.getBoolean("mascot_long_press", true)) MascotHold.MENU else MascotHold.OFF,
        mascotDanceButton = prefs.getBoolean("mascot_dance_button", true),
        mascotTemper = prefs.getString("mascot_temper", null)
            ?.let { runCatching { Temper.valueOf(it) }.getOrNull() }
            ?: Temper.NORMAL,
        mascotLimbs = prefs.getString("mascot_limbs", null)
            ?.let { runCatching { MascotLimbs.valueOf(it) }.getOrNull() }
            ?: MascotLimbs.WHITE,
        mascotX = prefs.getFloat("mascot_x", 0f),
        mascotY = prefs.getFloat("mascot_y", 0f),
        mascotScale = prefs.getFloat("mascot_scale", 1f),
        lyricsMode = enumPref("lyrics_mode", LyricsMode.NORMAL),
        lyricsSize = enumPref("lyrics_size", LyricsSize.MEDIUM),
        lyricsAutoOpen = prefs.getBoolean("lyrics_auto_open", false),
        lyricsMascot = prefs.getBoolean("lyrics_mascot", true),
        lyricsOffsetMs = prefs.getInt("lyrics_offset_ms", 0).coerceIn(LYRICS_OFFSET_RANGE),
        pipEnabled = prefs.getBoolean("pip_enabled", true),
        pipLyrics = prefs.getBoolean("pip_lyrics", false),
        carEnabled = prefs.getBoolean("car_enabled", true),
        carRecent = prefs.getBoolean("car_recent", true),
        carPlaylists = prefs.getBoolean("car_playlists", true),
        carAlbums = prefs.getBoolean("car_albums", true),
        carArtists = prefs.getBoolean("car_artists", true),
        carSongs = prefs.getBoolean("car_songs", true),
        carLyrics = prefs.getBoolean("car_lyrics", true),
        djEntry = prefs.getBoolean("dj_entry", true),
        djHomifitoBig = prefs.getBoolean("dj_homifito_big", false),
        djSimpleView = prefs.getBoolean("dj_simple_view", true),
        djShowTips = prefs.getBoolean("dj_show_tips", true),
        djBassSwap = prefs.getBoolean("dj_bass_swap", true),
        djKeyLock = prefs.getBoolean("dj_key_lock", true),
        djPads = loadPads(),
        djSections = loadSections(),
        pipMascot = prefs.getBoolean("pip_mascot", false),
        share = loadShare(),
        tv = TvSettings.fromJson(prefs.getString(TV_SETTINGS_KEY, null)),
        ai = AiSettings(
            provider = prefs.getString("ai_provider", "").orEmpty(),
            models = stringMap("ai_models"),
            baseUrls = stringMap("ai_base_urls"),
        ),
        soundReactButton = prefs.getBoolean("sound_react_button", true),
        soundLayerChip = prefs.getBoolean("sound_layer_chip", true),
        // the retired "Ask the AI" switch carries over until the new one is saved
        soundButton = if (prefs.contains("sound_button")) {
            prefs.getBoolean("sound_button", true)
        } else {
            prefs.getBoolean("sound_assistant_button", true)
        },
        playerButtons = PlayerButtons.of(prefs.getString("player_buttons", null)),
        soundTiltSliders = prefs.getBoolean("sound_tilt_sliders", true),
        signalChain = prefs.getBoolean("signal_chain", true),
        signalStyle = SignalStyle.of(prefs.getString("signal_style", null)),
        signalAnimate = prefs.getBoolean("signal_animate", true),
        soundSuggestions = prefs.getBoolean("sound_suggestions", true),
        tasteEditor = prefs.getString("taste_editor", null)?.takeIf { it in listOf("auto", "simple", "advanced") } ?: "auto",
        tidalTermsAccepted = prefs.getInt("tidal_terms_accepted", 0),
        tidalTermsAcceptedAt = prefs.getLong("tidal_terms_accepted_at", 0L),
        updateAutoCheck = prefs.getBoolean("update_auto_check", true),
        updatePrereleases = prefs.getBoolean("update_prereleases", false),
        whatsNew = prefs.getBoolean("whats_new", true),
        lastSeenVersion = prefs.getString("last_seen_version", null),
    )

    private fun stringMap(key: String): Map<String, String> = runCatching {
        val o = JSONObject(prefs.getString(key, null) ?: return emptyMap())
        o.keys().asSequence().associateWith { o.getString(it) }
    }.getOrDefault(emptyMap())

    /** Every pad's sound; anything unreadable or missing falls back to the default pad. */
    private fun loadPads(): List<SfxKind> {
        val saved = prefs.getString("dj_pads", null)?.split(",").orEmpty()
        return List(DJ_LAYOUT_PADS) { i -> saved.getOrNull(i)?.let { n -> runCatching { SfxKind.valueOf(n) }.getOrNull() } ?: DEFAULT_DJ_PADS[i] }
    }

    /** The saved section order; [djLayout] lets the core complete it. */
    private fun loadSections(): List<DjSection> =
        prefs.getString("dj_sections", null)?.split(",").orEmpty().mapNotNull { item ->
            val (name, flag) = item.split(":").takeIf { it.size == 2 } ?: return@mapNotNull null
            val kind = runCatching { DjSectionKind.valueOf(name) }.getOrNull() ?: return@mapNotNull null
            DjSection(kind, flag == "1")
        }

    private inline fun <reified E : Enum<E>> enumPref(key: String, default: E): E =
        prefs.getString(key, null)?.let { runCatching { enumValueOf<E>(it) }.getOrNull() } ?: default

    private fun loadShare(): ShareSettings {
        val d = ShareSettings()
        return ShareSettings(
            sessionName = prefs.getString("share_session", d.sessionName) ?: d.sessionName,
            name = prefs.getString("share_name", d.name) ?: d.name,
            color = prefs.getString("share_color", d.color) ?: d.color,
            network = enumPref("share_network", d.network),
            fixedCode = prefs.getBoolean("share_fixed_code", d.fixedCode),
            code = prefs.getString("share_code", d.code) ?: d.code,
            port = prefs.getInt("share_port", d.port),
            partyDefault = prefs.getBoolean("share_party_default", d.partyDefault),
            add = enumPref("share_add", d.add),
            maxPerGuest = prefs.getInt("share_max_per_guest", d.maxPerGuest),
            order = enumPref("share_order", d.order),
            skip = enumPref("share_skip", d.skip),
            playback = prefs.getBoolean("share_playback", d.playback),
            edit = enumPref("share_edit", d.edit),
            allowExplicit = prefs.getBoolean("share_explicit", d.allowExplicit),
            dropSongsOnLeave = prefs.getBoolean("share_drop_on_leave", d.dropSongsOnLeave),
            noticeJoined = prefs.getBoolean("share_notice_joined", d.noticeJoined),
            noticeLeft = prefs.getBoolean("share_notice_left", d.noticeLeft),
            noticeAdded = prefs.getBoolean("share_notice_added", d.noticeAdded),
            noticeApproval = prefs.getBoolean("share_notice_approval", d.noticeApproval),
            noticeSeconds = prefs.getInt("share_notice_seconds", d.noticeSeconds),
            discover = prefs.getBoolean("share_discover", d.discover),
            discoverEverywhere = prefs.getBoolean("share_discover_everywhere", d.discoverEverywhere),
            announceLan = prefs.getBoolean("share_announce_lan", d.announceLan),
            bluetooth = prefs.getBoolean("share_bluetooth", d.bluetooth),
            visibleWithGuests = prefs.getBoolean("share_visible_with_guests", d.visibleWithGuests),
            groupName = prefs.getString("share_group_name", d.groupName).orEmpty(),
            groupPass = prefs.getString("share_group_pass", d.groupPass).orEmpty(),
            playAlong = prefs.getBoolean("share_play_along", d.playAlong),
            speakerDelayMs = prefs.getInt("share_speaker_delay", d.speakerDelayMs),
            syncBySpeed = prefs.getBoolean("share_sync_by_speed", d.syncBySpeed),
            preloadSongs = prefs.getBoolean("share_preload_songs", d.preloadSongs),
            guestOpensPlayer = prefs.getBoolean("share_guest_opens_player", d.guestOpensPlayer),
            partyStartWaitSec = prefs.getInt("share_party_start_wait", d.partyStartWaitSec),
            sendLevels = prefs.getBoolean("share_send_levels", d.sendLevels),
        )
    }

    fun update(transform: (AppSettings) -> AppSettings) {
        val next = transform(_settings.value)
        prefs.edit()
            .putString("quality", next.quality.name)
            .putBoolean("embed_cover", next.embedCover)
            .putBoolean("embed_lyrics", next.embedLyrics)
            .putBoolean("include_videos", next.includeVideos)
            .putBoolean("skip_existing", next.skipExisting)
            .putInt("threads", next.threads)
            .putBoolean("lazy_lists", next.lazyLists)
            .putInt("api_cache_mb", next.apiCacheMb.coerceIn(0, ApiCacheDefaults.MAX_MB))
            .putInt("stream_cache_days", next.streamCacheDays.coerceAtLeast(0))
            .putBoolean("resume_playback", next.resumePlayback)
            .putBoolean("album_versions_group", next.albumVersionsGroup)
            .putString("artist_album_order", next.artistAlbumOrder.name)
            .putInt("artist_top_songs", next.artistTopSongs)
            .putBoolean("player_links", next.playerLinks)
            .putBoolean("library_artist_by_album", next.libraryArtistByAlbum)
            .putString("album_explicit", next.albumExplicit.name)
            .putString("album_spatial", next.albumSpatial.name)
            .putString("album_edition", next.albumEdition.name)
            .putString("template", next.template)
            .putString("download_dir", next.downloadDir)
            .putString("theme", next.theme.name)
            .putString("motion", next.motion.name)
            .putBoolean("haptics", next.haptics)
            .putString("settings_width", next.settingsWidth.name)
            .putInt("stage", next.stage)
            .putString("player_layout", next.playerLayout.name)
            .putBoolean("layout_everywhere", next.layoutEverywhere)
            .putString("immersive_shade", next.immersiveShade.name)
            .putBoolean("side_player", next.sidePlayer)
            .putString("progress_style", next.progressStyle.name)
            .putString("progress_thickness", next.progressThickness.name)
            .putBoolean("progress_animated", next.progressAnimated)
            .putString("mascot_mood", next.mascotMood?.name)
            .putString("mascot_dance", next.mascotDance?.name)
            .putString("mascot_specials", next.mascotSpecials.name)
            .putString("mascot_limbs", next.mascotLimbs.name)
            .putString("mascot_turns", next.mascotTurns.name)
            .putString("mascot_hair", next.mascotHair.name)
            .putBoolean("mascot_follow_beat", next.mascotFollowBeat)
            .putString("mascot_headbang", next.mascotHeadbang.name)
            .putString("mascot_hold", next.mascotHold.name)
            .putBoolean("mascot_dance_button", next.mascotDanceButton)
            .putString("mascot_temper", next.mascotTemper.name)
            .putFloat("mascot_x", next.mascotX)
            .putFloat("mascot_y", next.mascotY)
            .putFloat("mascot_scale", next.mascotScale)
            .putString("lyrics_mode", next.lyricsMode.name)
            .putString("lyrics_size", next.lyricsSize.name)
            .putBoolean("lyrics_auto_open", next.lyricsAutoOpen)
            .putBoolean("lyrics_mascot", next.lyricsMascot)
            .putInt("lyrics_offset_ms", next.lyricsOffsetMs.coerceIn(LYRICS_OFFSET_RANGE))
            .putBoolean("pip_enabled", next.pipEnabled)
            .putBoolean("pip_lyrics", next.pipLyrics)
            .putBoolean("car_enabled", next.carEnabled)
            .putBoolean("car_recent", next.carRecent)
            .putBoolean("car_playlists", next.carPlaylists)
            .putBoolean("car_albums", next.carAlbums)
            .putBoolean("car_artists", next.carArtists)
            .putBoolean("car_songs", next.carSongs)
            .putBoolean("car_lyrics", next.carLyrics)
            .putBoolean("dj_entry", next.djEntry)
            .putBoolean("dj_homifito_big", next.djHomifitoBig)
            .putBoolean("dj_simple_view", next.djSimpleView)
            .putBoolean("dj_show_tips", next.djShowTips)
            .putBoolean("dj_bass_swap", next.djBassSwap)
            .putBoolean("dj_key_lock", next.djKeyLock)
            .putString("dj_pads", next.djPads.joinToString(",") { it.name })
            .putString("dj_sections", next.djSections.joinToString(",") { "${it.kind.name}:${if (it.visible) 1 else 0}" })
            .putBoolean("pip_mascot", next.pipMascot)
            .putShare(next.share)
            .putString(TV_SETTINGS_KEY, next.tv.clamped().toJson())
            .putString("ai_provider", next.ai.provider)
            .putString("ai_models", JSONObject(next.ai.models).toString())
            .putString("ai_base_urls", JSONObject(next.ai.baseUrls).toString())
            .putBoolean("sound_react_button", next.soundReactButton)
            .putBoolean("sound_layer_chip", next.soundLayerChip)
            .putBoolean("sound_button", next.soundButton)
            .putString("player_buttons", next.playerButtons.key)
            .putBoolean("sound_tilt_sliders", next.soundTiltSliders)
            .putBoolean("signal_chain", next.signalChain)
            .putString("signal_style", next.signalStyle.key)
            .putBoolean("signal_animate", next.signalAnimate)
            .putBoolean("sound_suggestions", next.soundSuggestions)
            .putString("taste_editor", next.tasteEditor)
            .putInt("tidal_terms_accepted", next.tidalTermsAccepted)
            .putLong("tidal_terms_accepted_at", next.tidalTermsAcceptedAt)
            .putBoolean("update_auto_check", next.updateAutoCheck)
            .putBoolean("update_prereleases", next.updatePrereleases)
            .putBoolean("whats_new", next.whatsNew)
            .putString("last_seen_version", next.lastSeenVersion)
            .apply()
        _settings.value = next
    }

    private fun android.content.SharedPreferences.Editor.putShare(s: ShareSettings) = this
        .putString("share_session", s.sessionName)
        .putString("share_name", s.name)
        .putString("share_color", s.color)
        .putString("share_network", s.network.name)
        .putBoolean("share_fixed_code", s.fixedCode)
        .putString("share_code", s.code)
        .putInt("share_port", s.port)
        .putBoolean("share_party_default", s.partyDefault)
        .putString("share_add", s.add.name)
        .putInt("share_max_per_guest", s.maxPerGuest)
        .putString("share_order", s.order.name)
        .putString("share_skip", s.skip.name)
        .putBoolean("share_playback", s.playback)
        .putString("share_edit", s.edit.name)
        .putBoolean("share_explicit", s.allowExplicit)
        .putBoolean("share_drop_on_leave", s.dropSongsOnLeave)
        .putBoolean("share_notice_joined", s.noticeJoined)
        .putBoolean("share_notice_left", s.noticeLeft)
        .putBoolean("share_notice_added", s.noticeAdded)
        .putBoolean("share_notice_approval", s.noticeApproval)
        .putInt("share_notice_seconds", s.noticeSeconds)
        .putBoolean("share_discover", s.discover)
        .putBoolean("share_discover_everywhere", s.discoverEverywhere)
        .putBoolean("share_announce_lan", s.announceLan)
        .putBoolean("share_bluetooth", s.bluetooth)
        .putBoolean("share_visible_with_guests", s.visibleWithGuests)
        .putString("share_group_name", s.groupName)
        .putString("share_group_pass", s.groupPass)
        .putBoolean("share_play_along", s.playAlong)
        .putInt("share_speaker_delay", s.speakerDelayMs)
        .putBoolean("share_sync_by_speed", s.syncBySpeed)
        .putBoolean("share_preload_songs", s.preloadSongs)
        .putBoolean("share_guest_opens_player", s.guestOpensPlayer)
        .putInt("share_party_start_wait", s.partyStartWaitSec)
        .putBoolean("share_send_levels", s.sendLevels)

    /** The user accepted the current personal-use notice. */
    fun acceptTerms() = update { it.copy(tidalTermsAccepted = TIDAL_TERMS_VERSION, tidalTermsAcceptedAt = System.currentTimeMillis()) }

    fun updateTv(transform: (TvSettings) -> TvSettings) = update { it.copy(tv = transform(it.tv).clamped()) }

    fun updateAi(transform: (AiSettings) -> AiSettings) = update { it.copy(ai = transform(it.ai)) }

    // ------------------------------------------------------------ equalizer

    /**
     * The saved equalizer and taste settings, migrated once from 1.5.0 by the core (the master
     * switch absorbs the old taste switch, rules get targets). Migrate BEFORE any upsert.
     */
    private val loadedSound: MigratedSound = run {
        val eq = prefs.getString("eq_settings", null)?.let { runCatching { eqSettingsFromJson(it) }.getOrNull() } ?: eqDefaultSettings()
        val taste = prefs.getString("taste_settings", null)?.let { runCatching { tasteSettingsFromJson(it) }.getOrNull() } ?: tasteDefaultSettings()
        runCatching { tasteMigrate(eq, taste) }.getOrDefault(MigratedSound(eq, taste, false)).also { m ->
            if (m.changed) {
                prefs.edit()
                    .putString("eq_settings", eqSettingsToJson(m.eq))
                    .putString("taste_settings", tasteSettingsToJson(m.taste))
                    .apply()
            }
        }
    }

    private val _eq = MutableStateFlow(loadedSound.eq)
    /** On/off, automatic preamp and the profiles per output (the core's JSON, as on the desktop). */
    val eq: StateFlow<EqSettings> = _eq.asStateFlow()

    /** In memory at once (the audio follows); [saveEq] writes it. */
    fun setEq(settings: EqSettings) {
        _eq.value = settings
    }

    fun saveEq() = prefs.edit().putString("eq_settings", eqSettingsToJson(_eq.value)).apply()

    private val _eqPresets = MutableStateFlow(loadPresets())
    /** Profiles the user saved by name. */
    val eqPresets: StateFlow<Map<String, EqProfile>> = _eqPresets.asStateFlow()

    // kept in the settings' own JSON (its per-output map, by name), so profiles have one format
    private fun loadPresets(): Map<String, EqProfile> =
        prefs.getString("eq_presets", null)?.let { eqSettingsFromJson(it).perOutput } ?: emptyMap()

    fun setEqPresets(presets: Map<String, EqProfile>) {
        _eqPresets.value = presets
        val holder = eqDefaultSettings().copy(perOutput = presets)
        prefs.edit().putString("eq_presets", eqSettingsToJson(holder)).apply()
    }

    // ------------------------------------------------- taste layers, loudness

    private val _taste = MutableStateFlow(loadedSound.taste)
    /** Taste rules (a tilt per genre, artist, album, playlist or track), the core's JSON as on the desktop. */
    val taste: StateFlow<TasteSettings> = _taste.asStateFlow()

    fun setTaste(taste: TasteSettings) {
        _taste.value = taste
        prefs.edit().putString("taste_settings", tasteSettingsToJson(taste)).apply()
    }

    private val _loudness = MutableStateFlow(
        prefs.getString("loudness_settings", null)?.let { runCatching { loudnessSettingsFromJson(it) }.getOrNull() }
            ?: loudnessDefaultSettings(),
    )
    /** Loudness normalization (off by default: bit-perfect). */
    val loudness: StateFlow<LoudnessSettings> = _loudness.asStateFlow()

    fun setLoudness(loudness: LoudnessSettings) {
        _loudness.value = loudness
        prefs.edit().putString("loudness_settings", loudnessSettingsToJson(loudness)).apply()
    }

    // ------------------------------------------------------------ crossfade

    private val _crossfade = MutableStateFlow(
        prefs.getString("crossfade_settings", null)?.let { runCatching { crossfadeSettingsFromJson(it) }.getOrNull() }
            ?: crossfadeDefaultSettings(),
    )
    /** Crossfade between songs (off by default: gapless, bit-perfect); the desktop's `crossfade` JSON. */
    val crossfade: StateFlow<CrossfadeSettings> = _crossfade.asStateFlow()

    fun setCrossfade(crossfade: CrossfadeSettings) {
        _crossfade.value = crossfade
        prefs.edit().putString("crossfade_settings", crossfadeSettingsToJson(crossfade)).apply()
    }

    // ------------------------------------------------------------ playlists

    private val _playlists = MutableStateFlow(
        prefs.getString(PLAYLIST_SETTINGS_KEY, null)?.let { runCatching { playlistSettingsFromJson(it) }.getOrNull() }
            ?: playlistDefaultSettings(),
    )
    /** "Get ready for a concert" and the playlists screen; the desktop's `playlists` JSON. */
    val playlists: StateFlow<PlaylistSettings> = _playlists.asStateFlow()

    /** Stores the core's clamped version of [value] (the ranges and the threshold order live in the core). */
    fun setPlaylists(value: PlaylistSettings) {
        val clamped = runCatching { playlistSettingsClamped(value) }.getOrDefault(value)
        _playlists.value = clamped
        runCatching { playlistSettingsToJson(clamped) }.onSuccess { prefs.edit().putString(PLAYLIST_SETTINGS_KEY, it).apply() }
    }

    // ------------------------------------------------------------------ DJ

    private val _dj = MutableStateFlow(
        prefs.getString(DJ_SETTINGS_KEY, null)?.let { runCatching { djSettingsFromJson(it) }.getOrNull() } ?: djDefaultSettings(),
    )
    /** The DJ options the core owns (defaults and ranges live there), as the desktop's `dj` JSON. */
    val dj: StateFlow<DjSettings> = _dj.asStateFlow()

    fun setDj(value: DjSettings) {
        val clamped = runCatching { djSettingsClamped(value) }.getOrDefault(value)
        _dj.value = clamped
        runCatching { djSettingsToJson(clamped) }.onSuccess { prefs.edit().putString(DJ_SETTINGS_KEY, it).apply() }
    }

    // ------------------------------------------------------------ Exercise

    private val _exercise = MutableStateFlow(
        prefs.getString(EXERCISE_SETTINGS_KEY, null)?.let { runCatching { exerciseSettingsFromJson(it) }.getOrNull() }
            ?: exerciseDefaultSettings(),
    )
    /** The Exercise options the core owns (defaults and ranges live there), as the desktop's `exercise` JSON. */
    val exercise: StateFlow<ExerciseSettings> = _exercise.asStateFlow()

    fun setExercise(value: ExerciseSettings) {
        val clamped = runCatching { exerciseSettingsClamped(value) }.getOrDefault(value)
        _exercise.value = clamped
        runCatching { exerciseSettingsToJson(clamped) }.onSuccess { prefs.edit().putString(EXERCISE_SETTINGS_KEY, it).apply() }
    }

    /** Shortcut for the share section. */
    fun updateShare(transform: (ShareSettings) -> ShareSettings) = update { it.copy(share = transform(it.share)) }
}
