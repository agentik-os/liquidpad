import { Reveal } from "./Reveal";

type Feature = { title: string; body: string; icon: React.ReactNode };

const I = (d: string) => (
  <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" strokeLinejoin="round">
    <path d={d} />
  </svg>
);

const features: Feature[] = [
  {
    title: "Slide-over, instantly",
    body: "A borderless Liquid-Glass panel glides in from the right edge on your shortcut. It floats over anything and never steals focus.",
    icon: I("M14 4h5a1 1 0 0 1 1 1v14a1 1 0 0 1-1 1h-5M14 4H5a1 1 0 0 0-1 1v14a1 1 0 0 0 1 1h9M14 4v16"),
  },
  {
    title: "Chrome extensions, natively",
    body: "Install the extensions you already love, like uBlock Origin, Dark Reader and Dashlane, straight from the Chrome Web Store. They run natively in WebKit, with content scripts, popups and storage. No Chromium, no Electron. (macOS 15.4+)",
    icon: I("M9 4V3a2 2 0 0 1 4 0v1h3a1 1 0 0 1 1 1v3h1a2 2 0 0 1 0 4h-1v3a1 1 0 0 1-1 1h-3v1a2 2 0 0 1-4 0v-1H6a1 1 0 0 1-1-1v-3H4a2 2 0 0 1 0-4h1V5a1 1 0 0 1 1-1h3Z"),
  },
  {
    title: "Isolated sessions",
    body: "Run two Google accounts side by side. Each app can use its own cookie store, or share one. Your call, per app.",
    icon: I("M12 2a4 4 0 0 1 4 4v2H8V6a4 4 0 0 1 4-4ZM5 8h14l-1 12a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2L5 8Z"),
  },
  {
    title: "Boards & multi-view",
    body: "Drag one app onto another to fuse them into a shared multi-column board with a composite icon. Split them apart anytime.",
    icon: I("M4 5h6v14H4zM14 5h6v6h-6zM14 14h6v5h-6z"),
  },
  {
    title: "Top-level workspaces",
    body: "Keep separate sets of apps (Work, Personal, a client) and flip between them with ⌘1-9, or step through with ⌘⌥← / ⌘⌥→ (and ⌘⌥↑ / ⌘⌥↓ between apps). Each can have its own login profile, notification sound and Do-Not-Disturb. Think separate browsers, in one panel.",
    icon: I("M12 2 2 7l10 5 10-5-10-5ZM2 17l10 5 10-5M2 12l10 5 10-5"),
  },
  {
    title: "Group & label your workspaces",
    body: "Drag one workspace onto another to file them under a collapsible group, and fold a whole set of projects away with one click. Give any workspace or group its own icon (a native SF Symbol or an emoji) as text, icon-only, or both.",
    icon: I("M4 8a2 2 0 0 1 2-2h12a2 2 0 0 1 2 2M3 12a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-6Z"),
  },
  {
    title: "Command palette",
    body: "Hit ⌘K to jump to any app, board or tool, run an action, or open a saved workspace, without lifting your hands off the keyboard.",
    icon: I("M4 5h16a1 1 0 0 1 1 1v12a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V6a1 1 0 0 1 1-1ZM7 10l2.5 2L7 14M12 14h5"),
  },
  {
    title: "Workspace scenes",
    body: "Save a set of apps as a scene (“Morning”, “Design”, “Standup”) and bring the whole layout back in one keystroke.",
    icon: I("M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V7Z"),
  },
  {
    title: "Universal Picture in Picture",
    body: "Pop any video out into a resizable, always-on-top mini-player that keeps playing when the panel closes, full-screen and all. Or float a whole app on top. A music mini-player keeps audio going too.",
    icon: I("M3 5h18v14H3zM13 12h6v5h-6z"),
  },
  {
    title: "Lock apps with a PIN",
    body: "Vault any app behind a 4-digit PIN. It re-locks the moment the panel closes, so a glance can’t open your inbox or DMs.",
    icon: I("M6 10V8a6 6 0 0 1 12 0v2M5 10h14a1 1 0 0 1 1 1v8a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1v-8a1 1 0 0 1 1-1ZM12 14v3"),
  },
  {
    title: "Notification badges",
    body: "Unread counts surface right on the rail icons, so you see what needs you without opening every app.",
    icon: I("M6 8a6 6 0 0 1 12 0c0 7 3 7 3 9H3c0-2 3-2 3-9M10 21a2 2 0 0 0 4 0"),
  },
  {
    title: "Real macOS notifications",
    body: "Notifications from Gmail, Slack, Calendar and WhatsApp arrive as genuine macOS alerts, even while LiquidPad is the app you’re using. Click one to jump straight to that app.",
    icon: I("M18 8a6 6 0 0 0-12 0c0 7-3 9-3 9h18s-3-2-3-9M13.7 21a2 2 0 0 1-3.4 0"),
  },
  {
    title: "1-click site tweaks",
    body: "Right-click any app for ready-made native tweaks: force dark mode, hide cookie banners, kill YouTube Shorts, tidy up Gmail or your feeds. A stand-in for browser extensions, no code.",
    icon: I("M5 3l1.5 4L11 8.5 6.5 10 5 14l-1.5-4L-1 8.5 3.5 7 5 3ZM18 10l1 2.5 2.5 1-2.5 1L18 17l-1-2.5-2.5-1 2.5-1L18 10Z"),
  },
  {
    title: "Links open your way",
    body: "Click a link in any app and it opens in your default browser, or keep it inside LiquidPad. Your call, flipped anytime from a one-tap toggle in the top bar.",
    icon: I("M14 4h6v6M20 4l-8 8M18 13v5a1 1 0 0 1-1 1H6a1 1 0 0 1-1-1V7a1 1 0 0 1 1-1h5"),
  },
  {
    title: "Calls that actually ring",
    body: "Add WhatsApp, Telegram, Discord or Slack and they’re kept live automatically, so an incoming call or message still rings and shows a real macOS banner, even with the panel closed.",
    icon: I("M5 4h4l2 5-3 2a11 11 0 0 0 5 5l2-3 5 2v4a1 1 0 0 1-1 1A16 16 0 0 1 4 5a1 1 0 0 1 1-1Z"),
  },
  {
    title: "Block ads and trackers, even on YouTube",
    body: "A native content blocker (the same engine Safari uses) strips ads and trackers from every app, and a built-in YouTube ad-skipper jumps past video ads automatically. No extension, no Electron, just a faster, cleaner web.",
    icon: I("M12 3l8 3v6c0 5-3.5 7.5-8 9-4.5-1.5-8-4-8-9V6l8-3ZM8 12l8 0"),
  },
  {
    title: "Per-app custom scripts",
    body: "Can’t install a Chrome extension? Write a snippet of JavaScript or CSS per app, and it runs on every load. Hide a sidebar, force dark mode, tweak anything.",
    icon: I("M8 9l-3 3 3 3M16 9l3 3-3 3M13 5l-2 14"),
  },
  {
    title: "Do Not Disturb, per workspace",
    body: "Mute a whole workspace with one click. Personal stays quiet during work hours (no banners, no chimes) while the badges keep counting.",
    icon: I("M21 12.8A8 8 0 1 1 11.2 3a6 6 0 0 0 9.8 9.8Z"),
  },
  {
    title: "Sleep a workspace",
    body: "Parking a project? Put a whole workspace to sleep in one click and every app in it unloads and frees its RAM on the spot. The tab stays, just dimmed with a little moon, and wakes the moment you click it. An ultra-sleek focus mode.",
    icon: I("M5 7h6l-6 7h6M14 12h4l-4 5h4"),
  },
  {
    title: "Quick switcher",
    body: "Hold ⌥ and tap Tab to flip between your recent apps, ⌘Tab-style. Release to land. Your most-used app is always one keystroke away.",
    icon: I("M3 9h13l-3-3M21 15H8l3 3"),
  },
  {
    title: "Take your setup anywhere",
    body: "Export your apps, workspaces, boards and layout to a file and import them on any Mac. No account, no cloud: the file is yours.",
    icon: I("M7 18a4 4 0 0 1-.5-8A6 6 0 0 1 18 9a4 4 0 0 1 0 9H7ZM12 12v6M9.5 14.5 12 12l2.5 2.5"),
  },
  {
    title: "Stays logged in & instant",
    body: "Sessions persist on disk, so you stay signed in across launches. Recent apps are kept warm and snapshotted, so switching back is instant, without the RAM bill of a browser.",
    icon: I("M13 2 3 14h7l-1 8 10-12h-7l1-8Z"),
  },
  {
    title: "Built for 50 apps open, like a browser",
    body: "The same trick Chrome and Arc use for tabs: once you open an app it stays resident, so switching back is instant and it never reloads. The warm pool scales to your Mac's RAM, idle apps throttle themselves like background tabs, and only real memory pressure ever frees one. Keep your whole working set open all day.",
    icon: I("M3 5h18v14H3zM3 9h18M7 5v4M11 5v4"),
  },
  {
    title: "Desktop app or slide-over, your call",
    body: "Run LiquidPad as the edge slide-over, or as a normal resizable Dock window like any Mac app, switchable in Settings. The slide-over answers your shortcut; the desktop window stays put and behaves like a real app.",
    icon: I("M3 5h18a1 1 0 0 1 1 1v12a1 1 0 0 1-1 1H3a1 1 0 0 1-1-1V6a1 1 0 0 1 1-1ZM2 9h20"),
  },
  {
    title: "Multi-view: desktop and slide at once",
    body: "Want both? Multi-view keeps a desktop window on screen AND the edge slide-over. Your shortcut only summons the slide-over, the desktop window is never touched, so a project stays parked on one screen while you flick the panel in and out.",
    icon: I("M3 4h8v16H3zM13 4h8v7h-8zM13 14h8v6h-8z"),
  },
  {
    title: "Multiple windows, like Chrome or Arc",
    body: "In window mode, ⌘N opens another independent LiquidPad window with its own apps; ⌘W closes it. Spread your projects across displays, one window per context.",
    icon: I("M4 6h12v12H4zM8 4h12v12"),
  },
  {
    title: "A shortcut for every workspace",
    body: "Right-click a workspace tab and assign it any key combo. Jump straight to Work, a client, or Personal from anywhere in LiquidPad, no clicking through tabs.",
    icon: I("M4 7h16a1 1 0 0 1 1 1v8a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V8a1 1 0 0 1 1-1ZM7 11h.01M11 11h.01M15 11h2M8 14h8"),
  },
  {
    title: "Global shortcuts for any app or terminal",
    body: "Right-click any app (or a single terminal tab) and bind a global key combo. Press it from anywhere, even another macOS app, and you land right there in an instant, no slide-in. A locked SSH or terminal even re-runs its command if it had stopped.",
    icon: I("M6 5h12a1 1 0 0 1 1 1v12a1 1 0 0 1-1 1H6a1 1 0 0 1-1-1V6a1 1 0 0 1 1-1ZM9 9l3 3-3 3M13 15h3"),
  },
  {
    title: "Any website, plus native tools",
    body: "Add literally any site or link, with a searchable catalog of 500+ ready-to-add apps to start from, plus a built-in terminal, SSH, focus timer and habits.",
    icon: I("M4 6h16M4 12h16M4 18h10"),
  },
  {
    title: "Zoom, mute, pause",
    body: "⌘ +/−/0 to zoom any app or terminal. Mute a noisy tab. Pause an app to free its RAM. It reloads when you come back.",
    icon: I("M11 5 6 9H2v6h4l5 4V5ZM15.5 8.5a5 5 0 0 1 0 7M19 5a9 9 0 0 1 0 14"),
  },
];

const subtle = { background: "color-mix(in srgb, var(--ink) 6%, transparent)" };
const faintBg = { background: "color-mix(in srgb, var(--ink) 4%, transparent)" };

// The six features that earn their own custom-built cell. Everything else falls
// through to the editorial list below, so no two modules look the same.
const SIGNATURE = new Set([
  "Slide-over, instantly",
  "Chrome extensions, natively",
  "Group & label your workspaces",
  "Command palette",
  "Universal Picture in Picture",
  "Block ads and trackers, even on YouTube",
]);

export function Features() {
  const rest = features.filter((f) => !SIGNATURE.has(f.title));

  return (
    <section id="features" className="mx-auto max-w-6xl px-5 py-28">
      <Reveal className="mb-12 flex flex-wrap items-end justify-between gap-6">
        <div className="max-w-xl">
          <p className="eyebrow mb-3">The good part</p>
          <h2 className="display text-balance text-5xl text-ink sm:text-[66px]">
            One panel.
            <br />
            <span className="text-gradient">Your whole day.</span>
          </h2>
        </div>
        <p className="max-w-sm text-[17px] leading-relaxed text-muted">
          Native glass, real shortcuts, window behaviour that feels like part of macOS,
          because it is. It all does one thing: keep the apps you live in one keystroke
          away, warm and native, without the tabs. Here&rsquo;s what that buys you.
        </p>
      </Reveal>

      {/* Asymmetric bento - every cell built by hand, different size, different feel. */}
      <div className="grid gap-3.5 sm:grid-cols-2 lg:grid-cols-6 lg:auto-rows-[176px]">
        {/* Anchor: the slide-over itself */}
        <Reveal className="sm:col-span-2 lg:col-span-3 lg:row-span-2">
          <article className="spotlight group relative flex h-full flex-col overflow-hidden rounded-3xl glass-strong p-7">
            <span className="eyebrow text-[0.7rem]">Summon · ⌘←</span>
            <h3 className="mt-2 text-2xl font-semibold tracking-tightish text-ink">Slide-over, instantly</h3>
            <p className="mt-2 max-w-md text-[15px] leading-relaxed text-muted">
              A borderless Liquid-Glass panel glides in from the right on your shortcut.
              It floats over anything, never steals focus, and is gone the moment you let go.
            </p>
            {/* Mini panel illustration, sliding in on hover */}
            <div className="pointer-events-none mt-auto flex justify-end">
              <div className="w-[78%] translate-x-6 translate-y-6 transition-transform duration-500 group-hover:translate-x-2 group-hover:translate-y-3">
                <div className="overflow-hidden rounded-tl-2xl rounded-bl-2xl glass-strong">
                  <div className="flex h-[150px]">
                    <div className="flex w-11 flex-col items-center gap-2 py-3" style={{ borderRight: "1px solid var(--border)" }}>
                      <div className="h-6 w-6 rounded-full" style={subtle} />
                      {["from-[#EA4335] to-[#FBBC05]", "from-[#25D366] to-[#128C7E]", "from-[#5865F2] to-[#404EED]"].map((g, i) => (
                        <div key={i} className={`h-6 w-6 rounded-[7px] bg-gradient-to-br ${g}`} />
                      ))}
                    </div>
                    <div className="flex-1 p-3">
                      <div className="mb-2 flex gap-1.5">
                        <span className="rounded-full bg-ink px-2 py-0.5 text-[9px] font-semibold" style={{ color: "var(--bg)" }}>Work</span>
                        <span className="rounded-full px-2 py-0.5 text-[9px] text-muted" style={subtle}>Personal</span>
                      </div>
                      <div className="space-y-1.5">
                        <div className="h-2.5 w-4/5 rounded-full" style={subtle} />
                        <div className="h-2.5 w-3/5 rounded-full" style={faintBg} />
                        <div className="h-12 rounded-lg" style={faintBg} />
                      </div>
                    </div>
                  </div>
                </div>
              </div>
            </div>
          </article>
        </Reveal>

        {/* Chrome extensions */}
        <Reveal className="lg:col-span-3" delay={60}>
          <article className="spotlight group flex h-full items-center gap-5 overflow-hidden rounded-3xl glass p-7">
            <div className="flex-1">
              <h3 className="text-lg font-semibold text-ink">Chrome extensions, natively</h3>
              <p className="mt-1.5 text-[14px] leading-relaxed text-muted">
                uBlock, Dark Reader, Dashlane, straight from the Web Store. Real content scripts,
                popups and storage, on WebKit. No Chromium. <span className="text-faint">(15.4+)</span>
              </p>
            </div>
            <div className="hidden shrink-0 grid-cols-2 gap-2 sm:grid">
              {["⛔", "🌙", "🔑", "🧩"].map((e, i) => (
                <span key={i} className="grid h-11 w-11 place-items-center rounded-xl text-lg transition group-hover:-translate-y-0.5" style={{ ...subtle, transitionDelay: `${i * 40}ms` }}>{e}</span>
              ))}
            </div>
          </article>
        </Reveal>

        {/* Groups & workspaces */}
        <Reveal className="lg:col-span-3" delay={120}>
          <article className="spotlight group flex h-full items-center gap-5 overflow-hidden rounded-3xl glass p-7">
            <div className="flex-1">
              <h3 className="text-lg font-semibold text-ink">Group &amp; label your workspaces</h3>
              <p className="mt-1.5 text-[14px] leading-relaxed text-muted">
                Drag one onto another to file a whole set of projects under a collapsible group,
                each with its own SF Symbol or emoji. Fold it all away in a click.
              </p>
            </div>
            <div className="hidden shrink-0 flex-col gap-1.5 sm:flex">
              <span className="inline-flex items-center gap-1.5 rounded-full px-2.5 py-1 text-[11px] font-semibold text-ink" style={subtle}>
                <span>📁</span> Agentik <span className="text-faint">3</span>
              </span>
              <span className="ml-4 rounded-full bg-ink px-2.5 py-1 text-center text-[11px] font-semibold" style={{ color: "var(--bg)" }}>Build</span>
              <span className="ml-4 rounded-full px-2.5 py-1 text-center text-[11px] text-muted" style={subtle}>Mail</span>
            </div>
          </article>
        </Reveal>

        {/* Command palette */}
        <Reveal className="sm:col-span-1 lg:col-span-2" delay={60}>
          <article className="spotlight group flex h-full flex-col rounded-3xl p-6" style={faintBg}>
            <div className="flex items-center gap-2">
              <h3 className="text-base font-semibold text-ink">Command palette</h3>
              <span className="ml-auto flex gap-1">
                <kbd className="kbd text-[0.7rem]">⌘</kbd><kbd className="kbd text-[0.7rem]">K</kbd>
              </span>
            </div>
            <div className="mt-auto rounded-xl p-2.5" style={{ background: "var(--surface)", border: "1px solid var(--border)" }}>
              <div className="mb-2 flex items-center gap-2 text-[12px] text-faint">
                <svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2"><circle cx="11" cy="11" r="7" /><path d="m21 21-4-4" /></svg>
                Jump to anything…
              </div>
              <div className="space-y-1">
                <div className="flex items-center gap-2 rounded-md bg-accent/15 px-2 py-1 text-[11px] text-ink"><span className="text-accent">↳</span> Open WhatsApp</div>
                <div className="flex items-center gap-2 px-2 py-1 text-[11px] text-muted"><span className="text-faint">↳</span> Switch to “Design”</div>
              </div>
            </div>
          </article>
        </Reveal>

        {/* Picture in Picture */}
        <Reveal className="sm:col-span-1 lg:col-span-2" delay={120}>
          <article className="spotlight group relative flex h-full flex-col overflow-hidden rounded-3xl glass p-6">
            <h3 className="text-base font-semibold text-ink">Universal Picture-in-Picture</h3>
            <p className="mt-1.5 text-[13px] leading-relaxed text-muted">
              Pop any video out into an always-on-top mini-player that keeps going when the panel closes.
            </p>
            <div className="mt-auto flex justify-end">
              <div className="relative grid h-14 w-24 place-items-center rounded-lg bg-gradient-to-br from-[#1a73e8]/40 to-[#8ab4f8]/10 transition-transform duration-500 group-hover:-translate-y-1" style={{ border: "1px solid var(--border)" }}>
                <span className="grid h-7 w-7 place-items-center rounded-full glass-strong text-ink">
                  <svg width="11" height="11" viewBox="0 0 24 24" fill="currentColor"><path d="M8 5v14l11-7z" /></svg>
                </span>
              </div>
            </div>
          </article>
        </Reveal>

        {/* Ad blocking - accent-filled, the loud one */}
        <Reveal className="sm:col-span-2 lg:col-span-2" delay={180}>
          <article className="spotlight bevel group relative flex h-full flex-col overflow-hidden rounded-3xl bg-accent p-6 text-white">
            <div className="absolute -right-6 -top-8 opacity-20">
              <svg width="120" height="120" viewBox="0 0 24 24" fill="currentColor"><path d="M12 2l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V5l8-3Z" /></svg>
            </div>
            <div className="text-[52px] font-semibold leading-none tracking-tightish">0</div>
            <h3 className="mt-1 text-base font-semibold">ads, trackers, pre-rolls</h3>
            <p className="mt-1.5 text-[13px] leading-relaxed text-white/85">
              Safari&rsquo;s native content blocker across every app, plus a built-in YouTube ad-skipper.
              No extension, just a faster web.
            </p>
          </article>
        </Reveal>
      </div>

      {/* Everything else - an editorial index, not more cards. */}
      <Reveal className="mt-20">
        <div className="mb-8 flex items-baseline gap-4">
          <h3 className="text-2xl font-semibold tracking-tightish text-ink">And {rest.length}+ more, all native</h3>
          <span className="h-px flex-1" style={{ background: "var(--border)" }} />
        </div>
        <div className="grid gap-x-10 gap-y-0 sm:grid-cols-2 lg:grid-cols-3">
          {rest.map((f, i) => (
            <div
              key={f.title}
              className="group flex gap-3.5 py-4"
              style={{ borderTop: "1px solid var(--border)" }}
            >
              <span className="mt-0.5 text-faint transition group-hover:text-accent">{f.icon}</span>
              <div>
                <h4 className="text-[15px] font-semibold text-ink">{f.title}</h4>
                <p className="mt-1 text-[13px] leading-relaxed text-muted">{f.body}</p>
              </div>
            </div>
          ))}
        </div>
      </Reveal>

      <Reveal className="mt-16 flex justify-center">
        <p className="max-w-2xl rounded-2xl glass-clear px-6 py-4 text-center text-[15px] leading-relaxed text-muted">
          Could it replace Arc or Chrome? Maybe, one day. <span className="text-faint">Honestly, it&rsquo;d rather not.</span>{" "}
          Your browser keeps the open web; LiquidPad keeps the handful of apps you actually live in.
          It&rsquo;s totally complementary. All love to the greats. <span aria-hidden>✌️</span>
        </p>
      </Reveal>
    </section>
  );
}
