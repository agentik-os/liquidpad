import type { Metadata } from "next";
import { site } from "@/lib/site";
import { Nav } from "@/components/Nav";
import { Hero } from "@/components/Hero";
import { AppMarquee } from "@/components/AppMarquee";
import { Features } from "@/components/Features";
import { ShortcutsShowcase } from "@/components/ShortcutsShowcase";
import { TimeSaved } from "@/components/TimeSaved";
import { Tools } from "@/components/Tools";
import { Pricing } from "@/components/Pricing";
import { FAQ } from "@/components/FAQ";
import { CTA } from "@/components/CTA";
import { Footer } from "@/components/Footer";
import { Reveal } from "@/components/Reveal";

// Self-referencing canonical consolidates ?ref=… affiliate variants of the homepage,
// and a tighter keyword-led <title> (~52 chars, no SERP truncation) overrides the long
// layout default for the home page only.
export const metadata: Metadata = {
  title: "LiquidPad: Native macOS web-app launcher, no Electron",
  alternates: { canonical: `https://${site.domain}/` },
};

function Statement() {
  return (
    <section className="mx-auto max-w-5xl px-5 py-20">
      <Reveal>
        <p className="display text-balance text-3xl leading-[1.1] text-ink sm:text-[44px]">
          It&rsquo;s the web you live in, <span className="text-muted">minus the twenty tabs,</span>{" "}
          <span className="text-muted">the spinning fans,</span> and the{" "}
          <span className="text-faint line-through decoration-2">2&nbsp;GB</span>{" "}
          of Electron.
        </p>
      </Reveal>
    </section>
  );
}

const audiences = [
  {
    title: "You run several projects",
    body: "A workspace per project or client, grouped and colour-coded. Park the ones you're not on with one click; flip to the live one with a shortcut. No more hunting through 40 tabs to find the right doc.",
    stat: "Context-switch in one keystroke",
  },
  {
    title: "You juggle multiple accounts",
    body: "Two Gmails, three Slacks, a work and a personal everything, each in its own isolated session so logins never collide. The same app, signed into a different account per workspace.",
    stat: "No more logging in and out",
  },
  {
    title: "You live in a handful of apps",
    body: "Mail, chat, an AI or two, your calendar, a terminal. Keep them all open and warm all day, one swipe away over whatever you're doing, without a browser window full of tabs draining the battery.",
    stat: "Always there, never in the way",
  },
];

function ForWho() {
  return (
    <section className="mx-auto max-w-6xl px-5 py-24">
      <Reveal className="mb-12 max-w-2xl">
        <p className="eyebrow mb-3">Who it&rsquo;s for</p>
        <h2 className="display text-balance text-4xl text-ink sm:text-[54px]">
          Built for the<br /><span className="text-gradient">multitaskers.</span>
        </h2>
        <p className="mt-5 text-[17px] leading-relaxed text-muted">
          If your day is split across projects, clients and accounts, LiquidPad turns the daily
          chaos of windows and logins into one calm panel you drive from the keyboard, and gets
          you minutes back, every single switch.
        </p>
      </Reveal>
      <div className="grid gap-4 sm:grid-cols-3">
        {audiences.map((a, i) => (
          <Reveal key={a.title} delay={i * 80}>
            <article className="flex h-full flex-col rounded-3xl glass p-7">
              <h3 className="text-xl font-semibold tracking-tightish text-ink">{a.title}</h3>
              <p className="mt-3 flex-1 text-[15px] leading-relaxed text-muted">{a.body}</p>
              <p className="mt-5 text-sm font-semibold text-accent">{a.stat}</p>
            </article>
          </Reveal>
        ))}
      </div>
    </section>
  );
}

export default function Home() {
  return (
    <main className="relative">
      <Nav />
      <Hero />
      <Statement />
      <AppMarquee />
      <Features />
      <ShortcutsShowcase />
      <TimeSaved />
      <ForWho />
      <Tools />
      <Pricing />
      <FAQ />
      <CTA />
      <Footer />
    </main>
  );
}
