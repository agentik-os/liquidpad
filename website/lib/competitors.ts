// SEO comparison data: LiquidPad vs each competitor. Researched and kept fair:
// competitor strengths are stated honestly; LiquidPad's wins are genuine
// differentiators (native macOS, slide-from-edge, native tools, one-time price).

export type CompareRow = { label: string; liquidpad: string; them: string };

export type Competitor = {
 slug: string;
 name: string;
 url: string;
 category: string;
 oneLiner: string;
 intro: string;
 theirStrengths: string[];
 liquidpadWins: string[];
 features: CompareRow[];
 pricingNote: string;
 verdict: string;
};

export const competitors: Competitor[] = [
 {
 slug: "slidepad",
 name: "Slidepad",
 url: "https://slidepad.app/",
 category: "Slide-over web-app browser for Mac",
 oneLiner:
 "Slidepad is a native macOS slide-over browser that brings iPad-style multitasking to the Mac, keeping web apps a hover or shortcut away from any screen edge.",
 intro:
 "Slidepad is a well-loved, lightweight Mac utility that pioneered the slide-from-the-edge web-app workflow, and for simple quick-access browsing it does the job cleanly. LiquidPad is a newer, more ambitious take on the same idea, adding native productivity tools, isolated multi-account sessions, and a modern Liquid Glass interface on top of the core slide-over panel. Both are genuinely native (no Electron); the difference is how much each app does once the panel is open.",
 theirStrengths: [
 "Mature and proven: a long-established app with a polished, focused slide-over experience and an inexpensive one-time license.",
 "Hover-to-reveal activation from either screen edge, plus configurable keyboard shortcuts and trigger edges.",
 "No limit on the number of web apps you can add, even on the paid license.",
 "Available through Setapp, so existing Setapp subscribers can use it at no extra cost.",
 ],
 liquidpadWins: [
 "Per-app isolated sessions with separate cookie stores, so you can run multiple accounts of the same service (two Gmail or Slack logins) side by side.",
 "Built-in native tools Slidepad doesn't have: terminal, SSH manager, focus/pomodoro timer, and habits.",
 "Power-user navigation: Command palette (⌘K), Boards / multi-column view, and Workspace scenes for switching whole setups at once.",
 "Cloud sync of your entire setup across Macs (Pro), so a new machine is configured in seconds.",
 "Modern macOS Liquid Glass design, a 500+ app catalog, notification badges, Universal Picture-in-Picture, and a Vault to lock apps behind a PIN.",
 "Free tier to start (3 apps, 1 board) plus a 14-day trial, with an optional AI omnibar and a no-telemetry policy.",
 ],
 features: [
 { label: "Multiple workspaces (⌘1-9 switch)", liquidpad: "✓ (Pro)", them: "✗" },
 { label: "Native (no Electron)", liquidpad: "✓", them: "✓" },
 { label: "Slide-over panel from screen edge", liquidpad: "✓", them: "✓" },
 { label: "Picture-in-Picture", liquidpad: "✓ (Universal)", them: "✓" },
 { label: "Per-app isolated multi-account sessions", liquidpad: "✓", them: "Limited" },
 { label: "Command palette (⌘K)", liquidpad: "✓", them: "✗" },
 { label: "Boards / multi-column layout", liquidpad: "✓", them: "✗" },
 { label: "Native terminal + SSH manager", liquidpad: "✓", them: "✗" },
 { label: "Focus / pomodoro / habits", liquidpad: "✓", them: "✗" },
 { label: "Cloud sync across Macs", liquidpad: "✓ (Pro)", them: "✗" },
 { label: "Lock apps behind PIN (Vault)", liquidpad: "✓", them: "✗" },
 { label: "Free tier", liquidpad: "✓ (3 apps, 1 board)", them: "Trial, then paid" },
 { label: "Platforms", liquidpad: "macOS", them: "macOS" },
 ],
 pricingNote:
 "Slidepad is cheaper for the bare slide-over feature, with a low one-time license (or bundled in Setapp); LiquidPad starts free, with Pro at $4.99/mo or $47.88/yr for its much larger native tool set and cloud sync.",
 verdict:
 "Choose Slidepad if you want the cheapest, simplest way to slide a couple of web apps in from the edge and nothing more. Choose LiquidPad if you want that same slide-over convenience plus isolated multi-account sessions, native terminal/SSH and productivity tools, boards, a command palette, and cloud sync in one modern Liquid Glass app.",
 },
 {
 slug: "rambox",
 name: "Rambox",
 url: "https://rambox.app",
 category: "Cross-platform all-in-one messenger & workspace organizer",
 oneLiner:
 "An Electron desktop hub that combines 700+ web apps and messengers into one window across Windows, macOS, and Linux.",
 intro:
 "Rambox is a cross-platform workspace organizer that bundles 700+ preconfigured web apps and messaging services into a single Electron desktop window, with workspaces, multi-account login, notifications, and focus/hibernation tools. It runs the same on Windows, macOS, and Linux. LiquidPad takes a different approach: a native macOS menu-bar app on AppKit and WKWebView (not Electron) that slides a Liquid-Glass panel in from the screen edge on a global shortcut, pairs your web apps with native macOS tools. If you live across multiple operating systems, Rambox's breadth fits. If you want a fast, native, macOS-first experience, LiquidPad is built for that.",
 theirStrengths: [
 "True cross-platform: runs on Windows, macOS, and Linux with synced settings.",
 "Large catalog of 700+ preconfigured apps and services.",
 "Free Basic tier with unlimited apps and up to 2 instances per app.",
 "Mature product with workspaces, multi-login, and custom apps.",
 "Team plan with SAML/Active Directory, centralized billing, and custom branding.",
 ],
 liquidpadWins: [
 "Native macOS app on AppKit + WKWebView instead of Electron, for a lighter, faster, more native feel.",
 "Slide-from-edge Liquid-Glass panel triggered by a global shortcut, designed for the modern macOS look.",
 "Built-in native tools: terminal, SSH manager, focus/pomodoro, and habits.",
 "Per-app isolated sessions plus Boards/multi-view, Command palette (⌘K), Workspace scenes, and Universal PiP.",
 "Vault PIN lock, notification badges, and an AI omnibar.",
 "Native macOS tools, per-app isolated sessions, and no telemetry.",
 "No telemetry.",
 ],
 features: [
 { label: "Multiple workspaces (⌘1-9 switch)", liquidpad: "✓ (Pro)", them: "✓" },
 { label: "Platforms", liquidpad: "macOS only", them: "Windows, macOS, Linux" },
 { label: "Engine", liquidpad: "Native AppKit + WKWebView", them: "Electron" },
 { label: "Slide-from-edge panel on global shortcut", liquidpad: "✓", them: "✗" },
 { label: "App catalog", liquidpad: "500+ apps", them: "700+ apps" },
 { label: "Per-app isolated sessions / multi-account", liquidpad: "✓", them: "✓ (Pro)" },
 { label: "Workspaces / boards / multi-view", liquidpad: "✓", them: "✓ (Pro)" },
 { label: "Command palette (⌘K)", liquidpad: "✓", them: "✗" },
 { label: "Native tools (terminal, SSH, pomodoro, habits)", liquidpad: "✓", them: "✗" },
 { label: "Universal Picture-in-Picture", liquidpad: "✓", them: "✗" },
 { label: "App lock / privacy", liquidpad: "✓ (Vault PIN)", them: "✓ (password lock)" },
 { label: "Cloud sync across devices", liquidpad: "✓ (Pro)", them: "✓" },
 ],
 pricingNote:
 "Rambox offers a free Basic plan, Pro at $7/mo or $70/yr, and Teams at $14/user/mo, with no lifetime license currently listed. LiquidPad is free for 3 apps and 1 board, with Pro at $4.99/mo or $47.88/yr, and a 14-day trial. LiquidPad's Pro is cheaper.",
 verdict:
 "Choose Rambox if you need one consistent workspace across Windows, macOS, and Linux with the widest app catalog and team controls. Choose LiquidPad if you're on macOS and want a native, non-Electron app with a slide-from-edge panel, built-in native tools, per-app isolated sessions, no telemetry, and.",
 },
 {
 slug: "franz",
 name: "Franz",
 url: "https://meetfranz.com",
 category: "Cross-platform messaging aggregator (Electron)",
 oneLiner:
 "An Electron app that bundles WhatsApp, Slack, Telegram and 75+ other chat and email services into one tabbed window.",
 intro:
 "Franz is a mature, open-source (Apache 2.0) messaging aggregator that runs on macOS, Windows and Linux. It corrals 75+ chat and email services into a single Electron window with multi-account support, split view, workspaces and an optional AI assistant. LiquidPad takes a different approach: a native macOS-only menu-bar app built on AppKit and WKWebView (not Electron) that slides a Liquid-Glass panel in from the screen edge on a global shortcut, and pairs a 500+ app web catalog with native productivity tools. Franz is the better fit if you live across multiple operating systems and mainly want a chat hub; LiquidPad is for Mac users who want a fast, native launcher for any web app plus built-in developer and focus tools.",
 theirStrengths: [
 "Truly cross-platform: macOS, Windows and Linux.",
 "Open source under Apache 2.0.",
 "Purpose-built for messaging with 75+ supported chat/email services.",
 "Multiple accounts per service and split-view for two services side by side.",
 "Built-in AI assistant with local model, bring-your-own key, or EU-hosted cloud options.",
 "Generous free tier, native tools, and no telemetry.",
 ],
 liquidpadWins: [
 "Native macOS app on AppKit + WKWebView instead of an Electron/Chromium shell.",
 "Slides a Liquid-Glass panel in from the screen edge on a global shortcut for instant glance-and-dismiss access.",
 "Works with any web app via a 500+ app catalog, not only messaging services.",
 "Per-app isolated sessions for running multiple accounts of the same service.",
 "Built-in native tools: terminal, SSH manager, focus/pomodoro, and habits.",
 "Boards / multi-view, Workspace scenes, Command palette (⌘K), Universal PiP and an AI omnibar.",
 "Native macOS tools, per-app isolated sessions, and no telemetry.",
 ],
 features: [
 { label: "Multiple workspaces (⌘1-9 switch)", liquidpad: "✓ (Pro)", them: "✓" },
 { label: "Platform", liquidpad: "macOS only (native)", them: "macOS, Windows, Linux" },
 { label: "Engine", liquidpad: "Native AppKit + WKWebView", them: "Electron / Chromium" },
 { label: "Slide-from-edge panel + global shortcut", liquidpad: "✓", them: "✗" },
 { label: "App catalog scope", liquidpad: "500+ apps (any web app)", them: "75+ messaging services" },
 { label: "Isolated multi-account sessions", liquidpad: "✓", them: "✓" },
 { label: "Split / multi-view", liquidpad: "✓ (Boards)", them: "✓ (split view)" },
 { label: "Command palette (⌘K)", liquidpad: "✓", them: "✗" },
 { label: "Native terminal / SSH", liquidpad: "✓", them: "✗" },
 { label: "Focus / pomodoro / habits", liquidpad: "✓", them: "Tasks only" },
 { label: "AI assistant", liquidpad: "✓ (AI omnibar)", them: "✓" },
 { label: "Cloud sync across devices", liquidpad: "✓ (Pro)", them: "✓" },
 { label: "Open source", liquidpad: "✗", them: "✓ (Apache 2.0)" },
 ],
 pricingNote:
 "Franz: free Starter (3 services); Pro around €5/mo or €60/yr; a Pro Cloud tier; and a Lifetime around €149+. LiquidPad: free (3 apps, 1 board); Pro $4.99/mo or $47.88/yr; 14-day trial.",
 verdict:
 "Choose Franz if you need a cross-platform, open-source hub focused on consolidating many chat and email services. Choose LiquidPad if you're on macOS and want a fast, native, Liquid-Glass app that slides in from the edge on a shortcut, works with any web app, bundles native developer and focus tools, and offers a cheaper one-time license with no telemetry.",
 },
 {
 slug: "ferdium",
 name: "Ferdium",
 url: "https://ferdium.org",
 category: "All-in-one messaging aggregator (open source)",
 oneLiner:
 "Free, open-source, cross-platform Electron app that bundles 100+ messaging and web services into one desktop window.",
 intro:
 "Ferdium is a community-driven, open-source messaging aggregator (a fork of Ferdi, which forked Franz) built on Electron under Apache 2.0. It runs on Windows, macOS, and Linux, letting you pile Slack, WhatsApp, Telegram, Discord, Teams and hundreds of other services into a single window organized by Workspaces, with built-in Todos, service hibernation, and a self-hostable sync server. It is genuinely free. LiquidPad takes a different shape: a native macOS-only menu-bar app built on AppKit and WKWebView (not Electron) that slides a Liquid-Glass panel in from the screen edge on a global shortcut, pairing the multi-account web-app idea with native productivity tools and Apple-platform polish.",
 theirStrengths: [
 "Completely free and open-source (Apache 2.0), no subscription ever.",
 "Truly cross-platform: Windows, macOS, and Linux.",
 "Self-hostable sync server for full control over your data.",
 "100+ community-maintained service recipes, plus any custom website.",
 "Privacy-respecting: works without an account, data stays local unless you enable sync.",
 "Workspaces, built-in Todos, and service hibernation.",
 ],
 liquidpadWins: [
 "Native macOS app on AppKit + WKWebView instead of Electron, lighter and more system-integrated.",
 "Slides a Liquid-Glass panel in from the screen edge on a global shortcut for instant access.",
 "Native macOS Liquid Glass design rather than a generic web-tech UI.",
 "Built-in native tools: terminal, SSH manager, focus/pomodoro, and habits.",
 "Boards / multi-view, a ⌘K command palette, Workspace scenes, and Universal Picture-in-Picture.",
 "Vault PIN lock, AI omnibar, notification badges, and per-app fully isolated sessions.",
 "Cloud sync across Macs on Pro, with a curated 500+ app catalog.",
 ],
 features: [
 { label: "Multiple workspaces (⌘1-9 switch)", liquidpad: "✓ (Pro)", them: "✓" },
 { label: "Platforms", liquidpad: "macOS only", them: "Windows, macOS, Linux" },
 { label: "Architecture", liquidpad: "Native AppKit + WKWebView", them: "Electron" },
 { label: "Slide-from-edge panel on global shortcut", liquidpad: "✓", them: "✗" },
 { label: "Native macOS Liquid Glass design", liquidpad: "✓", them: "✗" },
 { label: "Isolated multi-account sessions", liquidpad: "✓ per-app", them: "✓" },
 { label: "Workspaces / multi-view", liquidpad: "✓ (Boards + scenes)", them: "✓ (Workspaces)" },
 { label: "Command palette (⌘K)", liquidpad: "✓", them: "✗" },
 { label: "Native tools (terminal, SSH, pomodoro, habits)", liquidpad: "✓", them: "✗" },
 { label: "Universal Picture-in-Picture", liquidpad: "✓", them: "✗" },
 { label: "App lock / PIN", liquidpad: "✓ (Vault PIN)", them: "✓ (password lock)" },
 { label: "Self-hostable / open source", liquidpad: "✗", them: "✓ (Apache 2.0)" },
 { label: "Price", liquidpad: "Free tier; Pro $4.99/mo", them: "Free" },
 ],
 pricingNote:
 "Ferdium is 100% free and open-source, and you can self-host its sync server at no cost. LiquidPad is freemium: free (3 apps, 1 board), Pro at $4.99/mo or $47.88/yr, with a 14-day trial. If price and open-source freedom are your priorities, Ferdium wins on cost.",
 verdict:
 "Choose Ferdium if you want a free, open-source, cross-platform aggregator that runs everywhere, can be self-hosted, and keeps your data under your control. Choose LiquidPad if you're on macOS and want a native, non-Electron app with a Liquid-Glass panel that slides in on a shortcut, plus built-in native tools and tight Apple-platform polish. Ferdium optimizes for openness and reach; LiquidPad for native macOS speed, design, and an all-in-one workspace.",
 },
 {
 slug: "shift",
 name: "Shift",
 url: "https://shift.com",
 category: "Cross-platform browser & workspace for email, apps and workflows",
 oneLiner:
 "A Chromium-based desktop workstation that bundles multiple email accounts, web apps and extensions into organized Spaces.",
 intro:
 "Shift (by Redbrick) is a cross-platform desktop app for people who juggle many email accounts and web apps. It loads Gmail, Outlook, Slack, Trello, WhatsApp and hundreds of other services inside a Chromium browser shell, organized into Spaces, so you can switch accounts without constant sign-ins. It runs on macOS and Windows and syncs across machines. LiquidPad takes a different approach: a native macOS menu-bar app built on AppKit and WKWebView (not Chromium) that slides a Liquid Glass panel in from the screen edge on a global shortcut, pairing your web apps with native macOS tools. Shift is the heavier all-day workstation; LiquidPad is the fast, native, glanceable Mac companion.",
 theirStrengths: [
 "Cross-platform: runs on both macOS and Windows, with setup syncing across devices.",
 "Mature, established product with a large user base.",
 "Deep multi-account email focus: switch between many Gmail/Outlook inboxes without re-login.",
 "Spaces group apps, tabs, bookmarks and Chrome extensions per project or team.",
 "Chrome extension support inside the workspace.",
 "Shift AI built into the address bar, plus a Teams plan with a shared dashboard.",
 ],
 liquidpadWins: [
 "Truly native macOS app on AppKit + WKWebView, not an Electron/Chromium wrapper, lighter and more energy-efficient.",
 "Slides a Liquid Glass panel in from the screen edge on a global shortcut for instant glance-and-go access.",
 "Built-in native tools: terminal, SSH manager, focus/pomodoro, and habits.",
 "Per-app isolated sessions for running multiple accounts of the same service.",
 "Command palette (⌘K), Boards/multi-view, Workspace scenes, and Universal Picture-in-Picture.",
 "Vault PIN lock, notification badges, and an AI omnibar.",
 "Native macOS tools, per-app isolated sessions, and no telemetry.",
 ],
 features: [
 { label: "Multiple workspaces (⌘1-9 switch)", liquidpad: "✓ (Pro)", them: "✓ (Spaces)" },
 { label: "Native macOS app (not Chromium)", liquidpad: "✓ AppKit + WKWebView", them: "✗ Chromium-based" },
 { label: "Platforms", liquidpad: "macOS only", them: "macOS + Windows" },
 { label: "Slide-from-edge panel on global shortcut", liquidpad: "✓", them: "✗" },
 { label: "Multiple accounts / isolated sessions", liquidpad: "✓ per-app", them: "✓ multi-account" },
 { label: "Workspaces / Spaces grouping", liquidpad: "✓ (Boards + scenes)", them: "✓ (Spaces)" },
 { label: "Command palette (⌘K)", liquidpad: "✓", them: "✗" },
 { label: "Built-in AI", liquidpad: "✓ (AI omnibar)", them: "✓ (Shift AI)" },
 { label: "Native tools (terminal, SSH, pomodoro, habits)", liquidpad: "✓", them: "✗" },
 { label: "Universal Picture-in-Picture", liquidpad: "✓", them: "✗" },
 { label: "Chrome extension support", liquidpad: "✗", them: "✓" },
 { label: "Cross-device sync", liquidpad: "✓ across Macs (Pro)", them: "✓ Mac + Windows" },
 ],
 pricingNote:
 "Shift offers a limited free plan and an Advanced plan around $149-$199/year (subscription-only, can get pricey). LiquidPad is free for 3 apps and 1 board, with Pro at $4.99/mo or $47.88/yr and a 14-day trial, so recurring cost can be far lower.",
 verdict:
 "Choose Shift if you need a cross-platform (Mac + Windows) all-day workstation built around many email accounts, Chrome extensions and team Spaces, and don't mind a Chromium app on a subscription. Choose LiquidPad if you're on macOS and want a fast, native, energy-efficient Liquid Glass panel that slides in on a shortcut, bundles native tools alongside your web apps, isolates accounts.",
 },
 {
 slug: "wavebox",
 name: "Wavebox",
 url: "https://wavebox.io",
 category: "Chromium-based productivity browser for web apps",
 oneLiner:
 "A full Chromium browser that organizes all your web apps into spaces and groups, with deep integrations, split-screen, and built-in AI.",
 intro:
 "Wavebox is a feature-rich Chromium-fork browser built to run your work web apps as first-class, app-centric tiles rather than loose tabs. It's genuinely powerful, with multi-account profiles, 2,500+ app 'boosts', split-screen, focus mode, dashboards and an AI assistant, and it runs on macOS, Windows and Linux. The trade-off is that it's a complete browser engine: heavier on memory and a bigger context switch than a panel that slides over your current work, and it's subscription-only. LiquidPad takes the opposite bet: a lightweight native macOS menu-bar panel on AppKit + WKWebView (no Chromium) that slides in on a global shortcut, isolates each app's session, and bundles native macOS tools.",
 theirStrengths: [
 "Mature, deep product with a catalog of 2,500+ app 'boosts'.",
 "Full Chromium engine means complete Chrome Web Store extension support and high web-app compatibility.",
 "Cross-platform: runs on macOS, Windows and Linux.",
 "App/space/group model that scales to very large numbers of apps and accounts.",
 "Strong notification handling, focus mode, and split-screen across apps/tabs.",
 "Cloud profile sync, dashboards, a built-in AI assistant, and a Team plan.",
 ],
 liquidpadWins: [
 "Native macOS app on AppKit + WKWebView, not a Chromium/Electron browser, so it's lighter on RAM and battery.",
 "Slides a Liquid-Glass panel in from the screen edge on a global shortcut instead of being a full standalone browser window.",
 "True Liquid Glass design that feels native to modern macOS.",
 "Bundled native tools Wavebox doesn't have: terminal, SSH manager, focus/pomodoro, and habits.",
 "Native macOS tools, per-app isolated sessions, and no telemetry.",
 "Vault PIN lock, Universal Picture-in-Picture, and an AI omnibar / Command palette (⌘K).",
 "Cheaper paid tier: Pro at $4.99/mo or $47.88/yr.",
 ],
 features: [
 { label: "Multiple workspaces (⌘1-9 switch)", liquidpad: "✓ (Pro)", them: "✓ (spaces)" },
 { label: "Platforms", liquidpad: "macOS only", them: "macOS, Windows, Linux" },
 { label: "Engine / footprint", liquidpad: "Native AppKit + WKWebView (light)", them: "Full Chromium fork (heavier)" },
 { label: "Access pattern", liquidpad: "Slide-from-edge panel", them: "Standalone browser window" },
 { label: "Per-app isolated sessions / multi-account", liquidpad: "✓", them: "✓ (profiles)" },
 { label: "Multi-view / split screen", liquidpad: "✓ (Boards)", them: "✓ (Split-screen)" },
 { label: "Notification badges", liquidpad: "✓", them: "✓" },
 { label: "Browser extensions (Chrome Web Store)", liquidpad: "✗", them: "✓" },
 { label: "Built-in AI", liquidpad: "✓ (AI omnibar)", them: "✓ (Brainbox)" },
 { label: "Native terminal / SSH", liquidpad: "✓", them: "✗" },
 { label: "Focus / pomodoro / habits", liquidpad: "✓", them: "Focus mode only" },
 { label: "Cloud sync across devices", liquidpad: "✓ (Pro)", them: "✓ (Pro)" },
 ],
 pricingNote:
 "Wavebox is subscription-only with no lifetime option: a limited free tier, Pro at roughly $8/mo billed annually, and a Teams plan, with a 7-day trial. LiquidPad is free for 3 apps and 1 board, with Pro at $4.99/mo or $47.88/yr, and a 14-day trial.",
 verdict:
 "Wavebox is the right pick if you want a full cross-platform browser dedicated to your web apps, with the broadest integration catalog, Chrome extensions, and team features, and you don't mind a heavier Chromium footprint and an ongoing subscription. LiquidPad is for Mac users who want their web apps one shortcut away in a fast, native, Liquid-Glass panel that slides over whatever they're doing, plus native tools, no telemetry, and a one-time purchase option. Wavebox replaces your browser; LiquidPad augments your Mac.",
 },
 {
 slug: "sidekick",
 name: "Sidekick",
 url: "https://www.meetsidekick.com",
 category: "Chromium productivity browser",
 oneLiner:
 "A full Chromium browser with a sidebar of web apps, sessions, and split view, designed to replace Chrome.",
 intro:
 "Sidekick was a Chromium-based productivity browser built around an app sidebar, session manager, split view, and an AI assistant, aiming to replace Chrome as your main browser on macOS, Windows, and Linux with full Chrome-extension support. In July 2025 Sidekick was acquired by Perplexity and the standalone browser was sunset (its site now redirects to Perplexity's Comet). LiquidPad takes the opposite approach: instead of replacing your browser, it's a lightweight native macOS menu-bar companion that slides a Liquid-Glass panel in from the screen edge on a global shortcut, so you keep Chrome, Safari, or Arc and call up your apps and native tools on top of them.",
 theirStrengths: [
 "Full standalone browser that replaced Chrome entirely.",
 "Cross-platform: macOS, Windows, and Linux.",
 "Built on Chromium with full Chrome-extension compatibility.",
 "App sidebar, session manager, and split view for multitasking.",
 "Built-in ad and tracker blocker plus an AI tab suspender for memory.",
 "Team plans with shared apps, roles, and a built-in VPN.",
 ],
 liquidpadWins: [
 "A companion, not a replacement: keep your existing browser and OS habits.",
 "Native macOS app (AppKit + WKWebView), not a heavy second Chromium engine.",
 "Slide-from-edge Liquid-Glass panel on a global shortcut for instant access.",
 "Native tools Sidekick never had: terminal, SSH manager, focus/pomodoro, and habits.",
 "Per-app isolated sessions, Boards, Command palette (⌘K), Workspace scenes, Universal PiP, Vault PIN, AI omnibar.",
 "Native macOS tools, per-app isolated sessions, and no telemetry.",
 "Actively maintained, where Sidekick was sunset after its 2025 Perplexity acquisition.",
 ],
 features: [
 { label: "Multiple workspaces (⌘1-9 switch)", liquidpad: "✓ (Pro)", them: "✓ (Pro)" },
 { label: "Replaces your browser", liquidpad: "No (companion)", them: "Yes (full browser)" },
 { label: "Platforms", liquidpad: "macOS only", them: "macOS, Windows, Linux" },
 { label: "Engine / architecture", liquidpad: "Native AppKit + WKWebView", them: "Full Chromium" },
 { label: "Slide-from-edge panel on global shortcut", liquidpad: "✓", them: "✗" },
 { label: "Liquid Glass native design", liquidpad: "✓", them: "✗" },
 { label: "Per-app isolated sessions (multi-account)", liquidpad: "✓", them: "✓" },
 { label: "Split view / multi-view", liquidpad: "✓ (Boards)", them: "✓ (Split View)" },
 { label: "Command palette / unified search", liquidpad: "✓ (⌘K)", them: "✓ (global search)" },
 { label: "Native dev tools (terminal, SSH)", liquidpad: "✓", them: "✗" },
 { label: "Focus / pomodoro / habits", liquidpad: "✓", them: "✗" },
 { label: "Status", liquidpad: "Active", them: "Sunset (acquired 2025)" },
 ],
 pricingNote:
 "Sidekick used a subscription freemium model (free tier plus Pro around $8/mo billed yearly) and is no longer sold following the Perplexity acquisition. LiquidPad is free for 3 apps and 1 board, Pro at $4.99/mo or $47.88/yr, or, with cloud sync on Pro.",
 verdict:
 "Sidekick was a polished cross-platform Chromium browser built to replace Chrome, but it was acquired and sunset in 2025 and ran a full second browser engine on subscription pricing. LiquidPad is for people who want to keep their existing browser: a lightweight, native macOS menu-bar companion that slides in on a shortcut, isolates accounts per app, and bundles native tools Sidekick never offered, with a no-telemetry stance, and active development.",
 },
 {
 slug: "webcatalog",
 name: "WebCatalog",
 url: "https://webcatalog.io",
 category: "Web-app desktop wrapper / site-specific browser",
 oneLiner:
 "WebCatalog turns websites into standalone Electron desktop apps with a large curated catalog and cross-platform support.",
 intro:
 "WebCatalog is a popular cross-platform tool that converts your favorite web apps into individual desktop applications, each running in its own Electron window with separate sessions. It ships with a large catalog and runs on macOS, Windows, and Linux, organizing apps and accounts into Spaces. LiquidPad takes a different approach: instead of generating a separate Electron app per site, it's a single native macOS menu-bar app (AppKit + WKWebView) that keeps every web app in one slide-over panel from the screen edge, with a lighter footprint and a suite of built-in native productivity tools.",
 theirStrengths: [
 "Large curated catalog of 1,500+ web apps ready to install.",
 "Truly cross-platform: macOS, Windows, and Linux.",
 "Each web app runs as its own standalone desktop app with its own window and Dock presence.",
 "Multiple-account profiles and Spaces for separating work and personal identities.",
 "Built-in ad/tracker blocker, app lock, and cloud sync on paid plans.",
 "Mature product with a team/Business tier.",
 ],
 liquidpadWins: [
 "Native macOS app on AppKit + WKWebView, not Electron, for a lighter, more memory-efficient footprint.",
 "All web apps live in ONE slide-over panel from the screen edge instead of dozens of separate apps and windows.",
 "Instant slide-from-edge UX toggled with a global hotkey, plus a Command palette (⌘K).",
 "Built-in native tools WebCatalog doesn't offer: terminal, SSH manager, focus/pomodoro, and habits.",
 "Boards / multi-view, Workspace scenes, Universal Picture-in-Picture, and an AI omnibar.",
 "Vault PIN lock and per-app isolated sessions with no telemetry.",
 "Native macOS tools, per-app isolated sessions, and no telemetry.",
 ],
 features: [
 { label: "Multiple workspaces (⌘1-9 switch)", liquidpad: "✓ (Pro)", them: "✓ (Spaces)" },
 { label: "Platform", liquidpad: "macOS only (native)", them: "macOS, Windows, Linux" },
 { label: "Engine", liquidpad: "Native AppKit + WKWebView", them: "Electron / Chromium" },
 { label: "How web apps appear", liquidpad: "One slide-over panel", them: "Separate app + window per site" },
 { label: "App catalog size", liquidpad: "500+ apps", them: "1,500+ apps" },
 { label: "Per-app isolated sessions / multi-account", liquidpad: "✓", them: "✓ (profiles + Spaces)" },
 { label: "Global hotkey slide-over + Command palette", liquidpad: "✓", them: "✗" },
 { label: "Boards / multi-view & Workspace scenes", liquidpad: "✓", them: "Spaces (separate windows)" },
 { label: "Universal PiP & AI omnibar", liquidpad: "✓", them: "✗" },
 { label: "Native tools (terminal, SSH, pomodoro, habits)", liquidpad: "✓", them: "✗" },
 { label: "Vault PIN / app lock", liquidpad: "✓ (Vault PIN)", them: "✓ (App lock, Pro)" },
 { label: "Cloud sync across devices", liquidpad: "✓ (Pro)", them: "✓ (Pro)" },
 ],
 pricingNote:
 "WebCatalog: free Basic plan (up to 2 apps), Pro from $5/user/mo billed yearly, Business from $8/user/mo, each with a 7-day trial; a limited Lifetime plan excludes cloud sync. LiquidPad: free (3 apps, 1 board), Pro $4.99/mo or $47.88/yr, with a 14-day trial.",
 verdict:
 "Choose WebCatalog if you need a cross-platform tool, want the largest ready-made app catalog, or prefer each web app as its own standalone desktop window. Choose LiquidPad if you're on macOS and want every web app in one fast, native slide-over panel rather than dozens of Electron windows, with a lighter footprint, built-in native tools, no telemetry.",
 },
 {
 slug: "termius",
 name: "Termius",
 url: "https://termius.com/",
 category: "Cross-platform SSH client",
 oneLiner:
 "Termius is a polished, account-based SSH client for Mac, Windows, Linux, iOS and Android, with cloud-synced hosts, SFTP, port forwarding and team sharing.",
 intro:
 "Termius is a dedicated, full-featured SSH client. If SSH is your whole job, it does a lot: synced hosts across every platform, SFTP, port forwarding, snippets and team vaults. LiquidPad isn't trying to be a full SSH IDE; its built-in SSH manager is a fast, native way to keep your hosts one keystroke away inside the same panel as your web apps and tools. Here's the real difference. LiquidPad drives your REAL local ssh (your keys, your ssh-agent, your ~/.ssh/config), so Tailscale, ProxyJump and jump hosts all just work, with no account, no cloud, and no syncing your hosts to a third party.",
 theirStrengths: [
 "True cross-platform: native apps on macOS, Windows, Linux, iOS and Android, with the same hosts everywhere.",
 "Full SSH toolkit: SFTP file transfer, port forwarding, saved snippets, and an in-app key generator.",
 "Cloud-synced hosts and team vaults for sharing connections across a company.",
 "A mature, dedicated SSH product with mobile access to your servers.",
 ],
 liquidpadWins: [
 "Uses your real local ssh, keys and ssh-agent and your ~/.ssh/config, so Tailscale, ProxyJump, jump hosts and existing host configs work instantly, with nothing to re-enter.",
 "No account and no cloud: your hosts and keys never leave your Mac (Termius's best features are tied to an account and host sync).",
 "Faster, lighter native macOS app, and your SSH sessions live in the SAME panel as Gmail, Slack, your AI tools and a real terminal, one shortcut away.",
 "Sessions stay warm in the background and reopen instantly; saved-host addresses stay hidden until you reveal them.",
 "Part of an all-in-one launcher (web apps, workspaces, tools), not a single-purpose app, and it's free to start with no telemetry.",
 ],
 features: [
 { label: "Uses your local keys / ssh-agent / ~/.ssh/config", liquidpad: "✓", them: "Imported / managed in-app" },
 { label: "Tailscale, ProxyJump & jump hosts just work", liquidpad: "✓ (your real ssh)", them: "✓ (with setup)" },
 { label: "No account required", liquidpad: "✓", them: "✗ (account for sync)" },
 { label: "Hosts stay local (no cloud)", liquidpad: "✓", them: "Cloud-synced" },
 { label: "SFTP / file transfer", liquidpad: "✗", them: "✓" },
 { label: "Port forwarding", liquidpad: "Via ssh flags", them: "✓ (UI)" },
 { label: "Web apps + native tools in the same app", liquidpad: "✓", them: "✗" },
 { label: "Native macOS, lightweight", liquidpad: "✓", them: "✓ (heavier)" },
 { label: "Platforms", liquidpad: "macOS", them: "macOS, Windows, Linux, iOS, Android" },
 { label: "Free tier", liquidpad: "✓ (3 apps, all tools)", them: "✓ (limited; Pro for sync)" },
 ],
 pricingNote:
 "Termius is free for basic use, with a Pro subscription (around $10/mo) unlocking host sync, SFTP and more; team plans cost more per user. LiquidPad is free to start, and Pro is $4.99/mo or $47.88/yr. Its SSH manager (with all native tools) is included on the free tier.",
 verdict:
 "Choose Termius if you need a dedicated cross-platform SSH client: mobile access, SFTP, port-forwarding UI, and synced hosts shared across a team. Choose LiquidPad if you're on macOS and want fast, native SSH that uses your existing keys and config (so Tailscale and jump hosts work with zero setup), kept right beside your web apps and tools, with no account and nothing synced to the cloud.",
 },
];

export function competitorBySlug(slug: string): Competitor | undefined {
 return competitors.find((c) => c.slug === slug);
}
