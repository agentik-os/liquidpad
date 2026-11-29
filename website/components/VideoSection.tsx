// The VSL slot right after the hero. Tella embed of the product tour.
const videoUrl: string | null = "https://www.tella.tv/video/vid_cmpyo0krh00c304jjeiwug5uw/embed";

export function VideoSection() {
  return (
    <section id="watch" className="mx-auto max-w-5xl px-5 pb-8 pt-4">
      <div className="mx-auto mb-6 max-w-2xl text-center">
        <h2 className="text-balance text-3xl font-semibold tracking-tightish text-ink sm:text-4xl">
          See everything LiquidPad does, in 2 minutes.
        </h2>
        <p className="mt-3 text-muted">A quick tour of the panel, workspaces, native tools and shortcuts.</p>
      </div>

      <div className="glass-strong relative aspect-video overflow-hidden rounded-[28px]">
        {videoUrl ? (
          <iframe
            src={videoUrl}
            title="LiquidPad tour"
            className="absolute inset-0 h-full w-full"
            allow="accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture"
            allowFullScreen
          />
        ) : (
          <div className="absolute inset-0 grid place-items-center">
            <div className="absolute -top-24 left-1/2 h-48 w-[36rem] -translate-x-1/2 rounded-full bg-accent/15 blur-3xl" aria-hidden />
            <button className="group glass-strong relative z-10 grid h-20 w-20 place-items-center rounded-full shadow-xl transition hover:scale-105">
              <svg width="30" height="30" viewBox="0 0 24 24" fill="currentColor" className="ml-1 text-accent">
                <path d="M8 5v14l11-7z" />
              </svg>
            </button>
            <span className="absolute bottom-5 z-10 text-sm font-medium text-muted">Tour video coming soon</span>
          </div>
        )}
      </div>
    </section>
  );
}
