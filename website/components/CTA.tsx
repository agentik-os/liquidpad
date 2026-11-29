import { site } from "@/lib/site";

export function CTA() {
  return (
    <section className="mx-auto max-w-6xl px-5 py-24">
      <div className="spotlight relative overflow-hidden rounded-[40px] glass-strong px-6 py-20 text-center sm:px-12 sm:py-28">
        {/* layered glow + dot field */}
        <div className="absolute -top-32 left-1/2 h-72 w-[44rem] -translate-x-1/2 rounded-full bg-accent/20 blur-[90px]" aria-hidden />
        <div
          className="absolute inset-0 -z-10 opacity-[0.5]"
          aria-hidden
          style={{
            backgroundImage: "radial-gradient(var(--dot) 1px, transparent 1.4px)",
            backgroundSize: "26px 26px",
            WebkitMaskImage: "radial-gradient(80% 60% at 50% 40%, #000, transparent 75%)",
            maskImage: "radial-gradient(80% 60% at 50% 40%, #000, transparent 75%)",
          }}
        />

        <p className="eyebrow mb-5">Pull the web in from the edge</p>
        <h2 className="display mx-auto max-w-3xl text-balance text-5xl text-ink sm:text-[80px]">
          One keystroke
          <br />
          <span className="text-gradient">and there it is.</span>
        </h2>
        <p className="text-balance mx-auto mt-6 max-w-lg text-lg text-muted">
          Download {site.name}, set your shortcut, and never dig through twenty tabs again.
          Free and open source. No account, no limits. ~11 MB. Native to the core.
        </p>

        <div className="mt-9 flex flex-wrap items-center justify-center gap-3">
          <a href={site.download} className="btn btn-primary px-7 py-4 text-base">
            <svg width="18" height="18" viewBox="0 0 24 24" fill="currentColor"><path d="M16.5 2.1c.1 1.2-.4 2.4-1.1 3.2-.8.9-2 1.6-3.2 1.5-.1-1.2.5-2.4 1.2-3.2.8-.9 2.1-1.5 3.1-1.5Zm3.6 16c-.6 1.3-.9 1.9-1.6 3-1 1.6-2.5 3.7-4.3 3.7-1.6 0-2-1-4.2-1-2.1 0-2.6 1-4.1 1-1.8 0-3.2-1.9-4.2-3.6C-1 17-1.3 11.4 1.4 8.4 2.7 6.9 4.7 6 6.6 6c1.8 0 3 1 4.5 1 1.5 0 2.4-1 4.5-1 1.6 0 3.3.9 4.5 2.4-4 2.2-3.3 7.9.5 9.7Z" /></svg>
            Download for Mac
          </a>
          <span className="flex items-center gap-1.5 text-sm text-faint">
            <span className="kbd">⌘</span><span className="kbd">←</span> and you&rsquo;re in.
          </span>
        </div>
        <p className="mt-6 text-sm text-faint">{site.minMacOS}</p>
        <p className="mt-3 text-sm text-faint">
          Want to help? <a href="https://github.com/agentik-os/liquidpad" className="underline transition hover:text-ink">Star it or open a pull request on GitHub.</a>
        </p>
      </div>
    </section>
  );
}
