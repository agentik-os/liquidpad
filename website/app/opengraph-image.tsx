import { ImageResponse } from "next/og";

export const dynamic = "force-static";

export const runtime = "edge";
export const alt = "LiquidPad: your web apps and native tools, one swipe from the edge";
export const size = { width: 1200, height: 630 };
export const contentType = "image/png";

// The link preview IS the first impression (WhatsApp, iMessage, X, Slack). Clean, like the
// site: near-black ground with a quiet top glow, the slide-over panel mark, a two-tone hero
// headline, one restrained indigo accent, and a hairline + mono meta footer.
export default function OG() {
  return new ImageResponse(
    (
      <div
        style={{
          width: "100%",
          height: "100%",
          display: "flex",
          flexDirection: "column",
          justifyContent: "space-between",
          padding: "72px 80px 60px",
          background: "#050507",
          backgroundImage:
            "radial-gradient(900px 380px at 50% -12%, rgba(139,140,240,0.12), transparent 65%)",
          color: "#f4f4f6",
          fontFamily: "sans-serif",
        }}
      >
        {/* Brand row: the slide-over panel mark + wordmark */}
        <div style={{ display: "flex", alignItems: "center", gap: "18px" }}>
          <div
            style={{
              width: "64px",
              height: "64px",
              borderRadius: "16px",
              background: "#0c0c10",
              border: "1px solid rgba(255,255,255,0.16)",
              display: "flex",
              alignItems: "center",
              justifyContent: "center",
            }}
          >
            <svg width="32" height="32" viewBox="0 0 24 24" fill="none" stroke="#f4f4f6" strokeWidth="1.7">
              <rect x="3" y="4.5" width="18" height="15" rx="3.2" />
              <rect x="13.5" y="4.5" width="7.5" height="15" rx="3.2" fill="#8b8cf0" stroke="none" />
            </svg>
          </div>
          <div style={{ fontSize: "40px", fontWeight: 600, letterSpacing: "-0.02em" }}>
            LiquidPad
          </div>
        </div>

        {/* Hero headline, two-tone like the site */}
        <div style={{ display: "flex", flexDirection: "column" }}>
          <div
            style={{
              fontSize: "100px",
              fontWeight: 700,
              lineHeight: 1.02,
              letterSpacing: "-0.035em",
              color: "#f4f4f6",
            }}
          >
            Your apps &amp; tools.
          </div>
          <div
            style={{
              fontSize: "100px",
              fontWeight: 700,
              lineHeight: 1.02,
              letterSpacing: "-0.035em",
              color: "#8b8cf0",
            }}
          >
            One swipe away.
          </div>
          <div
            style={{
              marginTop: "32px",
              fontSize: "30px",
              color: "rgba(244,244,246,0.62)",
              letterSpacing: "-0.01em",
            }}
          >
            A native macOS panel of your web apps and built-in tools. No Electron.
          </div>
        </div>

        {/* Footer: hairline + accent dot + quiet mono-style meta */}
        <div style={{ display: "flex", flexDirection: "column", gap: "24px" }}>
          <div style={{ height: "1px", background: "rgba(255,255,255,0.10)", display: "flex" }} />
          <div
            style={{
              display: "flex",
              alignItems: "center",
              gap: "14px",
              fontSize: "23px",
              letterSpacing: "0.14em",
              color: "rgba(244,244,246,0.55)",
            }}
          >
            <div
              style={{
                width: "12px",
                height: "12px",
                borderRadius: "50%",
                background: "#8b8cf0",
                display: "flex",
              }}
            />
            LIQUIDPAD.SPACE · FOR MACOS · APPLE SILICON
          </div>
        </div>
      </div>
    ),
    { ...size }
  );
}
