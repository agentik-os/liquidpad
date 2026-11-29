"use client";

// A route-level error boundary so a transient failure (e.g. a script
// failing to load on /sign-in or /sign-up) shows a recoverable message instead of a
// stalled blank page. Marketing pages are static and never reach this.
export default function Error({ reset }: { error: Error & { digest?: string }; reset: () => void }) {
  return (
    <main className="flex min-h-screen flex-col items-center justify-center gap-5 px-6 text-center">
      <h1 className="text-2xl font-semibold tracking-tightish text-ink">Something went wrong</h1>
      <p className="max-w-sm text-[15px] leading-relaxed text-muted">
        That page hit a snag. Usually it&rsquo;s just a momentary network or sign-in service
        hiccup. Try again, or head back home.
      </p>
      <div className="flex gap-3">
        <button onClick={() => reset()} className="btn btn-primary px-5 py-2.5 text-sm">
          Try again
        </button>
        <a href="/" className="btn btn-glass px-5 py-2.5 text-sm">Go home</a>
      </div>
    </main>
  );
}
