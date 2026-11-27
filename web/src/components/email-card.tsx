"use client";

import { useLayoutEffect, useRef, useState, type ReactNode } from "react";
import { MailIcon } from "./pipeline-ui";
import { cn } from "./ui";

/**
 * An email in a conversation. Texts are chat bubbles; an email is a letter:
 * a bordered card with an envelope, who it's from, the subject and the body,
 * so the two can't be mistaken for each other in the same thread.
 */
export function EmailCard({
  outbound,
  subject,
  body,
  meta,
  children,
  footer,
}: {
  outbound: boolean;
  subject: string | null;
  body: string | null;
  /** Time, and who sent ours. */
  meta: string;
  /** Attachments, below the body. */
  children?: ReactNode;
  /** Delivery status and the like, under the card. */
  footer?: ReactNode;
}) {
  const text = useRef<HTMLParagraphElement>(null);
  const [open, setOpen] = useState(false);
  const [long, setLong] = useState(false);

  useLayoutEffect(() => {
    const element = text.current;
    if (element && !open) setLong(element.scrollHeight > element.clientHeight + 2);
  }, [body, open]);

  return (
    <div className={cn("flex w-full flex-col", outbound ? "items-end" : "items-start")}>
      <article
        className={cn(
          "w-full max-w-[min(92%,560px)] overflow-hidden rounded-[10px] border border-[var(--color-border)] bg-[var(--color-surface)] text-[13px] leading-5 shadow-[0_1px_2px_rgb(0_0_0/0.04)]",
          "border-l-[3px]",
          outbound ? "border-l-[var(--color-brand)]" : "border-l-[var(--tag-purple-text)]",
        )}
      >
        <header className="flex items-center gap-2 border-b border-[var(--color-border)] bg-[var(--color-surface-2)] px-3 py-1.5">
          <span
            className={cn(
              "flex h-5 w-5 shrink-0 items-center justify-center rounded-full",
              outbound ? "bg-[var(--color-brand-soft)] text-[var(--color-brand)]" : "bg-[var(--tag-purple-bg)] text-[var(--tag-purple-text)]",
            )}
          >
            <MailIcon className="h-3 w-3" />
          </span>
          <span className="text-[11.5px] font-semibold uppercase tracking-wide text-[var(--color-muted)]">
            {outbound ? "Email sent" : "Email received"}
          </span>
          <span className="ml-auto truncate text-[11.5px] text-[var(--color-faint)]">{meta}</span>
        </header>
        <div className="px-3 py-2">
          <h4 className="font-semibold text-[var(--color-heading)]">{subject || "(no subject)"}</h4>
          {body ? (
            <p
              ref={text}
              className={cn("mt-1 whitespace-pre-line break-words text-[var(--color-text)]", !open && "line-clamp-6")}
            >
              {body}
            </p>
          ) : null}
          {long || open ? (
            <button
              type="button"
              onClick={() => setOpen((value) => !value)}
              className="mt-1 text-xs font-medium text-[var(--color-brand)] hover:underline"
            >
              {open ? "Show less" : "Show full email"}
            </button>
          ) : null}
          {children}
        </div>
      </article>
      {footer}
    </div>
  );
}
