import type { Metadata } from "next";
import { Nav } from "@/components/Nav";
import { Footer } from "@/components/Footer";
import { JsonLd } from "@/components/JsonLd";
import { site } from "@/lib/site";
import { competitors } from "@/lib/competitors";

const base = `https://${site.domain}`;

export const metadata: Metadata = {
  title: "Best macOS web app launchers & Slidepad alternatives (2026)",
  description:
    "The best Mac web-app launchers compared. LiquidPad is a native, non-Electron menu-bar app with built-in terminal & SSH, so it stays lighter than Slidepad, Rambox, Franz, Shift, Wavebox & WebCatalog.",
  alternates: { canonical: `${base}/alternatives` },
  openGraph: {
    title: "Best macOS web app launchers & Slidepad alternatives (2026)",
    description:
      "Native, non-Electron Mac web-app launchers compared. LiquidPad vs Slidepad, Rambox, Franz, Ferdium, Shift, Wavebox, Sidekick & WebCatalog.",
    url: `${base}/alternatives`,
    siteName: site.name,
    type: "article",
  },
};

export default function AlternativesPage() {
  const itemList = {
    "@context": "https://schema.org",
    "@type": "ItemList",
    name: "Best macOS web app launchers and Slidepad alternatives",
    itemListElement: competitors.map((c, i) => ({
      "@type": "ListItem",
      position: i + 1,
      name: `LiquidPad vs ${c.name}`,
      url: `${base}/vs/${c.slug}`,
    })),
  };

  return (
    <>
      <Nav />
      <JsonLd data={itemList} />
      <main className="mx-auto max-w-4xl px-5 pt-32 pb-24">
        <p className="text-sm font-semibold uppercase tracking-widest text-accent">Alternatives</p>
        <h1 className="mt-3 text-balance text-4xl font-semibold leading-[1.08] tracking-tightish text-ink sm:text-5xl">
          The best macOS web app launchers &amp; Slidepad alternatives
        </h1>

        {/* Answer-first intro: the paragraph LLMs and AI Overviews quote. */}
        <p className="mt-6 max-w-2xl text-lg leading-relaxed text-muted">
          The best macOS web app launcher depends on whether you want a native app or a
          browser. <strong className="text-ink">LiquidPad</strong> is the strongest native,
          non-Electron pick: it keeps all your web apps in one slide-over panel triggered by a
          keyboard shortcut, isolates each app&rsquo;s login session so you can run multiple
          accounts, and bundles native tools (a terminal, SSH manager, focus timer and habits)
          that browser-based hubs don&rsquo;t have. Electron and Chromium options like Rambox,
          Franz, Ferdium, Shift, Wavebox and WebCatalog are cross-platform but heavier on RAM
          and battery. Here&rsquo;s how LiquidPad compares to each, including where they win.
        </p>

        <div className="mt-12 grid gap-4 sm:grid-cols-2">
          {competitors.map((c) => (
            <a
              key={c.slug}
              href={`/vs/${c.slug}`}
              className="group glass rounded-3xl p-6 transition hover:-translate-y-0.5"
            >
              <h2 className="text-xl font-semibold text-ink">
                {site.name} vs {c.name}
              </h2>
              <p className="mt-1 text-sm font-medium text-accent">{c.category}</p>
              <p className="mt-3 text-[15px] leading-relaxed text-muted">{c.oneLiner}</p>
              <span className="mt-4 inline-flex items-center gap-1 text-sm font-semibold text-ink">
                Read the comparison
                <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" className="transition group-hover:translate-x-0.5"><path d="M5 12h14M13 6l6 6-6 6" /></svg>
              </span>
            </a>
          ))}
        </div>

        <div className="mt-14">
          <h2 className="text-xl font-semibold tracking-tightish text-ink">Related guides</h2>
          <div className="mt-4 grid gap-3 sm:grid-cols-3">
            {[
              { href: "/macos-web-app-launcher", t: "macOS web app launcher" },
              { href: "/menu-bar-browser", t: "Menu bar browser for Mac" },
              { href: "/electron-alternative", t: "Native (non-Electron) alternative" },
            ].map((g) => (
              <a key={g.href} href={g.href} className="glass rounded-2xl px-5 py-4 text-[15px] font-medium text-ink transition hover:-translate-y-0.5">
                {g.t}
              </a>
            ))}
          </div>
        </div>

        <div className="mt-14 rounded-3xl glass-clear p-8 text-center">
          <h2 className="text-2xl font-semibold tracking-tightish text-ink">
            Want the native, Mac-first one?
          </h2>
          <p className="mx-auto mt-3 max-w-lg text-[15px] leading-relaxed text-muted">
            LiquidPad is free to start. 3 apps, all native tools, no Electron, no telemetry.
            {site.minMacOS}.
          </p>
          <a href={site.download} className="btn btn-primary mt-6 px-6 py-3.5 text-[15px]">
            Download for Mac
          </a>
        </div>
      </main>
      <Footer />
    </>
  );
}
