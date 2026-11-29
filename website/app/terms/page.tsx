import type { Metadata } from "next";
import { ProsePage, Section } from "@/components/Prose";
import { site } from "@/lib/site";

const base = `https://${site.domain}`;

export const metadata: Metadata = {
  title: `Terms of Service · ${site.name}`,
  description:
    "The terms for using LiquidPad: the MIT license, acceptable use, and disclaimers.",
  alternates: { canonical: `${base}/terms` },
};

export default function TermsPage() {
  return (
    <ProsePage
      eyebrow="Legal"
      title="Terms of Service"
      intro="These terms govern your use of the LiquidPad macOS app and the liquidpad.space website. By downloading or using LiquidPad, you agree to them."
    >
      <p className="text-sm text-faint">Last updated: November 2026.</p>

      <Section title="License">
        <p>
          LiquidPad is free and open source under the{" "}
          <a href={`${site.repo}/blob/main/LICENSE`} className="text-ink underline underline-offset-2">MIT license</a>.
          You may use, copy, modify and distribute it under that license. The app is a launcher: the
          web apps you open are operated by their respective third parties under their own terms,
          which you remain responsible for following.
        </p>
      </Section>

      <Section title="Acceptable use">
        <p>
          Don&rsquo;t use LiquidPad to break the law or the terms of the services you connect to. The
          bundled terminal and SSH tools are powerful, so you are responsible for the commands you
          run and the systems you connect to.
        </p>
      </Section>

      <Section title="Disclaimer & liability">
        <p>
          LiquidPad is provided &ldquo;as is&rdquo;, without warranties of any kind. To the fullest
          extent permitted by law, Agentik OS is not liable for indirect or consequential damages
          arising from use of the app.
        </p>
      </Section>

      <Section title="Changes & contact">
        <p>
          We may update these terms as the product evolves; material changes will be reflected here
          with a new date. Questions? Email{" "}
          <a href={`mailto:${site.email}`} className="text-ink underline underline-offset-2">{site.email}</a>.
        </p>
      </Section>
    </ProsePage>
  );
}
