// A Liquid-Glass mock of the LiquidPad slide-over, theme-aware (adapts to the
// site's light/dark mode): a vertical rail of app tiles, a workspace bar with a
// collapsible GROUP plus standalone workspaces, and the active app surface.

const rail = [
  { g: "from-[#4285F4] to-[#34A853]", label: "G" }, // Gmail
  { g: "from-[#1a73e8] to-[#8ab4f8]", label: "✦" }, // Gemini
  { g: "from-[#25D366] to-[#128C7E]", label: "W" }, // WhatsApp
  { g: "from-[#FF3B30] to-[#cc0000]", label: "▶" }, // YouTube
  { g: "from-[#5865F2] to-[#404EED]", label: "◎" }, // Discord
];

const subtle = { background: "color-mix(in srgb, var(--ink) 8%, transparent)" };
const subtler = { background: "color-mix(in srgb, var(--ink) 5%, transparent)" };
const line = { background: "var(--border)" };

export function PanelMock() {
  return (
    <div className="relative w-full max-w-[420px] animate-floaty">
      <div className="glass-strong overflow-hidden rounded-[26px]">
        <div className="flex h-[452px]">
          {/* Rail */}
          <div className="flex w-[58px] flex-col items-center gap-2 py-3" style={{ borderRight: "1px solid var(--border)" }}>
            <div className="grid h-9 w-9 place-items-center rounded-full text-faint" style={subtle}>
              <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.6">
                <circle cx="12" cy="8" r="3.4" /><path d="M5 20c0-3.5 3-5.5 7-5.5s7 2 7 5.5" />
              </svg>
            </div>
            <div className="my-1 h-px w-7" style={line} />
            {rail.map((r, i) => (
              <div
                key={i}
                className={`grid h-9 w-9 place-items-center rounded-[10px] bg-gradient-to-br ${r.g} text-[13px] font-bold text-white shadow-sm ${i === 1 ? "ring-2 ring-offset-2" : ""}`}
                style={i === 1 ? { boxShadow: "0 0 0 2px var(--accent)", outline: "2px solid var(--bg)" } : undefined}
              >
                {r.label}
              </div>
            ))}
            <div className="flex-1" />
            <button className="grid h-8 w-8 place-items-center rounded-[9px] text-faint">
              <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8"><path d="M12 5v14M5 12h14" /></svg>
            </button>
            <span className="mt-1 h-2.5 w-2.5 rounded-full bg-emerald-400 shadow-[0_0_0_3px_rgba(52,211,153,0.18)]" title="Keep active" />
          </div>

          {/* Right: workspace bar (with a group) + active app */}
          <div className="flex flex-1 flex-col">
            <div className="flex items-center gap-1.5 px-3 py-2.5" style={{ borderBottom: "1px solid var(--border)" }}>
              {/* a collapsible GROUP */}
              <span className="inline-flex items-center gap-1.5 rounded-full px-2.5 py-1 text-[11px] font-semibold text-ink" style={subtle}>
                <svg width="11" height="11" viewBox="0 0 24 24" fill="currentColor"><path d="M4 8a2 2 0 0 1 2-2h4l2 2h6a2 2 0 0 1 2 2v6a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V8Z" /></svg>
                Agentik
                <span className="text-faint">3</span>
              </span>
              {/* the group's members (open) */}
              <span className="rounded-full bg-ink px-2.5 py-1 text-[11px] font-semibold" style={{ color: "var(--bg)" }}>Mail</span>
              <span className="rounded-full px-2.5 py-1 text-[11px] font-medium text-muted">Build</span>
              <span className="h-1 w-1 rounded-full" style={{ background: "var(--faint)" }} />
              {/* standalone workspace */}
              <span className="rounded-full px-2.5 py-1 text-[11px] font-medium text-muted">Personal</span>
              <span className="px-1 text-[14px] leading-none text-faint">+</span>
            </div>

            {/* Active app surface */}
            <div className="flex-1 p-4" style={subtler}>
              <div className="mb-3 flex items-center gap-2">
                <div className="h-2 w-2 rounded-full" style={subtle} />
                <div className="h-2 w-24 rounded-full" style={subtle} />
              </div>
              <div className="space-y-2.5">
                <div className="h-20 rounded-2xl bg-gradient-to-br from-[#1a73e8]/30 to-[#8ab4f8]/10" style={{ outline: "1px solid var(--border)" }} />
                <div className="h-3 w-4/5 rounded-full" style={subtle} />
                <div className="h-3 w-3/5 rounded-full" style={subtle} />
                <div className="h-3 w-2/3 rounded-full" style={subtler} />
                <div className="mt-4 flex gap-2">
                  <div className="h-9 w-9 rounded-xl" style={subtle} />
                  <div className="h-9 flex-1 rounded-xl" style={{ background: "var(--surface)", outline: "1px solid var(--border)" }} />
                </div>
                <div className="h-3 w-1/2 rounded-full" style={subtler} />
                <div className="h-3 w-3/4 rounded-full" style={subtler} />
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}
