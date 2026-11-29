import type { Metadata } from "next";
import { Nav } from "@/components/Nav";
import { Footer } from "@/components/Footer";
import { JsonLd } from "@/components/JsonLd";
import { site } from "@/lib/site";

const base = `https://${site.domain}`;

export const metadata: Metadata = {
  title: "macOS Web App Launcher: run all your web apps in one panel",
  description:
    "A macOS web app launcher keeps your web apps one keystroke away in a single panel. LiquidPad is the native, non-Electron pick: isolated sessions, a built-in terminal, command palette and more.",
  alternates: { canonical: `${base}/macos-web-app-launcher` },
  openGraph: {
    title: "macOS Web App Launcher: LiquidPad",
    description: "Run all your web apps from one native panel, a keystroke away. Not Electron.",
    url: `${base}/macos-web-app-launcher`,
    siteName: site.name,
    type: "article",
  },
};

const faqs = [
  {
    q: "What is a macOS web app launcher?",
    a: "A macOS web app launcher is an app that turns the websites and web apps you use all day (Gmail, Slack, Notion, ChatGPT and the rest) into a single, fast surface you open with a keyboard shortcut, instead of hunting through browser tabs. LiquidPad is a native one. It slides a panel of your web apps in from the screen edge and adds native tools a browser can't.",
  },
  {
    q: "Is LiquidPad native or Electron?",
    a: "Native. LiquidPad is built on Apple's AppKit and WKWebView (the WebKit engine behind Safari), not Electron or Chromium. That means far less RAM and battery than Electron-based hubs, and access to native macOS behaviour like a true menu-bar slide-over and Picture-in-Picture.",
  },
  {
    q: "Can I run two accounts of the same app?",
    a: "Yes. Each app can use an isolated login session, so you can run two Gmail, two Slack, or two of any service side by side without logging in and out.",
  },
  {
    q: "How much does it cost?",
    a: "Yes. LiquidPad is free and open source under the MIT license, with every feature included and no account.",
  },
];

export default function Page() {
  const faqLd = {
    "@context": "https://schema.org",
    "@type": "FAQPage",
    mainEntity: faqs.map((f) => ({
      "@type": "Question",
      name: f.q,
      acceptedAnswer: { "@type": "Answer", text: f.a },
    })),
  };

  return (
    <>
      <Nav />
      <JsonLd data={faqLd} />
      <main className="mx-auto max-w-3xl px-5 pt-32 pb-24">
        <p className="text-sm font-semibold uppercase tracking-widest text-accent">Guide</p>
        <h1 className="mt-3 text-balance text-4xl font-semibold leading-[1.08] tracking-tightish text-ink sm:text-5xl">
          The native macOS web app launcher
        </h1>

        <p className="mt-6 text-lg leading-relaxed text-muted">
          A <strong className="text-ink">macOS web app launcher</strong> puts every web app you use
          all day (email, chat, docs, AI) one keystroke away in a single panel, instead of buried
          in browser tabs.{" "}
          <strong className="text-ink">LiquidPad</strong> is the native one. It slides a Liquid-Glass
          panel in from the screen edge on a global shortcut, keeps each app warm so it never
          reloads, isolates logins so you can run multiple accounts, and bundles native tools a
          browser-based hub can&rsquo;t offer: a terminal, SSH manager, command palette and focus
          timer. And because it uses Apple&rsquo;s WebKit rather than a bundled Chromium,
          it stays light on RAM and battery.
        </p>

        <div className="prose-liquid mt-12 space-y-8 text-[15px] leading-relaxed text-muted">
          <section className="space-y-3">
            <h2 className="text-xl font-semibold tracking-tightish text-ink">Why a launcher beats tabs</h2>
            <p>
              Tabs scatter; windows pile up; Electron apps each spin a full browser. A launcher
              gives you one home for the apps you live in. Instant to summon, instant to dismiss,
              and it never steals focus. Open apps stay resident like browser tabs, idle apps throttle,
              and the warm pool scales to your Mac&rsquo;s RAM, so it&rsquo;s built for fifty apps
              open without lag.
            </p>
          </section>

          <section className="space-y-3">
            <h2 className="text-xl font-semibold tracking-tightish text-ink">What makes LiquidPad different</h2>
            <ul className="ml-5 list-disc space-y-1.5">
              <li><strong className="text-ink">Native, not Electron:</strong> AppKit + WKWebView, no telemetry.</li>
              <li><strong className="text-ink">Isolated sessions:</strong> multiple accounts of the same service.</li>
              <li><strong className="text-ink">Built-in terminal & SSH</strong>, command palette (⌘K), boards, multi-view.</li>
              <li><strong className="text-ink">Per-app & per-tab global shortcuts:</strong> jump straight to any app.</li>
              <li><strong className="text-ink">Export / import</strong> your whole setup between Macs.</li>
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
            Compare LiquidPad to every alternative on the{" "}
            <a href="/alternatives" className="text-ink underline underline-offset-2">alternatives page</a>,
            see the head-to-heads in the{" "}
            <a href="/vs" className="text-ink underline underline-offset-2">comparison hub</a>, or{" "}
            <a href={site.download} className="text-ink underline underline-offset-2">download LiquidPad free</a>.
          </p>
        </div>
      </main>
      <Footer />
    </>
  );
}
