import type { Metadata } from "next";
import { Nav } from "@/components/Nav";
import { Footer } from "@/components/Footer";
import { JsonLd } from "@/components/JsonLd";
import { site } from "@/lib/site";

const base = `https://${site.domain}`;

export const metadata: Metadata = {
  title: "Menu Bar Browser for Mac: your web apps a keystroke away",
  description:
    "A menu-bar browser for Mac keeps your web apps in a panel you summon with a shortcut. LiquidPad is the native, non-Electron one, with isolated sessions and built-in terminal & SSH.",
  alternates: { canonical: `${base}/menu-bar-browser` },
  openGraph: {
    title: "Menu Bar Browser for Mac, by LiquidPad",
    description: "A native slide-over panel of your web apps, summoned from the menu bar.",
    url: `${base}/menu-bar-browser`,
    siteName: site.name,
    type: "article",
  },
};

const faqs = [
  {
    q: "What is a menu bar browser?",
    a: "A menu-bar browser is a Mac app that lives in the menu bar (or off-screen) and slides a small browser panel of your web apps into view on a keyboard shortcut, so you can glance at email or chat without switching windows. LiquidPad is a native one: it floats over whatever you're doing and disappears the moment you're done.",
  },
  {
    q: "Is it a replacement for my main browser?",
    a: "It's a companion. Use your main browser for open-ended browsing, and use LiquidPad for the handful of web apps you live in all day. They stay logged in, stay warm, and sit one keystroke away.",
  },
  {
    q: "Does it work over full-screen apps?",
    a: "Yes. The panel overlays full-screen apps without switching Spaces, so you can check a message mid-task and slide it away.",
  },
  {
    q: "How is it lighter than Chrome or an Electron app?",
    a: "It uses Apple's WKWebView instead of bundling Chromium, and idle apps throttle like background tabs. So a dozen web apps cost a fraction of the RAM and battery of separate Electron apps.",
  },
];

export default function Page() {
  const faqLd = {
    "@context": "https://schema.org",
    "@type": "FAQPage",
    mainEntity: faqs.map((f) => ({ "@type": "Question", name: f.q, acceptedAnswer: { "@type": "Answer", text: f.a } })),
  };
  return (
    <>
      <Nav />
      <JsonLd data={faqLd} />
      <main className="mx-auto max-w-3xl px-5 pt-32 pb-24">
        <p className="text-sm font-semibold uppercase tracking-widest text-accent">Guide</p>
        <h1 className="mt-3 text-balance text-4xl font-semibold leading-[1.08] tracking-tightish text-ink sm:text-5xl">
          A menu bar browser for Mac
        </h1>
        <p className="mt-6 text-lg leading-relaxed text-muted">
          A <strong className="text-ink">menu bar browser</strong> keeps the web apps you use all day
          in a panel you summon with a keyboard shortcut and dismiss just as fast. No window
          juggling.{" "}
          <strong className="text-ink">LiquidPad</strong> is the native one for macOS: a Liquid-Glass
          slide-over that floats over anything (even full-screen apps), never steals focus, and keeps
          every app logged in and warm. It also adds native tools a browser can&rsquo;t, like terminal,
          SSH, and a command palette. And it&rsquo;s built on Apple&rsquo;s WebKit, so it&rsquo;s far
          lighter than Chrome or an Electron hub.
        </p>
        <div className="prose-liquid mt-12 space-y-8 text-[15px] leading-relaxed text-muted">
          <section className="space-y-3">
            <h2 className="text-xl font-semibold tracking-tightish text-ink">What you get</h2>
            <ul className="ml-5 list-disc space-y-1.5">
              <li>Summon all your web apps from the menu bar with one global shortcut (⌘← by default).</li>
              <li>Isolated logins, so you can run two Gmail or two Slack accounts at once.</li>
              <li>Overlays full-screen apps without switching Spaces.</li>
              <li>Built-in terminal, SSH manager, focus timer and habits.</li>
              <li>Native, no Electron, no telemetry. Light on RAM and battery.</li>
            </ul>
          </section>
          <section className="space-y-3">
            <h2 className="text-xl font-semibold tracking-tightish text-ink">Frequently asked questions</h2>
            {faqs.map((f) => (
              <div key={f.q} className="space-y-1.5">
                <h3 className="font-semibold text-ink">{f.q}</h3>
                <p>{f.a}</p>
              </div>
            ))}
          </section>
          <p className="border-t border-line pt-6">
            See how it compares on the{" "}
            <a href="/alternatives" className="text-ink underline underline-offset-2">alternatives page</a>, or{" "}
            <a href={site.download} className="text-ink underline underline-offset-2">download LiquidPad free</a>.
          </p>
        </div>
      </main>
      <Footer />
    </>
  );
}
