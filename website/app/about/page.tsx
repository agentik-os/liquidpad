import type { Metadata } from "next";
import { ProsePage, Section } from "@/components/Prose";
import { JsonLd } from "@/components/JsonLd";
import { site } from "@/lib/site";

const base = `https://${site.domain}`;

export const metadata: Metadata = {
  title: `About · ${site.name}`,
  description:
    "LiquidPad is a native macOS web-app launcher built by Agentik OS on AppKit and WebKit, not Electron. The story, the philosophy, and who's behind it.",
  alternates: { canonical: `${base}/about` },
  openGraph: {
    title: `About LiquidPad`,
    description: "A native, Mac-first home for the web apps you live in. Built on AppKit and WebKit, not Electron.",
    url: `${base}/about`,
    siteName: site.name,
    type: "article",
  },
};

export default function AboutPage() {
  const org = {
    "@context": "https://schema.org",
    "@type": "Organization",
    name: "Agentik OS",
    url: base,
    logo: `${base}/icon.png`,
    description:
      "Maker of LiquidPad, a native macOS menu-bar web-app launcher built on AppKit and WKWebView (not Electron).",
    sameAs: ["https://discord.gg/7xfkfQN9AR"],
  };

  return (
    <ProsePage
      eyebrow="About"
      title="A native home for the web apps you live in"
      intro="LiquidPad is a macOS menu-bar app that slides a Liquid-Glass panel of your web apps and built-in native tools in from the screen edge on a global keyboard shortcut. It's built on Apple's own AppKit and WebKit (not Electron, not Chromium), so it stays light on RAM and battery."
    >
      <JsonLd data={org} />

      <Section title="Why it exists">
        <p>
          Most people run their work life across a dozen browser tabs and a handful of heavy
          Electron apps. Each one is a full Chromium copy eating RAM and battery. LiquidPad collapses
          that into one fast, glanceable panel that&rsquo;s a keystroke away and never steals focus.
          And because it&rsquo;s native, it can do things a browser tab can&rsquo;t: per-app isolated
          login sessions for running multiple accounts of the same service, a built-in terminal and
          SSH manager, a command palette, boards, Picture-in-Picture for anything, and more.
        </p>
      </Section>

      <Section title="Native, not Electron">
        <p>
          The whole point is restraint. LiquidPad uses <strong className="text-ink">WKWebView</strong>,
          the same WebKit engine Safari uses, wrapped in <strong className="text-ink">AppKit</strong>.
          There&rsquo;s no bundled browser engine per app, no telemetry, and no background Chromium
          fleet. Open apps stay warm like browser tabs; idle ones throttle. It&rsquo;s built for fifty
          apps open without lag, on a Mac, the Mac way.
        </p>
      </Section>

      <Section title="Who builds it">
        <p>
          LiquidPad is made by <strong className="text-ink">Agentik OS</strong>, a small independent
          studio. It&rsquo;s a focused, opinionated product shipped continuously. See the{" "}
          <a href="/changelog" className="text-ink underline underline-offset-2">changelog</a> for the
          near-daily pace of updates. There is no investor pressure to harvest your data; the app is
          free and open source, supported by the occasional tip.
        </p>
      </Section>

      <Section title="Get in touch">
        <p>
          Questions, ideas, or feedback? See the{" "}
          <a href="/contact" className="text-ink underline underline-offset-2">contact page</a>, suggest
          and upvote features on the{" "}
          <a href="https://github.com/agentik-os/liquidpad/issues" className="text-ink underline underline-offset-2">GitHub Issues</a>, or just{" "}
          <a href={site.download} className="text-ink underline underline-offset-2">download LiquidPad</a>{" "}
          and try it. It's free and open source.
        </p>
      </Section>
    </ProsePage>
  );
}
