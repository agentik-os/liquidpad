"use client";

import { useState } from "react";
import { Reveal } from "@/components/Reveal";

// Honest, conservative numbers. Chrome way: surface the right window, find the tab,
// click in, hop to the right Space/desktop - call it 4 seconds (it's often 6–8).
// LiquidPad: one global shortcut lands you there, under a second.
const CHROME = 4; // seconds per switch, the slow way
const LIQUID = 0.8; // seconds per switch, a LiquidPad shortcut
const DAYS = 250; // working days a year
const SAVED = CHROME - LIQUID; // 3.2s saved per switch

function fmtHours(h: number) {
  return h >= 100 ? Math.round(h).toLocaleString() : h.toFixed(1);
}

export function TimeSaved() {
  const [perDay, setPerDay] = useState(80);
  const secondsYear = perDay * SAVED * DAYS;
  const hours = secondsYear / 3600;
  const workdays = hours / 8;

  const max = CHROME;
  const chromePct = (CHROME / max) * 100;
  const liquidPct = (LIQUID / max) * 100;

  return (
    <section id="time-saved" className="mx-auto max-w-6xl px-5 py-28">
      <Reveal className="mb-12 max-w-2xl">
        <p className="eyebrow mb-3">Do the math</p>
        <h2 className="display text-balance text-5xl text-ink sm:text-[60px]">
          A shortcut beats hunting
          <br />
          for a window. <span className="text-gradient">Every time.</span>
        </h2>
        <p className="mt-5 max-w-lg text-[17px] leading-relaxed text-muted">
          Bind a global key to any app or terminal tab. No surfacing the right window, no
          scanning tabs, no hopping Spaces. You&rsquo;re just there. Those seconds add up to
          days a year.
        </p>
      </Reveal>

      <div className="grid gap-3.5 lg:grid-cols-2">
        {/* The race: 4s the old way vs under a second */}
        <Reveal>
          <div className="flex h-full flex-col gap-7 rounded-3xl glass-strong p-8">
            <div>
              <div className="mb-2 flex items-baseline justify-between">
                <span className="text-[15px] font-medium text-ink">Chrome / Spaces, the usual way</span>
                <span className="font-mono text-[15px] text-muted">≈ 4s</span>
              </div>
              <div className="h-3 w-full overflow-hidden rounded-full" style={{ background: "color-mix(in srgb, var(--ink) 8%, transparent)" }}>
                <div className="h-full rounded-full" style={{ width: `${chromePct}%`, background: "color-mix(in srgb, var(--ink) 35%, transparent)" }} />
              </div>
              <p className="mt-2 text-[13px] text-muted">Find the window → find the tab → click in → switch desktop.</p>
            </div>
            <div>
              <div className="mb-2 flex items-baseline justify-between">
                <span className="text-[15px] font-medium text-ink">LiquidPad shortcut</span>
                <span className="font-mono text-[15px] text-gradient">&lt; 1s</span>
              </div>
              <div className="h-3 w-full overflow-hidden rounded-full" style={{ background: "color-mix(in srgb, var(--ink) 8%, transparent)" }}>
                <div className="h-full rounded-full bg-gradient-to-r from-[var(--accent,#6aa8ff)] to-[var(--accent2,#a98bff)]" style={{ width: `${liquidPct}%` }} />
              </div>
              <p className="mt-2 text-[13px] text-muted">Press the combo → you&rsquo;re on the exact app or terminal tab.</p>
            </div>
            <p className="mt-auto text-[13px] leading-relaxed text-muted">
              That&rsquo;s <span className="font-medium text-ink">~3 seconds saved</span> on every single switch. And a power user switches dozens of times a day.
            </p>
          </div>
        </Reveal>

        {/* The calculator */}
        <Reveal>
          <div className="flex h-full flex-col rounded-3xl glass-strong p-8">
            <label htmlFor="switches" className="text-[15px] font-medium text-ink">
              How many times a day do you switch app or context?
            </label>
            <div className="mt-4 flex items-center gap-4">
              <input
                id="switches"
                type="range"
                min={20}
                max={240}
                step={5}
                value={perDay}
                onChange={(e) => setPerDay(Number(e.target.value))}
                className="ts-range h-2 w-full cursor-pointer appearance-none rounded-full"
                style={{ background: "color-mix(in srgb, var(--ink) 12%, transparent)" }}
              />
              <span className="w-14 shrink-0 text-right font-mono text-[17px] text-ink">{perDay}</span>
            </div>

            <div className="mt-8 rounded-2xl p-6 text-center" style={{ background: "color-mix(in srgb, var(--ink) 5%, transparent)" }}>
              <div className="eyebrow mb-1">You get back</div>
              <div className="display text-gradient text-6xl leading-none sm:text-7xl">{fmtHours(hours)}</div>
              <div className="mt-1 text-[15px] text-muted">hours every year</div>
              <div className="mt-3 text-[15px] font-medium text-ink">
                ≈ {workdays.toFixed(1)} full workdays, back in your pocket.
              </div>
            </div>

            <p className="mt-5 text-[12px] leading-relaxed text-muted">
              Assumes ~4s the old way (often 6 to 8) vs under 1s with a shortcut, over {DAYS} working
              days. Move the slider. It&rsquo;s your day.
            </p>
          </div>
        </Reveal>
      </div>

      <style>{`
        .ts-range::-webkit-slider-thumb {
          -webkit-appearance: none; appearance: none;
          width: 22px; height: 22px; border-radius: 9999px;
          background: var(--ink); border: 3px solid var(--bg);
          box-shadow: 0 1px 4px rgba(0,0,0,.25); cursor: pointer;
        }
        .ts-range::-moz-range-thumb {
          width: 22px; height: 22px; border-radius: 9999px;
          background: var(--ink); border: 3px solid var(--bg); cursor: pointer;
        }
      `}</style>
    </section>
  );
}
