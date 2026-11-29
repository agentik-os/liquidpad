import { site } from "@/lib/site";
import { PanelMock } from "./PanelMock";

const stats = [
  { big: "~11 MB", small: "the whole app, not 150" },
  { big: "0", small: "Electron processes" },
  { big: "1 key", small: "to your entire web" },
];

export function Hero() {
  return (
    <section id="top" className="relative mx-auto max-w-6xl px-5 pt-36 pb-24 sm:pt-44">
      <div className="grid items-center gap-14 lg:grid-cols-[1.04fr_0.96fr]">
        {/* Copy */}
        <div className="animate-rise">
          <a
            href="/changelog"
            className="group mb-7 inline-flex items-center gap-2 rounded-full glass px-3 py-1.5 text-xs font-medium text-muted transition hover:text-ink"
          >
            <span className="rounded-full bg-emerald-500/15 px-2 py-0.5 text-[10px] font-semibold uppercase tracking-wide text-emerald-500">
              New in v{site.version}
            </span>
            Chrome extensions, running natively
            <span aria-hidden className="transition group-hover:translate-x-0.5">→</span>
          </a>

          <h1 className="text-balance text-5xl font-semibold leading-[1.02] tracking-tightish text-ink sm:text-[70px]">
            Your web apps and native tools.{" "}
            <span className="text-gradient">One swipe from the edge.</span>
          </h1>

          <p className="mt-6 max-w-xl text-[19px] leading-relaxed text-muted">
            LiquidPad lives in your menu bar. Hit your shortcut and a Liquid-Glass panel
            slides in with Gmail, WhatsApp, ChatGPT, a real terminal, SSH, all the things you
            keep open all day. Let go and it&rsquo;s gone. Native macOS — built on AppKit and WebKit, no Electron bundled — so it never turns into
            twenty browser tabs eating your battery.
          </p>
          <p className="mt-4 max-w-xl text-[16px] leading-relaxed text-faint">
            Made for people juggling several projects, clients or accounts at once: a workspace
            per context, two Gmails side by side, your whole stack one keystroke away. The
            companion to your browser — Chrome, Safari, Arc — for the handful of apps you actually live in.
          </p>

          <div className="mt-9 flex flex-wrap items-center gap-3">
            <a href={site.download} className="btn btn-primary px-6 py-3.5 text-[15px]">
              <svg width="18" height="18" viewBox="0 0 24 24" fill="currentColor"><path d="M16.5 2.1c.1 1.2-.4 2.4-1.1 3.2-.8.9-2 1.6-3.2 1.5-.1-1.2.5-2.4 1.2-3.2.8-.9 2.1-1.5 3.1-1.5Zm3.6 16c-.6 1.3-.9 1.9-1.6 3-1 1.6-2.5 3.7-4.3 3.7-1.6 0-2-1-4.2-1-2.1 0-2.6 1-4.1 1-1.8 0-3.2-1.9-4.2-3.6C-1 17-1.3 11.4 1.4 8.4 2.7 6.9 4.7 6 6.6 6c1.8 0 3 1 4.5 1 1.5 0 2.4-1 4.5-1 1.6 0 3.3.9 4.5 2.4-4 2.2-3.3 7.9.5 9.7Z" /></svg>
              Download for Mac
            </a>
            <a href="#features" className="btn btn-glass px-5 py-3.5 text-[15px]">
              See how it works
            </a>
          </div>
          <p className="mt-5 text-sm text-faint">{site.minMacOS}. Free forever for 3 apps — no card, no telemetry.</p>

          {/* Stat strip */}
          <div className="mt-10 grid max-w-md grid-cols-3 overflow-hidden rounded-2xl glass-clear">
            {stats.map((s, i) => (
              <div key={s.big} className={`px-4 py-4 text-center ${i > 0 ? "border-l border-line" : ""}`}>
                <div className="text-2xl font-semibold tracking-tightish text-ink">{s.big}</div>
                <div className="mt-0.5 text-[11px] leading-tight text-muted">{s.small}</div>
              </div>
            ))}
          </div>

          <div className="mt-7 flex flex-wrap items-center gap-2 text-sm">
            <span className="kbd">⌘</span>
            <span className="kbd">←</span>
            <span className="text-faint">to summon it.</span>
            <span className="mx-1 text-faint">/</span>
            <span className="kbd">⌘</span>
            <span className="kbd">K</span>
            <span className="text-faint">to search everything.</span>
          </div>
        </div>

        {/* Animated panel mock */}
        <div className="flex justify-center lg:justify-end">
          <div className="relative w-full max-w-[440px]">
            <div className="glow left-1/2 top-1/2 h-[80%] w-[88%] -translate-x-1/2 -translate-y-1/2" aria-hidden />
            <PanelMock />
          </div>
        </div>
      </div>
    </section>
  );
}
