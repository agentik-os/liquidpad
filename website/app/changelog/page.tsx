import type { Metadata } from "next";
import { Nav } from "@/components/Nav";
import { Footer } from "@/components/Footer";
import { changelog } from "@/lib/changelog";
import { site } from "@/lib/site";

export const metadata: Metadata = {
  title: `Changelog · ${site.name}`,
  description: "Every LiquidPad update, with what changed in each version.",
  alternates: { canonical: `https://${site.domain}/changelog` },
};

export default function ChangelogPage() {
  return (
    <main className="relative">
      <Nav />
      <section className="mx-auto max-w-3xl px-5 py-20 sm:py-24">
        <header className="mb-14 max-w-2xl">
          <p className="mb-3 text-sm font-medium text-accent">v{site.version} · the latest</p>
          <h1 className="text-balance text-4xl font-semibold tracking-tightish text-ink sm:text-5xl">
            Changelog
          </h1>
          <p className="mt-4 text-lg text-muted">
            Everything we&rsquo;ve shipped, newest first. LiquidPad updates itself silently
            in the background, so you always have the latest.
          </p>
        </header>

        <ol className="relative space-y-10 border-l border-line pl-6 sm:pl-8">
          {changelog.map((e) => (
            <li key={e.v} className="relative">
              {/* version dot on the timeline */}
              <span
                aria-hidden
                className="absolute -left-[31px] top-1.5 grid h-3.5 w-3.5 place-items-center rounded-full bg-accent ring-4 ring-[var(--bg)] sm:-left-[39px]"
              />
              <div className="flex items-baseline gap-3">
                <span className="inline-flex items-center rounded-full bg-accent/10 px-2.5 py-0.5 text-sm font-semibold text-accent">
                  v{e.v}
                </span>
                <h2 className="text-lg font-semibold text-ink">{e.title}</h2>
              </div>
              {e.points && e.points.length > 0 && (
                <ul className="mt-3 space-y-1.5">
                  {e.points.map((p, i) => (
                    <li key={i} className="flex gap-2.5 text-[15px] leading-relaxed text-muted">
                      <span aria-hidden className="mt-2 h-1.5 w-1.5 shrink-0 rounded-full bg-accent/40" />
                      <span>{p}</span>
                    </li>
                  ))}
                </ul>
              )}
            </li>
          ))}
        </ol>
      </section>
      <Footer />
    </main>
  );
}
