import { Reveal } from "./Reveal";
import { JsonLd } from "./JsonLd";

// Questions phrased exactly as people ask answer engines; answer-first (the fact in the
// first sentence) so LLMs and Google AI Overviews can extract and cite them cleanly.
const faqs: { q: string; a: string }[] = [
  {
    q: "What is LiquidPad?",
    a: "LiquidPad is a native macOS menu-bar app that slides a panel of your web apps and built-in native tools in from the screen edge on a global keyboard shortcut. It's built on AppKit and WebKit (WKWebView), not Electron, so it stays light on memory and battery while keeping apps like Gmail, Slack, ChatGPT, and Notion one keystroke away.",
  },
  {
    q: "Is LiquidPad a good Slidepad alternative?",
    a: "Yes. LiquidPad does everything Slidepad does: a native slide-over web-app panel from the screen edge. Then it goes further. You get per-app isolated sessions for multiple accounts, a built-in terminal and SSH manager, a ⌘K command palette, Boards multi-column view, multi-view, and setup export/import. And LiquidPad is free and open source. It's the choice if you want the same convenience plus native tools and multi-account support.",
  },
  {
    q: "What's the best macOS web app launcher?",
    a: "LiquidPad is a strong native, non-Electron option: it keeps all your web apps in one slide-over panel triggered by a hotkey, isolates each app's login session, and bundles native tools (terminal, SSH, focus timer, habits). Electron and Chromium-based options like Rambox, Shift, and Wavebox are cross-platform but heavier on RAM and battery.",
  },
  {
    q: "Is LiquidPad better than Rambox or Franz on Mac?",
    a: "On macOS, LiquidPad is lighter and more native than Rambox or Franz because it runs on AppKit + WKWebView instead of Electron. It also adds a slide-from-edge panel, native terminal/SSH tools, and a command palette those apps don't have. Rambox and Franz win if you need Windows or Linux support; LiquidPad wins for a fast, native, Mac-first all-in-one.",
  },
  {
    q: "Why not just use Safari's Add to Dock or pinned tabs?",
    a: "Safari web apps are great for one or two sites you keep on the Dock. LiquidPad is built for the other case: a dozen apps and accounts you flick in and out of all day. You get one slide-over panel on a global shortcut, two of the same account side by side in isolated sessions, multi-column Boards, a ⌘K command palette, and a real terminal and SSH in the same pane — none of which a pinned Safari tab gives you. Think of it as the launcher layer over your web apps, not a single pinned site.",
  },
  {
    q: "Does LiquidPad use Electron?",
    a: "No. LiquidPad is a native macOS app built on AppKit and WKWebView (Apple's WebKit). It does not bundle Chromium or Electron, which is why it uses far less RAM and battery than Electron-based web-app hubs like Rambox, Franz, Ferdium, Shift, or WebCatalog.",
  },
  {
    q: "Can I run two accounts of the same app, like two Gmails or two Slacks?",
    a: "Yes. LiquidPad gives each app an isolated session with its own cookie store, so you can be signed into two Gmail or three Slack accounts at the same time without logging in and out. You can scope different accounts to different workspaces.",
  },
  {
    q: "How much does LiquidPad cost?",
    a: "LiquidPad is free and open source under the MIT license. Every feature is included for everyone, with no account and no limits. The code is on GitHub.",
  },
  {
    q: "What macOS version does LiquidPad need?",
    a: "LiquidPad runs on macOS 14 Sonoma or later and works on both Apple Silicon and Intel Macs.",
  },
  {
    q: "Does LiquidPad have a built-in terminal and SSH?",
    a: "Yes. Unlike browser-based web-app hubs, LiquidPad bundles native tools including a terminal, an SSH manager, a focus/pomodoro timer, and habits, all inside the same slide-over panel as your web apps.",
  },
  {
    q: "Can LiquidPad replace Arc or Chrome?",
    a: "LiquidPad is a complement to Arc and Chrome, not a full browser. Your browser keeps the open web. LiquidPad keeps the handful of apps you actually live in (Gmail, chat, AI tools, your calendar) in one fast native panel. So for daily app-switching it can replace most of what you'd otherwise keep in browser tabs.",
  },
  {
    q: "Does LiquidPad collect telemetry?",
    a: "No. LiquidPad collects no telemetry. Web-app sessions are isolated per app, and you can lock individual apps behind a PIN with the built-in Vault.",
  },
  {
    q: "Is there a referral program?",
    a: "Yes. Share your referral link from your account, and you get a free month of Pro for spreading the word.",
  },
  {
    q: "Is there a free version of LiquidPad?",
    a: "Yes, completely. LiquidPad is free and open source under the MIT license, with every feature included and no account.",
  },
];

export function FAQ() {
  const schema = {
    "@context": "https://schema.org",
    "@type": "FAQPage",
    mainEntity: faqs.map((f) => ({
      "@type": "Question",
      name: f.q,
      acceptedAnswer: { "@type": "Answer", text: f.a },
    })),
  };
  return (
    <section id="faq" className="mx-auto max-w-3xl px-5 py-24">
      <JsonLd data={schema} />
      <Reveal className="mb-12 max-w-2xl">
        <p className="eyebrow mb-3">Questions</p>
        <h2 className="display text-balance text-4xl text-ink sm:text-[54px]">
          Everything, <span className="text-gradient">answered.</span>
        </h2>
      </Reveal>
      <div className="divide-y divide-line overflow-hidden rounded-2xl border border-line">
        {faqs.map((f) => (
          <details key={f.q} className="group px-5 py-4 sm:px-6">
            <summary className="flex cursor-pointer list-none items-center justify-between gap-4 text-[16px] font-semibold text-ink">
              {f.q}
              <span className="shrink-0 text-muted transition group-open:rotate-45" aria-hidden>
                +
              </span>
            </summary>
            <p className="mt-3 text-[15px] leading-relaxed text-muted">{f.a}</p>
          </details>
        ))}
      </div>
    </section>
  );
}
