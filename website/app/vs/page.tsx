import type { Metadata } from "next";
import { Nav } from "@/components/Nav";
import { Footer } from "@/components/Footer";
import { site } from "@/lib/site";
import { competitors } from "@/lib/competitors";
import { JsonLd } from "@/components/JsonLd";

export const metadata: Metadata = {
  title: `LiquidPad vs the alternatives · ${site.name}`,
  description:
    "Honest, detailed comparisons of LiquidPad with Slidepad, Rambox, Franz, Ferdium, Shift, Wavebox, Sidekick and WebCatalog. See features, pricing and who each is best for.",
  alternates: { canonical: `https://${site.domain}/vs` },
};

export default function CompareIndex() {
  return (
    <>
      <Nav />
      <JsonLd
        data={{
          "@context": "https://schema.org",
          "@type": "ItemList",
          name: "LiquidPad vs. macOS web-app launchers",
          itemListElement: competitors.map((c, i) => ({
            "@type": "ListItem",
            position: i + 1,
            name: `LiquidPad vs ${c.name}`,
            url: `https://${site.domain}/vs/${c.slug}`,
          })),
        }}
      />
      <main className="mx-auto max-w-5xl px-5 pt-32 pb-24">
        <p className="text-sm font-semibold uppercase tracking-widest text-accent">Compare</p>
        <h1 className="mt-3 text-balance text-4xl font-semibold leading-[1.08] tracking-tightish text-ink sm:text-5xl">
          How LiquidPad stacks up.
        </h1>
        <p className="mt-5 max-w-2xl text-lg leading-relaxed text-muted">
          There are great tools for wrangling your web apps. Here's an honest look at how {site.name},
          a native macOS slide-over with built-in tools, compares to each of them, including where
          they win.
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
      </main>
      <Footer />
    </>
  );
}
