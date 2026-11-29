import type { ManualSection } from "@/components/Manual";

// Authored via a dynamic workflow (feature inventory → per-section writers → completeness
// critic), then corrected to the 4 real native tools and the accurate catalog size.
export const manualSections: ManualSection[] = [
  {
    "id": "getting-started",
    "title": "Getting started",
    "intro": "LiquidPad is a native macOS app (built on AppKit and WKWebView, no Electron, no Chromium) that slides a Liquid-Glass panel of your web apps and built-in tools in from the screen edge on a keyboard shortcut. This section gets you from a fresh install to a panel that holds your whole working set, with shortcuts, workspaces, boards, and an SSH connection of your own.",
    "blocks": [
      {
        "type": "subhead",
        "text": "Install and summon the panel"
      },
      {
        "type": "para",
        "text": "LiquidPad runs on macOS 14 Sonoma or later (Apple Silicon and Intel). After installing the app, you summon and dismiss the panel from anywhere on your Mac with a global hotkey. By default that is Command + Left Arrow (⌘←): tap it once and the borderless glass panel glides in from the edge; tap it again and it slides away. The panel floats over whatever you are doing and never steals focus."
      },
      {
        "type": "steps",
        "items": [
          "Open LiquidPad. The app lives in your menu bar rather than the Dock.",
          "Press ⌘← to slide the panel in. Press it again to dismiss it.",
          "To change the summon key, open Settings → Shortcut and re-record it. The same screen also lets you re-record Previous workspace (⌥←) and Next workspace (⌥→)."
        ]
      },
      {
        "type": "tip",
        "text": "Prefer the panel to stay put? In Settings → Behavior you can turn off Auto-hide on click-away so the panel pins open instead of sliding away when you click elsewhere."
      },
      {
        "type": "subhead",
        "text": "Add your first app"
      },
      {
        "type": "para",
        "text": "Apps live on the rail down the side of the panel. You can add literally any website or link, and there is a searchable catalog of 500+ ready-to-add apps to start from. Recently used apps are kept warm so switching back to them is instant, without the RAM bill of a browser."
      },
      {
        "type": "steps",
        "items": [
          "Open the app catalog from the rail and search for the service you want (Gmail, Slack, WhatsApp, and so on), or paste any URL to add a custom site.",
          "Click the app to add it. It appears as an icon on the rail.",
          "Click the icon to open the app in the panel. Unread counts surface as badges right on the rail icons.",
          "Right-click the app for per-app options, including Go to home page and Set current page as home. The app then always opens on the page you choose."
        ]
      },
      {
        "type": "tip",
        "text": "LiquidPad is free and open source: every feature is included, with no account and no telemetry."
      },
      {
        "type": "subhead",
        "text": "Run two accounts at once with isolated sessions"
      },
      {
        "type": "para",
        "text": "Each app can use its own isolated login session, so you can run two Google or two Slack accounts side by side. Sessions persist on disk, so you stay signed in across launches."
      },
      {
        "type": "steps",
        "items": [
          "Add the same service twice (for example, two copies of Gmail).",
          "Right-click the second copy and choose Separate login, or use Duplicate and pick a separate session when prompted.",
          "Sign in to each copy with a different account. Each keeps its own cookie store unless you choose to share one."
        ]
      },
      {
        "type": "subhead",
        "text": "Organize apps into workspaces"
      },
      {
        "type": "para",
        "text": "Workspaces are top-level sets of apps. Think Work, Personal, or a specific client. You flip between them like separate browsers inside one panel, and each workspace can have its own login profile, notification sound, and Do-Not-Disturb."
      },
      {
        "type": "steps",
        "items": [
          "Create a workspace from the workspace tabs at the top of the panel.",
          "Add the apps you want into it. Drag rail icons to reorder them.",
          "Switch workspaces with ⌘1 through ⌘9 to jump straight to one, or step through them with ⌥← / ⌥→ (also ⌘⌥← / ⌘⌥→).",
          "Step between apps within a workspace using ⌘⌥↑ (previous) and ⌘⌥↓ (next)."
        ]
      },
      {
        "type": "tip",
        "text": "Parking a project? Right-click a workspace and Sleep it. Every app inside unloads and frees its RAM on the spot. The tab stays, dimmed with a little moon, and wakes the instant you click it."
      },
      {
        "type": "subhead",
        "text": "Group and ungroup workspaces"
      },
      {
        "type": "para",
        "text": "When you have several related workspaces, file them under a collapsible group (a folder) so you can fold a whole set of projects away with one click. Give any workspace or group its own icon: a native SF Symbol or an emoji."
      },
      {
        "type": "steps",
        "items": [
          "To group: drag one workspace tab onto another. They file together under a collapsible group.",
          "Right-click the group to Rename it, set an Icon (SF Symbol or emoji) and Color, and Collapse / expand it.",
          "To fold the whole set of projects away, collapse the group with one click. You can also Sleep the whole group to free its RAM.",
          "To ungroup: right-click the group and choose Ungroup. The workspaces return to the top level."
        ]
      },
      {
        "type": "subhead",
        "text": "Fuse two apps into a Board (and split them apart)"
      },
      {
        "type": "para",
        "text": "A Board is a shared multi-column view that shows two or more apps side by side in the panel. It's useful for keeping, say, a chat and a doc visible at once."
      },
      {
        "type": "steps",
        "items": [
          "Drag one app onto another in the rail. They fuse into a multi-view Board with a composite icon.",
          "Click the Board's icon to open all its apps together in columns.",
          "To split them apart again, separate the apps from the Board. They return to standalone rail icons."
        ]
      },
      {
        "type": "subhead",
        "text": "Assign a global shortcut to a workspace, app, or terminal tab"
      },
      {
        "type": "para",
        "text": "Beyond the built-in ⌘1–9, you can bind your own key combo to a specific workspace, a single app, or even one terminal tab. Workspace shortcuts work from anywhere inside LiquidPad. App and terminal-tab shortcuts are true global shortcuts: press the combo from any other macOS app and you land right there, no slide-in first."
      },
      {
        "type": "steps",
        "items": [
          "Workspace: right-click a workspace tab and choose Assign keyboard shortcut, then press the combo you want. Use it to jump straight to Work, a client, or Personal from anywhere in LiquidPad.",
          "App: right-click an app in the rail and bind a global key combo. Press it from any macOS app to jump straight to that app.",
          "Terminal tab: right-click a single terminal tab and bind a global key combo the same way."
        ]
      },
      {
        "type": "tip",
        "text": "A locked SSH or terminal tab bound to a global shortcut will even re-run its command if it had stopped, so one keypress brings the session right back."
      },
      {
        "type": "subhead",
        "text": "Jump anywhere with the command palette"
      },
      {
        "type": "para",
        "text": "Press ⌘K to open the command palette. Start typing to jump to any app, board, or tool, run an action, or open a saved workspace, all without lifting your hands off the keyboard."
      },
      {
        "type": "list",
        "items": [
          "⌥⇥ switches to the next recent app (keep tapping to cycle; release to land); ⌥⇧⇥ goes the other way.",
          "⌘N opens a new independent LiquidPad window (window mode); ⌘W closes the focused window.",
          "⌘ + / ⌘ − / ⌘0 zoom the current app or terminal in, out, or back to normal (remembered per app).",
          "⎋ dismisses the app switcher or any open overlay."
        ]
      },
      {
        "type": "subhead",
        "text": "Connect and save an SSH server"
      },
      {
        "type": "para",
        "text": "LiquidPad ships a built-in terminal and a native SSH manager that sits right beside your apps. No separate window, no account, no cloud. It uses your real ssh, keys, and agent, so your ~/.ssh/config, ProxyJump, and Tailscale machines all just work. Save a host once and jump back into it in a tap; connections stay warm in the background and addresses stay hidden until you need them."
      },
      {
        "type": "steps",
        "items": [
          "Open the SSH manager from the rail.",
          "Add a new connection with its host details. You can organize saved connections into folders.",
          "Optionally set a startup command that runs each time you connect, and turn on per-connection lock for sensitive hosts.",
          "Save the connection. Click it any time to reconnect, and the warm session means you are back in instantly.",
          "Tune the look with terminal transparency, and set a terminal tab as the app's home so it opens straight into that session."
        ]
      },
      {
        "type": "tip",
        "text": "Terminal sessions stay alive in the background between opens, and tabs are reorderable, so a long-running command keeps going while you switch to another app and back."
      },
      {
        "type": "subhead",
        "text": "Choose your view: slide-over, desktop window, or both"
      },
      {
        "type": "para",
        "text": "LiquidPad can run as the edge slide-over that answers your shortcut, or as a normal resizable Dock window like any Mac app. You switch between them in Settings. With Multi-view you can have both at once: a desktop window stays parked on one screen while the edge slide-over answers your shortcut independently."
      },
      {
        "type": "steps",
        "items": [
          "Open Settings and pick slide-over mode or desktop-window mode.",
          "Enable Multi-view to keep a desktop window on screen and the edge slide-over at the same time. Your shortcut only summons the slide-over, so the desktop window is never touched.",
          "In window mode, press ⌘N to open another independent window with its own apps, and spread your projects across displays, one window per context."
        ]
      },
      {
        "type": "tip",
        "text": "Export your entire setup from Settings → Backup, then import it on another Mac: your apps, workspaces, boards and layout come with it."
      }
    ]
  },
  {
    "id": "workspaces",
    "title": "Workspaces",
    "intro": "Workspaces are separate sets of apps (Work, Personal, a client) that you flip between in one panel, each like its own browser with its own logins, sound and Do-Not-Disturb. This section covers creating and organizing workspaces, grouping them into folders, fusing apps into boards, sleeping a project to free RAM, and binding global jump shortcuts to a workspace, an app, or a single terminal tab.",
    "blocks": [
      {
        "type": "subhead",
        "text": "What a workspace is"
      },
      {
        "type": "para",
        "text": "Each top-level workspace holds its own set of apps and remembers its own state. The horizontal bar across the top of the panel lists your workspaces left to right; the rail below shows the active one's apps. A workspace can carry its own login profile (its own cookie jar, so the same service can be two different accounts across two workspaces), its own notification sound, and its own Do-Not-Disturb. Think separate browsers, all in one panel. The bar appears as soon as you have more than one workspace, or when you're on Pro."
      },
      {
        "type": "tip",
        "text": "There is no limit on workspaces. Export / import (Settings → Backup) carries your apps, workspaces, boards and layout to another Mac."
      },
      {
        "type": "subhead",
        "text": "Add a workspace"
      },
      {
        "type": "steps",
        "items": [
          "Click the + at the right end of the workspace bar (\"New workspace\").",
          "The new workspace opens empty and active. Add apps to it from the rail's add button.",
          "Right-click the new tab and choose Rename… to give it a name."
        ]
      },
      {
        "type": "tip",
        "text": "Reorder workspaces by dragging their tabs along the bar."
      },
      {
        "type": "subhead",
        "text": "Switch between workspaces"
      },
      {
        "type": "list",
        "items": [
          "⌘1–9 jumps straight to workspace 1 through 9.",
          "⌥← / ⌥→ step to the previous / next workspace (works anywhere on your Mac).",
          "⌘⌥← / ⌘⌥→ do the same while the panel is open.",
          "⌘K opens the command palette so you can search for a workspace by name (\"Switch to Design\")."
        ]
      },
      {
        "type": "subhead",
        "text": "Give a workspace its own profile, sound and Do-Not-Disturb"
      },
      {
        "type": "para",
        "text": "Right-click a workspace tab for its menu. From there you can:"
      },
      {
        "type": "list",
        "items": [
          "Rename… changes its name.",
          "Icon lets you pick an emoji, or No icon.",
          "Notification sound chooses the chime this workspace's apps use.",
          "Do Not Disturb mutes the whole workspace in one click; banners and chimes stop while the badge counts keep ticking. The tab shows a \"Do Not Disturb\" marker.",
          "Separate session (own logins) gives this workspace its own login profile, so the same service can be a different account here than in another workspace."
        ]
      },
      {
        "type": "subhead",
        "text": "Add a workspace with two linked apps (a Board)"
      },
      {
        "type": "para",
        "text": "A Board fuses two or more apps into a shared multi-column view under one composite icon. It's great for keeping, say, your docs and chat side by side inside a single workspace slot."
      },
      {
        "type": "steps",
        "items": [
          "Add the apps you want to link to the workspace.",
          "In the rail, drag one app's icon directly onto another.",
          "They fuse into a Board: a single rail entry with a composite icon that opens both apps as side-by-side columns. The members are hidden from the top-level rail.",
          "Drag the column edges to resize each column; your layout is remembered across launches."
        ]
      },
      {
        "type": "tip",
        "text": "To split a Board back into separate apps, right-click it and choose \"Split board\". Unread counts from every member roll up onto the Board's badge."
      },
      {
        "type": "subhead",
        "text": "Group / ungroup workspaces (folders)"
      },
      {
        "type": "para",
        "text": "Groups are collapsible folders that file a set of related workspaces together, so you can fold a whole client or project away with one click."
      },
      {
        "type": "steps",
        "items": [
          "To group: drag one workspace tab onto another. They cluster under a collapsible group header at the group's position in the bar.",
          "To add more: drag any other workspace tab onto the group.",
          "To collapse or expand: click the group header, or right-click it and choose Collapse / Expand.",
          "To remove one workspace from a group: right-click that workspace tab and choose \"Remove from group\".",
          "To ungroup entirely: right-click the group header and choose Ungroup. The workspaces become standalone tabs again."
        ]
      },
      {
        "type": "para",
        "text": "Right-click a group header to also Rename it, give it an Icon (an SF Symbol or an emoji), or set a Color."
      },
      {
        "type": "subhead",
        "text": "Sleep a workspace (free its RAM)"
      },
      {
        "type": "para",
        "text": "Parking a project? Sleeping a workspace unloads every app inside it and frees its RAM on the spot. The tab stays, just dimmed with a little moon, and wakes the instant you click it (its apps reload as you enter)."
      },
      {
        "type": "steps",
        "items": [
          "Right-click a workspace tab and choose \"Sleep (free RAM)\". To wake it, click the tab, or right-click and choose \"Wake up workspace\".",
          "To sleep a whole group at once: right-click the group header and choose \"Sleep group (free RAM)\"; \"Wake group\" brings them all back.",
          "To sleep everything: use the moon button in the workspace bar (\"Sleep all workspaces & groups\") for a one-click RAM purge, and click it again to wake everything."
        ]
      },
      {
        "type": "subhead",
        "text": "Assign a shortcut to a workspace"
      },
      {
        "type": "para",
        "text": "Beyond ⌘1–9, you can bind any key combo to a specific workspace so you land on it from anywhere in LiquidPad."
      },
      {
        "type": "steps",
        "items": [
          "Right-click the workspace tab.",
          "Choose \"Assign keyboard shortcut…\" (it reads \"Change shortcut\" once one is set).",
          "Press the key combination you want.",
          "To remove it later, right-click the tab and choose \"Clear shortcut\"."
        ]
      },
      {
        "type": "subhead",
        "text": "Assign a global jump shortcut to an app or a terminal tab"
      },
      {
        "type": "para",
        "text": "App and terminal-tab shortcuts are global: press them from anywhere on your Mac, even inside another app, and you land directly on that app or tab, no slide-in. A locked SSH or terminal even re-runs its command if it had stopped."
      },
      {
        "type": "steps",
        "items": [
          "Right-click an app in the rail (or right-click a single terminal tab) and assign a key combo.",
          "Press it from anywhere in macOS to jump straight there.",
          "A terminal-tab shortcut follows the tab by name, so it survives relaunches and keeps pointing at the right tab."
        ]
      },
      {
        "type": "subhead",
        "text": "Set a workspace's home page / move an app between workspaces"
      },
      {
        "type": "list",
        "items": [
          "Right-click an app for \"Go to home page\" or \"Set current page as home\", so the app always opens where you want it.",
          "Right-click an app and use the move-to-workspace menu to send it to a different workspace.",
          "Right-click an app for \"Separate login\" or \"Duplicate (same or separate session)\" to run a second account of the same service alongside the first."
        ]
      },
      {
        "type": "subhead",
        "text": "Connect & save an SSH server"
      },
      {
        "type": "para",
        "text": "The built-in SSH manager saves your hosts once, Tailscale machines included, and jumps you back into any with a tap. It uses your real ssh, keys and agent, so ~/.ssh/config, ProxyJump and Tailscale all just work. Connections stay warm and addresses stay hidden until you need them. No account, no cloud."
      },
      {
        "type": "steps",
        "items": [
          "Open the SSH tool from the rail and add a connection. Give it a name and the command you'd type after ssh (e.g. an alias or user@host).",
          "Optionally add a startup snippet: commands that run on the remote right after connecting.",
          "Optionally file it in a folder (Clients, Personal, Prod, Gaming…) to keep your hosts organized.",
          "Save it. Tap the saved server anytime to reconnect; the session stays warm in the background between opens."
        ]
      },
      {
        "type": "list",
        "items": [
          "Lock a connection with a per-connection password (a LiquidPad soft lock) so a glance can't open a sensitive host.",
          "Edit a saved server anytime to change its name, command, startup snippet or folder; rename a folder to move every host in it at once.",
          "Set the current terminal/SSH tabs as home so reopening restores exactly that arrangement; terminal transparency follows your chosen terminal mode."
        ]
      },
      {
        "type": "tip",
        "text": "Terminal sessions and SSH connections persist in the background between opens, so switching back is instant. A tab bound to a global shortcut even re-runs its command if it had stopped."
      }
    ]
  },
  {
    "id": "apps-and-sessions",
    "title": "Apps & sessions",
    "intro": "LiquidPad organizes the handful of web apps you live in into workspaces, boards, and groups, giving each app its own login session, jump shortcut, and right-click tweaks. This section covers adding and arranging apps, linking them into boards, isolating accounts, sleeping a workspace, locking with the Vault, Picture-in-Picture, and the built-in Terminal and SSH manager.",
    "blocks": [
      {
        "type": "subhead",
        "text": "Add an app"
      },
      {
        "type": "para",
        "text": "Any website becomes an app in LiquidPad. There's a searchable catalog of 500+ ready-to-add apps to start from, and you can paste in literally any URL. The app gets an icon and a slot in the rail, the vertical strip of icons down the side of the panel."
      },
      {
        "type": "steps",
        "items": [
          "Summon the panel with your shortcut (⌘← by default).",
          "Open the add-app screen from the rail (the + button).",
          "Pick an app from the catalog, or type/paste any website URL.",
          "The app appears in the rail of the current workspace and stays signed in across launches."
        ]
      },
      {
        "type": "tip",
        "text": "To set where an app opens, navigate to the page you want, then right-click the app and choose \"Set current page as home.\" \"Go to home page\" jumps back there anytime."
      },
      {
        "type": "subhead",
        "text": "Workspaces: keep separate sets of apps"
      },
      {
        "type": "para",
        "text": "A workspace is a top-level set of apps: Work, Personal, a specific client. Switch between them and the rail swaps to that workspace's apps. Each workspace can carry its own login profile, notification sound, and Do-Not-Disturb state, so it behaves like a separate browser inside one panel. You can have as many workspaces as you like."
      },
      {
        "type": "list",
        "items": [
          "Press ⌘1–9 to jump straight to workspace 1 through 9.",
          "Step through workspaces with ⌘⌥← (previous) and ⌘⌥→ (next).",
          "Step between apps in the current rail with ⌘⌥↑ (previous) and ⌘⌥↓ (next).",
          "Drag a workspace tab left or right in the top bar to reorder it."
        ]
      },
      {
        "type": "subhead",
        "text": "Add a workspace with two linked apps"
      },
      {
        "type": "para",
        "text": "A \"board\" is a multi-column, multi-view layout: two or more apps shown side by side in one slot, sharing a composite icon. Here's how to set up a fresh workspace and link two of its apps into a board."
      },
      {
        "type": "steps",
        "items": [
          "Create or switch to the workspace you want (use the top workspace bar; on Pro you can add as many as you like).",
          "Add the two apps you want to pair, each from the catalog or by URL, so both sit in the rail.",
          "Drag one app's rail icon directly onto the other, and LiquidPad fuses them into a shared multi-column board with a composite icon.",
          "Open the board and the two apps render side by side in their own resizable columns; hand-tuned column widths are remembered across launches."
        ]
      },
      {
        "type": "tip",
        "text": "To split a board back into separate apps, right-click the board and choose Split (Separate). The apps return to the rail individually, untouched."
      },
      {
        "type": "subhead",
        "text": "Group / ungroup workspaces"
      },
      {
        "type": "para",
        "text": "When you have many workspaces, file related ones into a collapsible group (a folder) so you can fold a whole set of projects away with one click. Each group (and each workspace) can carry its own SF Symbol or emoji icon, shown as text, icon-only, or both."
      },
      {
        "type": "steps",
        "items": [
          "To group: drag one workspace tab directly onto another. They file together under a collapsible group.",
          "To name and style the group: right-click the group header and use Rename, Icon (SF Symbol or emoji), and Color.",
          "To fold or unfold: right-click the group and choose Collapse / expand, or click the group header.",
          "To ungroup: right-click the group header and choose Ungroup. The workspaces return to the top level."
        ]
      },
      {
        "type": "tip",
        "text": "Sleep the whole group from the same right-click menu to unload every app inside it and free its RAM in one click."
      },
      {
        "type": "subhead",
        "text": "Isolated login sessions for multiple accounts"
      },
      {
        "type": "para",
        "text": "Each app can keep its own cookie store, so you can run two Google accounts (or two Slacks) side by side without logging in and out. By default apps in a workspace share that workspace's profile; you choose per app whether an app gets its own isolated session. Sessions persist on disk, so you stay signed in across launches."
      },
      {
        "type": "steps",
        "items": [
          "Right-click the app in the rail.",
          "Choose Duplicate to make a second copy, either sharing the same session or using a Separate login for a different account.",
          "The duplicated app gets its own isolated cookie store, so the two accounts stay independent."
        ]
      },
      {
        "type": "subhead",
        "text": "Assign a jump shortcut to a workspace, app, or terminal tab"
      },
      {
        "type": "para",
        "text": "Beyond ⌘1–9, you can bind your own global key combo to a specific workspace, a single app, or even one terminal tab. Global shortcuts fire from anywhere on your Mac, even from another app, and land you right there instantly, with no slide-in animation."
      },
      {
        "type": "steps",
        "items": [
          "To a workspace: right-click the workspace tab → Assign keyboard shortcut, then press the combo you want.",
          "To an app: right-click the app in the rail and bind a global key combo. Press it from anywhere and you jump straight to that app.",
          "To a single terminal tab: right-click that tab and bind a global combo, handy for one specific shell or server.",
          "Press your combo from any macOS app to land directly on the target."
        ]
      },
      {
        "type": "tip",
        "text": "A locked SSH or terminal bound to a global shortcut even re-runs its startup command if the session had stopped, so you land back in a live shell."
      },
      {
        "type": "subhead",
        "text": "Sleep a workspace"
      },
      {
        "type": "para",
        "text": "Parking a project? Put a whole workspace to sleep and every app in it unloads and frees its RAM on the spot. The tab stays, just dimmed with a small moon, and the workspace wakes the moment you click it. It's a clean focus mode that keeps your panel light."
      },
      {
        "type": "list",
        "items": [
          "Right-click a workspace group → Sleep to unload everything inside it at once.",
          "Pause a single app (right-click → Pause) to free just that app's RAM; it reloads when you come back.",
          "Idle apps also throttle themselves like background browser tabs, so an open working set stays light on its own."
        ]
      },
      {
        "type": "subhead",
        "text": "Lock an app with the Vault (PIN)"
      },
      {
        "type": "para",
        "text": "Vault any app behind a 4-digit PIN. It re-locks the instant the panel closes, so a passing glance can't open your inbox or DMs."
      },
      {
        "type": "steps",
        "items": [
          "Right-click the app in the rail.",
          "Choose Lock with the Vault (PIN) and set a 4-digit PIN.",
          "The app now asks for the PIN to open, and re-locks automatically every time the panel closes."
        ]
      },
      {
        "type": "subhead",
        "text": "Picture-in-Picture & Float"
      },
      {
        "type": "para",
        "text": "Universal Picture-in-Picture pops any video out into a resizable, always-on-top mini-player that keeps playing when the panel closes, even over full-screen apps. A music app's mini-player keeps audio going too. Float does the same for a whole app, pinning it on top."
      },
      {
        "type": "list",
        "items": [
          "Right-click an app → Picture-in-Picture to pop its video into the floating mini-player.",
          "Right-click an app → Float (always on top) to keep the whole app pinned above everything.",
          "Right-click → Mute to silence a noisy app without closing it."
        ]
      },
      {
        "type": "subhead",
        "text": "Built-in Terminal"
      },
      {
        "type": "para",
        "text": "LiquidPad ships a real native terminal alongside your web apps: actual shells with reorderable tabs and a dark theme. Sessions stay alive in the background between opens, so a long-running command keeps going while you switch away."
      },
      {
        "type": "list",
        "items": [
          "Add the Terminal tool from the rail, then open new shells as tabs.",
          "Drag tabs to reorder them; each tab is an independent live shell.",
          "Bind a global jump shortcut to a single tab (right-click the tab) to land on a specific shell from anywhere.",
          "Zoom any terminal with ⌘+ / ⌘− / ⌘0, just like an app."
        ]
      },
      {
        "type": "subhead",
        "text": "Connect & save an SSH server"
      },
      {
        "type": "para",
        "text": "The built-in SSH manager is a native, account-free take on Termius. Save your hosts once and jump back into any with a tap. It uses your real ssh, keys, and agent, so Tailscale, ProxyJump, and your ~/.ssh/config all just work. Connections stay warm and addresses stay hidden until you need them."
      },
      {
        "type": "steps",
        "items": [
          "Open the SSH manager from the rail and add a new connection (host, user, and any options your ssh already knows).",
          "Save it, optionally filed into a folder to keep many hosts organized.",
          "Tap the saved connection to open it; it reuses your keys and agent, so authentication just works.",
          "Set a startup command if you want the session to run something on connect."
        ]
      },
      {
        "type": "list",
        "items": [
          "Lock a connection with a per-connection PIN for sensitive servers.",
          "Set tabs as home so a server opens to where you left off.",
          "Adjust transparency on a connection to suit your setup.",
          "Saved Tailscale machines connect over your tailnet using your real ssh config."
        ]
      },
      {
        "type": "tip",
        "text": "A locked SSH connection bound to a global shortcut re-runs its startup command if it had stopped. Press the combo and you're dropped straight back into a live shell."
      }
    ]
  },
  {
    "id": "boards-and-multi-view",
    "title": "Boards & multi-view",
    "intro": "LiquidPad isn't limited to one app at a time. Fuse apps into multi-column Boards, run the desktop window and the edge slide-over together, spread work across multiple windows, and bind a global shortcut to any workspace, app, or terminal tab so you land exactly where you need to.",
    "blocks": [
      {
        "type": "subhead",
        "text": "Boards: two or more apps, side by side"
      },
      {
        "type": "para",
        "text": "A Board fuses several apps into one tile with a composite icon. Open it and the apps render as scrollable, resizable columns in a single view: your chat next to your docs next to your tracker, all live at once. Members of a board are folded out of the main rail and live inside the board tile instead, and the tile's unread badge sums every app it holds."
      },
      {
        "type": "para",
        "text": "Add a workspace with two linked apps (create a Board):"
      },
      {
        "type": "steps",
        "items": [
          "Make sure both apps are already in your rail (add them from the catalog or by URL first).",
          "Drag one app's rail icon directly onto the other and drop it.",
          "The two fuse into a single Board tile with a composite icon. Click it to see both apps as side-by-side columns.",
          "To add a third (or more), drag another app onto the Board tile and it joins as a new column. You can also drag a whole Board onto a single app to pull that app in."
        ]
      },
      {
        "type": "tip",
        "text": "There is no limit on boards or on the number of apps in a board."
      },
      {
        "type": "para",
        "text": "Resize a column: drag the divider between two columns. LiquidPad remembers each board's hand-tuned column widths across restarts, so your layout comes back exactly as you left it."
      },
      {
        "type": "para",
        "text": "Split a board apart (ungroup the apps):"
      },
      {
        "type": "steps",
        "items": [
          "Right-click the Board tile in the rail.",
          "Choose Split board.",
          "The board dissolves and each member returns to the rail as its own standalone app. Nothing is lost; only the grouping is removed."
        ]
      },
      {
        "type": "tip",
        "text": "Right-click a Board tile for Rename board and Split board. The board's subtitle shows how many apps it holds."
      },
      {
        "type": "subhead",
        "text": "Multi-view: desktop window and slide-over together"
      },
      {
        "type": "para",
        "text": "LiquidPad can run two ways: as the borderless edge slide-over that answers your shortcut, or as a normal resizable Dock window like any Mac app. Multi-view keeps both on screen at the same time: a desktop window parked on one display AND the edge slide-over you flick in and out."
      },
      {
        "type": "para",
        "text": "Turn on Multi-view:"
      },
      {
        "type": "steps",
        "items": [
          "Open Settings from the rail (the gear icon).",
          "Under Tools & power features, enable Multi-view.",
          "A desktop window appears alongside the slide-over."
        ]
      },
      {
        "type": "tip",
        "text": "Your summon shortcut (⌘← by default) only ever calls the slide-over. The desktop window is never touched by the shortcut, so a project can stay parked on one screen while you flick the panel in and out over everything else."
      },
      {
        "type": "subhead",
        "text": "Multiple windows"
      },
      {
        "type": "para",
        "text": "In window (desktop) mode you can open several independent LiquidPad windows, each with its own apps: one window per context, spread across your displays, the way Chrome or Arc handle windows."
      },
      {
        "type": "list",
        "items": [
          "⌘N opens a new independent LiquidPad window.",
          "⌘W closes the focused window."
        ]
      },
      {
        "type": "subhead",
        "text": "Workspace groups (folders)"
      },
      {
        "type": "para",
        "text": "Workspaces are separate sets of apps (Work, Personal, a client). When you have a lot of them, file related workspaces into a collapsible group, a folder in the top workspace bar, and fold a whole set of projects away with one click."
      },
      {
        "type": "para",
        "text": "Group workspaces into a folder:"
      },
      {
        "type": "steps",
        "items": [
          "In the workspace bar along the top, drag one workspace tab onto another and hold briefly until it highlights.",
          "Drop it, and the two are filed together under a new collapsible group.",
          "Drag any other workspace tab onto the group to add it to that folder.",
          "Click the group header to collapse or expand the whole set."
        ]
      },
      {
        "type": "para",
        "text": "Customize a group: right-click its header to Rename, set an Icon (a native SF Symbol or an emoji), choose a Color, Collapse / expand it, or Sleep the whole group to free its RAM at once."
      },
      {
        "type": "para",
        "text": "Ungroup:"
      },
      {
        "type": "steps",
        "items": [
          "Right-click the group header and choose Ungroup to dissolve the folder. Every workspace inside it returns to the bar as a standalone tab.",
          "To pull just one workspace out, right-click that workspace tab and choose Remove from group."
        ]
      },
      {
        "type": "tip",
        "text": "Drag rail icons or workspace tabs at any time to reorder them. Dropping a tab onto another ungrouped tab creates a group; dropping it onto an existing group files it inside."
      },
      {
        "type": "subhead",
        "text": "Jump shortcuts for any workspace, app, or terminal tab"
      },
      {
        "type": "para",
        "text": "Beyond the built-in ⌘1–9 (jump to workspace 1–9), you can bind your own global key combo to a specific workspace, a single app, or even one terminal tab, then trigger it from anywhere, even from another macOS app."
      },
      {
        "type": "para",
        "text": "Assign a shortcut to a workspace:"
      },
      {
        "type": "steps",
        "items": [
          "Right-click the workspace tab in the top bar.",
          "Choose Assign keyboard shortcut (it reads Change shortcut once one is set).",
          "Press the key combo you want and confirm. Press it from anywhere in LiquidPad to jump straight to that workspace."
        ]
      },
      {
        "type": "para",
        "text": "Assign a shortcut to an app or a terminal tab:"
      },
      {
        "type": "steps",
        "items": [
          "Right-click the app's rail icon, or right-click a single terminal tab.",
          "Choose Assign keyboard shortcut and press your combo.",
          "Press it from anywhere on your Mac, even inside another app, and you land right there instantly, no slide-in first."
        ]
      },
      {
        "type": "tip",
        "text": "A locked SSH or terminal bound to a global shortcut even re-runs its startup command if the session had stopped, so the shortcut always drops you into a live session."
      },
      {
        "type": "subhead",
        "text": "Built-in terminal & SSH manager"
      },
      {
        "type": "para",
        "text": "Alongside your web apps, LiquidPad ships a real native terminal and an SSH manager: saved hosts you jump back into in a tap. It uses your real ssh, keys and agent, so Tailscale, ProxyJump and ~/.ssh/config all just work. No account, no cloud. Connections stay warm in the background and addresses stay hidden until you need them."
      },
      {
        "type": "para",
        "text": "Connect & save an SSH server:"
      },
      {
        "type": "steps",
        "items": [
          "Open the SSH manager from the rail.",
          "Add a new connection with its host (including a Tailscale machine name) and any options; it uses your existing keys and ~/.ssh/config.",
          "Optionally file it into a folder, give it a startup command to run on connect, and lock it behind a PIN.",
          "Connect once; the saved host stays in your list and the session stays warm for an instant tap back in later."
        ]
      },
      {
        "type": "para",
        "text": "Set a terminal or SSH tab as its home:"
      },
      {
        "type": "steps",
        "items": [
          "Get the tab into the state you want to return to.",
          "Right-click the terminal/SSH app in the rail and choose Set current tabs as home.",
          "That tab layout is snapshotted, so reopening the tool restores exactly those tabs."
        ]
      },
      {
        "type": "tip",
        "text": "Terminal tabs are reorderable and their sessions stay alive in the background between opens, so nothing reloads when you come back."
      }
    ]
  },
  {
    "blocks": [
      {
        "type": "para",
        "text": "LiquidPad is built to be driven from the keyboard. Every shortcut below works while the panel is open, except the global summon and the jump shortcuts, which fire from anywhere on your Mac, even from inside another app."
      },
      {
        "type": "subhead",
        "text": "Summon and navigate"
      },
      {
        "type": "para",
        "text": "These three work anywhere, even when LiquidPad is in the background. They are the only built-in shortcuts you can re-record yourself, under Settings → Shortcut."
      },
      {
        "type": "list",
        "items": [
          "⌘ + ←  Summon or dismiss the panel. It slides in from the screen edge, and slides back out on the same keys.",
          "⌥ + ←  Go to the previous workspace.",
          "⌥ + →  Go to the next workspace."
        ]
      },
      {
        "type": "tip",
        "text": "Don't love the defaults? Open Settings → Shortcut and re-record any of the three. ⌘← is the factory summon hotkey, but anything you press is fair game."
      },
      {
        "type": "subhead",
        "text": "Switch between apps and windows"
      },
      {
        "type": "para",
        "text": "Once the panel is open, move between your apps and workspaces without touching the mouse."
      },
      {
        "type": "list",
        "items": [
          "⌥ + ⇥  Switch to the next recent app. One tap is one switch; keep tapping to cycle through your recents.",
          "⌥ + ⇧ + ⇥  Cycle recents the other way.",
          "⌘ + ⌥ + ↑  Previous app in the rail.",
          "⌘ + ⌥ + ↓  Next app in the rail.",
          "⌘ + K  Open the command palette and jump to any app by name.",
          "⌘ + N  Open a new window: a second, fully independent LiquidPad window.",
          "⌘ + W  Close the focused window.",
          "⌘ + 1…9  Jump straight to workspace 1 through 9.",
          "⌘ + ⌥ + ←  Previous workspace.",
          "⌘ + ⌥ + →  Next workspace.",
          "⎋  Dismiss the app switcher or close an open overlay."
        ]
      },
      {
        "type": "subhead",
        "text": "Control the current app"
      },
      {
        "type": "para",
        "text": "These act on whichever app is in front. Zoom is remembered per app, so each one keeps its own size."
      },
      {
        "type": "list",
        "items": [
          "⌘ + +  Zoom in (saved per app).",
          "⌘ + −  Zoom out.",
          "⌘ + 0  Reset zoom to 100%.",
          "⌘ + L  Copy the current page's URL.",
          "⌃ + ⌘ + F  Toggle full-screen / window mode."
        ]
      },
      {
        "type": "subhead",
        "text": "Jump shortcuts: your own combos"
      },
      {
        "type": "para",
        "text": "Beyond the built-in keys, you can give any workspace, app, or terminal tab its own custom global jump shortcut. Assign each one once from its right-click menu and it sticks."
      },
      {
        "type": "steps",
        "items": [
          "Right-click the workspace tab you want.",
          "Choose \"Assign keyboard shortcut…\".",
          "Click the recorder button in the dialog, then press your combo (it must include ⌘, ⌥, ⌃, or ⇧).",
          "Save. While LiquidPad is focused, that combo now jumps straight to this workspace.",
          "To change it later, right-click the tab again and pick \"Change shortcut\"; to remove it, choose \"Clear shortcut\"."
        ]
      },
      {
        "type": "tip",
        "text": "Workspace jump shortcuts fire while LiquidPad is focused. If you'd rather number them, ⌘1 through ⌘9 already jump to your first nine workspaces with no setup."
      },
      {
        "type": "steps",
        "items": [
          "Right-click an app in the rail.",
          "Choose \"Set jump shortcut…\".",
          "Press a combo with ⌘, ⌥, or ⌃. Each app's combo is kept unique, so no two apps clash.",
          "Save. This combo jumps straight to that app from anywhere, even from another Mac app with LiquidPad in the background.",
          "Right-click the app again any time to change the combo or remove it."
        ]
      },
      {
        "type": "para",
        "text": "Terminal tabs work the same way: each saved tab can carry its own global jump shortcut, registered independently so the terminal need not be open for the key to fire. Set it from the tab's context menu, exactly like an app's."
      },
      {
        "type": "tip",
        "text": "App and terminal-tab jump shortcuts are global: they reach your app from inside any other program. Workspace jump shortcuts only fire while LiquidPad itself is focused. Pick global combos that don't collide with another app's hotkeys."
      }
    ],
    "id": "keyboard-shortcuts",
    "intro": "LiquidPad is built to be driven from the keyboard. This is the full map: the global summon and navigation keys, in-panel switching, controls for the current app, and the custom jump shortcuts you can assign to any workspace, app, or terminal tab.",
    "title": "Keyboard shortcuts"
  },
  {
    "id": "native-tools",
    "title": "Native tools",
    "intro": "LiquidPad isn't only a place for web apps. It ships first-class macOS utilities that live right beside them in the same pane of glass. No extra windows, no context-switching: a real terminal, an SSH manager, a focus timer and a habits tracker are always one shortcut away.",
    "blocks": [
      {
        "type": "para",
        "text": "Every tool here is genuinely native (AppKit + WKWebView, not Electron), so it stays light on RAM and battery. Add the ones you want from the app catalog just like any web app. They appear in the rail and answer the same shortcuts, drag-and-drop, and right-click actions as everything else. All native tools are included on the Free plan."
      },
      {
        "type": "subhead",
        "text": "Terminal"
      },
      {
        "type": "para",
        "text": "A real shell, with reorderable tabs and a dark theme, that you can summon over any app. Sessions stay alive in the background between opens, so a long-running build or log tail keeps going while the panel is closed."
      },
      {
        "type": "steps",
        "items": [
          "Add the Terminal tool from the catalog; it lands in your rail like any app.",
          "Open it and you get a live shell. Use the tab bar to open more tabs and drag them to reorder.",
          "Tap the little appearance button in the tab bar to cycle the background between Dark, Light, and Transparent (the desktop or panel glass shows straight through).",
          "Zoom the text with ⌘+ / ⌘− and reset with ⌘0; it's remembered per tool.",
          "Mute the tool from its right-click menu if a script is noisy."
        ]
      },
      {
        "type": "tip",
        "text": "Set your current tabs as the tool's home so your exact arrangement comes back every time you reopen it. See \"Set current tabs as home\" below."
      },
      {
        "type": "subhead",
        "text": "SSH Manager"
      },
      {
        "type": "para",
        "text": "Save your hosts once and jump back into any of them in a tap. It's a fast, native take on Termius with no account and no cloud. It uses your real ssh, your keys, and your agent, so Tailscale, ProxyJump, and your ~/.ssh/config all just work. Connections stay warm and addresses stay hidden until you need them."
      },
      {
        "type": "para",
        "text": "To connect and save a server:"
      },
      {
        "type": "steps",
        "items": [
          "Open the SSH Manager tool and start a new connection.",
          "Enter the connection command, whatever you'd type after ssh, e.g. -p 42820 lab@station.example.com or -i ~/.ssh/key user@10.0.0.5.",
          "Give it a friendly name (this is what you'll see and search for).",
          "Optionally add a startup snippet: commands run on the remote right after connecting (e.g. tmux attach).",
          "Connect. The host is saved and stays warm, so next time it's a single tap to jump back in."
        ]
      },
      {
        "type": "para",
        "text": "To organize saved servers into folders:"
      },
      {
        "type": "steps",
        "items": [
          "Assign any connection to a folder (Clients, Personal, Prod, Gaming, your call) when you save or edit it.",
          "Leave a server's folder empty to keep it ungrouped.",
          "Rename a folder to move every server in it at once."
        ]
      },
      {
        "type": "para",
        "text": "To put a per-connection lock on a sensitive server:"
      },
      {
        "type": "steps",
        "items": [
          "Edit the saved connection and set a LiquidPad lock password.",
          "From then on, that password is asked before the connection opens: an extra gate on top of your SSH credentials.",
          "Clear it by setting an empty password to remove the lock."
        ]
      },
      {
        "type": "tip",
        "text": "The SSH screen doubles as a local-command launcher: save a \"local shortcut\" whose command is a plain shell command (like cd ~/proj && nvim) instead of ssh args, and it runs locally in a tab."
      },
      {
        "type": "subhead",
        "text": "Set current tabs as home (Terminal & SSH)"
      },
      {
        "type": "para",
        "text": "Both the Terminal and the SSH Manager can snapshot their open tabs as a \"home\" arrangement, so reopening the tool restores your exact layout. Your local shells and SSH tabs all come back, like a web app's home page."
      },
      {
        "type": "steps",
        "items": [
          "Arrange your tabs the way you want them.",
          "Right-click the tool in the rail and choose \"Set current tabs as home\".",
          "Reopen the tool any time to get that arrangement back; SSH tabs auto-reconnect.",
          "To clear it, right-click again and choose to clear the saved arrangement."
        ]
      },
      {
        "type": "subhead",
        "text": "Per-tab global jump shortcuts"
      },
      {
        "type": "para",
        "text": "Beyond per-app shortcuts, you can bind a global key combo to a single terminal tab. Press it from anywhere on your Mac, even inside another macOS app, and you land right on that tab instantly. If the tab was a locked SSH or terminal session that had stopped, it re-runs its command on the way in."
      },
      {
        "type": "steps",
        "items": [
          "Open the Terminal or SSH tool and go to the tab you want.",
          "Assign that tab a global keyboard shortcut.",
          "Press the combo from anywhere to jump straight to that tab. The shortcut survives a relaunch; it's tied to the tab's name, which the home/auto-save restores."
        ]
      },
      {
        "type": "subhead",
        "text": "Focus / Pomodoro"
      },
      {
        "type": "para",
        "text": "A built-in timer that keeps you in the zone, right beside the apps you're working in. Start a focus session, and the timer rides along in the panel. No separate window, no extra app to install."
      },
      {
        "type": "subhead",
        "text": "Habits"
      },
      {
        "type": "para",
        "text": "A full calendar-year grid for the things you want to do every day. Fill a cell a day and watch the streak build across the year: a glanceable, satisfying record that lives one keystroke from any app."
      },
      {
        "type": "para",
        "text": "All of these tools behave like first-class apps: they sit in the rail, respond to the command palette (⌘K), can be muted, zoomed, and given their own global jump shortcut, and they ship fast. Something new tends to land most weeks."
      }
    ]
  },
  {
    "id": "free-and-open-source",
    "title": "Free & open source",
    "intro": "LiquidPad is free and open source under the MIT license. There is no account, no plan and no server: every feature is included, and your setup stays on your Mac.",
    "blocks": [
      {
        "type": "subhead",
        "text": "Everything is included"
      },
      {
        "type": "list",
        "items": [
          "Unlimited apps, workspaces and multi-view boards.",
          "All the native tools: Terminal, SSH manager, Focus/Pomodoro and Habits.",
          "Export and import of your whole setup.",
          "No sign-in, no telemetry."
        ]
      },
      {
        "type": "subhead",
        "text": "Move your setup to another Mac"
      },
      {
        "type": "steps",
        "items": [
          "On the first Mac, open Settings and choose \"Export setup…\". Save the file wherever you like.",
          "On the other Mac, install LiquidPad, open Settings and choose \"Import setup…\", then pick that file.",
          "Your apps, workspaces, boards and layout appear. Web apps keep their own logins, so sign in to each service once."
        ]
      },
      {
        "type": "subhead",
        "text": "Report a bug or suggest a feature"
      },
      {
        "type": "para",
        "text": "Open the panel menu and choose \"Report a bug…\", or go straight to GitHub Issues. Pull requests are welcome."
      }
    ]
  },
  {
    "id": "tips-power-moves",
    "title": "Tips & power moves",
    "intro": "Once the basics feel natural, these are the moves that make LiquidPad fast. Most of the power lives in right-click menus, drag-and-drop, and a few keyboard bindings you set once and keep forever.",
    "blocks": [
      {
        "type": "subhead",
        "text": "Build a workspace with two linked apps"
      },
      {
        "type": "para",
        "text": "A board fuses two or more apps into a single shared multi-column view with a composite icon, so you can watch them side by side in one tab. Here is how to set one up inside a workspace."
      },
      {
        "type": "steps",
        "items": [
          "Open the workspace where you want the pair to live (or create a new one and switch to it).",
          "Add the first app from the rail's add button: pick from the 500+ catalog or paste any URL.",
          "Add the second app the same way.",
          "Drag one rail icon directly onto the other. They fuse into a multi-view Board with a composite icon.",
          "Open the board and drag the divider to set each column's width. Your hand-tuned layout is remembered across launches."
        ]
      },
      {
        "type": "tip",
        "text": "Apps, workspaces and boards are unlimited, so multi-app boards across many workspaces are easy to build."
      },
      {
        "type": "subhead",
        "text": "Group and ungroup workspaces"
      },
      {
        "type": "para",
        "text": "Groups are folders for your workspace tabs. File a whole set of projects under one collapsible heading and fold them away with a click."
      },
      {
        "type": "steps",
        "items": [
          "To group: drag one workspace tab onto another. They fold under a collapsible group.",
          "Right-click the group to Rename it, give it an Icon (an SF Symbol or an emoji) and a Color.",
          "Click the group heading to Collapse or expand it.",
          "To add more workspaces later: drag any workspace tab onto the group to file it inside.",
          "To ungroup: right-click the group and choose Ungroup. The workspaces become standalone tabs again."
        ]
      },
      {
        "type": "tip",
        "text": "Right-click a group and choose Sleep the whole group to unload every app inside it and free its RAM at once. Perfect for a project you're parking for the day."
      },
      {
        "type": "subhead",
        "text": "Assign a jump shortcut to a workspace, an app, or a terminal tab"
      },
      {
        "type": "para",
        "text": "LiquidPad lets you bind a global key combo to three different things. Press the combo from anywhere on your Mac, even inside another app, and you land right there instantly, no slide-in animation."
      },
      {
        "type": "steps",
        "items": [
          "For a workspace: right-click its tab and choose Assign keyboard shortcut, then record the combo you want. (Workspaces 1–9 already answer ⌘1–⌘9.)",
          "For an app: right-click its rail icon and choose Assign keyboard shortcut, then record your combo.",
          "For a single terminal or SSH tab: right-click the tab and choose its shortcut option, then record the combo.",
          "To change or remove any of them, right-click again. The menu shows the current combo so you can re-record or clear it."
        ]
      },
      {
        "type": "tip",
        "text": "A shortcut bound to a locked SSH or terminal tab re-runs its startup command when you jump in, so a stopped session comes right back to life."
      },
      {
        "type": "subhead",
        "text": "Set a home page (or home tabs)"
      },
      {
        "type": "para",
        "text": "Pick exactly where an app opens, instead of whatever page you left it on."
      },
      {
        "type": "steps",
        "items": [
          "Navigate the app to the page you want as its landing spot.",
          "Right-click the app's rail icon and choose Set current page as home.",
          "From then on, Go to home page (also in the right-click menu) snaps it back there.",
          "For the terminal: arrange the tabs you want, then right-click and choose Set current tabs as home. Reopening the terminal restores that exact set."
        ]
      },
      {
        "type": "subhead",
        "text": "Connect and save an SSH server"
      },
      {
        "type": "para",
        "text": "The built-in SSH manager uses your real ssh, keys and agent, so ~/.ssh/config, ProxyJump and Tailscale all just work. No account, no cloud. Saved connections stay warm and their addresses stay hidden until you need them."
      },
      {
        "type": "steps",
        "items": [
          "Open the SSH manager from the rail.",
          "Enter the connection command (your host, just like you'd type ssh on the command line).",
          "Optionally fill in Startup commands, which run on connect to auto-run a snippet the moment the session opens.",
          "Connect once with a name, and the connection lands in your Saved Connections list.",
          "Next time, tap the saved name to jump straight back in; the session stays warm in the background between opens."
        ]
      },
      {
        "type": "tip",
        "text": "To edit a saved connection later, open its submenu in the Saved Connections list to rename it, change its command, or update its startup snippet. You can also put a soft PIN lock on a connection so it asks before reconnecting."
      },
      {
        "type": "subhead",
        "text": "Run multiple accounts of the same service"
      },
      {
        "type": "para",
        "text": "Each app can keep its own isolated login session, so two Gmail or two Slack accounts run side by side without signing in and out."
      },
      {
        "type": "steps",
        "items": [
          "Add the service once and sign in to your first account.",
          "Right-click the app and choose Duplicate (separate session) to spin up a second copy with its own cookie store.",
          "Sign in to your second account in the duplicate.",
          "To give an existing app its own account instead of the shared store, right-click it and choose Separate login (own account)."
        ]
      },
      {
        "type": "subhead",
        "text": "Float a video or an app on top with Picture-in-Picture"
      },
      {
        "type": "para",
        "text": "Universal Picture-in-Picture pops any video into a resizable, always-on-top mini-player that keeps playing after the panel closes, even over full-screen apps. You can also float a whole app."
      },
      {
        "type": "steps",
        "items": [
          "Right-click the app playing the video and choose Picture-in-Picture to pop the video out.",
          "Or choose Float (always on top) to keep the entire app floating above everything.",
          "Resize and reposition the mini-player anywhere on screen.",
          "Close the panel, and playback (plus audio, for a music mini-player) keeps going."
        ]
      },
      {
        "type": "subhead",
        "text": "Lock private apps behind a PIN"
      },
      {
        "type": "para",
        "text": "The Vault hides an app behind a 4-digit PIN so a glance can't open your inbox or DMs. It re-locks itself the instant the panel closes."
      },
      {
        "type": "steps",
        "items": [
          "Right-click the app you want to protect and choose Lock with the Vault (PIN).",
          "Set your PIN.",
          "From now on the app asks for the PIN to open, and re-locks automatically the moment you dismiss the panel."
        ]
      },
      {
        "type": "subhead",
        "text": "More small power moves"
      },
      {
        "type": "list",
        "items": [
          "Free RAM on demand: right-click any app and Pause it (or Sleep a whole workspace) to unload it on the spot; it reloads when you come back.",
          "Keep comms alive: right-click a chat app and choose Keep active so calls and notifications from WhatsApp, Telegram, Discord or Slack still ring with the panel closed.",
          "Mute a noisy tab: right-click an app and Mute it without pausing it.",
          "1-click site tweaks: right-click an app for ready-made native fixes (force dark mode, hide cookie banners), or add a Custom script (JavaScript or CSS) that runs on every load when no Chrome extension exists.",
          "Reorder anything: drag rail icons or workspace tabs to put your most-used items where your hand expects them.",
          "Run multiple windows: in window mode, ⌘N opens another independent LiquidPad window with its own apps and ⌘W closes it, so you can spread projects across displays.",
          "Multi-view: keep a desktop window parked on one screen and still flick the edge slide-over in and out with your shortcut; the desktop window is never touched.",
          "Save a scene: capture a set of apps as a Workspace scene (\"Morning\", \"Standup\") and bring the whole layout back in one keystroke."
        ]
      },
      {
        "type": "tip",
        "text": "Export your setup from Settings → Backup and import it on your other Macs, so your whole power-user setup follows you."
      }
    ]
  },
  {
    "blocks": [
      {
        "type": "subhead",
        "text": "Workspace scenes"
      },
      {
        "type": "para",
        "text": "A scene is a saved snapshot of a set of apps, for example \"Morning\", \"Design\", or \"Standup\". Instead of manually opening and arranging the apps you need for a given context, you save that set once and bring the whole layout back in a single move. LiquidPad remembers which apps belong to the scene and which one should be active when you reopen it."
      },
      {
        "type": "para",
        "text": "Scenes live in the command palette (⌘K), so saving and restoring a layout is always one keystroke away. You never leave the keyboard and never hunt through settings."
      },
      {
        "type": "steps",
        "items": [
          "Press ⌘K to open the command palette.",
          "Choose \"Save current as scene…\" and type a name (e.g. \"Morning\" or \"Design\"). LiquidPad captures the current workspace's apps and remembers which one is active.",
          "Later, press ⌘K again and pick \"Open scene: <name>\" to bring that whole set back instantly. The palette shows how many apps each scene contains.",
          "To update a scene, save again with the same name; it overwrites the existing scene rather than creating a duplicate."
        ]
      },
      {
        "type": "tip",
        "text": "Opening a scene never adds or deletes apps. It selects the scene's saved active app (or the first one that still exists), so a scene stays robust even if you've since removed an app it referenced."
      }
    ],
    "id": "more",
    "intro": "A few more LiquidPad capabilities worth knowing, starting with workspace scenes, a fast way to save and recall whole sets of apps.",
    "title": "More you can do"
  }
];
