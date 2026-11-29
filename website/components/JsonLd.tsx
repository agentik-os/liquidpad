import { site } from "@/lib/site";

/// Server component that emits a <script type="application/ld+json"> block.
/// Drop structured data into any page; pass one object or an array of objects.
export function JsonLd({ data }: { data: object | object[] }) {
  return (
    <script
      type="application/ld+json"
      // JSON-LD is trusted, generated server-side from our own data, so it is safe to inline.
      dangerouslySetInnerHTML={{ __html: JSON.stringify(data) }}
    />
  );
}

const base = `https://${site.domain}`;

/// Site-wide entity graph: the app, the publisher, and the website. No aggregateRating
/// until we have real verifiable reviews (fake ratings are a penalty + trust risk).
export const siteJsonLd: object[] = [
  {
    "@context": "https://schema.org",
    "@type": "SoftwareApplication",
    name: "LiquidPad",
    operatingSystem: "macOS 14.0",
    applicationCategory: "ProductivityApplication",
    applicationSubCategory: "Web app launcher / menu-bar browser",
    description:
      "LiquidPad is a native macOS menu-bar app that slides a Liquid-Glass panel of your web apps and built-in native tools in from the screen edge on a global shortcut. Built on AppKit and WKWebView, not Electron.",
    url: `${base}/`,
    // The .dmg file itself, the same target every download button uses.
    downloadUrl: site.download,
    softwareVersion: site.version,
    publisher: { "@type": "Organization", name: "Agentik OS", url: `${base}/` },
    featureList: [
      "Slide-over web-app panel from the screen edge via a global hotkey",
      "Native AppKit + WKWebView engine (no Electron, no Chromium)",
      "Per-app isolated sessions for multiple accounts of the same service",
      "Built-in native terminal and SSH manager",
      "Focus / pomodoro timer and a habits tracker",
      "Command palette (Cmd-K)",
      "Boards / multi-column layout and Workspace scenes",
      "Multi-view: desktop window and slide-over together; multiple windows (Cmd-N)",
      "Native Chrome-extension support (macOS 15.4+)",
      "Universal Picture-in-Picture",
      "Vault PIN lock",
      "Export / import your setup",
      "Keeps 50+ apps warm with no reloads, like a browser",
      "No telemetry",
    ],
    offers: [
      { "@type": "Offer", name: "Free", price: "0", priceCurrency: "USD" },
    ],
  },
  {
    "@context": "https://schema.org",
    "@type": "Organization",
    name: "Agentik OS",
    url: `${base}/`,
    logo: `${base}/icon.png`,
    sameAs: ["https://discord.gg/7xfkfQN9AR", "https://github.com/agentik-os/liquidpad-releases"],
  },
  {
    "@context": "https://schema.org",
    "@type": "WebSite",
    name: "LiquidPad",
    url: `${base}/`,
    potentialAction: {
      "@type": "SearchAction",
      target: { "@type": "EntryPoint", urlTemplate: `${base}/vs?q={search_term_string}` },
      "query-input": "required name=search_term_string",
    },
  },
];
