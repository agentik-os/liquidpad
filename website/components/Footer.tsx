import Image from "next/image";
import { site } from "@/lib/site";
import { CopyField } from "./CopyField";

export function Footer() {
  return (
    <footer id="support" className="mx-auto max-w-6xl px-5 pb-12 pt-8">
      {/* Donate, now living only here */}
      <div className="grid gap-7 rounded-3xl glass p-7 sm:grid-cols-[1fr_1.1fr] sm:items-center sm:p-8">
        <div>
          <h3 className="text-xl font-semibold tracking-tightish text-ink">Support the project</h3>
          <p className="mt-2 max-w-sm text-[14px] leading-relaxed text-muted">
            {site.name} is built in public by one developer, in active development. Follow the
            build on <a href={site.discord} target="_blank" rel="noreferrer" className="underline transition hover:text-ink">Discord</a> and
            shape what&rsquo;s next on the <a href="https://github.com/agentik-os/liquidpad/issues" className="underline transition hover:text-ink">GitHub Issues</a>.
            If it earns a place on your Mac, a tip keeps the updates coming.
          </p>
          <a
            href={site.donate.paypal}
            target="_blank"
            rel="noreferrer"
            className="btn btn-glass mt-5 px-5 py-2.5 text-sm"
          >
            <svg width="14" height="16" viewBox="0 0 24 28" fill="currentColor" aria-hidden>
              <path d="M8.2 26.6H4.1a.7.7 0 0 1-.7-.8L7 3.2a1 1 0 0 1 1-.8h8.3c3.7 0 6.3 1 7.5 3 .6.9.8 1.9.8 3.1 0 .2 0 .4-.1.6v.6l.5.3c.4.3.8.6 1 1 .5.7.7 1.6.7 2.7 0 1.2-.3 2.5-.9 3.7a7.2 7.2 0 0 1-4 3.6c-1.2.5-2.6.7-4.2.7h-1c-.7 0-1.4.5-1.5 1.3v.2l-.9 5.4v.2c0 .3-.3.5-.6.5H8.2Z" />
            </svg>
            Donate with PayPal
          </a>
        </div>
        <div className="space-y-2.5">
          <CopyField label="Ethereum" value={site.donate.eth} />
          <CopyField label="Bitcoin" value={site.donate.btc} />
        </div>
      </div>

      <div className="mt-10 flex flex-col items-start justify-between gap-6 border-t border-line pt-8 sm:flex-row sm:items-center">
        <div className="flex items-center gap-2.5">
          <Image src="/icon.png" alt="LiquidPad" width={26} height={26} className="rounded-lg" />
          <span className="text-sm font-semibold text-ink">{site.name}</span>
          <span className="text-sm text-faint">· {site.domain}</span>
        </div>
        <nav className="flex flex-wrap items-center gap-x-6 gap-y-2 text-sm text-muted">
          <a href="/#features" className="transition hover:text-ink">Features</a>
          <a href="/#open-source" className="transition hover:text-ink">Open source</a>
          <a href="/vs" className="transition hover:text-ink">Compare</a>
          <a href="/alternatives" className="transition hover:text-ink">Alternatives</a>
          <a href="/electron-alternative" className="transition hover:text-ink">Electron alternative</a>
          <a href="/menu-bar-browser" className="transition hover:text-ink">Menu bar browser</a>
          <a href="/shortcuts" className="transition hover:text-ink">Shortcuts</a>
          <a href="/changelog" className="transition hover:text-ink">Changelog</a>
          <a href="https://github.com/agentik-os/liquidpad/issues" className="transition hover:text-ink">Issues</a>
          <a href="https://github.com/agentik-os/liquidpad" className="transition hover:text-ink">GitHub</a>
        </nav>
      </div>
      <div className="mt-6 flex flex-wrap items-center gap-x-6 gap-y-2 text-xs text-faint">
        <a href="/guide" className="transition hover:text-ink">User guide</a>
        <a href="/about" className="transition hover:text-ink">About</a>
        <a href="/privacy" className="transition hover:text-ink">Privacy</a>
        <a href="/terms" className="transition hover:text-ink">Terms</a>
        <a href="/contact" className="transition hover:text-ink">Contact</a>
        <a href={site.discord} target="_blank" rel="noreferrer" className="transition hover:text-ink">Discord</a>
      </div>
      <p className="mt-6 text-xs text-faint">
        © {new Date().getFullYear()} Agentik OS · Built with AppKit &amp; WebKit, not Electron.
      </p>
    </footer>
  );
}
