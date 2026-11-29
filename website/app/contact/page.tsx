import type { Metadata } from "next";
import { ProsePage, Section } from "@/components/Prose";
import { JsonLd } from "@/components/JsonLd";
import { site } from "@/lib/site";

const base = `https://${site.domain}`;

export const metadata: Metadata = {
  title: `Contact · ${site.name}`,
  description:
    "Get in touch about LiquidPad: email support, report a bug on GitHub, or request a feature on the public wishlist.",
  alternates: { canonical: `${base}/contact` },
};

export default function ContactPage() {
  const contact = {
    "@context": "https://schema.org",
    "@type": "ContactPage",
    name: "Contact LiquidPad",
    url: `${base}/contact`,
    mainEntity: {
      "@type": "Organization",
      name: "Agentik OS",
      url: base,
      email: site.email,
      contactPoint: {
        "@type": "ContactPoint",
        contactType: "customer support",
        email: site.email,
        availableLanguage: ["English", "French"],
      },
    },
  };

  return (
    <ProsePage
      eyebrow="Contact"
      title="Get in touch"
      intro="A real person reads everything. Bug, question or idea: here's the fastest way to reach us."
    >
      <JsonLd data={contact} />

      <Section title="Email">
        <p>
          For support, billing, privacy requests, or anything else, email{" "}
          <a href={`mailto:${site.email}`} className="text-ink underline underline-offset-2">{site.email}</a>.
        </p>
      </Section>

      <Section title="Report a bug">
        <p>
          Found something broken? Tell us on{" "}
          <a href={site.discord} target="_blank" rel="noreferrer" className="text-ink underline underline-offset-2">
            Discord
          </a>{" "}
          or email{" "}
          <a href={`mailto:${site.email}`} className="text-ink underline underline-offset-2">{site.email}</a>.{" "}
          It&rsquo;s the quickest way to get a fix into the next release.
        </p>
      </Section>

      <Section title="Request a feature">
        <p>
          Suggest and upvote ideas on the public{" "}
          <a href="https://github.com/agentik-os/liquidpad/issues" className="text-ink underline underline-offset-2">GitHub Issues</a>. What rises
          to the top tends to ship.
        </p>
      </Section>
    </ProsePage>
  );
}
