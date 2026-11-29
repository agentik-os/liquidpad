import type { MetadataRoute } from "next";
import { site } from "@/lib/site";

export const dynamic = "force-static";

// We WANT AI answer-engine + search crawlers in (this is a consumer Mac app — broad
// ingestion seeds future citations in ChatGPT / Perplexity / Google AI Overviews / Siri).
// Listed explicitly so the intent is unambiguous and future-proof.
const AI_BOTS = [
  "GPTBot", "OAI-SearchBot", "ChatGPT-User",   // OpenAI
  "ClaudeBot", "Claude-Web", "anthropic-ai",   // Anthropic
  "PerplexityBot", "Perplexity-User",          // Perplexity
  "Google-Extended", "Googlebot",              // Google AI Overviews + classic
  "Applebot", "Applebot-Extended",             // Apple Intelligence / Siri
  "Bingbot", "CCBot", "Amazonbot", "Meta-ExternalAgent", "cohere-ai",
];

export default function robots(): MetadataRoute.Robots {
  const disallow: string[] = [];
  return {
    rules: [
      { userAgent: "*", allow: "/", disallow },
      ...AI_BOTS.map((userAgent) => ({ userAgent, allow: "/", disallow })),
    ],
    sitemap: `https://${site.domain}/sitemap.xml`,
    host: `https://${site.domain}`,
  };
}
