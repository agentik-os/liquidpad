import { Nav } from "@/components/Nav";
import { Footer } from "@/components/Footer";

export type ManualBlock =
  | { type: "para"; text: string }
  | { type: "subhead"; text: string }
  | { type: "tip"; text: string }
  | { type: "steps"; items: string[] }
  | { type: "list"; items: string[] };

export type ManualSection = {
  id: string;
  title: string;
  intro?: string;
  blocks: ManualBlock[];
};

function Block({ b }: { b: ManualBlock }) {
  switch (b.type) {
    case "subhead":
      return <h3 className="pt-2 text-[17px] font-semibold tracking-tightish text-ink">{b.text}</h3>;
    case "para":
      return <p className="leading-relaxed text-muted">{b.text}</p>;
    case "tip":
      return (
        <div className="rounded-2xl border border-line bg-[color-mix(in_srgb,var(--accent,#6aa8ff)_8%,transparent)] px-5 py-3.5 text-[14px] leading-relaxed text-muted">
          <span className="font-semibold text-ink">Tip · </span>
          {b.text}
        </div>
      );
    case "steps":
      return (
        <ol className="ml-1 space-y-2">
          {b.items.map((s, i) => (
            <li key={i} className="flex gap-3 leading-relaxed text-muted">
              <span className="mt-0.5 flex h-5 w-5 shrink-0 items-center justify-center rounded-full bg-[color-mix(in_srgb,var(--ink)_8%,transparent)] text-[11px] font-semibold text-ink">
                {i + 1}
              </span>
              <span>{s}</span>
            </li>
          ))}
        </ol>
      );
    case "list":
      return (
        <ul className="ml-5 list-disc space-y-1.5 leading-relaxed text-muted marker:text-faint">
          {b.items.map((s, i) => (
            <li key={i}>{s}</li>
          ))}
        </ul>
      );
  }
}

export function Manual({
  eyebrow,
  title,
  intro,
  sections,
}: {
  eyebrow: string;
  title: string;
  intro: string;
  sections: ManualSection[];
}) {
  return (
    <>
      <Nav />
      <main className="mx-auto max-w-6xl px-5 pt-32 pb-24">
        <header className="max-w-2xl">
          <p className="text-sm font-semibold uppercase tracking-widest text-accent">{eyebrow}</p>
          <h1 className="mt-3 text-balance text-4xl font-semibold leading-[1.08] tracking-tightish text-ink sm:text-5xl">
            {title}
          </h1>
          <p className="mt-6 text-lg leading-relaxed text-muted">{intro}</p>
        </header>

        <div className="mt-14 grid gap-10 lg:grid-cols-[220px_1fr]">
          {/* Sticky table of contents */}
          <nav className="top-28 hidden h-max lg:sticky lg:block">
            <p className="mb-3 text-[11px] font-semibold uppercase tracking-widest text-faint">Contents</p>
            <ul className="space-y-2 text-[14px]">
              {sections.map((s) => (
                <li key={s.id}>
                  <a href={`#${s.id}`} className="text-muted transition hover:text-ink">{s.title}</a>
                </li>
              ))}
            </ul>
          </nav>

          <div className="min-w-0 space-y-16">
            {sections.map((s) => (
              <section key={s.id} id={s.id} className="scroll-mt-28 text-[15px]">
                <h2 className="text-2xl font-semibold tracking-tightish text-ink">{s.title}</h2>
                {s.intro ? <p className="mt-2 leading-relaxed text-muted">{s.intro}</p> : null}
                <div className="mt-5 space-y-4">
                  {s.blocks.map((b, i) => (
                    <Block key={i} b={b} />
                  ))}
                </div>
              </section>
            ))}
          </div>
        </div>
      </main>
      <Footer />
    </>
  );
}
