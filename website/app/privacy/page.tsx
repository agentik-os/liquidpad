import type { Metadata } from "next";
import { ProsePage, Section } from "@/components/Prose";
import { site } from "@/lib/site";

const base = `https://${site.domain}`;

export const metadata: Metadata = {
  title: `Privacy Policy · ${site.name}`,
  description:
    "How LiquidPad handles your data: no telemetry, no account, no server. Everything stays on your Mac.",
  alternates: { canonical: `${base}/privacy` },
};

export default function PrivacyPage() {
  return (
    <ProsePage
      eyebrow="Legal"
      title="Privacy Policy"
      intro="LiquidPad is built privacy-first: the Mac app ships with no telemetry and no analytics. There is no account and no LiquidPad server: everything stays on your Mac."
    >
      <p className="text-sm text-faint">Last updated: November 2026.</p>

      <Section title="The app sends no telemetry">
        <p>
          The LiquidPad macOS app contains <strong className="text-ink">no analytics, no tracking,
          and no telemetry</strong>. Your browsing inside the panel, the apps you add, your terminal
          and SSH sessions, and your usage stay on your Mac. Web apps you open run in Apple&rsquo;s
          WKWebView and talk directly to those services exactly as they would in Safari. We never
          see or proxy that traffic.
        </p>
      </Section>

      <Section title="Your setup stays on your Mac">
        <p>
          Your list of apps, workspaces, boards and preferences is stored locally. To move it to
          another Mac, use Export and Import in Settings: the file goes wherever you put it, never
          through us.
        </p>
      </Section>

      <Section title="The website">
        <p>
          {site.domain} is a static site hosted on Cloudflare Pages. It sets no advertising cookies
          and has no sign-in.
        </p>
      </Section>

      <Section title="Your rights & contact">
        <p>
          For any privacy question, open an issue on GitHub or email{" "}
          <a href={`mailto:${site.email}`} className="text-ink underline underline-offset-2">{site.email}</a>.
        </p>
      </Section>
    </ProsePage>
  );
}
