import { site } from "@/lib/site";
import { CopyField } from "./CopyField";

export function Support() {
  return (
    <section id="support" className="mx-auto max-w-6xl px-5 py-24">
      <div className="mx-auto max-w-xl">
        <div className="glass rounded-3xl p-8 min-w-0">
          <h2 className="text-balance text-3xl font-semibold tracking-tightish text-ink">Support the project.</h2>
          <p className="mt-4 text-[15px] leading-relaxed text-muted">
            {site.name} is built by one developer. If it earns a place on your Mac, a tip keeps
            the updates coming.
          </p>
          <a
            href={site.donate.paypal}
            className="btn mt-6 w-full bg-[#0070ba] px-4 py-3 text-sm text-white shadow hover:bg-[#0079c9]"
          >
            Donate with PayPal
          </a>
          <div className="mt-4 space-y-3">
            <CopyField label="Ethereum" value={site.donate.eth} />
            <CopyField label="Bitcoin" value={site.donate.btc} />
          </div>
        </div>
      </div>
    </section>
  );
}
