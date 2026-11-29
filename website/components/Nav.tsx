"use client";

import Image from "next/image";
import { site } from "@/lib/site";
import { ThemeToggle } from "./ThemeToggle";

export function Nav() {
  return (
    <header className="fixed inset-x-0 top-0 z-50 px-4">
      <div className="mx-auto mt-4 flex max-w-6xl items-center justify-between rounded-full glass px-3 py-2 pl-4 sm:px-4 sm:pl-5">
        <a href="/" className="flex items-center gap-2.5">
          <Image src="/icon.png" alt="LiquidPad" width={28} height={28} className="rounded-[8px]" />
          <span className="text-[15px] font-semibold tracking-tightish text-ink">{site.name}</span>
        </a>
        <nav className="hidden items-center gap-8 text-[13px] font-medium text-muted md:flex">
          <a href="/#features" className="transition hover:text-ink">Features</a>
          <a href="/#open-source" className="transition hover:text-ink">Open source</a>
          <a href="/guide" className="transition hover:text-ink">Guide</a>
          <a href="/alternatives" className="transition hover:text-ink">Alternatives</a>
          <a href="/vs" className="transition hover:text-ink">Compare</a>
          <a href="/shortcuts" className="transition hover:text-ink">Shortcuts</a>
          <a href="/changelog" className="transition hover:text-ink">Changelog</a>
        </nav>
        <div className="flex items-center gap-2.5">
          <ThemeToggle />
          <a href={site.repo} className="hidden px-2 text-[13px] font-medium text-muted transition hover:text-ink sm:inline">
            GitHub
          </a>
          <a href={site.download} className="btn btn-primary px-4 py-1.5 text-[13px]">
            Download
          </a>
        </div>
      </div>
    </header>
  );
}
