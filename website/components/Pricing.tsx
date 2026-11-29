import { site } from "@/lib/site";

const included = [
  "Unlimited web apps, workspaces and multi-view boards",
  "Native tools: terminal, SSH, focus timer, habits",
  "Per-app isolated sessions, command palette, vault, PiP",
  "Export and import your whole setup",
  "No account, no telemetry, no server",
];

export function Pricing() {
  return (
    <section id="open-source" className="mx-auto max-w-6xl px-5 py-24">
      <div className="mb-12 text-center">
        <h2 className="text-balance text-4xl font-semibold tracking-tightish text-ink sm:text-5xl">
          Free and open source.
        </h2>
        <p className="text-balance mx-auto mt-4 max-w-xl text-lg text-muted">
          Every feature, for everyone, with no sign-in. The code is MIT licensed on GitHub: read it, build it, change it.
        </p>
      </div>

      <div className="mx-auto max-w-2xl overflow-hidden rounded-3xl glass">
        {included.map((item) => (
          <div key={item} className="flex items-center gap-3 px-5 py-3 text-sm odd:bg-[color-mix(in_srgb,var(--ink)_3%,transparent)]">
            <span className="font-medium text-accent">✓</span>
            <span className="text-ink">{item}</span>
          </div>
        ))}
      </div>

      <div className="mt-10 flex flex-wrap items-center justify-center gap-3">
        <a href={site.download} className="btn btn-primary px-6 py-2.5 text-sm">Download for Mac</a>
        <a href={site.repo} className="btn px-6 py-2.5 text-sm">View on GitHub</a>
      </div>
    </section>
  );
}
