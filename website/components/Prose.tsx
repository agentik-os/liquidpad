import { Nav } from "@/components/Nav";
import { Footer } from "@/components/Footer";

/** A simple, on-brand wrapper for text/legal pages: nav, a titled prose column, footer. */
export function ProsePage({
  eyebrow,
  title,
  intro,
  children,
}: {
  eyebrow: string;
  title: string;
  intro?: string;
  children: React.ReactNode;
}) {
  return (
    <>
      <Nav />
      <main className="mx-auto max-w-3xl px-5 pt-32 pb-24">
        <p className="text-sm font-semibold uppercase tracking-widest text-accent">{eyebrow}</p>
        <h1 className="mt-3 text-balance text-4xl font-semibold leading-[1.08] tracking-tightish text-ink sm:text-5xl">
          {title}
        </h1>
        {intro ? <p className="mt-6 text-lg leading-relaxed text-muted">{intro}</p> : null}
        <div className="prose-liquid mt-10 space-y-6 text-[15px] leading-relaxed text-muted">
          {children}
        </div>
      </main>
      <Footer />
    </>
  );
}

/** A titled section inside a ProsePage. */
export function Section({ title, children }: { title: string; children: React.ReactNode }) {
  return (
    <section className="space-y-3">
      <h2 className="text-xl font-semibold tracking-tightish text-ink">{title}</h2>
      {children}
    </section>
  );
}
