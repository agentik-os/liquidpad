// Full LiquidPad update history, newest first. No dates: just version, a short
// description, and bullet points of what changed. Keep this file in sync with the
// GitHub releases when you ship.

export type ChangelogEntry = {
  v: string;
  title: string;
  points?: string[];
};

export const changelog: ChangelogEntry[] = [
  {
    v: "3.63",
    title: "Your music and video keep playing when you switch.",
    points: [
      "Switching to another app or workspace no longer cuts what's playing. A backgrounded player briefly reports “not playing” between tracks, during an ad, or while buffering — and LiquidPad used to take that moment to put it to sleep, which froze the page so the next track could never start, silently killing playback. A player now stays awake across those gaps, so your music and video keep going in the background until you actually stop them.",
    ],
  },
  {
    v: "3.62",
    title: "Players that wouldn't start are fixed.",
    points: [
      "The big one: apps that LiquidPad warms up in the background loaded with their media held in a suspended state — and waking them back up didn't actually restart it, so opening a player often left it frozen, paused at the very beginning, or “loading forever”. When you open a warmed-up app now, its cued video or track is kicked back into playing right away, exactly as if it had never been parked. A song you deliberately paused stays paused.",
    ],
  },
  {
    v: "3.61",
    title: "Music and video stop freezing when you switch apps.",
    points: [
      "Start a song or video and immediately switch to another app, and the player could freeze mid-load: it would stop, or sit there loading forever. The app you just left now gets a short grace period to finish starting before LiquidPad puts background media to sleep, so switching away no longer kills a player that was just getting going.",
    ],
  },
  {
    v: "3.60",
    title: "Tighter account isolation, and no more lock-screen freezes.",
    points: [
      "Switching between accounts on the same Mac is now fully sealed: each account stays in its own web-session cookie jar across every switch, so one account can never land inside another's logged-in sites.",
      "Typing your unlock PIN wrong a few times used to freeze the whole panel for several seconds. The lock now slows brute-force attempts down without ever blocking the interface.",
      "Importing a setup file no longer lets two workspaces end up sharing the same app.",
      "A round of memory fixes: closing a window now properly frees what it was holding, and a few long-lived leaks are gone.",
    ],
  },
  {
    v: "3.59",
    title: "Cooler, quieter, lighter.",
    points: [
      "More of the background work that kept the fans spinning is gone: parked tabs settle down instead of waking the CPU every second, and a few timers that never stopped now do.",
      "A pass of correctness fixes across the terminal, workspaces and links — including domain matching that's now exact, so look-alike links can't slip through.",
    ],
  },
  {
    v: "3.58",
    title: "Embedded videos and in-site links, fixed.",
    points: [
      "YouTube videos embedded in other sites — like the videos on a Discogs release page — now play, instead of showing “video unavailable”.",
      "Clicking through to an artist on Bandcamp now opens in place, instead of spawning a stray pop-up window.",
    ],
  },
  {
    v: "3.57",
    title: "The fans stay quiet on launch.",
    points: [
      "LiquidPad no longer tries to load all of your apps at once when it starts up — that burst is what used to spin the fans. Your most-used apps warm up first and the rest load the instant you click them, then stay warm.",
      "Backgrounded tabs that aren't playing anything now go properly idle, so a parked app can't keep a core busy in the background.",
    ],
  },
  {
    v: "3.56",
    title: "RAM profiles, a self-cleaning WhatsApp, and a profile photo that sticks.",
    points: [
      "Full screen now stays full screen when you jump straight to an app or terminal tab with its keyboard shortcut. It used to drop back to the slide panel; switching apps or workspaces in full screen keeps you full screen.",
      "New RAM profile picker in Settings: Comfort keeps everything instant (the default, unchanged), Balanced keeps 8 apps warm, Eco keeps only your comms connected. Apps marked Keep active never unload, whatever the profile, so WhatsApp and Telegram stay connected.",
      "Long-running comms pages slowly leak memory (WhatsApp Web grows by roughly 100 MB an hour). Once a day, while the panel has been closed for a while and nothing is playing, LiquidPad quietly reloads them, and mutes the notification replay that a reload triggers.",
      "Your profile photo and name no longer vanish when the silent session check has a bad day. The app remembers them and shows them from the start; a failed check also heals itself by re-importing the session once and retrying.",
      "Unloaded app views now tear down their page bridges cleanly, so a freed app can't linger in memory.",
    ],
  },
  {
    v: "3.55",
    title: "Music resume could break the player. Fixed.",
    points: [
      "The music app restored at launch could be built against the wrong session (the active workspace's profile instead of its own), which left it logged out and the player dead. Apps now always open in their own workspace's session, wherever they are restored from.",
      "Music resume no longer touches an already-running app view, and tries autoplay once instead of twice.",
    ],
  },
  {
    v: "3.54",
    title: "Full screen exits cleanly, and your music survives a relaunch.",
    points: [
      "Leaving full screen now puts the slide panel back exactly where it was, at exactly the size it was. It used to snap back to a small factory size, and could come back wearing the desktop-window behavior instead of the slide-over's.",
      "Quit LiquidPad while music plays and the next launch quietly reloads that app on the same page, ready to resume. The now-playing bar comes back by itself; if the site refuses to autoplay without a click, play is one tap away.",
    ],
  },
  {
    v: "3.53",
    title: "Each account gets its own app logins too.",
    points: [
      "Shared-session apps now live in a per-account cookie jar. Sign in with a different account and Gmail, Notion and the rest start from that account's own sessions, never the previous owner's. Sign back into your account and all your logins are exactly where you left them.",
      "Nobody gets logged out by this update: the account already on your Mac keeps the historical shared session as-is.",
    ],
  },
  {
    v: "3.52",
    title: "The rename dialogs look right in every theme.",
    points: [
      "The Save button in the terminal and SSH rename dialogs could paint itself with the wrong theme when LiquidPad's appearance was forced light or dark away from the system setting, leaving its label unreadable. Buttons now always resolve their colors against the panel's actual appearance, and follow along when you switch themes.",
      "The rename dialog got a small polish: a roomier card, and Esc now closes it.",
    ],
  },
  {
    v: "3.51",
    title: "Custom icons for terminals and built-in tools.",
    points: [
      "Right-click a terminal, SSH session or any built-in tool in the rail and pick Change icon to give it your own image. Reset icon brings the original back.",
      "Your custom icon follows the tool everywhere: the rail, boards, the quick switcher, the floating window and its notifications.",
    ],
  },
  {
    v: "3.50",
    title: "Each account gets its own interface.",
    points: [
      "Signing out now resets the panel to a clean slate. Your setup is safely stashed first (and pushed to cloud sync on Pro), so nothing is lost.",
      "Signing back in restores that account's interface exactly as you left it, workspaces, apps, boards and all. On Pro, cloud sync then brings in your latest setup from your other Macs.",
      "Switching between two accounts on the same Mac now really switches the whole interface: each account keeps its own apps, workspaces and sessions, and one account's setup can never overwrite the other's cloud backup.",
    ],
  },
  {
    v: "3.49",
    title: "Clean sign-out, readable buttons, and drag files into the terminal.",
    points: [
      "Signing out now really signs you out. The account session lives in its own private cookie jar, and signing out wipes it completely, so reconnecting no longer pre-selects the Google account you just left. Your Gmail, YouTube and other app logins in the panel are untouched.",
      "Primary buttons are readable again. With the default monochrome accent in dark mode, buttons like Upgrade to Pro drew white text on a white pill. Button text now always contrasts with its fill, whatever accent you use.",
      "Drag a file from Finder onto a terminal and it types the shell-escaped path at your cursor, exactly like Terminal.app, in local shells and SSH sessions alike.",
    ],
  },
  {
    v: "3.48",
    title: "The glass stays glass when you click away.",
    points: [
      "The panel's blur and vibrancy no longer drop to a flat, washed-out look when LiquidPad loses focus. The Liquid-Glass effect you picked stays exactly the same whether the window is focused or not, including the floating mini-player.",
    ],
  },
  {
    v: "3.47",
    title: "One notification sound, and Telegram banners are back.",
    points: [
      "Notifications no longer double up. A new message used to play both the macOS default ding and your chosen LiquidPad sound at the same time. Now only your sound plays, so it stays soft and single.",
      "Telegram notifications and their macOS banners come through again. Keeping a messaging app connected made its page believe it was always in the foreground, so Telegram never fired its alerts. The page now correctly reads as backgrounded when the panel is closed, so its notifications arrive, while the connection still stays warm in the background.",
    ],
  },
  {
    v: "3.46",
    title: "Round group chips that line up with the workspaces.",
    points: [
      "An icon-only workspace group now renders as a clean circle at the exact same height as the workspace tabs, instead of a slightly-off wider pill.",
    ],
  },
  {
    v: "3.45",
    title: "Soft marimba notification sounds.",
    points: [
      "Ten warm, mellow marimba notification sounds are now built in. Pick one in Settings → Sound (it previews as you choose), or set a different one per workspace. Gentle on the ears, no more harsh ding.",
    ],
  },
  {
    v: "3.44",
    title: "Pick your SSH key, cleaner rail, instant terminal.",
    points: [
      "The SSH connect screen now auto-detects the SSH keys on your Mac (~/.ssh) and the keys in your agent (including Touch-ID / Secretive keys). Pick one from the Key dropdown to connect with it; the agent/Touch-ID keys are used automatically.",
      "The app rail no longer shows a scrollbar. It still scrolls with the trackpad when you have lots of apps, just without the bar.",
      "Press Connect on the + new-session screen with nothing typed and you get a plain terminal (a fresh home shell) named “terminal”, instantly.",
    ],
  },
  {
    v: "3.43",
    title: "WhatsApp & Telegram stay connected. No more reload screen.",
    points: [
      "Kept-active messaging apps (WhatsApp, Telegram…) no longer reconnect from the “loading / connecting” screen when you reopen the panel. Their page now stays running in the background instead of being suspended when the panel hides, so the websocket stays alive and your chats are just there.",
    ],
  },
  {
    v: "3.42",
    title: "Smoother app rail: reliable drag & a scroll for big setups.",
    points: [
      "Fixed dragging apps in the left rail to reorder them: they now always land exactly where you drop them, instead of occasionally slotting into the wrong place or overlapping.",
      "The rail now scrolls when you have more apps than fit, so every app stays reachable no matter how many you add.",
    ],
  },
  {
    v: "3.41",
    title: "SSH keys, passkeys & certificates, plus a tidy Settings.",
    points: [
      "The SSH screen now spells out that it uses your real ssh: key files, your agent, FIDO2 passkeys / security keys, OpenSSH certificates, and Touch-ID agents (like Secretive) all work. Nothing to configure in the app.",
      "Settings tidied up.",
    ],
  },
  {
    v: "3.40",
    title: "Join the Discord community.",
    points: [
      "Settings now has a “Join the Discord community” link. Hop in to share setups, request features, and get help.",
    ],
  },
  {
    v: "3.39",
    title: "Polished shortcut card + instant jumps.",
    points: [
      "The “assign a shortcut” dialog is now a proper Liquid-Glass card (full-width recorder button, app icon, aligned actions) instead of the plain system alert.",
      "Pressing an app or tab jump shortcut now switches instantly, with no slide-in re-open animation.",
      "Restored SSH tabs now re-run their startup command (e.g. omg on the remote), matching how local terminal tabs already re-ran theirs.",
      "Tidied the workspace-group end-dot: it only shows when an ungrouped workspace follows the group, never before the + button.",
    ],
  },
  {
    v: "3.38",
    title: "Per-tab keyboard shortcuts in the terminal.",
    points: [
      "Right-click any terminal tab → “Set shortcut…” to bind a global combo to that exact tab (VPS, MacOS, …). Press it from anywhere and you land right on that tab. If its session had stopped, its command is re-run automatically, so you always arrive on a live session.",
      "Shortcuts follow the tab by name, so they keep working across relaunches and after you set a home arrangement; renaming the tab moves the shortcut with it.",
    ],
  },
  {
    v: "3.37",
    title: "“Set as home” now reliably reopens every tab.",
    points: [
      "Real fix: the terminal saved its tabs under your signed-in account, but at launch the account isn't loaded yet, so a home saved as “you@email” was looked up as “local”, missed, and fell back to a single bare tab. Terminal tabs are now stored per-tool only (no account), so your full arrangement (every SSH + every local command tab, with the commands that auto-run inside them) reopens exactly, however many you saved. Existing saved homes are migrated automatically.",
    ],
  },
  {
    v: "3.36",
    title: "Jump to any app with a global shortcut.",
    points: [
      "Right-click any app (a terminal especially) → “Set jump shortcut…” and record a key combo. Press it from anywhere, even from another macOS app, and LiquidPad comes forward, switches to the right workspace, and lands you straight on that terminal.",
      "The shortcut is global (no Accessibility permission needed) and each combo belongs to one app. Re-open the menu to change or remove it.",
    ],
  },
  {
    v: "3.35",
    title: "“Set as home” now actually sticks.",
    points: [
      "Set as home used to be quietly overwritten by the normal auto-save the moment you closed a tab, so your saved arrangement drifted and came back wrong. It's now a separate, sticky snapshot that wins on every reopen, no matter what you do afterwards. Right-click → “Clear saved home” to go back to last-state.",
      "A restored SSH tab that wasn't connected yet comes back as the SSH launcher instead of a bare shell.",
      "Restored SSH tabs now show the connection's current name. Rename a connection (e.g. “Vibe” → “fvps”) and the tab follows.",
    ],
  },
  {
    v: "3.34",
    title: "Startup commands for local terminals + a password lock.",
    points: [
      "Clicking + now opens the full launcher (SSH ↔ Local terminal + your saved connections) right in a new tab. Left-click for the view, right-click for quick options.",
      "Local terminal shortcuts now take startup commands too, just like SSH: setup runs first, then your command. Leave the command empty and Connect for a plain shell.",
      "Lock any saved connection with a LiquidPad-only password (the lock icon on each row): it's asked before that terminal or SSH session opens, an extra gate, just in case. The password is never stored, only a salted hash, and a locked session stays locked across restarts.",
      "Fixed: a restored command tab now actually re-runs its command (tmux/rmux sessions come back) instead of opening a bare shell.",
    ],
  },
  {
    v: "3.33",
    title: "Terminal + SSH, merged into one launcher.",
    points: [
      "The SSH screen now doubles as a quick-launcher for local terminals: a SSH ↔ Local terminal toggle lets you save and one-click launch local command shortcuts (tmux attach, cd ~/proj && nvim, htop…) right alongside your SSH servers. Same saved list, same folders.",
      "Local shortcuts and SSH servers are told apart by an icon, and launching one opens the terminal running exactly that command (dropping to a shell when it exits).",
      "Rename a folder by right-clicking its header, and every connection inside moves with it.",
      "A plain Terminal tool is still there for when you just want a shell.",
    ],
  },
  {
    v: "3.32",
    title: "Truly transparent terminal.",
    points: [
      "The terminal's third appearance (Dark → Light → Transparent) is now 100% see-through: it drops the frosted backing entirely so the desktop shows straight through the panel glass, with light text for readability. No more washed-out white slab.",
    ],
  },
  {
    v: "3.11",
    title: "Multiple windows in app mode.",
    points: [
      "Open LiquidPad more than once, just like Chrome or Arc: in app/window mode, \u2318N opens a new independent window with its own apps, and \u2318W closes it. A standard Window menu lists them all (\u2318` to cycle).",
      "Each window is fully independent (its own web views); the menu-bar icon, global shortcut and your saved setup stay owned by the main window, so nothing clobbers anything.",
    ],
  },
  {
    v: "3.10",
    title: "Rail aligns with the player.",
    points: [
      "The left rail now ends on the same bottom line as the content and the now-playing card, instead of dipping a touch lower. A cleaner, consistent bottom edge.",
    ],
  },
  {
    v: "3.9",
    title: "Consistent now-playing margins + accent volume.",
    points: [
      "The now-playing card now floats with the exact same margins as the content and the rail (no longer stuck to the bottom/edges) for a fully consistent layout, and it still collapses cleanly when nothing is playing.",
      "The volume slider now uses your chosen accent color from Settings instead of the default system blue.",
    ],
  },
  {
    v: "3.8",
    title: "Now-playing bar matches the rail.",
    points: [
      "The bottom audio/now-playing bar is redesigned to match the left rail exactly (same floating glass card, rounded corners and hairline border) instead of the washed-out strip.",
    ],
  },
  {
    v: "3.7",
    title: "Smoother file picker.",
    points: [
      "Picking a file to upload is snappier: while the macOS file window is open, your background apps pause their animations (you\u2019re not looking at them anyway), freeing the GPU so the picker scrolls smoothly. Everything resumes the moment you\u2019re done.",
    ],
  },
  {
    v: "3.6",
    title: "File uploads work again.",
    points: [
      "Fixed the file picker not opening when you click to upload an image or attach a file (Telegram, Reddit, anywhere). The panel was auto-hiding the moment the picker tried to take focus, taking it down with it. The picker now opens as its own window and stays put until you\u2019re done.",
    ],
  },
  {
    v: "3.5",
    title: "Never reload an app you've opened + per-workspace shortcuts.",
    points: [
      "Built for leaving open 24/7: once you've actually opened an app, it now stays resident, so switching back is instant and never reloads. The warm-pool size scales to your Mac's RAM, the speculative pre-warm pool is what gets trimmed (not apps you use), and only genuine out-of-memory pressure ever frees an opened app (oldest first).",
      "Routine macOS memory-pressure warnings no longer tear down your apps, so LiquidPad stays instant without hurting your other apps.",
      "Right-click a workspace tab → Assign keyboard shortcut: pick any combo to jump straight to that workspace while LiquidPad is focused.",
    ],
  },
  {
    v: "3.4",
    title: "Simpler ⌥Tab switching.",
    points: [
      "⌥Tab now switches apps on every press. One tap already opens the next app, instead of having to hold and release. Keep tapping to cycle.",
    ],
  },
  {
    v: "3.3",
    title: "App switcher commit + Telegram downloads.",
    points: [
      "The \u2325Tab app switcher now opens the highlighted app the moment you release Option (it could miss the release when a web view had focus, so nothing opened).",
      "Files now download from Telegram (and similar apps): we also catch the programmatic, off-DOM download clicks those apps use, and honor attachment responses streamed by their service worker.",
    ],
  },
  {
    v: "3.2",
    title: "More idle-efficiency.",
    points: [
      "Further trims background work with many apps open: the media \u201Cis-playing\u201D and now-playing watchers slow right down when nothing is playing, the system-stats disk reading is cached, and after a memory-pressure cleanup LiquidPad no longer immediately re-loads everything it just freed: it re-warms lazily so your Mac recovers faster.",
    ],
  },
  {
    v: "3.1",
    title: "Security hardening + lighter on the battery.",
    points: [
      "Pro status and your account email are now stored in the macOS Keychain instead of plain preferences, so they can\u2019t be flipped with a one-line command; the dev-only unlock is gone from release builds; and a Pro session re-verifies online at least every 30 days.",
      "Performance: badge updates, mute, the YouTube ad-skipper and the terminal now do far less idle work across your warm apps (post-only-on-change, run-only-when-needed, adaptive polling), so LiquidPad is lighter on CPU and battery with many apps open.",
    ],
  },
  {
    v: "3.0",
    title: "No more lag during (and after) video calls.",
    points: [
      "Fixed a persistent slowdown that kicked in when you joined a video call (Google Meet, etc.) in another app: the glass blur no longer re-renders the live call behind the panel every frame. It now goes idle whenever LiquidPad is hidden, covered, or not focused, and the extra backdrop blur is fully switched off (not just filter-less).",
      "Fixed the part where it kept lagging even after the call ended: a stuck \u201Caudio playing\u201D state (from a WebRTC/ringtone element that never paused) used to pin a web app as resident forever; it\u2019s now released when the call\u2019s audio actually stops.",
    ],
  },
  {
    v: "2.99",
    title: "Colour your workspace groups.",
    points: [
      "Right-click a workspace group to give it an accent colour (Indigo, Blue, Teal, Green, Orange, Pink, Purple, Red, Yellow, or back to default), and it tints the group\u2019s icon, name and pill.",
      "Tidied the group separator dot: it now only appears when an ungrouped workspace follows a group, not between two groups.",
    ],
  },
  {
    v: "2.98",
    title: "Workspace-group chips: pure white, bigger icons.",
    points: [
      "The workspace-group chips now use pure white icons and text in dark mode (max contrast), and their icons are larger to match the weight of the workspace tabs next to them.",
    ],
  },
  {
    v: "2.97",
    title: "Clearer workspace-group chips.",
    points: [
      "The workspace-group chips at the top (their icon + name) now use the primary label colour (crisp white in dark mode) instead of a faint grey, with a slightly stronger pill background, so they\u2019re easy to read at a glance.",
    ],
  },
  {
    v: "2.96",
    title: "Terminal padding done right.",
    points: [
      "The shell now has comfortable inner padding so your prompt isn\u2019t glued to the edge. The black bar/border is gone too: LiquidPad now detects the real background colour a full-screen app is painting and fills the padding and the sub-cell strip with it, so it blends seamlessly instead of showing near-black.",
    ],
  },
  {
    v: "2.95",
    title: "SSH server folders.",
    points: [
      "Saved SSH servers can now be organized into collapsible folders: Clients, Personal, Prod, Gaming, whatever you like. Hit the folder icon on a server to move it into a group (or create one), and click a folder header to open/close it. Your collapsed state is remembered.",
    ],
  },
  {
    v: "2.94",
    title: "Terminal goes truly edge-to-edge.",
    points: [
      "Removed the last inner padding and outer inset in the terminal/SSH views. The near-black session background that showed as a thin border around the content (and the black line at the bottom) is gone. The terminal now fills the panel completely.",
    ],
  },
  {
    v: "2.93",
    title: "Roomier terminal & SSH.",
    points: [
      "The terminal and SSH views now run nearly edge-to-edge: the old inset that showed the panel glass as a rounded \u201Cframe\u201D around the terminal is gone, the inner padding is tighter, and the tabs get a touch of breathing room at the top. Cleaner, with more usable space.",
    ],
  },
  {
    v: "2.92",
    title: "App icons keep their real shape.",
    points: [
      "Rail icons are no longer clipped to a rounded square. Each app icon now renders at its natural shape, exactly as the site ships it (round, square, or transparent). No more cropped corners.",
    ],
  },
  {
    v: "2.91",
    title: "Habits, reimagined.",
    points: [
      "The Habits tool is rebuilt as a proper habit tracker: a one-tap Today circle per habit (with a satisfying check), current streak \uD83D\uDD25, best streak \uD83C\uDFC6, 30-day completion rate and this-week progress, a header ring showing how many habits are done today, flexible schedules (every day / specific weekdays / N\u00D7 per week) that the streaks and the year heatmap respect, plus per-habit emoji and color.",
    ],
  },
  {
    v: "2.90",
    title: "YouTube video plays again.",
    points: [
      "YouTube video now plays. The web views identified as Safari, which tripped YouTube's bot check into serving an \u201CUnavailable\u201D/captcha screen (so the video never loaded), while YouTube Music was unaffected. YouTube views now use WebKit\u2019s default identity, and a one-time cleanup clears the stuck flag on existing installs.",
    ],
  },
  {
    v: "2.89",
    title: "Video & audio playback fixed + smoother Picture-in-Picture.",
    points: [
      "YouTube, YouTube Music and every site now play video and audio again. A media setting was requiring a fresh user gesture for every play, which their async players never satisfy, so nothing played. Playback (and resume after switching apps) works again.",
      "Picture-in-Picture opens smoothly: it no longer yanked the panel into an overlapping hide animation, and the in-float view no longer rewrote its stylesheet every 600ms (the stutter).",
    ],
  },
  {
    v: "2.88",
    title: "Rounded corners on every in-panel screen.",
    points: [
      "Onboarding, Wishlist, Feedback and Settings now all render as proper rounded cards matching the panel (the onboarding bug where it filled the panel as a square that hid the interface is fixed), and they always sit above your apps.",
    ],
  },
  {
    v: "2.87",
    title: "Onboarding fix + Lifetime plan retired.",
    points: [
      "The first-run onboarding now shows as a proper modal over the whole panel (no app slides over it), with matching rounded corners, and only disappears once you finish or skip it. You can replay it anytime from Settings → Updates → Show onboarding again.",
      "The Lifetime plan has been retired (it wasn't working). LiquidPad is subscription-only now (Monthly / Annual). Anyone who already bought Lifetime keeps full Pro access.",
    ],
  },
  {
    v: "2.86",
    title: "One-tap light / dark, now in the right spot.",
    points: [
      "The sun / moon appearance toggle now sits at the very bottom of the icon rail, just above the keep-active dot, where it belongs. One click cycles Auto → Light → Dark.",
    ],
  },
  {
    v: "2.85",
    title: "One-tap light / dark from the rail.",
    points: [
      "A new sun / moon button at the bottom of the icon rail (just above the keep-active dot) cycles your appearance between Auto, Light and Dark. No need to open Settings.",
    ],
  },
  {
    v: "2.84",
    title: "Symbol icons now tint correctly (sleep moon, pause).",
    points: [
      "Fixed the root cause behind dark-rendering symbols: the sleeping-workspace moon, the paused-app badge and the group icon all tint to their label color now, via one shared helper. No more near-black glyphs.",
    ],
  },
  {
    v: "2.83",
    title: "Rail icons no longer clipped, cleaner workspace groups.",
    points: [
      "Fixed rail icons getting cropped after the floating-card change. They now size to the card and show in full.",
      "Workspace groups are cleaner: the member count is gone, the header has a discreet background (no border), and its icon is tinted to match the labels.",
    ],
  },
  {
    v: "2.82",
    title: "Rail polish + a finer glass edge.",
    points: [
      "The icon rail card is a touch wider and sits closer to your apps (the extra right gap is gone), the profile picture and apps move up to align with the card's top edge, and the panel's outer border is now a delicate glass hairline instead of a bright outline, closer to the macOS Liquid-Glass look.",
    ],
  },
  {
    v: "2.81",
    title: "The icon rail is now a floating card.",
    points: [
      "The left icon rail no longer hugs the panel edges. It sits as its own rounded, inset card with a hairline edge, so the menu reads as a floating panel inside the glass. Subtle, but much more polished.",
    ],
  },
  {
    v: "2.80",
    title: "Style your selection, and tidier workspace groups.",
    points: [
      "Make the active app yours: pick the left marker (None / Bar / Dot / Pill / Caret) and the background behind it (None / Halo / Frosted / Solid / Outline) independently in Settings → Appearance. Both follow your accent color.",
      "Workspace group headers now match the workspace tabs instead of sitting in a permanent grey pill, so the bar looks consistent.",
    ],
  },
  {
    v: "2.79",
    title: "The panel now floats.",
    points: [
      "The slide-over no longer hugs the screen edges. It sits as a rounded floating card with a clear margin on every side, so all four corners read as a proper glass panel over your desktop.",
    ],
  },
  {
    v: "2.78",
    title: "Softer selection: the hard ring is gone.",
    points: [
      "The active app no longer gets a hard outlined box. Instead there's a soft, discreet halo behind it (tinted to your accent), so the rail feels calmer and more glass.",
    ],
  },
  {
    v: "2.77",
    title: "Real glass, your way: deeper materials, adjustable blur, tinier icons.",
    points: [
      "Two new glass materials, Crystal and Ultra, give that deep, luminous translucency you get from the macOS widgets panel and Notification Center. The new Crystal preset dials it in for you.",
      "A Blur intensity slider lets you push the frost from crisp to dreamy, on top of any material.",
      "New Super Small icon size for a tighter, more compact rail.",
    ],
  },
  {
    v: "2.76",
    title: "Make it yours: a big appearance & customization update.",
    points: [
      "New Appearance controls in Settings: accent color (monochrome or 7 tints + your own custom color), glass material (Frosted / Soft / Sidebar / HUD), color mode (Light / Dark / Auto), corner radius, panel shadow, and reduce-motion.",
      "One-click theme presets (Frosted, Midnight, Minimal, Vibrant) that set the whole look at once. The accent retints the entire UI instantly.",
      "Also fixes: extensions that open their own page (e.g. Dashlane's full sign-in) opened a blank window. They were loaded with the wrong WebKit configuration; they now use the extension's own context and load correctly.",
    ],
  },
  {
    v: "2.75",
    title: "Fix: extension sign-in windows opening blank (Dashlane).",
    points: [
      "When an extension opened its login / OAuth flow with a pop-out window, it appeared blank. The popup didn't forward window.open, and the new window was built with the wrong WebKit configuration so the page never loaded. Both are fixed: sign-in windows now open and load properly.",
    ],
  },
  {
    v: "2.74",
    title: "A real, much stronger ad blocker.",
    points: [
      "The built-in ad blocker is rebuilt and actually working now: the old rule list had an encoding bug that made it silently fail to compile, so it blocked nothing. Fixed at the root.",
      "It's also far more powerful: ~200 curated ad/tracker/fingerprinting domains, ad-specific request patterns, and a live cosmetic engine that keeps hiding ad slots as the page changes. Plus it now removes most cookie-consent walls and gives you back the scroll they locked.",
      "Toggle it in Settings → Behavior (on by default).",
    ],
  },
  {
    v: "2.73",
    title: "Fix: YouTube Music playback stopping.",
    points: [
      "The YouTube video ad-skipper was also running on YouTube Music (music.youtube.com) and its seek-to-end could trip the audio player and halt playback. It now skips YouTube Music entirely, so your music plays through.",
    ],
  },
  {
    v: "2.72",
    title: "Summon is back to ⌘← (and navigation stays ⌘⌥ arrows).",
    points: [
      "Open / close the panel with ⌘← again. Now that workspace and app navigation live on ⌘⌥ arrows, the two never collide.",
      "Recap: summon ⌘← · switch workspace ⌘⌥← / ⌘⌥→ (or ⌘1-9) · switch app ⌘⌥↑ / ⌘⌥↓ · in-page Back/Forward ⌥← / ⌥→. All editable in Settings → Shortcut.",
    ],
  },
  {
    v: "2.71",
    title: "Workspace & app navigation is now ⌘⌥ arrows.",
    points: [
      "Step through workspaces with ⌘⌥← / ⌘⌥→ and through apps with ⌘⌥↑ / ⌘⌥↓. A dedicated combo that won't clash with text editing or in-page Back/Forward. Jump straight to a workspace with ⌘1-9 as before.",
      "Summon stays ⌥Space, in-page Back/Forward stay ⌥← / ⌥→. The full list lives in Settings → Shortcut.",
    ],
  },
  {
    v: "2.70",
    title: "Keyboard navigation moves to ⌘ arrows.",
    points: [
      "Step through your workspaces with ⌘← / ⌘→ and through apps with ⌘↑ / ⌘↓ (you can still jump straight to a workspace with ⌘1-9).",
      "The panel is summoned with ⌥Space, and in-page Back / Forward stay on ⌥← / ⌥→. All of it is listed in Settings → Shortcut.",
    ],
  },
  {
    v: "2.69",
    title: "Fix: subscribed but the app still showed Free, plus clearer plan limits.",
    points: [
      "The big one: if you were subscribed online but the app didn't unlock, it does now. LiquidPad re-checks your plan straight from Stripe by your email (no fragile session dance), and it never drops you back to Free on a network blip. There's a new “Refresh subscription status” button in Settings → Account if you ever want to force a re-check.",
      "When the free limits are reached (3 apps · 2 workspaces · 1 board of 2), adding more cleanly prompts an upgrade instead of failing silently.",
      "If a subscription lapses, your extra workspaces are now clearly locked (never deleted) so you can see exactly what re-subscribing brings back, and a small reminder keeps Free plans honest.",
    ],
  },
  {
    v: "2.68",
    title: "Extensions: popups reopen reliably, plus a security + reliability sweep.",
    points: [
      "Clicking an extension a second time now reopens its popup (it was getting stuck closed). The popup talks to its background again, so logins behave.",
      "Under the hood: an internal audit hardened a batch of things, web Notification text is sanitised, the PIN lock now resists brute force across relaunches, downloads can't escape your Downloads folder, extension installs clean up after themselves, and the billing API endpoints got origin-locked CORS and rate limiting.",
    ],
  },
  {
    v: "2.67",
    title: "Fix: downloading files from web apps (Telegram, WhatsApp, Gmail).",
    points: [
      "Files sent through apps like Telegram are handed to you as an in-memory blob, which WebKit didn't always save. LiquidPad now catches those downloads and writes them straight to your Downloads folder, with a tidy filename. Plus two reliability fixes under the hood (a retain cycle in Picture-in-Picture and a workspace-reorder edge case).",
    ],
  },
  {
    v: "2.66",
    title: "Fix: extension popups stuck loading (Dashlane).",
    points: [
      "Some extension popups got stuck on a loading screen, Dashlane showed “taking longer than expected to load” and never reached its login. The popup is now presented in a way that lets it talk to its background, so it loads to the real UI.",
    ],
  },
  {
    v: "2.65",
    title: "Fix: extension login & setup pages opened blank.",
    points: [
      "When an extension opened an external page, a login, sign-up or OAuth flow, it appeared in a blank window. LiquidPad now drives those tabs properly (navigation, popups and redirects), so logging into an extension like Dashlane works.",
    ],
  },
  {
    v: "2.64",
    title: "Fix: extensions that use WebAssembly (like Dashlane) now work.",
    points: [
      "WebKit's extension engine only resolves .wasm modules from the extension root, while many extensions ship them in subfolders, so Dashlane's argon2 module failed to load and its popup hung on “taking longer than expected”. LiquidPad now mirrors every .wasm to the root, so those extensions load. Existing extensions are fixed automatically on the next launch.",
      "Extensions are now inspectable via Safari ▸ Develop, and load errors are logged, to make future issues easy to diagnose.",
    ],
  },
  {
    v: "2.63",
    title: "Tidier top bar + a one-tap update button.",
    points: [
      "A small chevron at the far right of the top bar collapses the cluster of controls (PiP, open-in-browser, sleep, extensions, full-screen) so the bar stays clean, tap it to reveal them, tap again to hide.",
      "When a new version is available, a blue update button appears in the bar, click it to download and install the update right away.",
    ],
  },
  {
    v: "2.62",
    title: "Arrow-key navigation: ⌥← → between workspaces, ⌥↑ ↓ between apps.",
    points: [
      "Hold Option and use the arrow keys: ← / → move between workspaces (the top tabs), ↑ / ↓ move between apps in the current workspace's rail. Workspace navigation skips sleeping workspaces so it won't wake them.",
    ],
  },
  {
    v: "2.61",
    title: "Extensions can open their login & setup pages now.",
    points: [
      "Some extension popups need to open a login, setup or options page, before, clicking did nothing. LiquidPad now opens those pages in a window and grants URL access on demand, so more extensions complete their flow.",
      "Note: WebKit's extension support is broad but not 100% of Chrome's, extensions that rely on Chrome-only APIs (some OAuth/identity, request-blocking specifics) may still not fully work.",
    ],
  },
  {
    v: "2.60",
    title: "“Add to Chrome” → “Add to LiquidPad”, right in the Store.",
    points: [
      "Browse the Chrome Web Store like any other app: Google's disabled “Add to Chrome” button is now replaced with a working “Add to LiquidPad” button on every extension page. One click downloads and installs it natively.",
      "Works wherever you open the Store, as a workspace app or in the built-in Store browser.",
    ],
  },
  {
    v: "2.59",
    title: "Fix: “Item currently unavailable” in the Store browser.",
    points: [
      "The Chrome Web Store blocks non-Chrome browsers with “Item currently unavailable”. The built-in Store browser now identifies as Chrome (User-Agent + navigator.userAgentData) so pages render.",
      "And it works regardless: the “Add” button installs the extension straight from the page URL even if the page looks blocked, plus a new field lets you paste any Store URL or extension ID to install it directly.",
    ],
  },
  {
    v: "2.58",
    title: "Add extensions from a file, or straight from the Chrome Web Store.",
    points: [
      "The puzzle button now offers two ways to add an extension: pick a folder or a .zip, or “Browse Chrome Web Store…”, navigate to any extension's page and click “Add to LiquidPad” to download and install it natively.",
      "Verified end-to-end against real Store extensions (e.g. React Developer Tools): downloaded, unpacked and loaded into WebKit with zero errors.",
    ],
  },
  {
    v: "2.57",
    title: "Chrome extensions, running natively, no Chromium.",
    points: [
      "LiquidPad now runs Chrome-format browser extensions (the WebExtensions standard) natively in its WebKit views, content scripts, background workers and action popups all work. No Electron, no Chromium.",
      "Add one from the new puzzle button in the top-right controls → “Add extension…”, then pick an unpacked extension folder (the one with manifest.json). Run its popup or remove it from the same menu.",
      "Requires macOS 15.4 or later. Most standards-based extensions work; some Chrome-specific APIs may differ.",
    ],
  },
  {
    v: "2.56",
    title: "Sleep everything with one tap.",
    points: [
      "A new moon button in the top-right controls puts every workspace, all apps and all groups, to sleep at once, freeing all their RAM. Tap it again to wake everything back up.",
    ],
  },
  {
    v: "2.55",
    title: "Fix: WhatsApp voice notes wouldn’t play.",
    points: [
      "A previous change that kept audio alive across app switches was too intrusive and could stop WhatsApp voice notes from playing at all. Playback detection is now fully non-intrusive, it observes playback without ever touching it, so voice notes play normally and still keep going when you switch apps.",
    ],
  },
  {
    v: "2.54",
    title: "A workspace bar that scrolls, with crisper group icons.",
    points: [
      "Lots of workspaces or groups? The bar now scrolls horizontally instead of clipping or squashing, every workspace stays reachable and the right-side controls stay put.",
      "Group icons keep their real proportions now (no more squashed SF Symbols), and the icon picker has way more choices, 70+ symbols and 60+ emoji.",
      "The end-of-group dot got proper breathing room so it no longer crowds the “+”.",
    ],
  },
  {
    v: "2.53",
    title: "Sleep a whole group of workspaces at once.",
    points: [
      "Right-click a workspace group → Sleep group: every workspace inside it unloads and frees its RAM, just like sleeping a single workspace. Right-click → Wake group brings them all back.",
    ],
  },
  {
    v: "2.52",
    title: "WhatsApp voice notes really keep playing now.",
    points: [
      "WhatsApp plays voice notes through a detached audio element that lives outside the page, which nothing could see, so it got cut the moment you switched apps. LiquidPad now hooks media playback directly and keeps that page alive, so the voice note keeps going. (Proven against a real WebKit audio probe.)",
    ],
  },
  {
    v: "2.51",
    title: "Leave full-screen cleanly, and a tidier workspace bar.",
    points: [
      "Exiting full-screen with your toggle shortcut now actually leaves full-screen instead of sliding the panel out of its full-screen Space (which left a black screen).",
      "Tighter spacing between workspace tabs, and the end-of-group dot now hugs its group instead of crowding the “+”.",
    ],
  },
  {
    v: "2.44",
    title: "Group your workspaces, with icons.",
    points: [
      "Drag one workspace tab onto another to group them under a collapsible header; click the header to fold the whole group away, click again to bring it back.",
      "Give a workspace or a group its own icon, a native SF Symbol or an emoji, as text, icon-only, or both. Right-click → Icon.",
      "Right-click a group to rename it, change its icon, or ungroup; right-click a tab to remove it from its group.",
    ],
  },
  {
    v: "2.41",
    title: "Sleep a whole workspace to free its RAM.",
    points: [
      "Right-click a workspace tab → Sleep: every app in it unloads and its memory is freed, so you can focus on the projects you’re actually using.",
      "The tab stays visible but dimmed with a little moon, click it (or Wake up) to bring the whole workspace back instantly. Ultra-sleek focus mode.",
      "The keep-active indicator is now a discreet breathing dot instead of a bold badge.",
    ],
  },
  {
    v: "2.37",
    title: "Smoother than ever, background media no longer hogs the GPU.",
    points: [
      "Pages you’re not looking at pause their video/audio rendering, so switching and scrolling stay buttery; the page you’re actually playing keeps going.",
    ],
  },
  {
    v: "2.34",
    title: "Load once, never reload.",
    points: [
      "Pre-cache keeps your apps warm in the background, sized to your Mac’s RAM, so opening and switching are instant and pages don’t reload.",
      "Messaging apps are always kept live, so notifications stay real-time even with the panel closed.",
    ],
  },
  {
    v: "2.31",
    title: "File uploads everywhere.",
    points: [
      "Pick a file or photo on any site, change a profile picture, attach a document, and the native file picker opens as expected.",
    ],
  },
  {
    v: "2.26",
    title: "A real now-playing player.",
    points: [
      "The bottom mini-player gets proper previous/next track controls, a volume slider, a native AirPlay button and an audio-output picker (Bluetooth, speakers…).",
      "Click the cover art or title to jump straight to the app that’s playing.",
    ],
  },
  {
    v: "2.14",
    title: "Tap a notification, land on the app.",
    points: [
      "Clicking a message banner opens LiquidPad straight to the app that sent it, switching to its workspace and selecting it.",
    ],
  },
  {
    v: "2.22",
    title: "Configurable in-page navigation shortcuts.",
    points: [
      "Back and Forward now have their own configurable shortcuts (default ⌥← / ⌥→), set in Settings → Shortcut, alongside the trackpad swipe.",
    ],
  },
  {
    v: "2.21",
    title: "Header toggle, home-page fix, and SSH editing.",
    points: [
      "A new top-bar icon (next to full-screen) hides or shows the per-app headers on board columns, globally.",
      "'Set current page as home' now sticks, reopening an app lands on the page you set.",
      "Edit a saved SSH server's name, command and startup snippet from the pencil.",
    ],
  },
  {
    v: "2.20",
    title: "SSH startup snippets and mosh.",
    points: [
      "Give a saved SSH server a startup snippet, commands that run automatically on connect, before dropping you into your shell.",
      "Toggle 'Use mosh' to connect over mosh instead of ssh: it roams across networks and survives sleep (when mosh is installed).",
    ],
  },
  {
    v: "2.19",
    title: "Quick toggles in the top bar.",
    points: [
      "Two icons next to full-screen: toggle Auto Picture-in-Picture, and switch where clicked links open, your default browser or in-app.",
    ],
  },
  {
    v: "2.18",
    title: "Pop-out window polish.",
    points: ["The 'Open in Browser' button now keeps a margin from the window edge."],
  },
  {
    v: "2.17",
    title: "Steadier selection highlight.",
    points: [
      "The selected-app pill is pinned to its icon, so it no longer drifts mid-rail when the panel opens over a full-screen Space.",
    ],
  },
  {
    v: "2.16",
    title: "Board layouts that stick.",
    points: ["Hand-resized board column widths are saved and restored on restart."],
  },
  {
    v: "2.15",
    title: "Tighter notification banners.",
    points: [
      "Sender and message only, the redundant app-name line is gone, since the app icon already identifies it.",
    ],
  },
  {
    v: "2.14",
    title: "Tap a notification, land on the app.",
    points: [
      "Clicking a message banner opens LiquidPad straight to the app that sent it, switching workspace and selecting it (or its board).",
    ],
  },
  {
    v: "2.13",
    title: "Apps stay connected in the background.",
    points: [
      "Loaded web views stay attached to the window, so WhatsApp / Telegram / Slack keep their connection and keep delivering notifications.",
      "Messaging apps are auto kept-alive and preloaded; App Nap is opted out while any is active (without blocking system sleep).",
    ],
  },
  {
    v: "2.12",
    title: "Better message notifications.",
    points: [
      "The real sender stays as the title and the app's icon becomes the thumbnail.",
      "Removed the broken communication-notification path; notification sound on by default.",
    ],
  },
  {
    v: "2.11",
    title: "Smoother board reordering.",
    points: [
      "Dragging a column lifts it with a soft shadow and slides the others live to make room, then settles into place, live web views keep running.",
    ],
  },
  {
    v: "2.10",
    title: "Reorder board columns.",
    points: ["Drag a column's title bar left or right to rearrange a board."],
  },
  {
    v: "2.9",
    title: "Links open where you want.",
    points: [
      "Clicked links open in your default browser by default (toggle in Settings → Behavior).",
      "In-app pop-out windows get an 'Open in Browser' button.",
    ],
  },
  {
    v: "2.8",
    title: "A fresh look.",
    points: ["New minimalist app icon and menu-bar glyph, the slide-panel mark."],
  },
  {
    v: "2.7",
    title: "Mute means mute.",
    points: [
      "Muting an app now also silences its notifications; unmute restores them.",
      "Notifications show the app name.",
    ],
  },
  {
    v: "2.6",
    title: "Reliable notification icons.",
    points: [
      "Banners are built only once the sending app's icon is resolved, rendered to a crisp 256px thumbnail, so the logo never goes missing.",
    ],
  },
  {
    v: "2.5",
    title: "Simplified.",
    points: ["Removed the AI assistant / omnibar. 1-click Tweaks stay (right-click an app → Tweaks…)."],
  },
  {
    v: "2.4",
    title: "Ask AI from the rail.",
    points: ["A ✨ button in the left rail, plus Ask AI and Tweaks in the command palette (⌘K)."],
  },
  {
    v: "2.3",
    title: "AI and Tweaks, easier to find.",
    points: ["'Ask AI about this page…' and 'Tweaks…' moved into the panel menu."],
  },
  {
    v: "2.2",
    title: "AI side-kick (bring your own key).",
    points: [
      "Summarize, pull key points, reply, explain or translate the page you're on, answered inline with your own Claude or ChatGPT key.",
    ],
  },
  {
    v: "2.1",
    title: "Notifications show the sending app's icon.",
    points: ["A WhatsApp / Gmail / Slack alert now carries that app's own logo as the notification image."],
  },
  {
    v: "2.0",
    title: "Terminal zoom persists.",
    points: ["⌘+ / ⌘− / ⌘0 zoom level is restored across relaunches, for shells and SSH sessions."],
  },
  {
    v: "1.99",
    title: "Rounded terminal corners in every mode.",
    points: ["Full-screen TUIs no longer square off the terminal's bottom corners."],
  },
  {
    v: "1.98",
    title: "Smart terminal padding.",
    points: [
      "Comfortable padding at the shell prompt; edge-to-edge automatically for full-screen TUIs (tmux, vim, htop, less…).",
    ],
  },
  {
    v: "1.97",
    title: "Terminal matches the SSH screen.",
    points: ["Unified, rounded session background so the shell and SSH screens look identical."],
  },
  {
    v: "1.96",
    title: "Readable glass terminal.",
    points: ["Transparent mode is now a frosted glass with dark text; solid mode keeps light text."],
  },
  {
    v: "1.95",
    title: "Terminal transparency toggle.",
    points: ["A ◐ button makes the terminal background fully transparent, the desktop shows straight through. Remembered per user."],
  },
  {
    v: "1.94",
    title: "Terminal look fixes.",
    points: ["Removed the stray white square on the SSH screen."],
  },
  {
    v: "1.93",
    title: "Terminal & SSH polish.",
    points: ["More breathing room inside the saved-SSH-server cards."],
  },
  {
    v: "1.92",
    title: "Tighter app icon.",
    points: ["Artwork zoomed so the bright liquid fills the tile, no dark gradient edges in the Dock / Finder / DMG."],
  },
  {
    v: "1.91",
    title: "Liquid-glass terminal.",
    points: ["The terminal and SSH connect screen are now translucent glass, with readable light text on the form."],
  },
  {
    v: "1.90",
    title: "Notifications, actually authorized.",
    points: [
      "LiquidPad checks notification permission on launch and prompts you (or links to System Settings) so web-app alerts always arrive.",
    ],
  },
  {
    v: "1.89",
    title: "Referral program.",
    points: ["Settings → Account → 'Invite friends, get a free month'."],
  },
  {
    v: "1.88",
    title: "Ad-block on YouTube.",
    points: [
      "A uBlock-style ad-skipper clicks Skip Ad, fast-forwards unskippable ads, closes overlays and hides promoted slots, on the page and inside Picture-in-Picture.",
    ],
  },
  {
    v: "1.87",
    title: "Picture-in-Picture plays every YouTube video.",
    points: [
      "Uses YouTube's IFrame Player API, with an automatic fallback to the full watch page for embed-disabled videos.",
    ],
  },
  {
    v: "1.86",
    title: "Fix YouTube PiP 'Error 153'.",
    points: ["The embed is hosted in an iframe on a youtube.com-origin page, the way YouTube embeds are meant to load."],
  },
  {
    v: "1.85",
    title: "Clean full-screen from the PiP mini-player.",
    points: ["The little float hides while the video is full-screen and reappears when you exit."],
  },
  {
    v: "1.84",
    title: "Faster Picture-in-Picture.",
    points: [
      "YouTube pops out via the lightweight embed player and seeks straight to your spot, near-instant, with no page flash.",
    ],
  },
  {
    v: "1.83",
    title: "Notifications + PiP fix.",
    points: ["Web-app notifications now fire reliably."],
  },
  {
    v: "1.82",
    title: "Picture-in-Picture polish.",
    points: [
      "The PiP window always stays above the panel.",
      "The panel shows a 'Playing in Picture-in-Picture' placeholder instead of a second, paused copy of the page.",
    ],
  },
  {
    v: "1.81",
    title: "Picture-in-Picture, rebuilt.",
    points: ["A new approach avoids the GPU compositing corruption that bled other apps' video into a popped-out view."],
  },
  {
    v: "1.80",
    title: "Picture-in-Picture return fix.",
    points: ["Returning a popped-out video to the panel no longer comes back black or corrupted."],
  },
];
