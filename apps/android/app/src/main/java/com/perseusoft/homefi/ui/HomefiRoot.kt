package com.perseusoft.homefi.ui

import com.perseusoft.homefi.ui.player.SidePlayer
import com.perseusoft.homefi.ui.player.SIDE_PLAYER_MIN_SCREEN_DP
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.ui.platform.LocalConfiguration
import com.perseusoft.homefi.player.EqPanel
import com.perseusoft.homefi.ui.eq.AssistantScreen
import com.perseusoft.homefi.ui.eq.OutputCurveEditor
import com.perseusoft.homefi.ui.eq.AssistantSheet
import com.perseusoft.homefi.ui.sound.SoundMenu
import com.perseusoft.homefi.ui.sound.SoundButton
import com.perseusoft.homefi.data.PlayerButtons
import androidx.compose.material3.IconButton
import androidx.compose.material.icons.rounded.Groups
import com.perseusoft.homefi.ui.sound.SoundScreen
import com.perseusoft.homefi.ui.dj.DjScreen
import androidx.compose.material.icons.rounded.Headphones

import com.perseusoft.homefi.ui.haptics
import android.Manifest
import com.perseusoft.homefi.ui.home.HomeScreen
import androidx.compose.foundation.clickable
import androidx.compose.material.icons.rounded.Home
import android.os.Build
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.ExperimentalSharedTransitionApi
import androidx.compose.animation.SharedTransitionLayout
import androidx.compose.runtime.CompositionLocalProvider
import com.perseusoft.homefi.ui.theme.LocalCoverVisibility
import com.perseusoft.homefi.ui.theme.LocalMotion
import com.perseusoft.homefi.ui.theme.LocalSharedCover
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.AutoAwesome
import com.perseusoft.homefi.ui.playlists.ConversationsSheet
import androidx.compose.material.icons.automirrored.rounded.DirectionsBike
import androidx.compose.material.icons.rounded.LibraryMusic
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material3.Badge
import androidx.compose.material3.BadgedBox
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.NavigationBarDefaults
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.ui.graphics.Color
import com.perseusoft.homefi.ui.theme.LocalSkin
import com.perseusoft.homefi.ui.theme.chrome
import com.perseusoft.homefi.ui.theme.skinCaps
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import com.perseusoft.homefi.R
import com.perseusoft.homefi.homefi
import com.perseusoft.homefi.ui.downloads.DownloadsScreen
import com.perseusoft.homefi.ui.library.LibraryScreen
import com.perseusoft.homefi.ui.library.LibraryTarget
import com.perseusoft.homefi.ui.tidal.TidalRoute
import com.perseusoft.homefi.ui.tidal.TidalViewModel
import androidx.lifecycle.viewmodel.compose.viewModel
import com.perseusoft.homefi.ui.login.LoginScreen
import com.perseusoft.homefi.ui.login.TermsDialog
import kotlinx.coroutines.launch
import com.perseusoft.homefi.ui.player.MiniPlayer
import com.perseusoft.homefi.ui.player.NowPlayingScreen
import com.perseusoft.homefi.ui.search.SearchScreen
import com.perseusoft.homefi.ui.settings.SettingsScreen
import com.perseusoft.homefi.ui.share.GuestScreen
import com.perseusoft.homefi.ui.share.GuestPlayer
import com.perseusoft.homefi.ui.player.playerSource
import com.perseusoft.homefi.share.GuestStatus
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.remember
import com.perseusoft.homefi.ui.share.JoinDialog
import com.perseusoft.homefi.ui.share.NearbySessions
import com.perseusoft.homefi.ui.share.ShareNotices
import kotlinx.coroutines.flow.Flow
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.runtime.key
import com.perseusoft.homefi.ui.sound.HowSoundsSheet
import com.perseusoft.homefi.ui.sound.SoundNotices

enum class Tab(val label: Int, val icon: ImageVector) {
    /** Reached with the logo in the top bar, not from the navigation bar. */
    HOME(R.string.home_title, Icons.Rounded.Home),
    LIBRARY(R.string.tab_library, Icons.Rounded.LibraryMusic),
    SEARCH(R.string.tab_search, Icons.Rounded.Search),
    /** Exercise mode; hidden from the bar when its `show_entry` setting is off. */
    TRAIN(R.string.ex_tab, Icons.AutoMirrored.Rounded.DirectionsBike),
    DOWNLOADS(R.string.tab_downloads, Icons.Rounded.Download),
    SETTINGS(R.string.tab_settings, Icons.Rounded.Settings),
}

/**
 * The side player's width, measured from the screen: about a third of it, never narrower than
 * a phone's player (320 dp) nor so wide the app on the left gets cramped (440 dp).
 */
private fun sidePlayerWidth(screenWidthDp: Int) = (screenWidthDp * 0.32f).dp.coerceIn(320.dp, 440.dp)

/** What the content area shows: a destination, or the login in its place. */
private data class Screen(val tab: Tab, val login: Boolean)

/** Navigation requests coming from intents (shared links, opened files, notification taps). */
enum class Destination { DOWNLOADS, PLAYER }

@OptIn(ExperimentalMaterial3Api::class, ExperimentalSharedTransitionApi::class)
@Composable
fun HomefiRoot(destinations: Flow<Destination>) {
    val app = LocalContext.current.homefi
    // read once off the main thread, again after logging in or out
    val loggedIn = app.account.account.collectAsStateWithLifecycle().value != null
    val accountKnown by app.account.loaded.collectAsStateWithLifecycle()
    var tab by rememberSaveable { mutableStateOf(Tab.HOME) }
    var playerOpen by rememberSaveable { mutableStateOf(false) }
    // the player's "Go to artist / album": a Tidal page on the Search tab, or a library page on the Library tab
    val tidal: TidalViewModel = viewModel()
    var libraryTarget by remember { mutableStateOf<LibraryTarget?>(null) }
    val openTidal: (TidalRoute) -> Unit = {
        tidal.push(it)
        tab = Tab.SEARCH
        playerOpen = false
    }
    val openLibrary: (LibraryTarget) -> Unit = {
        libraryTarget = it
        tab = Tab.LIBRARY
        playerOpen = false
    }
    // back from another tab goes Home first, then out of the app (screens and panels on top handle it before this)
    BackHandler(enabled = tab != Tab.HOME) { tab = Tab.HOME }
    val downloads by app.downloads.state.collectAsStateWithLifecycle()
    val playing by app.player.state.collectAsStateWithLifecycle()
    val busy by Busy.count.collectAsStateWithLifecycle()
    val library by app.library.state.collectAsStateWithLifecycle()
    val guestOpen by app.share.guestOpen.collectAsStateWithLifecycle()
    // while this phone is in someone's room, "now playing" is the room's until it leaves
    val guestUi by app.share.guest.collectAsStateWithLifecycle()
    val settings by app.settings.settings.collectAsStateWithLifecycle()
    val inRoom = guestUi.status == GuestStatus.CONNECTED
    val scope = rememberCoroutineScope()
    val roomPlayer = remember(app.share) { GuestPlayer(app.share, loggedIn = app.account.account, scope = scope) }
    val ownPlayer = playerSource()
    // a wide screen (tablet, landscape) keeps the player beside the app, Spotify-like; the
    // full-screen player is then the "maximized" one
    val wide = settings.sidePlayer && LocalConfiguration.current.screenWidthDp >= SIDE_PLAYER_MIN_SCREEN_DP
    var sideHidden by rememberSaveable { mutableStateOf(false) }
    val openPlayer = {
        when {
            app.share.guest.value.status == GuestStatus.CONNECTED -> app.share.openGuest(true)
            wide && sideHidden -> sideHidden = false
            else -> playerOpen = true
        }
    }
    val joinRequest by app.share.joinRequest.collectAsStateWithLifecycle()
    // the DJ screen shows while the session is open (it survives rotation and the notification's tap)
    val djOpen by app.dj.isOpen.collectAsStateWithLifecycle()
    val exercise by app.settings.exercise.collectAsStateWithLifecycle()
    val rideUi by app.ride.ui.collectAsStateWithLifecycle()
    val rideOpen by app.ride.isOpen.collectAsStateWithLifecycle()
    val riding = rideUi is com.perseusoft.homefi.player.exercise.RideUi.Riding
    val skin = LocalSkin.current

    val notifications = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {}
    LaunchedEffect(loggedIn) {
        if (loggedIn && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            notifications.launch(Manifest.permission.POST_NOTIFICATIONS)
        }
    }
    // a new version is looked for at most every 6 hours, only while the app is in front
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { app.updates.onForeground() }
    LaunchedEffect(Unit) {
        app.player.connect() // restores a session that kept playing in the background
        destinations.collect {
            when (it) {
                Destination.DOWNLOADS -> tab = Tab.DOWNLOADS
                // the notification's tap during a ride goes back to the ride, not to the player under it
                Destination.PLAYER -> if (app.ride.ui.value is com.perseusoft.homefi.player.exercise.RideUi.Riding) app.ride.open() else openPlayer()
            }
        }
    }

    // "Playlist like this" or a chat picked in the chats menu: the player closes and the library opens the AI chat
    val chatRequest by app.chatRequests.request.collectAsStateWithLifecycle()
    val aiChats by app.conversations.list.collectAsStateWithLifecycle()
    val aiChatsBusy by app.conversations.busy.collectAsStateWithLifecycle()
    val chatsMenu by app.conversations.menuOpen.collectAsStateWithLifecycle()
    LaunchedEffect(chatRequest) {
        if (chatRequest != null) {
            playerOpen = false
            tab = Tab.LIBRARY
        }
    }

    val motion = LocalMotion.current
    val nowPlayingShown = playerOpen && !inRoom && playing.current != null
    val sideShown = wide && !sideHidden && !playerOpen && !inRoom && playing.current != null
    val body: @Composable () -> Unit = {
    Box(Modifier.fillMaxSize()) {
      Row(Modifier.fillMaxSize()) {
        Scaffold(
            modifier = Modifier.weight(1f),
            topBar = {
                Column {
                val bar = skin.topBar
                TopAppBar(
                    title = {
                        // the logo goes home, like on the web
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            modifier = Modifier.clickable(onClickLabel = stringResource(R.string.home_title)) { tab = Tab.HOME },
                        ) {
                            HomefiLogo(28.dp)
                            Spacer(Modifier.width(10.dp))
                            Text(stringResource(R.string.app_name), fontWeight = FontWeight.Bold)
                        }
                    },
                    actions = {
                        // one Sound control; in a room the Groups icon mirrors the desktop's sharing status
                        if (aiChats.any { !it.unavailable }) {
                            IconButton(onClick = { app.conversations.menuOpen.value = true }) {
                                if (aiChatsBusy) {
                                    BadgedBox(badge = { Badge() }) { Icon(Icons.Rounded.AutoAwesome, stringResource(R.string.pl_chats_title)) }
                                } else {
                                    Icon(Icons.Rounded.AutoAwesome, stringResource(R.string.pl_chats_title))
                                }
                            }
                        }
                        if (settings.djEntry) {
                            IconButton(onClick = app.dj::open) { Icon(Icons.Rounded.Headphones, stringResource(R.string.dj_title)) }
                        }
                        if (settings.playerButtons == PlayerButtons.TOP) SoundButton(remote = false)
                        if (inRoom) {
                            IconButton(onClick = { app.share.openGuest(true) }) {
                                Icon(Icons.Rounded.Groups, stringResource(R.string.sharing_title))
                            }
                        }
                    },
                    colors = if (bar == null) {
                        TopAppBarDefaults.topAppBarColors()
                    } else {
                        TopAppBarDefaults.topAppBarColors(
                            containerColor = Color.Transparent,
                            titleContentColor = bar.content,
                            navigationIconContentColor = bar.content,
                            actionIconContentColor = bar.content,
                        )
                    },
                    modifier = if (bar == null) Modifier else Modifier.chrome(bar, edgeAtTop = false),
                )
                LoadingBar(busy > 0 || library.scanning)
                }
            },
            bottomBar = {
                Column {
                    // a ride going on behind the app: always in sight, one tap back to it
                    AnimatedVisibility(visible = riding && !rideOpen, enter = motion.reveal(), exit = motion.conceal()) {
                        com.perseusoft.homefi.ui.exercise.RideBar()
                    }
                    // its cover steps aside while a full-screen panel shows it (and grows into it)
                    // the side player already shows the song: no bar for it here
                    AnimatedVisibility(visible = !sideShown, enter = motion.reveal(), exit = motion.conceal()) {
                        MiniPlayer(source = if (inRoom) roomPlayer else ownPlayer, onOpen = openPlayer, coverShown = !nowPlayingShown && !guestOpen)
                    }
                    val bar = skin.navBar
                    NavigationBar(
                        containerColor = if (bar == null) NavigationBarDefaults.containerColor else Color.Transparent,
                        modifier = if (bar == null) Modifier else Modifier.chrome(bar, edgeAtTop = true),
                    ) {
                        val colors = if (bar == null) {
                            NavigationBarItemDefaults.colors()
                        } else {
                            NavigationBarItemDefaults.colors(
                                selectedIconColor = bar.onIndicator,
                                selectedTextColor = bar.onIndicator,
                                indicatorColor = bar.indicator,
                                unselectedIconColor = bar.contentVariant,
                                unselectedTextColor = bar.contentVariant,
                            )
                        }
                        val haptics = haptics()
                        Tab.entries.filter { it != Tab.HOME && (it != Tab.TRAIN || exercise.showEntry) }.forEach { t ->
                            NavigationBarItem(
                                selected = tab == t,
                                onClick = {
                                    if (tab != t) haptics.tick()
                                    tab = t
                                },
                                icon = {
                                    if (t == Tab.TRAIN && riding) {
                                        BadgedBox(badge = { Badge() }) { Icon(t.icon, null) }
                                    } else if (t == Tab.DOWNLOADS && downloads.isBusy) {
                                        BadgedBox(badge = { Badge { Text("${downloads.active.size}") } }) { Icon(t.icon, null) }
                                    } else {
                                        Icon(t.icon, null)
                                    }
                                },
                                label = { Text(skinCaps(stringResource(t.label)), maxLines = 1) },
                                colors = colors,
                            )
                        }
                    }
                }
            },
        ) { padding ->
            // destinations slide along the navigation bar's order (back = the other way);
            // logging in swaps the screen in place
            // not before the account is known: a signed-in user would see the login flash by
            val screen = Screen(tab, login = accountKnown && !loggedIn && (tab == Tab.SEARCH || tab == Tab.DOWNLOADS))
            AnimatedContent(
                targetState = screen,
                modifier = Modifier.padding(padding),
                transitionSpec = {
                    if (initialState.tab == targetState.tab) {
                        motion.fadeThrough()
                    } else {
                        motion.screens(forward = targetState.tab.ordinal > initialState.tab.ordinal)
                    }
                },
                label = "tabs",
            ) { shown ->
                when {
                    shown.login -> LoginScreen(onLoggedIn = { if (!app.account.isLoggedIn) app.account.refresh() })
                    shown.tab == Tab.HOME -> HomeScreen(onTrain = { tab = Tab.TRAIN })
                    shown.tab == Tab.TRAIN -> com.perseusoft.homefi.ui.exercise.TrainScreen()
                    shown.tab == Tab.LIBRARY -> LibraryScreen(libraryTarget) { libraryTarget = null }
                    shown.tab == Tab.SEARCH -> SearchScreen(onQueued = { tab = Tab.DOWNLOADS })
                    shown.tab == Tab.DOWNLOADS -> DownloadsScreen()
                    else -> SettingsScreen(
                        loggedIn = loggedIn,
                        onLogin = { tab = Tab.SEARCH },
                        onLoggedOut = { app.account.signedOut() },
                    )
                }
            }
        }

        // the player beside the app, a share of the width (a setting), never narrower than a phone
        AnimatedVisibility(
            visible = sideShown,
            enter = motion.sideEnter(),
            exit = motion.sideExit(),
        ) {
            SidePlayer(
                onHide = { sideHidden = true },
                onMaximize = { playerOpen = true },
                onOpenTidal = openTidal,
                onOpenLibrary = openLibrary,
                modifier = Modifier.width(sidePlayerWidth(LocalConfiguration.current.screenWidthDp)).fillMaxHeight(),
            )
        }
      }

        AnimatedVisibility(
            visible = nowPlayingShown,
            enter = motion.panelEnter(),
            exit = motion.panelExit(),
        ) {
            CompositionLocalProvider(LocalCoverVisibility provides this) {
                NowPlayingScreen(onClose = { playerOpen = false }, docked = wide && !sideHidden, onOpenTidal = openTidal, onOpenLibrary = openLibrary)
            }
        }

        // DJ mode: two decks over everything else (the normal player is paused meanwhile)
        AnimatedVisibility(
            visible = djOpen,
            enter = motion.panelEnter(),
            exit = motion.panelExit(),
        ) {
            Box(Modifier.fillMaxSize().clickable(enabled = false) {}) { DjScreen(onClose = app.dj::close) }
        }

        // Exercise: the ride (and its summary) over everything, always dark
        AnimatedVisibility(
            visible = rideOpen,
            enter = motion.panelEnter(),
            exit = motion.panelExit(),
        ) {
            Box(Modifier.fillMaxSize().clickable(enabled = false) {}) { com.perseusoft.homefi.ui.exercise.RideOverlay() }
        }

        // a guest's remote for someone else's hub
        AnimatedVisibility(
            visible = guestOpen,
            enter = motion.panelEnter(),
            exit = motion.panelExit(),
        ) {
            CompositionLocalProvider(LocalCoverVisibility provides this) {
                GuestScreen(player = roomPlayer, onClose = { app.share.openGuest(false) })
            }
        }

        // the equalizer and the sound assistant, over everything (player included)
        val eqPanel by app.equalizer.panel.collectAsStateWithLifecycle()
        AnimatedVisibility(
            visible = eqPanel != null,
            enter = motion.panelEnter(),
            exit = motion.panelExit(),
        ) {
            // the last panel stays drawn while it slides away
            var shown by remember { mutableStateOf(eqPanel ?: EqPanel.SOUND) }
            LaunchedEffect(eqPanel) { eqPanel?.let { shown = it } }
            Box(Modifier.fillMaxSize().clickable(enabled = false) {}) {
                AnimatedContent(
                    targetState = shown,
                    transitionSpec = { motion.screens(forward = targetState != EqPanel.SOUND) },
                    label = "eq-panel",
                ) { panel ->
                    when (panel) {
                        EqPanel.SOUND -> SoundScreen(onClose = app.equalizer::close)
                        EqPanel.OUTPUT_CURVE -> OutputCurveEditor(
                            onClose = app.equalizer::back,
                            onAssistant = { app.equalizer.open(EqPanel.ASSISTANT) },
                        )
                        EqPanel.ASSISTANT -> AssistantScreen(
                            onClose = app.equalizer::back,
                            onEqualizer = { app.equalizer.open(EqPanel.OUTPUT_CURVE) },
                        )
                    }
                }
            }
        }

        // "How does it sound?" and "Sound for this…", from the player or any list
        val howOpen by app.sound.howOpen.collectAsStateWithLifecycle()
        if (howOpen) HowSoundsSheet(onDismiss = { app.sound.openHow(false) })
        val soundMenu by app.sound.soundMenu.collectAsStateWithLifecycle()
        soundMenu?.let { req -> key(req) { SoundMenu(req.scope, onDismiss = { app.sound.openMenu(null) }) } }
        // "Ask the AI": a sheet over whatever is open
        val assistantOpen by app.sound.assistantOpen.collectAsStateWithLifecycle()
        if (assistantOpen) AssistantSheet(onDismiss = { app.sound.openAssistant(false) })
        // what a reaction changed, with Undo, over everything (the player included)
        val soundSnackbar = remember { SnackbarHostState() }
        SoundNotices(soundSnackbar)
        // rides and DJ setups: saved, imported, a refused file
        NoteNotices(soundSnackbar)
        IncomingFileDialog()
        if (chatsMenu) ConversationsSheet(onDismiss = { app.conversations.menuOpen.value = false })
        SnackbarHost(soundSnackbar, Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = 72.dp))

        // the hub's discreet notices, over every screen
        ShareNotices(Modifier.align(Alignment.TopCenter))

        // "HomeFi X is available" above, then sessions nearby: searched while the app is open,
        // offered here outside Home
        Column(Modifier.align(Alignment.TopCenter)) {
            UpdateCard()
            NearbySessions(offer = tab != Tab.HOME || playerOpen || guestOpen)
        }
    }
    }

    // one shared scope, so the mini player's cover grows into the player's. Always there (the
    // motion setting only decides whether the cover uses it): adding or removing it would
    // rebuild the whole UI while that very setting is being changed
    SharedTransitionLayout(Modifier.fillMaxSize()) {
        CompositionLocalProvider(LocalSharedCover provides this) { body() }
    }

    joinRequest?.let { JoinDialog(it) }

    // "Ask before spending" before an AI action, over every screen
    SpendGateDialog()

    // signed in before the personal-use notice existed (or it changed): shown once, accept or sign out
    if (loggedIn && !settings.termsAccepted) {
        val signingOut = rememberLoadingTask()
        TermsDialog(
            onAccept = { app.settings.acceptTerms() },
            signingOut = signingOut.active,
            onSignOut = {
                signingOut.run {
                    app.downloads.cancelAll()
                    app.engine.logout()
                    app.account.signedOut()
                }
            },
        )
    }

    // once per version after an update, never over the terms notice
    val releaseNotes by app.whatsNew.pending.collectAsStateWithLifecycle()
    if (releaseNotes.isNotEmpty() && !(loggedIn && !settings.termsAccepted)) {
        ReleaseNotesDialog(notes = releaseNotes, onDismiss = app.whatsNew::dismiss)
    }
}
