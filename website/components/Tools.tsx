import { Reveal } from "./Reveal";

const tools = [
  { name: "Terminal", desc: "Real shells with reorderable tabs and a dark theme. Sessions stay alive in the background between opens.", glyph: ">_" },
  { name: "SSH Manager", desc: "Save your hosts once (Tailscale machines too) and jump back into any of them in a tap. It uses your real ssh, keys and agent, so Tailscale, ProxyJump and ~/.ssh/config all just work. Connections stay warm; addresses stay hidden until you need them. Think of it as a faster, native take on Termius: no account, no cloud.", glyph: "⌁" },
  { name: "Focus / Pomodoro", desc: "A built-in timer that keeps you in the zone.", glyph: "◔" },
  { name: "Habits", desc: "A full calendar-year grid. Fill a cell a day.", glyph: "▦" },
  { name: "System Monitor", desc: "CPU, memory and network at a glance.", glyph: "⊞", soon: true },
  { name: "Password autofill", desc: "Sign in everywhere from a secure on-device vault, synced across your Macs.", glyph: "⚷", soon: true },
  { name: "Notes & snippets", desc: "Scratch notes and reusable command snippets, a keystroke from any app.", glyph: "✎", soon: true },
  { name: "Clipboard history", desc: "Everything you copied, searchable and ready to paste back.", glyph: "⧉", soon: true },
];

export function Tools() {
  return (
    <section id="tools" className="mx-auto max-w-6xl px-5 py-24">
      <div className="grid gap-12 lg:grid-cols-[0.92fr_1.08fr] lg:items-start">
        {/* Left: the pitch + a real terminal window */}
        <div className="lg:sticky lg:top-28">
          <p className="mb-3 text-sm font-semibold uppercase tracking-widest text-accent">Not just web apps</p>
          <h2 className="display text-balance text-4xl text-ink sm:text-[54px]">
            A toolbox, in the
            <br />same pane of glass.
          </h2>
          <p className="mt-5 max-w-md text-[17px] leading-relaxed text-muted">
            First-class native utilities live right beside your apps. No extra windows,
            no context-switching. And we ship fast: something new lands most weeks.
          </p>

          {/* Terminal mock */}
          <div className="mt-8 overflow-hidden rounded-2xl glass-strong">
            <div className="flex items-center gap-2 px-4 py-2.5" style={{ borderBottom: "1px solid var(--border)" }}>
              <span className="h-3 w-3 rounded-full bg-[#ff5f57]" />
              <span className="h-3 w-3 rounded-full bg-[#febc2e]" />
              <span className="h-3 w-3 rounded-full bg-[#28c840]" />
              <span className="ml-2 font-mono text-[11px] text-faint">ssh · production</span>
            </div>
            <div className="space-y-1.5 p-4 font-mono text-[12.5px] leading-relaxed">
              <div className="text-muted"><span className="text-accent">➜</span> <span className="text-ink">~</span> ssh prod</div>
              <div className="text-faint">Last login: today on liquidpad</div>
              <div className="text-muted"><span className="text-emerald-500">✓</span> sessions stay warm in the background</div>
              <div className="text-muted"><span className="text-accent">➜</span> <span className="text-ink">~</span> <span className="inline-block h-3.5 w-[7px] translate-y-0.5 animate-pulse bg-ink/70" /></div>
            </div>
          </div>
        </div>

        {/* Right: the tools as a tight index, not cards */}
        <div>
          {tools.map((t, i) => (
            <Reveal key={t.name} delay={(i % 2) * 50}>
              <div
                className={`group flex items-center gap-4 py-4 ${t.soon ? "opacity-70" : ""}`}
                style={{ borderTop: i === 0 ? "none" : "1px solid var(--border)" }}
              >
                <div className="grid h-10 w-10 shrink-0 place-items-center rounded-xl font-mono text-base text-ink transition group-hover:scale-105" style={{ background: "color-mix(in srgb, var(--ink) 6%, transparent)" }}>
                  {t.glyph}
                </div>
                <div className="min-w-0 flex-1">
                  <div className="flex items-center gap-2">
                    <h3 className="font-semibold text-ink">{t.name}</h3>
                    {t.soon && (
                      <span className="rounded-full bg-accent/10 px-2 py-0.5 text-[10px] font-semibold uppercase tracking-wide text-accent">Soon</span>
                    )}
                  </div>
                  <p className="mt-0.5 text-[13px] leading-relaxed text-muted">{t.desc}</p>
                </div>
              </div>
            </Reveal>
          ))}
          <p className="mt-6 text-sm text-muted">
            More on the way, most weeks. Got an idea?{" "}
            <a href="https://github.com/agentik-os/liquidpad/issues" className="font-medium text-accent hover:underline">Add it to GitHub Issues</a>.
          </p>
        </div>
      </div>
    </section>
  );
}
