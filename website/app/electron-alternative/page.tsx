import type { Metadata } from "next";
import { Nav } from "@/components/Nav";
import { Footer } from "@/components/Footer";
import { JsonLd } from "@/components/JsonLd";
import { site } from "@/lib/site";

const base = `https://${site.domain}`;

export const metadata: Metadata = {
  title: "Native (non-Electron) alternative for Mac web apps | LiquidPad",
  description:
    "Tired of Electron eating RAM? LiquidPad is a native macOS alternative built on AppKit and WKWebView. It's a lighter way to run Rambox, Franz, Ferdium, Shift or Wavebox-style web-app hubs.",
  alternates: { canonical: `${base}/electron-alternative` },
  openGraph: {
    title: "Native (non-Electron) alternative | LiquidPad",
    description: "A native macOS web-app hub built on WebKit, not Chromium. Light on RAM and battery.",
    url: `${base}/electron-alternative`,
    siteName: site.name,
    type: "article",
  },
};

const faqs = [
  {
    q: "Why look for a non-Electron alternative?",
    a: "Each Electron app bundles a full copy of Chromium. Run several of them (Rambox, a chat app, a notes app) and you multiply RAM use and drain battery. A native app built on the system's own browser engine avoids that overhead entirely.",
  },
  {
    q: "What makes LiquidPad non-Electron?",
    a: "LiquidPad is written in Swift on Apple's AppKit and renders web apps with WKWebView, the same WebKit engine Safari uses. There's no bundled Chromium and no Node runtime per app, so memory and battery cost are a fraction of an Electron hub.",
  },
  {
    q: "What does it replace?",
    a: "It's a native, Mac-first alternative to Electron/Chromium web-app hubs like Rambox, Franz, Ferdium, Shift, Wavebox and WebCatalog. You also get isolated sessions, a built-in terminal and SSH, and a menu-bar slide-over.",
  },
  {
    q: "Is there a tradeoff?",
    a: "It's macOS-only (those Electron apps are cross-platform). If you live on a Mac, that's the point. You get native speed, integration and battery life instead of lowest-common-denominator portability.",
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
          A native, non-Electron alternative
        </h1>
        <p className="mt-6 text-lg leading-relaxed text-muted">
          If your Mac is hot and your fans are loud, Electron is usually why: every Electron app
          ships its own Chromium.{" "}
          <strong className="text-ink">LiquidPad</strong> is the native alternative: it runs all your
          web apps in one menu-bar panel using Apple&rsquo;s own WebKit (WKWebView) on AppKit, with no
          bundled browser engine, no Node runtime per app, and no telemetry. You get the convenience
          of a Rambox-style hub at a fraction of the RAM and battery. You also get isolated sessions, a
          built-in terminal and SSH, and a slide-over that feels like part of macOS.
        </p>
        <div className="prose-liquid mt-12 space-y-8 text-[15px] leading-relaxed text-muted">
          <section className="space-y-3">
            <h2 className="text-xl font-semibold tracking-tightish text-ink">Native vs Electron, briefly</h2>
            <ul className="ml-5 list-disc space-y-1.5">
              <li><strong className="text-ink">Electron hub:</strong> one Chromium per app, cross-platform, heavy on RAM/battery.</li>
              <li><strong className="text-ink">LiquidPad:</strong> one native app, shared WebKit, macOS-only, light and fast.</li>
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
            See the head-to-heads with{" "}
            <a href="/vs/rambox" className="text-ink underline underline-offset-2">Rambox</a>,{" "}
            <a href="/vs/franz" className="text-ink underline underline-offset-2">Franz</a> and{" "}
            <a href="/vs/ferdium" className="text-ink underline underline-offset-2">Ferdium</a>, the full{" "}
            <a href="/alternatives" className="text-ink underline underline-offset-2">alternatives list</a>, or{" "}
            <a href={site.download} className="text-ink underline underline-offset-2">download LiquidPad free</a>.
          </p>
        </div>
      </main>
      <Footer />
    </>
  );
}
