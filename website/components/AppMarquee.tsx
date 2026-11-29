// A living catalog band: two rows of app chips drifting in opposite directions,
// pausing on hover. Stands in for the 500+ ready-to-add apps without a grid of
// identical cards. Colours are each brand's, so the row reads as "the web".

type Chip = { name: string; g: string; mark: string };

const ROW_A: Chip[] = [
  { name: "Gmail", g: "from-[#EA4335] to-[#FBBC05]", mark: "M" },
  { name: "ChatGPT", g: "from-[#10a37f] to-[#0d8a6a]", mark: "✶" },
  { name: "WhatsApp", g: "from-[#25D366] to-[#128C7E]", mark: "" },
  { name: "Notion", g: "from-[#2f2f2f] to-[#000] dark:from-[#e9e9e9] dark:to-[#bdbdbd]", mark: "N" },
  { name: "Figma", g: "from-[#F24E1E] to-[#A259FF]", mark: "" },
  { name: "Linear", g: "from-[#5e6ad2] to-[#8a92e8]", mark: "" },
  { name: "Slack", g: "from-[#36C5F0] to-[#E01E5A]", mark: "#" },
  { name: "Claude", g: "from-[#d97757] to-[#c45f3c]", mark: "✳" },
  { name: "X", g: "from-[#1d1d1f] to-[#000] dark:from-[#fff] dark:to-[#cfcfcf]", mark: "𝕏" },
  { name: "YouTube", g: "from-[#FF0000] to-[#cc0000]", mark: "▶" },
];

const ROW_B: Chip[] = [
  { name: "Gemini", g: "from-[#1a73e8] to-[#8ab4f8]", mark: "✦" },
  { name: "Telegram", g: "from-[#2AABEE] to-[#229ED9]", mark: "✈" },
  { name: "Discord", g: "from-[#5865F2] to-[#404EED]", mark: "◎" },
  { name: "Spotify", g: "from-[#1DB954] to-[#159c45]", mark: "♪" },
  { name: "GitHub", g: "from-[#333] to-[#000] dark:from-[#f0f0f0] dark:to-[#c9c9c9]", mark: "" },
  { name: "Calendar", g: "from-[#4285F4] to-[#34A853]", mark: "31" },
  { name: "Perplexity", g: "from-[#20808d] to-[#1a6b76]", mark: "≈" },
  { name: "Trello", g: "from-[#0079BF] to-[#5067C5]", mark: "▤" },
  { name: "Drive", g: "from-[#FFCF63] to-[#1DA462]", mark: "△" },
  { name: "Messenger", g: "from-[#0084FF] to-[#A033FF]", mark: "" },
];

function Row({ chips, reverse }: { chips: Chip[]; reverse?: boolean }) {
  const doubled = [...chips, ...chips];
  return (
    <div className="marquee-row edge-fade overflow-hidden py-1.5">
      <div className={`marquee ${reverse ? "marquee-rev" : ""}`}>
        {doubled.map((c, i) => (
          <span
            key={`${c.name}-${i}`}
            className="flex shrink-0 items-center gap-2.5 rounded-full glass px-3.5 py-2 text-sm font-medium text-ink"
          >
            <span className={`grid h-6 w-6 place-items-center rounded-[7px] bg-gradient-to-br ${c.g} text-[11px] font-bold text-white`}>
              {c.mark}
            </span>
            {c.name}
          </span>
        ))}
      </div>
    </div>
  );
}

export function AppMarquee() {
  return (
    <section className="relative overflow-hidden py-14">
      <div className="mx-auto mb-7 max-w-6xl px-5">
        <p className="text-sm text-muted">
          <span className="font-semibold text-ink">500+ apps</span>, ready to drop in. Or paste any URL and it&rsquo;s an app.
        </p>
      </div>
      <div className="flex flex-col gap-1">
        <Row chips={ROW_A} />
        <Row chips={ROW_B} reverse />
      </div>
    </section>
  );
}
