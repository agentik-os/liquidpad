import { Reveal } from "@/components/Reveal";

const tiers = [
  { tier: "Summon the panel", combo: ["⌘", "←"], desc: "Your global hotkey glides the Liquid-Glass panel in from the edge over whatever you're in, without stealing focus. Tap it again and it's gone just as fast. Re-record it any time in Settings." },
  { tier: "A whole workspace", combo: ["⌘", "⌥", "1"], desc: "Right-click a workspace tab and assign it any combo. Jump straight to Work, a client, or Personal (the whole set of apps) from anywhere in LiquidPad." },
  { tier: "A single app", combo: ["⌘", "⌥", "G"], desc: "Right-click any app and bind a global combo. Press it from anywhere, even inside another macOS app, and you land right on Gmail or Slack instantly. A direct switch, no animation." },
  { tier: "A terminal tab", combo: ["⌘", "⌥", "⌃", "P"], desc: "Bind a combo to one specific terminal tab. It mounts and focuses that exact tab on press. And if its SSH or shell session had stopped, it re-runs the command for you." },
];

const useCase = [
  { time: "9:14", text: "A Slack ping from Acme. The old way: Mission Control, find the window, find the Space, click into Slack. Four seconds, and her train of thought is gone. Now she taps ⌘⌥1 from inside VS Code and the Acme workspace is just there." },
  { time: "9:40", text: "She needs the prod deploy log. Old way: hunt for the terminal, scroll tabs, realize the SSH session timed out, reconnect by hand. Now ⌘⌥⌃P lands on the exact prod tab and re-runs the ssh command because the session had dropped. The log is streaming before she lets go of the keys." },
  { time: "11:02", text: "Standup. She fires ⌘⌥G straight from her browser into the Bolt board, glances at the column, and answers. No Space-switch, no animation, under a second." },
  { time: "2:30", text: "Context flip to her own side project: ⌘⌥2, and a whole different set of apps, logins and Do-Not-Disturb is on screen. The clients stay quietly parked." },
];

function Kbd({ keys }: { keys: string[] }) {
  return (
    <span className="inline-flex items-center gap-1">
      {keys.map((k, i) => (
        <kbd key={i} className="rounded-md border border-line bg-[color-mix(in_srgb,var(--ink)_6%,transparent)] px-2 py-1 font-mono text-[13px] font-semibold text-ink">
          {k}
        </kbd>
      ))}
    </span>
  );
}

export function ShortcutsShowcase() {
  return (
    <section id="shortcuts" className="mx-auto max-w-6xl px-5 py-28">
      <Reveal className="mb-12 max-w-2xl">
        <p className="eyebrow mb-3">Shortcuts</p>
        <h2 className="display text-balance text-5xl text-ink sm:text-[60px]">
          Land anywhere on your Mac
          <br />
          <span className="text-gradient">in one keystroke.</span>
        </h2>
        <p className="mt-5 max-w-lg text-[17px] leading-relaxed text-muted">
          A global summon hotkey is just the start. Bind your own combo to a whole workspace, a
          single app, or even one terminal tab. Then press it from anywhere, including another
          macOS app, and you&rsquo;re there. No window hunting, no slide-in. A stopped command even
          re-runs itself.
        </p>
      </Reveal>

      <div className="grid gap-3.5 sm:grid-cols-2 lg:grid-cols-4">
        {tiers.map((t) => (
          <Reveal key={t.tier}>
            <article className="flex h-full flex-col rounded-3xl glass-strong p-6">
              <Kbd keys={t.combo} />
              <h3 className="mt-4 text-[17px] font-semibold tracking-tightish text-ink">{t.tier}</h3>
              <p className="mt-2 text-[14px] leading-relaxed text-muted">{t.desc}</p>
            </article>
          </Reveal>
        ))}
      </div>

      {/* Use case: a believable day-in-the-life */}
      <Reveal className="mt-4">
        <div className="rounded-3xl glass p-8 sm:p-10">
          <div className="flex flex-wrap items-baseline justify-between gap-3">
            <h3 className="text-2xl font-semibold tracking-tightish text-ink">
              Maya runs three clients out of one panel
            </h3>
            <span className="text-[13px] text-faint">A day in the life</span>
          </div>
          <p className="mt-2 max-w-2xl text-[15px] leading-relaxed text-muted">
            Maya is a freelance developer juggling three client workspaces (Acme, Bolt, and her own
            side project), plus a live prod box she babysits over SSH.
          </p>
          <ol className="mt-7 space-y-5">
            {useCase.map((u) => (
              <li key={u.time} className="flex gap-4">
                <span className="mt-0.5 w-14 shrink-0 font-mono text-[13px] font-semibold text-accent">{u.time}</span>
                <span className="text-[15px] leading-relaxed text-muted">{u.text}</span>
              </li>
            ))}
          </ol>
          <p className="mt-7 border-t border-line pt-6 text-[15px] leading-relaxed text-ink">
            Maybe forty of these jumps a day, each a single combo instead of a window hunt. ~3 seconds
            saved per jump is roughly{" "}
            <span className="font-semibold text-gradient">9 hours a year handed back</span>. And far
            more focus kept. <a href="/guide#keyboard-shortcuts" className="underline underline-offset-2">Set yours up →</a>
          </p>
        </div>
      </Reveal>
    </section>
  );
}
