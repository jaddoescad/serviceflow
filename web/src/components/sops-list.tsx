"use client";

import Link from "next/link";
import { useState, useTransition } from "react";
import { useRouter } from "next/navigation";
import { createSop, type SopSummary } from "@/lib/actions/sops";
import { Button, Card, EmptyState } from "@/components/ui";

function fmtUpdated(value: string): string {
  return new Date(value).toLocaleString("en-US", {
    timeZone: "America/Toronto",
    month: "short",
    day: "numeric",
    year: "numeric",
    hour: "numeric",
    minute: "2-digit",
  });
}

export function SopsList({ sops, canEdit }: { sops: SopSummary[]; canEdit: boolean }) {
  const router = useRouter();
  const [error, setError] = useState("");
  const [pending, startTransition] = useTransition();

  function create() {
    startTransition(async () => {
      setError("");
      const result = await createSop();
      if (!result.ok || !result.sopId) {
        setError(result.error ?? "Could not create SOP.");
      } else {
        router.push(`/sops/${result.sopId}`);
      }
    });
  }

  return (
    <div className="space-y-4">
      <div className="flex items-center justify-between gap-4">
        <h1 className="text-xl font-semibold text-[var(--color-heading)]">SOPs</h1>
        {canEdit ? (
          <Button onClick={create} disabled={pending}>
            {pending ? "Creating…" : "New SOP"}
          </Button>
        ) : null}
      </div>

      {error ? (
        <p role="alert" className="text-sm text-[var(--color-bad)]">
          {error}
        </p>
      ) : null}

      {sops.length ? (
        <Card className="overflow-hidden p-0">
          <ul className="divide-y divide-[var(--color-border)]">
            {sops.map((sop) => (
              <li key={sop.id}>
                <Link
                  href={`/sops/${sop.id}`}
                  className="flex items-center justify-between gap-4 px-4 py-3 text-sm transition-colors hover:bg-[var(--color-hover)]"
                >
                  <span className="min-w-0 truncate font-medium text-[var(--color-heading)]">
                    {sop.name}
                  </span>
                  <span className="shrink-0 text-xs text-[var(--color-muted)] tabular-nums">
                    Updated {fmtUpdated(sop.updatedAt)}
                  </span>
                </Link>
              </li>
            ))}
          </ul>
        </Card>
      ) : (
        <EmptyState>
          <p className="font-medium text-[var(--color-heading)]">No SOPs yet</p>
          <p className="mt-1 text-sm text-[var(--color-muted)]">
            Create standard operating procedures for your team and automations.
          </p>
          {canEdit ? (
            <div className="mt-4">
              <Button onClick={create} disabled={pending}>
                {pending ? "Creating…" : "New SOP"}
              </Button>
            </div>
          ) : null}
        </EmptyState>
      )}
    </div>
  );
}
