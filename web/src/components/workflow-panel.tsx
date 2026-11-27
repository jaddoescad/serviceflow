"use client";

import Link from "next/link";
import { useEffect, useState, useTransition } from "react";
import { getConversation, markConversationRead } from "@/lib/actions/inbox";
import { turnWorkflowAiOff } from "@/lib/actions/workflows";
import { fmtRelativeTime } from "@/lib/format";
import type { Thread } from "@/lib/inbox-types";
import type { WorkflowPanelItem } from "@/lib/workflow-types";
import { ThreadMessages, ThreadScroller, useEarlierMessages } from "./inbox/thread";
import { Button, Spinner, Tag, buttonClassName, cn, type TagTone } from "./ui";

/** Where the person is with us, as the panel tags it. */
export function panelTag(item: WorkflowPanelItem): { name: string; tone: TagTone } | null {
  if (item.aiOff) return { name: "Ignored", tone: "gray" };
  const stage = item.card?.stage;
  if (stage === "maybe") return { name: "Maybe lead", tone: "purple" };
  if (stage === "cold") return { name: "Cold lead", tone: "blue" };
  if (stage === "warm") return { name: "Warm lead", tone: "orange" };
  if (stage === "job_won") return { name: "Job won", tone: "green" };
  if (stage === "proposal_sent") return { name: "Proposal sent", tone: "blue" };
  if (stage === "booked" && item.card?.upcoming) return { name: "Booked", tone: "yellow" };
  if (item.state === "active_job") return { name: "Active job", tone: "green" };
  if (item.state === "proposal_out") return { name: "Proposal out", tone: "blue" };
  if (stage === "booked") return { name: "Booked", tone: "yellow" };
  if (item.state === "past_customer") return { name: "Past customer", tone: "gray" };
  return null;
}

/**
 * The communication panel: every phone conversation, newest first, read or
 * unread (the same as the Inbox). It isn't part of the workflow; it shows
 * the comms so nothing is missed. Opening one shows the thread, read only,
 * with a link to their card.
 */
export function WorkflowPanel({ items, onOpenCard }: { items: WorkflowPanelItem[]; onOpenCard: (cardId: string) => void }) {
  const [filter, setFilter] = useState<"all" | "unread">("all");
  const [openId, setOpenId] = useState<string | null>(null);
  // Read here before the page reloads.
  const [read, setRead] = useState<Set<string>>(new Set());
  const unread = (item: WorkflowPanelItem) => item.unread && !read.has(item.id);
  const shown = filter === "unread" ? items.filter(unread) : items;
  const unreadCount = items.filter(unread).length;
  const open = items.find((item) => item.id === openId) ?? null;

  return (
    // A white, outlined card beside the grey columns: it shows the comms, it isn't a step.
    <aside
      aria-label="Communication"
      className="flex h-full w-[296px] shrink-0 flex-col overflow-hidden rounded-[var(--radius)] border border-[var(--color-border-strong)] bg-[var(--color-surface)] shadow-[0_1px_3px_rgb(16_24_40/0.06)]"
    >
      <header className="flex h-11 shrink-0 items-center gap-2 border-b border-[var(--color-border)] px-3">
        <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" className="h-4 w-4 shrink-0 text-[var(--color-brand)]">
          <path d="M21 12a8 8 0 0 1-11.6 7.1L4 20l1-4.6A8 8 0 1 1 21 12Z" />
        </svg>
        <h2 className="text-[13px] font-semibold text-[var(--color-heading)]">Communication</h2>
        <div role="tablist" aria-label="Show" className="ml-auto flex rounded-md bg-[var(--color-surface-2)] p-0.5 text-xs">
          {(["all", "unread"] as const).map((value) => (
            <button
              key={value}
              type="button"
              role="tab"
              aria-selected={filter === value}
              onClick={() => setFilter(value)}
              className={cn(
                "rounded px-2 py-0.5 font-medium",
                filter === value ? "bg-[var(--color-surface)] text-[var(--color-heading)] shadow-sm" : "text-[var(--color-muted)]",
              )}
            >
              {value === "all" ? "All" : `Unread${unreadCount ? ` ${unreadCount}` : ""}`}
            </button>
          ))}
        </div>
      </header>
      <ul className="min-h-0 flex-1 divide-y divide-[var(--color-border)] overflow-y-auto">
        {shown.map((item) => {
          const tag = panelTag(item);
          const isUnread = unread(item);
          return (
            <li key={item.id}>
              <button
                type="button"
                onClick={() => {
                  setOpenId(item.id);
                  if (isUnread) {
                    setRead((current) => new Set(current).add(item.id));
                    void markConversationRead(item.id, true);
                  }
                }}
                className={cn(
                  "flex w-full flex-col gap-0.5 px-3 py-2.5 text-left outline-none hover:bg-[var(--color-hover)] focus-visible:bg-[var(--color-hover)]",
                  openId === item.id && "bg-[var(--color-hover)]",
                )}
              >
                <span className="flex items-baseline gap-2">
                  {isUnread ? <span aria-label="Unread" className="h-2 w-2 shrink-0 self-center rounded-full bg-[var(--color-brand)]" /> : null}
                  <span className={cn("min-w-0 flex-1 truncate text-[13px] text-[var(--color-heading)]", isUnread ? "font-semibold" : "font-medium")}>{item.name}</span>
                  <span className="shrink-0 text-[11px] tabular-nums text-[var(--color-faint)]">{fmtRelativeTime(item.at)}</span>
                </span>
                <span className={cn("line-clamp-2 text-xs leading-[17px]", isUnread ? "text-[var(--color-text)]" : "text-[var(--color-muted)]")}>
                  {item.direction === "outbound" ? "You: " : ""}
                  {item.preview || (item.channel === "call" ? "Call" : "")}
                </span>
                {tag ? (
                  <span className="mt-0.5">
                    <Tag tone={tag.tone}>{tag.name}</Tag>
                  </span>
                ) : null}
              </button>
            </li>
          );
        })}
        {!shown.length ? <li className="px-3 py-8 text-center text-[13px] text-[var(--color-faint)]">{filter === "unread" ? "All read" : "No conversations"}</li> : null}
      </ul>
      {open ? <PanelThread key={open.id} item={open} onClose={() => setOpenId(null)} onOpenCard={onOpenCard} /> : null}
    </aside>
  );
}

/** One conversation, read only: replies happen in the Inbox, and approvals on the card. */
function PanelThread({ item, onClose, onOpenCard }: { item: WorkflowPanelItem; onClose: () => void; onOpenCard: (cardId: string) => void }) {
  const [thread, setThread] = useState<(Thread & { id: string }) | null>(null);
  const [error, setError] = useState("");
  const [turningOff, setTurningOff] = useState(false);
  const [pending, startTransition] = useTransition();
  const [notice, setNotice] = useState("");

  useEffect(() => {
    let cancelled = false;
    getConversation(item.id).then(
      (loaded) => {
        if (cancelled) return;
        if (loaded) setThread(loaded as Thread & { id: string });
        else setError("This conversation is gone.");
      },
      () => !cancelled && setError("It couldn't load."),
    );
    return () => {
      cancelled = true;
    };
  }, [item.id]);

  useEffect(() => {
    const keydown = (event: KeyboardEvent) => {
      if (event.key === "Escape") onClose();
    };
    window.addEventListener("keydown", keydown);
    return () => window.removeEventListener("keydown", keydown);
  }, [onClose]);

  const tag = panelTag(item);
  const openCard = item.card && item.card.stage !== "closed" ? item.card : null;

  return (
    <div
      className="fixed inset-0 z-40 flex justify-start bg-[var(--color-backdrop)]"
      onMouseDown={(event) => {
        if (event.target === event.currentTarget) onClose();
      }}
    >
      <section role="dialog" aria-modal="true" aria-label={item.name} className="flex h-full w-full max-w-[520px] flex-col bg-[var(--color-surface)] shadow-[var(--shadow-pop)]">
        <header className="flex shrink-0 items-start gap-3 border-b border-[var(--color-border)] px-4 py-3">
          <div className="min-w-0 flex-1">
            <div className="flex items-center gap-2">
              <h2 className="truncate text-[15px] font-semibold text-[var(--color-heading)]">{item.name}</h2>
              {tag ? <Tag tone={tag.tone}>{tag.name}</Tag> : null}
            </div>
            <p className="truncate text-xs text-[var(--color-muted)]">
              {item.handle}
              {item.aiOff ? ` · Asmaa doesn't read this number (${item.aiOff})` : ""}
            </p>
          </div>
          <button
            type="button"
            onClick={onClose}
            aria-label="Close"
            className="flex h-7 w-7 shrink-0 items-center justify-center rounded-md text-[var(--color-muted)] outline-none hover:bg-[var(--color-hover)] hover:text-[var(--color-heading)] focus-visible:shadow-[var(--focus-ring)]"
          >
            <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" className="h-4 w-4">
              <path d="M6 6l12 12M18 6 6 18" />
            </svg>
          </button>
        </header>
        <div className="flex shrink-0 flex-wrap items-center gap-2 border-b border-[var(--color-border)] px-4 py-2">
          {openCard ? (
            <Button
              type="button"
              size="sm"
              onClick={() => {
                onClose();
                onOpenCard(openCard.id);
              }}
            >
              Open card
            </Button>
          ) : null}
          <Link href={`/inbox?c=${item.id}`} className={buttonClassName({ variant: "secondary", size: "sm" })}>
            Reply in Inbox
          </Link>
          {!item.aiOff && item.card?.stage === "maybe" ? (
            turningOff ? (
              <span className="flex items-center gap-1.5">
                <span className="text-xs text-[var(--color-text)]">Ignore this number? Asmaa stops reading it.</span>
                <Button
                  type="button"
                  size="sm"
                  variant="danger"
                  disabled={pending}
                  onClick={() =>
                    startTransition(async () => {
                      const result = await turnWorkflowAiOff({ conversationId: item.id }, "other", null);
                      setNotice(result.ok ? "Ignored. Asmaa won't read this number, and its open cards are closed." : (result.error ?? "That didn't work."));
                      setTurningOff(false);
                    })
                  }
                >
                  Ignore
                </Button>
                <Button type="button" size="sm" variant="ghost" onClick={() => setTurningOff(false)}>
                  Cancel
                </Button>
              </span>
            ) : (
              <Button type="button" size="sm" variant="ghost" onClick={() => setTurningOff(true)}>
                Ignore this number
              </Button>
            )
          ) : null}
          {notice ? <p className="w-full text-xs text-[var(--color-muted)]">{notice}</p> : null}
        </div>
        {thread ? (
          <ThreadBody thread={thread} />
        ) : (
          <p className="flex items-center gap-2 px-4 py-6 text-[13px] text-[var(--color-muted)]">
            {error || (
              <>
                <Spinner className="h-3.5 w-3.5" /> Loading…
              </>
            )}
          </p>
        )}
      </section>
    </div>
  );
}

function ThreadBody({ thread }: { thread: Thread & { id: string } }) {
  const { messages, earlier } = useEarlierMessages(thread);
  return (
    <ThreadScroller scrollKey={thread.messages[thread.messages.length - 1]?.id} className="flex-1 px-4 py-4">
      {messages.length ? <ThreadMessages messages={messages} earlier={earlier} /> : <p className="py-12 text-center text-[13px] text-[var(--color-muted)]">No messages yet.</p>}
    </ThreadScroller>
  );
}
