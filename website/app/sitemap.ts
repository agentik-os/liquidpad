import type { MetadataRoute } from "next";
import { site } from "@/lib/site";
import { competitors } from "@/lib/competitors";

export const dynamic = "force-static";

export default function sitemap(): MetadataRoute.Sitemap {
  const base = `https://${site.domain}`;
  const now = new Date();
  const staticPaths = ["", "/vs", "/alternatives", "/guide", "/shortcuts", "/changelog"];
  // Keyword guide pages (high-intent foundational queries).
  const guidePaths = ["/macos-web-app-launcher", "/menu-bar-browser", "/electron-alternative"];
  // Company / legal pages.
  const legalPaths = ["/about", "/contact", "/privacy", "/terms"];
  const vsPaths = competitors.map((c) => `/vs/${c.slug}`);
  return [...staticPaths, ...guidePaths, ...legalPaths, ...vsPaths].map((path) => ({
    url: `${base}${path}`,
    lastModified: now,
    changeFrequency: path.startsWith("/vs") ? "monthly" : legalPaths.includes(path) ? "yearly" : "weekly",
    priority:
      path === "" ? 1
        : path === "/alternatives" || path === "/guide" ? 0.9
        : guidePaths.includes(path) ? 0.85
        : path.startsWith("/vs/") ? 0.8
        : legalPaths.includes(path) ? 0.3
        : 0.6,
  }));
}
