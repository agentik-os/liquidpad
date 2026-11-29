import type { Metadata } from "next";
import { Manual } from "@/components/Manual";
import { JsonLd } from "@/components/JsonLd";
import { manualSections } from "@/lib/manual";
import { site } from "@/lib/site";

const base = `https://${site.domain}`;

export const metadata: Metadata = {
  title: "LiquidPad user guide: set up workspaces, boards, shortcuts & SSH",
  description:
    "The complete LiquidPad manual: install and summon the panel, add apps with isolated sessions, build workspaces and groups, fuse apps into boards, assign global shortcuts, and use the built-in terminal & SSH.",
  alternates: { canonical: `${base}/guide` },
  openGraph: {
    title: "LiquidPad user guide",
    description: "Everything LiquidPad can do, step by step, from your first app to per-tab terminal shortcuts.",
    url: `${base}/guide`,
    siteName: site.name,
    type: "article",
  },
};

export default function GuidePage() {
  const article = {
    "@context": "https://schema.org",
    "@type": "TechArticle",
    headline: "LiquidPad user guide",
    description:
      "The complete LiquidPad manual: workspaces, groups, boards, multi-view, global shortcuts, and the built-in terminal & SSH manager.",
    url: `${base}/guide`,
    isPartOf: { "@type": "WebSite", name: site.name, url: base },
    publisher: { "@type": "Organization", name: "Agentik OS", url: base, logo: `${base}/icon.png` },
    articleSection: manualSections.map((s) => s.title),
  };
  const breadcrumb = {
    "@context": "https://schema.org",
    "@type": "BreadcrumbList",
    itemListElement: [
      { "@type": "ListItem", position: 1, name: "Home", item: `${base}/` },
      { "@type": "ListItem", position: 2, name: "User guide", item: `${base}/guide` },
    ],
  };

  return (
    <>
      <JsonLd data={article} />
      <JsonLd data={breadcrumb} />
      <Manual
        eyebrow="User guide"
        title="The complete LiquidPad manual"
        intro="Everything LiquidPad can do, step by step, from summoning the panel to per-tab terminal shortcuts. New here? Start at the top. Already set up? Jump to a section from the contents."
        sections={manualSections}
      />
    </>
  );
}
