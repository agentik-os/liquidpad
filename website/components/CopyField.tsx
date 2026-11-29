"use client";

import { useState } from "react";

export function CopyField({ label, value }: { label: string; value: string }) {
  const [copied, setCopied] = useState(false);

  const copy = async () => {
    try {
      await navigator.clipboard.writeText(value);
      setCopied(true);
      setTimeout(() => setCopied(false), 1500);
    } catch {
      /* clipboard unavailable */
    }
  };

  return (
    <button
      onClick={copy}
      title="Click to copy"
      className="group flex w-full items-center justify-between gap-3 rounded-2xl glass-clear px-4 py-3 text-left transition hover:-translate-y-0.5"
    >
      <span className="min-w-0">
        <span className="block text-xs font-semibold uppercase tracking-wider text-faint">{label}</span>
        <span className="block truncate font-mono text-sm text-ink">{value}</span>
      </span>
      <span className="shrink-0 text-xs font-semibold text-accent">
        {copied ? "Copied" : "Copy"}
      </span>
    </button>
  );
}
