import type { Metadata } from "next";
import { notFound } from "next/navigation";
import { Nav } from "@/components/Nav";
import { Footer } from "@/components/Footer";
import { JsonLd } from "@/components/JsonLd";
import { site } from "@/lib/site";
import { competitors, competitorBySlug } from "@/lib/competitors";

export function generateStaticParams() {
  return competitors.map((c) => ({ slug: c.slug }));
}

export async function generateMetadata({
  params,
}: {
  params: Promise<{ slug: string }>;
}): Promise<Metadata> {
  const { slug } = await params;
  const c = competitorBySlug(slug);
  if (!c) return { title: `Compare · ${site.name}` };
  const title = `${site.name} vs ${c.name}: which is better in 2026?`;
  const description = `A fair, detailed comparison of ${site.name} and ${c.name}: features, pricing and who each is best for. ${c.oneLiner}`;
  return {
    title,
    description,
    alternates: { canonical: `https://${site.domain}/vs/${c.slug}` },
    openGraph: {
      title,
      description,
      url: `https://${site.domain}/vs/${c.slug}`,
      siteName: site.name,
      images: [{ url: "/icon.png", width: 512, height: 512 }],
      type: "article",
    },
    twitter: { card: "summary", title, description, images: ["/icon.png"] },
  };
}

function Cell({ v }: { v: string }) {
  if (v === "✓") return <span className="font-semibold text-accent">✓</span>;
  if (v === "✗") return <span className="text-faint">✗</span>;
  return <span className="text-[13px] text-muted">{v}</span>;
}

export default async function ComparePage({
  params,
}: {
  params: Promise<{ slug: string }>;
}) {
  const { slug } = await params;
  const c = competitorBySlug(slug);
  if (!c) notFound();

  const others = competitors.filter((x) => x.slug !== c.slug);

  const breadcrumb = {
    "@context": "https://schema.org",
    "@type": "BreadcrumbList",
    itemListElement: [
      { "@type": "ListItem", position: 1, name: "Home", item: `https://${site.domain}/` },
      { "@type": "ListItem", position: 2, name: "Compare", item: `https://${site.domain}/vs` },
      { "@type": "ListItem", position: 3, name: `LiquidPad vs ${c.name}`, item: `https://${site.domain}/vs/${c.slug}` },
    ],
  };

  return (
    <>
      <Nav />
      <JsonLd data={breadcrumb} />
      <main className="mx-auto max-w-4xl px-5 pt-32 pb-24">
        <p className="text-sm font-semibold uppercase tracking-widest text-accent">Comparison</p>
        <h1 className="mt-3 text-balance text-4xl font-semibold leading-[1.08] tracking-tightish text-ink sm:text-5xl">
          {site.name} vs {c.name}
        </h1>
        <p className="mt-5 max-w-2xl text-lg leading-relaxed text-muted">{c.intro}</p>

        <div className="mt-8 flex flex-wrap gap-3">
          <a href={site.download} className="btn btn-primary px-6 py-3 text-[15px]">Download LiquidPad free</a>
          <a href={c.url} target="_blank" rel="noopener noreferrer" className="btn btn-glass px-6 py-3 text-[15px]">
            Visit {c.name}
          </a>
        </div>

        {/* Feature checklist */}
        <section className="mt-16">
          <h2 className="text-2xl font-semibold tracking-tightish text-ink">Feature comparison</h2>
          <div className="mt-6 overflow-hidden rounded-3xl glass">
            <div className="grid grid-cols-[1.7fr_1fr_1fr] items-center border-b border-line px-5 py-3 text-sm font-semibold">
              <span className="text-ink">Feature</span>
              <span className="text-center text-accent">{site.name}</span>
              <span className="text-center text-muted">{c.name}</span>
            </div>
            {c.features.map((r) => (
              <div
                key={r.label}
                className="grid grid-cols-[1.7fr_1fr_1fr] items-center px-5 py-2.5 text-sm odd:bg-[color-mix(in_srgb,var(--ink)_3%,transparent)]"
              >
                <span className="pr-3 text-muted">{r.label}</span>
                <span className="text-center"><Cell v={r.liquidpad} /></span>
                <span className="text-center"><Cell v={r.them} /></span>
              </div>
            ))}
          </div>
        </section>

        {/* Why LiquidPad */}
        <section className="mt-16">
          <h2 className="text-2xl font-semibold tracking-tightish text-ink">
            Why people pick {site.name} over {c.name}
          </h2>
          <ul className="mt-6 grid gap-3 sm:grid-cols-2">
            {c.liquidpadWins.map((w) => (
              <li key={w} className="flex items-start gap-3 rounded-2xl glass p-4 text-[15px] text-muted">
                <svg className="mt-0.5 shrink-0 text-accent" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round"><path d="M5 12l5 5L20 6" /></svg>
                {w}
              </li>
            ))}
          </ul>
        </section>

        {/* Where the competitor shines (fair) */}
        <section className="mt-14">
          <h2 className="text-2xl font-semibold tracking-tightish text-ink">Where {c.name} shines</h2>
          <p className="mt-2 text-muted">Credit where it's due, {c.name} is a strong product. It's the better choice when:</p>
          <ul className="mt-5 grid gap-2.5">
            {c.theirStrengths.map((s) => (
              <li key={s} className="flex items-start gap-3 text-[15px] text-muted">
                <span className="mt-2 h-1.5 w-1.5 shrink-0 rounded-full bg-[color-mix(in_srgb,var(--ink)_40%,transparent)]" />
                {s}
              </li>
            ))}
          </ul>
        </section>

        {/* Pricing + verdict */}
        <section className="mt-14 grid gap-4">
          <div className="glass rounded-3xl p-7">
            <h2 className="text-lg font-semibold text-ink">Pricing</h2>
            <p className="mt-2 text-[15px] leading-relaxed text-muted">{c.pricingNote}</p>
          </div>
          <div className="glass-strong rounded-3xl p-7 ring-1 ring-accent/20">
            <h2 className="text-lg font-semibold text-ink">The verdict</h2>
            <p className="mt-2 text-[15px] leading-relaxed text-muted">{c.verdict}</p>
          </div>
        </section>

        {/* CTA */}
        <section className="mt-16 text-center">
          <h2 className="text-balance text-3xl font-semibold tracking-tightish text-ink">
            Try {site.name} free, no account needed.
          </h2>
          <p className="mx-auto mt-3 max-w-lg text-muted">
            Free and open source, with every feature included.
          </p>
          <a href={site.download} className="btn btn-primary mt-7 px-7 py-3.5 text-[15px]">Download for Mac</a>
          <p className="mt-4 text-sm text-faint">{site.minMacOS}</p>
        </section>

        {/* Other comparisons */}
        <section className="mt-20 border-t border-line pt-10">
          <h2 className="text-lg font-semibold text-ink">More comparisons</h2>
          <div className="mt-4 flex flex-wrap gap-2.5">
            {others.map((o) => (
              <a key={o.slug} href={`/vs/${o.slug}`} className="rounded-full glass px-4 py-2 text-sm text-muted transition hover:text-ink">
                {site.name} vs {o.name}
              </a>
            ))}
          </div>
        </section>
      </main>
      <Footer />
    </>
  );
}
