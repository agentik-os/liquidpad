import type { Metadata } from "next";
import { Nav } from "@/components/Nav";
import { Footer } from "@/components/Footer";
import { site } from "@/lib/site";

export const metadata: Metadata = {
  title: `Shortcuts & docs · ${site.name}`,
  description:
    "Every LiquidPad keyboard shortcut, right-click action and setting in one place. A quick reference for everything you can do.",
  alternates: { canonical: `https://${site.domain}/shortcuts` },
};

/* ---- data ---- */

type Row = { keys: string[]; what: string; note?: string };
type Group = { title: string; sub?: string; rows: Row[] };

const SHORTCUTS: Group[] = [
  {
    title: "Summon & navigate",
    sub: "Work anywhere on your Mac. All three are customizable in Settings → Shortcut.",
    rows: [
      { keys: ["⌘", "←"], what: "Summon / dismiss the panel", note: "slides in from the edge, and out again" },
      { keys: ["⌥", "←"], what: "Previous workspace" },
      { keys: ["⌥", "→"], what: "Next workspace" },
    ],
  },
  {
    title: "Switch between apps",
    sub: "While the panel is open.",
    rows: [
      { keys: ["⌥", "⇥"], what: "Switch to the next recent app", note: "one tap = one switch; keep tapping to cycle" },
      { keys: ["⌥", "⇧", "⇥"], what: "Switch the other way" },
      { keys: ["⌘", "⌥", "↑"], what: "Previous app in the rail" },
      { keys: ["⌘", "⌥", "↓"], what: "Next app in the rail" },
      { keys: ["⌘", "K"], what: "Command palette: jump to any app" },
      { keys: ["⌘", "N"], what: "New window", note: "app mode opens a second independent LiquidPad window" },
      { keys: ["⌘", "W"], what: "Close the focused window" },
      { keys: ["⌘", "1…9"], what: "Jump straight to workspace 1–9" },
      { keys: ["your", "combo"], what: "Jump to a specific workspace", note: "right-click a workspace tab → Assign keyboard shortcut" },
      { keys: ["⌘", "⌥", "←"], what: "Previous workspace" },
      { keys: ["⌘", "⌥", "→"], what: "Next workspace" },
    ],
  },
  {
    title: "The current app",
    rows: [
      { keys: ["⌘", "+"], what: "Zoom in", note: "per-app, remembered" },
      { keys: ["⌘", "−"], what: "Zoom out" },
      { keys: ["⌘", "0"], what: "Reset zoom" },
      { keys: ["⌘", "L"], what: "Copy the current page's URL" },
      { keys: ["⌃", "⌘", "F"], what: "Full-screen / window mode" },
      { keys: ["⎋"], what: "Dismiss the app switcher / an open overlay" },
    ],
  },
];

const RIGHT_CLICK: { title: string; items: string[] }[] = [
  {
    title: "Right-click an app (in the rail)",
    items: [
      "Mute · Pause (free RAM) · Keep active (calls & notifications)",
      "Picture-in-Picture · Float (always on top)",
      "Duplicate (same or separate session) · Separate login",
      "Tweaks (force dark, hide cookie banners, zoom) · Custom script",
      "Change / refresh icon",
      "Go to home page · Set current page as home",
      "Lock with the Vault (PIN) · Remove",
    ],
  },
  {
    title: "Right-click a workspace group",
    items: [
      "Rename · Icon (SF Symbol or emoji) · Color",
      "Collapse / expand · Sleep the whole group (free RAM)",
      "Ungroup",
      "Assign a custom keyboard shortcut to a workspace tab",
    ],
  },
  {
    title: "Drag & drop",
    items: [
      "Drag one app onto another → make a multi-view Board",
      "Drag a workspace tab onto a group → file it in that folder",
      "Drag rail icons or workspace tabs to reorder",
    ],
  },
];

const SETTINGS: { title: string; items: string[] }[] = [
  {
    title: "Appearance",
    items: [
      "Accent color · glass material · blur intensity · corner radius",
      "Light / Dark / Auto · presets (Frosted, Crystal, Midnight, Minimal, Vibrant)",
      "Icon size (incl. Super small) · selection style · reduce motion",
    ],
  },
  {
    title: "Behavior",
    items: [
      "Auto-hide on click-away (or pin it open) · week start",
      "Notification sounds · built-in ad/tracker blocker",
      "Open external links in your default browser",
    ],
  },
  {
    title: "Tools & power features",
    items: [
      "Native tools: Terminal, SSH (with folders), Focus (Pomodoro), Habits",
      "Multi-view Boards · per-app isolated logins · Vault (PIN-lock apps)",
      "Focus timer · keep comms apps alive for real-time calls & notifications",
    ],
  },
  {
    title: "Account, sync & more",
    items: [
      "Sign in · manage billing · invite friends for a free month",
      "Export / import your whole setup",
      "Clear cache · check for updates · replay onboarding",
    ],
  },
];

/* ---- ui ---- */

function Kbd({ k }: { k: string }) {
  return (
    <kbd className="inline-flex min-w-[26px] items-center justify-center rounded-md border border-line bg-white/[0.05] px-2 py-1 text-[13px] font-semibold text-ink shadow-sm">
      {k}
    </kbd>
  );
}

export default function ShortcutsPage() {
  return (
    <main className="relative">
      <Nav />
      <section className="mx-auto max-w-3xl px-5 py-20 sm:py-24">
        <header className="mb-14 max-w-2xl">
          <p className="mb-3 text-sm font-medium text-accent">Reference</p>
          <h1 className="text-balance text-4xl font-semibold tracking-tightish text-ink sm:text-5xl">
            Shortcuts &amp; what you can do
          </h1>
          <p className="mt-4 text-lg text-muted">
            Every keyboard shortcut, right-click action and setting in one place. LiquidPad is
            built to be driven from the keyboard, so here&rsquo;s the whole map.
          </p>
        </header>

        {/* keyboard shortcuts */}
        <div className="space-y-12">
          {SHORTCUTS.map((g) => (
            <div key={g.title}>
              <h2 className="text-xl font-semibold tracking-tightish text-ink">{g.title}</h2>
              {g.sub && <p className="mt-1.5 text-sm text-muted">{g.sub}</p>}
              <div className="mt-5 divide-y divide-line overflow-hidden rounded-2xl border border-line">
                {g.rows.map((r, i) => (
                  <div key={i} className="flex items-center gap-4 px-4 py-3.5 sm:px-5">
                    <div className="flex shrink-0 items-center gap-1">
                      {r.keys.map((k, j) => (
                        <span key={j} className="flex items-center gap-1">
                          {j > 0 && <span className="text-xs text-muted">+</span>}
                          <Kbd k={k} />
                        </span>
                      ))}
                    </div>
                    <div className="min-w-0">
                      <p className="text-[15px] font-medium text-ink">{r.what}</p>
                      {r.note && <p className="text-[13px] text-muted">{r.note}</p>}
                    </div>
                  </div>
                ))}
              </div>
            </div>
          ))}
        </div>

        {/* right-click + drag */}
        <h2 className="mt-16 text-2xl font-semibold tracking-tightish text-ink">
          Right-click &amp; drag
        </h2>
        <p className="mt-1.5 text-sm text-muted">
          Most power lives in the context menus. Right-click any app or group.
        </p>
        <div className="mt-6 grid gap-4 sm:grid-cols-1">
          {RIGHT_CLICK.map((c) => (
            <div key={c.title} className="rounded-2xl border border-line p-5">
              <h3 className="text-base font-semibold text-ink">{c.title}</h3>
              <ul className="mt-3 space-y-1.5">
                {c.items.map((it, i) => (
                  <li key={i} className="flex gap-2 text-sm text-muted">
                    <span className="text-accent">·</span>
                    <span>{it}</span>
                  </li>
                ))}
              </ul>
            </div>
          ))}
        </div>

        {/* settings */}
        <h2 className="mt-16 text-2xl font-semibold tracking-tightish text-ink">
          In the settings
        </h2>
        <p className="mt-1.5 text-sm text-muted">
          Open Settings from the rail (the gear). Everything you can tune:
        </p>
        <div className="mt-6 grid gap-4 sm:grid-cols-2">
          {SETTINGS.map((c) => (
            <div key={c.title} className="rounded-2xl border border-line p-5">
              <h3 className="text-base font-semibold text-ink">{c.title}</h3>
              <ul className="mt-3 space-y-1.5">
                {c.items.map((it, i) => (
                  <li key={i} className="flex gap-2 text-sm text-muted">
                    <span className="text-accent">·</span>
                    <span>{it}</span>
                  </li>
                ))}
              </ul>
            </div>
          ))}
        </div>

        <p className="mt-14 text-sm text-muted">
          Tip: the three summon/navigate shortcuts can be re-recorded in{" "}
          <span className="text-ink">Settings → Shortcut</span>. Don&rsquo;t see a shortcut you want?{" "}
          <a href="https://github.com/agentik-os/liquidpad/issues" className="text-accent">Suggest it on GitHub</a>.
        </p>
      </section>
      <Footer />
    </main>
  );
}
