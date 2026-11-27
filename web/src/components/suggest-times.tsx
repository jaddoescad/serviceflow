"use client";

import Link from "next/link";
import { useEffect, useRef, useState, useTransition } from "react";
import { suggestTimes } from "@/lib/actions/booking";
import type { DayBlock, DrawnDay, SuggestedTimes } from "@/lib/booking-types";
import { Spinner, Tag, cn } from "./ui";
import { settingsHref } from "@/lib/settings-pages";

type Search = { address: string; minutes: number; userId: string | null; appointmentId: string | null };

/** Days listed before "Show more days". */
const SHOWN = 5;
/** A new location or length searches once typing pauses this long. */
const SEARCH_DELAY_MS = 600;
/** Height of a minute in an opened day. */
const PX_PER_MINUTE = 1.15;
/** Room above the first hour line for its label. */
const TOP = 8;
/** Shortest drive band, so its label fits. */
const MIN_BAND = 22;

const OPEN = "m18 15-6-6-6 6";
const CLOSED = "m6 9 6 6 6-6";
const CAR =
  "M5 17H4a1 1 0 0 1-1-1v-4l2-5h11l3 5h1a1 1 0 0 1 1 1v3a1 1 0 0 1-1 1h-1M7.5 15.2a1.8 1.8 0 1 0 0 3.6 1.8 1.8 0 0 0 0-3.6zM16.5 15.2a1.8 1.8 0 1 0 0 3.6 1.8 1.8 0 0 0 0-3.6z";

/** A YYYY-MM-DD day's parts; the date is read as UTC so no zone shifts it. */
const dayPart = (day: string, options: Intl.DateTimeFormatOptions) =>
  new Intl.DateTimeFormat("en-US", { timeZone: "UTC", ...options }).format(new Date(`${day}T00:00:00Z`));

const clock = (at: string | number, timeZone: string) =>
  new Intl.DateTimeFormat("en-US", { timeZone, hour: "numeric", minute: "2-digit" }).format(new Date(at));

/** "9:00 – 10:30 AM", or "11:00 AM – 12:00 PM" across noon. */
function timeRange(start: string | number, end: string | number, timeZone: string): string {
  const [startClock, startPeriod] = clock(start, timeZone).split(/\s+/);
  const [endClock, endPeriod] = clock(end, timeZone).split(/\s+/);
  return startPeriod === endPeriod
    ? `${startClock} – ${endClock} ${endPeriod}`
    : `${startClock} ${startPeriod} – ${endClock} ${endPeriod}`;
}

/** "104 Stonewood Dr, Carleton Place" from "104 Stonewood Dr, Carleton Place ON K7C 3P2". */
const place = (address: string) =>
  address
    .split(",")
    .slice(0, 2)
    .map((part) => part.replace(/\s+[A-Z]{2}(\s+[A-Z]\d[A-Z]\s?\d[A-Z]\d)?\s*$/, "").trim())
    .filter(Boolean)
    .join(", ");

/** "16 min drive · 16 km". */
const driveLabel = (minutes: number, meters: number | null) =>
  `${minutes} min drive${meters === null ? "" : ` · ${Math.max(1, Math.round(meters / 1000))} km`}`;

/** Short drives green, up to half an hour amber, longer red. */
const driveTone = (minutes: number) => (minutes <= 15 ? "green" : minutes <= 30 ? "yellow" : "red");

/** A block's longer drive, in or out; null on a day with no other visits. */
const blockDrive = (block: DayBlock) => {
  const drives = [block.before, block.after].filter((drive) => drive !== null);
  return drives.length ? Math.max(...drives.map((drive) => drive.minutes)) : null;
};

/** The block to show on a closed day: the least driving, then the earliest. */
const bestBlock = (day: DrawnDay) =>
  day.blocks.reduce((best, block) => ((blockDrive(block) ?? 0) < (blockDrive(best) ?? 0) ? block : best), day.blocks[0]);

const ms = (at: string) => new Date(at).getTime();
const plural = (count: number, word: string) => `${count} ${word}${count === 1 ? "" : "s"}`;

type Band = { key: string; at: number; minutes: number; meters: number | null };
type Wall = { id: string; start: number; end: number; drive: number; buffer: number; meters: number | null };
type Pocket = { start: number; end: number };
type FlexibleRange = { start: string; end: string; minutes: number; outsideHours: boolean };

const MOVE_SNAP_MIN = 30;
const DUR_SNAP_MIN = 10;
const MIN_DURATION_MIN = 20;
const FLEX_PX_NORMAL = 1.05;
const FLEX_PX_OUTSIDE = 0.72;

function fmtDuration(minutes: number): string {
  if (minutes < 60) return `${minutes}m`;
  const h = Math.floor(minutes / 60);
  const m = minutes % 60;
  return m === 0 ? `${h}h` : `${h}h ${m}m`;
}

function wallLabel(wall: Wall): string {
  if (wall.drive > 0 && wall.buffer > 0) return `${wall.drive}m drive + ${wall.buffer}m buffer`;
  if (wall.drive > 0) return driveLabel(wall.drive, wall.meters);
  return `${wall.buffer}m buffer`;
}

/**
 * An opened day drawn to scale over the person's hours: their visits in grey,
 * the drive between one place and the next as a striped band as long as the
 * drive, and either clickable open blocks (dialog) or a flexible drag/resize
 * canvas (Appointment workflows) with drive+buffer limits and optional manual
 * outside-hours booking.
 */
export function DayDrawing({
  day,
  timezone,
  isPicked,
  onPick,
  held = [],
  onTakeHeld,
  flexible = false,
  defaultMinutes = 60,
  selected = null,
  draftSlots = [],
  onSelectRange,
  onClearSelected,
}: {
  day: DrawnDay;
  timezone: string;
  isPicked: (block: DayBlock) => boolean;
  onPick: (block: DayBlock) => void;
  /** Times offered to other customers who might still take them: drawn, and not offered as open. */
  held?: { start: string; end: string; label: string }[];
  /** Take a held time anyway (the caller releases it); without this, held times can't be clicked. */
  onTakeHeld?: (hold: { start: string; end: string; label: string }) => void;
  /** Enable flexible 30m move, 10m duration-relative edge resize, exact Start–End pickers, and manual outside-hours toggle. */
  flexible?: boolean;
  /** Default appointment length in minutes when clicking open space. */
  defaultMinutes?: number;
  /** Currently selected/edited slot in flexible mode (null shows prominent `draftSlots` if any). */
  selected?: { start: string; end: string } | null;
  /** Times currently offered in Asmaa's draft text for this day & person. */
  draftSlots?: { start: string; end: string }[];
  /** Fired whenever the user places, drags, resizes, or edits a slot in flexible mode. */
  onSelectRange?: (range: FlexibleRange) => void;
  /** Clears `selected` back to blank / draft preview state. */
  onClearSelected?: () => void;
}) {
  const scrollRef = useRef<HTMLDivElement>(null);
  const [hoverMs, setHoverMs] = useState<number | null>(null);
  const [hitWallId, setHitWallId] = useState<string | null>(null);
  const [dragState, setDragState] = useState<{
    type: "move" | "top" | "bottom" | "draw";
    pocket: Pocket;
    originY: number;
    anchorStart: number;
    origStart: number;
    origEnd: number;
    moved: boolean;
    liveStart: number;
    liveEnd: number;
  } | null>(null);
  const gridRef = useRef<HTMLDivElement | null>(null);
  const hitWallTimer = useRef<ReturnType<typeof setTimeout> | null>(null);

  useEffect(() => {
    return () => {
      if (hitWallTimer.current) clearTimeout(hitWallTimer.current);
    };
  }, []);

  // Auto-open outside hours if a selected slot or draft slot sits outside working hours.
  useEffect(() => {
    if (!flexible || !selected) return;
    const s = ms(selected.start);
    const e = ms(selected.end);
  }, [flexible, selected, day.open, day.close]);

  const dayKey = new Date(day.open).toLocaleDateString("en-CA", { timeZone: timezone });
  const onSameDay = (iso: string) => new Date(iso).toLocaleDateString("en-CA", { timeZone: timezone }) === dayKey;
  const heldNow = held.filter(
    (hold) => onSameDay(hold.start) || (ms(hold.end) > ms(day.open) && ms(hold.start) < ms(day.close)),
  );
  const isHeld = (block: DayBlock) => heldNow.some((hold) => ms(hold.start) < ms(block.end) && ms(block.start) < ms(hold.end));
  const baseOpen = ms(day.open);
  const baseClose = ms(day.close);
  const activeStartMs = dragState ? dragState.liveStart : selected ? ms(selected.start) : null;
  const activeEndMs = dragState ? dragState.liveEnd : selected ? ms(selected.end) : null;
  const draftNow = draftSlots.filter((item) => onSameDay(item.start));

  const itemStarts = [
    baseOpen,
    ...(flexible ? [baseOpen - 2 * 3_600_000] : []),
    ...day.visits.map((v) => ms(v.start)),
    ...(!flexible ? day.blocks.map((b) => ms(b.start)) : []),
    ...heldNow.map((h) => ms(h.start)),
    ...draftNow.map((d) => ms(d.start)),
    ...(activeStartMs !== null ? [activeStartMs] : []),
  ];
  const itemEnds = [
    baseClose,
    ...(flexible ? [baseClose + 4 * 3_600_000] : []),
    ...day.visits.map((v) => ms(v.end)),
    ...(!flexible ? day.blocks.map((b) => ms(b.end)) : []),
    ...heldNow.map((h) => ms(h.end)),
    ...draftNow.map((d) => ms(d.end)),
    ...(activeEndMs !== null ? [activeEndMs] : []),
  ];
  const minAt = Math.min(...itemStarts);
  const maxAt = Math.max(...itemEnds);
  // Expand the visible hour grid in whole-hour steps so visits/overrides before open or past close draw at full height.
  const open = minAt < baseOpen ? baseOpen - Math.ceil((baseOpen - minAt) / 3_600_000) * 3_600_000 : baseOpen;
  const close = maxAt > baseClose ? baseClose + Math.ceil((maxAt - baseClose) / 3_600_000) * 3_600_000 : baseClose;
  const pxPerMin = flexible ? FLEX_PX_NORMAL : PX_PER_MINUTE;
  const y = (at: number) => TOP + Math.round(((Math.min(Math.max(at, open), close) - open) / 60_000) * pxPerMin);
  const hours: number[] = [];
  for (let at = open; at <= close; at += 3_600_000) hours.push(at);
  const halfHours: number[] = [];
  if (flexible) {
    for (let at = open + 1_800_000; at < close; at += 3_600_000) halfHours.push(at);
  }

  // Start scrolled to working hours so early/late outside hours are cleanly scrollable without compressing the grid.
  useEffect(() => {
    if (!flexible || !scrollRef.current) return;
    scrollRef.current.scrollTop = Math.max(0, y(baseOpen) - 12);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [day.date, flexible]);

  // Side-by-side column lanes for overlapping visits (e.g. a manager override overlapping another visit).
  const visitLayout = (() => {
    const indexed = day.visits.map((visit, index) => ({ index, start: ms(visit.start), end: ms(visit.end) }));
    const colOf = new Map<number, number>();
    const totalOf = new Map<number, number>();
    const sorted = [...indexed].sort((a, b) => a.start - b.start || a.end - b.end);
    let cluster: typeof sorted = [];
    let clusterEnd = -Infinity;
    const flush = () => {
      if (!cluster.length) return;
      const laneEnds: number[] = [];
      for (const item of cluster) {
        let lane = laneEnds.findIndex((end) => end <= item.start);
        if (lane === -1) {
          lane = laneEnds.length;
          laneEnds.push(item.end);
        } else {
          laneEnds[lane] = item.end;
        }
        colOf.set(item.index, lane);
      }
      const cols = Math.max(1, laneEnds.length);
      for (const item of cluster) totalOf.set(item.index, cols);
      cluster = [];
      clusterEnd = -Infinity;
    };
    for (const item of sorted) {
      if (cluster.length && item.start >= clusterEnd) flush();
      cluster.push(item);
      if (item.end > clusterEnd) clusterEnd = item.end;
    }
    flush();
    return { colOf, totalOf };
  })();

  // Flexible mode: compute protected drive + buffer walls around every visit, and valid open pockets.
  const bufferMin = day.bufferMinutes ?? 10;
  const flexWalls: Wall[] = [];
  const flexPockets: Pocket[] = [];
  if (flexible) {
    const sortedVisits = day.visits
      .map((visit, index) => ({
        index,
        start: ms(visit.start),
        end: ms(visit.end),
        driveFrom: visit.driveFrom ?? day.blocks.find((b) => b.before?.visit === index)?.before ?? null,
        driveTo: visit.driveTo ?? day.blocks.find((b) => b.after?.visit === index)?.after ?? null,
      }))
      .sort((a, b) => a.start - b.start || a.end - b.end);

    sortedVisits.forEach((visit, i) => {
      const prev = sortedVisits[i - 1];
      const next = sortedVisits[i + 1];
      // Drive + buffer BEFORE visit
      if (visit.start > open && (!prev || prev.end < visit.start)) {
        const driveMin = visit.driveTo?.minutes ?? 0;
        const totalMin = driveMin + bufferMin;
        if (totalMin > 0) {
          const wStart = Math.max(prev ? prev.end : open, visit.start - totalMin * 60_000);
          if (visit.start > wStart) {
            flexWalls.push({
              id: `wb-${visit.index}`,
              start: wStart,
              end: visit.start,
              drive: driveMin,
              buffer: bufferMin,
              meters: visit.driveTo?.meters ?? null,
            });
          }
        }
      }
      // Drive + buffer AFTER visit
      if (visit.end < close && (!next || next.start > visit.end)) {
        const driveMin = visit.driveFrom?.minutes ?? 0;
        const totalMin = driveMin + bufferMin;
        if (totalMin > 0) {
          const wEnd = Math.min(next ? next.start : close, visit.end + totalMin * 60_000);
          if (wEnd > visit.end) {
            flexWalls.push({
              id: `wa-${visit.index}`,
              start: visit.end,
              end: wEnd,
              drive: driveMin,
              buffer: bufferMin,
              meters: visit.driveFrom?.meters ?? null,
            });
          }
        }
      }
    });

    const blocked = [
      ...sortedVisits.map((v) => ({ start: v.start, end: v.end })),
      ...heldNow.map((h) => ({ start: ms(h.start), end: ms(h.end) })),
      ...flexWalls.map((w) => ({ start: w.start, end: w.end })),
    ].sort((a, b) => a.start - b.start);

    const merged: Pocket[] = [];
    for (const item of blocked) {
      const s = Math.max(open, item.start);
      const e = Math.min(close, item.end);
      if (e <= s) continue;
      const last = merged[merged.length - 1];
      if (last && s <= last.end) last.end = Math.max(last.end, e);
      else merged.push({ start: s, end: e });
    }
    let cursor = open;
    for (const item of merged) {
      if (item.start - cursor >= MIN_DURATION_MIN * 60_000) flexPockets.push({ start: cursor, end: item.start });
      cursor = Math.max(cursor, item.end);
    }
    if (close - cursor >= MIN_DURATION_MIN * 60_000) flexPockets.push({ start: cursor, end: close });
  }

  const pocketContaining = (atMs: number) => flexPockets.find((p) => atMs >= p.start && atMs <= p.end) ?? null;
  const pocketForRange = (s: number, e: number): Pocket => {
    const exact = flexPockets.find((p) => s >= p.start && e <= p.end);
    if (exact) return exact;
    const containingStart = flexPockets.find((p) => s >= p.start && s <= p.end);
    if (containingStart) return containingStart;
    // Fallback to open stretch between surrounding visits if an existing saved override sits near a wall.
    const prevEnd = day.visits.map((v) => ms(v.end)).filter((end) => end <= s).sort((a, b) => b - a)[0] ?? open;
    const nextStart = day.visits.map((v) => ms(v.start)).filter((start) => start >= e).sort((a, b) => a - b)[0] ?? close;
    return { start: Math.min(s, Math.max(open, prevEnd)), end: Math.max(e, Math.min(close, nextStart)) };
  };

  const snapMoveInPocket = (rawMs: number, durMs: number, pocket: Pocket) => {
    const stepMs = MOVE_SNAP_MIN * 60_000;
    const snapped = open + Math.round((rawMs - open) / stepMs) * stepMs;
    return Math.max(pocket.start, Math.min(pocket.end - durMs, snapped));
  };

  const pingWall = (wallId: string | null) => {
    if (!wallId) return;
    setHitWallId(wallId);
    if (hitWallTimer.current) clearTimeout(hitWallTimer.current);
    hitWallTimer.current = setTimeout(() => setHitWallId(null), 380);
  };

  const wallAtBoundary = (boundMs: number, side: "top" | "bottom") =>
    flexWalls.find((w) => (side === "top" ? w.end === boundMs : w.start === boundMs))?.id ?? null;

  const commitRange = (startMs: number, endMs: number) => {
    const mins = Math.max(MIN_DURATION_MIN, Math.round((endMs - startMs) / 60_000));
    onSelectRange?.({
      start: new Date(startMs).toISOString(),
      end: new Date(endMs).toISOString(),
      minutes: mins,
      outsideHours: startMs < baseOpen || endMs > baseClose,
    });
  };

  // Classic non-flexible bands (for SuggestTimes dialog)
  const bands: Band[] = [];
  if (!flexible) {
    day.visits.forEach((visit, index) => {
      const block = day.blocks.find((item) => item.before?.visit === index);
      if (block?.before) bands.push({ key: `v${index}`, at: ms(visit.end), minutes: block.before.minutes, meters: block.before.meters });
      else if (visit.next) bands.push({ key: `v${index}`, at: ms(visit.end), minutes: visit.next.minutes, meters: visit.next.meters });
    });
    day.blocks.forEach((block, index) => {
      const following = day.blocks[index + 1];
      if (block.after && following?.after?.visit !== block.after.visit) {
        bands.push({ key: `b${index}`, at: ms(block.end), minutes: block.after.minutes, meters: block.after.meters });
      }
    });
  }

  // Exact 5-min option builder for the fixed-height header Start/End selectors
  const buildTimeOptions = (currentMs: number, minMs: number, maxMs: number) => {
    const stepMs = 5 * 60_000;
    const set = new Set<number>([minMs, maxMs, currentMs]);
    const firstTick = open + Math.ceil((minMs - open) / stepMs) * stepMs;
    for (let at = firstTick; at <= maxMs; at += stepMs) set.add(at);
    return [...set].filter((at) => at >= minMs && at <= maxMs).sort((a, b) => a - b);
  };

  const activePocket = activeStartMs !== null && activeEndMs !== null ? pocketForRange(activeStartMs, activeEndMs) : null;

  const handlePointerDown = (event: React.PointerEvent<HTMLDivElement>) => {
    if (!flexible || !gridRef.current) return;
    // Let held-time buttons handle their own clicks.
    if ((event.target as HTMLElement).closest("[data-held-btn]")) return;
    const rect = gridRef.current.getBoundingClientRect();
    const relY = event.clientY - rect.top;

    // 1. Top or bottom resize handle on active block
    const resizeEl = (event.target as HTMLElement).closest("[data-resize]") as HTMLElement | null;
    if (resizeEl && activeStartMs !== null && activeEndMs !== null) {
      event.preventDefault();
      gridRef.current.setPointerCapture(event.pointerId);
      setDragState({
        type: resizeEl.dataset.resize as "top" | "bottom",
        pocket: pocketForRange(activeStartMs, activeEndMs),
        originY: relY,
        anchorStart: activeStartMs,
        origStart: activeStartMs,
        origEnd: activeEndMs,
        moved: false,
        liveStart: activeStartMs,
        liveEnd: activeEndMs,
      });
      return;
    }

    // 2. Dragging active block
    if ((event.target as HTMLElement).closest("[data-active-block]") && activeStartMs !== null && activeEndMs !== null) {
      event.preventDefault();
      gridRef.current.setPointerCapture(event.pointerId);
      setDragState({
        type: "move",
        pocket: pocketForRange(activeStartMs, activeEndMs),
        originY: relY,
        anchorStart: activeStartMs,
        origStart: activeStartMs,
        origEnd: activeEndMs,
        moved: false,
        liveStart: activeStartMs,
        liveEnd: activeEndMs,
      });
      return;
    }

    // 3. Clicking or immediately dragging a prominent/muted "In draft" block
    const draftEl = (event.target as HTMLElement).closest("[data-draft-start]") as HTMLElement | null;
    if (draftEl) {
      event.preventDefault();
      const s = Number(draftEl.dataset.draftStart);
      const e = Number(draftEl.dataset.draftEnd);
      gridRef.current.setPointerCapture(event.pointerId);
      setDragState({
        type: "move",
        pocket: pocketForRange(s, e),
        originY: relY,
        anchorStart: s,
        origStart: s,
        origEnd: e,
        moved: false,
        liveStart: s,
        liveEnd: e,
      });
      return;
    }

    // 4. Click or drag anywhere in a valid open pocket
    const rawMs = Math.max(open, Math.min(close, open + Math.round((relY - TOP) / pxPerMin) * 60_000));
    const pocket = pocketContaining(rawMs);
    if (!pocket) {
      const wall = flexWalls.find((w) => rawMs >= w.start && rawMs <= w.end);
      if (wall) pingWall(wall.id);
      return;
    }
    event.preventDefault();
    gridRef.current.setPointerCapture(event.pointerId);
    const durMs = Math.min(defaultMinutes * 60_000, pocket.end - pocket.start);
    const snappedStart = snapMoveInPocket(rawMs, durMs, pocket);
    setDragState({
      type: "draw",
      pocket,
      originY: relY,
      anchorStart: snappedStart,
      origStart: snappedStart,
      origEnd: snappedStart + durMs,
      moved: false,
      liveStart: snappedStart,
      liveEnd: snappedStart + durMs,
    });
  };

  const handlePointerMove = (event: React.PointerEvent<HTMLDivElement>) => {
    if (!flexible || !gridRef.current) return;
    const rect = gridRef.current.getBoundingClientRect();
    const relY = event.clientY - rect.top;

    if (dragState) {
      const dy = relY - dragState.originY;
      const moved = dragState.moved || Math.abs(dy) > 3;
      const { pocket } = dragState;
      const durStepMs = DUR_SNAP_MIN * 60_000;
      const minDurMs = MIN_DURATION_MIN * 60_000;

      if (dragState.type === "move") {
        const durMs = dragState.origEnd - dragState.origStart;
        const rawStart = dragState.origStart + (dy / pxPerMin) * 60_000;
        const stepMs = MOVE_SNAP_MIN * 60_000;
        const snapped = open + Math.round((rawStart - open) / stepMs) * stepMs;
        if (snapped < pocket.start) pingWall(wallAtBoundary(pocket.start, "top"));
        if (snapped + durMs > pocket.end) pingWall(wallAtBoundary(pocket.end, "bottom"));
        const nextStart = Math.max(pocket.start, Math.min(pocket.end - durMs, snapped));
        setDragState({ ...dragState, moved, liveStart: nextStart, liveEnd: nextStart + durMs });
      } else if (dragState.type === "bottom") {
        // Duration-relative 10m snapping so 11:45 AM always lands cleanly on 1h (12:45 PM)
        const rawDurMs = dragState.origEnd - dragState.origStart + (dy / pxPerMin) * 60_000;
        const snappedDurMs = Math.max(minDurMs, Math.round(rawDurMs / durStepMs) * durStepMs);
        const candidateEnd = dragState.origStart + snappedDurMs;
        if (candidateEnd > pocket.end) pingWall(wallAtBoundary(pocket.end, "bottom"));
        const nextEnd = Math.min(pocket.end, candidateEnd);
        setDragState({ ...dragState, moved, liveStart: dragState.origStart, liveEnd: nextEnd });
      } else if (dragState.type === "top") {
        const rawDurMs = dragState.origEnd - dragState.origStart - (dy / pxPerMin) * 60_000;
        const snappedDurMs = Math.max(minDurMs, Math.round(rawDurMs / durStepMs) * durStepMs);
        const candidateStart = dragState.origEnd - snappedDurMs;
        if (candidateStart < pocket.start) pingWall(wallAtBoundary(pocket.start, "top"));
        const nextStart = Math.max(pocket.start, candidateStart);
        setDragState({ ...dragState, moved, liveStart: nextStart, liveEnd: dragState.origEnd });
      } else if (dragState.type === "draw") {
        const rawCur = open + ((relY - TOP) / pxPerMin) * 60_000;
        const rawDurMs = Math.max(minDurMs, rawCur - dragState.anchorStart);
        const snappedDurMs = Math.max(minDurMs, Math.round(rawDurMs / durStepMs) * durStepMs);
        const nextEnd = Math.min(pocket.end, dragState.anchorStart + snappedDurMs);
        setDragState({ ...dragState, moved, liveStart: dragState.anchorStart, liveEnd: nextEnd });
      }
      return;
    }

    const rawMs = Math.max(open, Math.min(close, open + Math.round((relY - TOP) / pxPerMin) * 60_000));
    setHoverMs(rawMs);
  };

  const handlePointerUp = () => {
    if (!dragState) return;
    const finished = dragState;
    setDragState(null);
    if (finished.type === "draw" && !finished.moved) {
      const durMs = Math.min(defaultMinutes * 60_000, finished.pocket.end - finished.pocket.start);
      commitRange(finished.anchorStart, finished.anchorStart + durMs);
    } else {
      commitRange(finished.liveStart, finished.liveEnd);
    }
  };

  // Compute live 30-min hover ghost preview anywhere in an open pocket (except directly over the active block itself).
  const hoverGhost = (() => {
    if (!flexible || dragState || hoverMs === null) return null;
    const pocket = pocketContaining(hoverMs);
    if (!pocket) return null;
    const overActive = activeStartMs !== null && activeEndMs !== null && hoverMs >= activeStartMs && hoverMs <= activeEndMs;
    const overProminentDraft =
      activeStartMs === null && draftNow.some((d) => hoverMs >= ms(d.start) && hoverMs <= ms(d.end));
    if (overActive || overProminentDraft) return null;
    const durMs = Math.min(defaultMinutes * 60_000, pocket.end - pocket.start);
    const gs = snapMoveInPocket(hoverMs, durMs, pocket);
    const ge = Math.min(pocket.end, gs + durMs);
    return { start: gs, end: ge, outside: gs < baseOpen || ge > baseClose };
  })();

  return (
    <div className="border-t border-[var(--color-border)] px-3 pb-4 pt-2.5">
      {flexible ? (
        /* Fixed-height utility bar: zero layout shift when clicking/dragging/clearing a slot */
        <div className="mb-2 flex h-7 items-center justify-between gap-2">
          <span className="truncate text-[11px] text-[var(--color-muted)]">30m steps · click or drag</span>
          {activeStartMs !== null && activeEndMs !== null && activePocket ? (
            <div className="flex items-center gap-1">
              <select
                aria-label="Start time"
                value={activeStartMs}
                onChange={(event) => {
                  const nextStart = Number(event.target.value);
                  const curDur = Math.max(MIN_DURATION_MIN * 60_000, activeEndMs - activeStartMs);
                  const nextEnd = Math.min(activePocket.end, Math.max(nextStart + MIN_DURATION_MIN * 60_000, nextStart + curDur));
                  commitRange(nextStart, nextEnd);
                }}
                className="h-7 rounded-[var(--radius-control)] border border-[var(--color-border)] bg-[var(--color-surface)] px-1.5 text-[11px] font-medium tabular-nums text-[var(--color-heading)] outline-none focus:border-[var(--color-brand)]"
              >
                {buildTimeOptions(activeStartMs, activePocket.start, activePocket.end - MIN_DURATION_MIN * 60_000).map((at) => (
                  <option key={at} value={at}>
                    {clock(at, timezone)}
                  </option>
                ))}
              </select>
              <span className="text-[11px] text-[var(--color-muted)]">–</span>
              <select
                aria-label="End time"
                value={activeEndMs}
                onChange={(event) => {
                  const nextEnd = Number(event.target.value);
                  commitRange(activeStartMs, Math.max(activeStartMs + MIN_DURATION_MIN * 60_000, nextEnd));
                }}
                className="h-7 rounded-[var(--radius-control)] border border-[var(--color-border)] bg-[var(--color-surface)] px-1.5 text-[11px] font-medium tabular-nums text-[var(--color-heading)] outline-none focus:border-[var(--color-brand)]"
              >
                {buildTimeOptions(activeEndMs, activeStartMs + MIN_DURATION_MIN * 60_000, activePocket.end).map((at) => (
                  <option key={at} value={at}>
                    {clock(at, timezone)}
                  </option>
                ))}
              </select>
              {onClearSelected ? (
                <button
                  type="button"
                  aria-label="Clear selected time"
                  onClick={onClearSelected}
                  className="flex h-7 w-6 items-center justify-center rounded-[var(--radius-control)] border border-[var(--color-border)] text-[11px] text-[var(--color-muted)] hover:border-[var(--color-border-strong)] hover:text-[var(--color-heading)]"
                >
                  ✕
                </button>
              ) : null}
            </div>
          ) : null}
        </div>
      ) : null}

      <div ref={scrollRef} className={cn(flexible && "max-h-[420px] overflow-y-auto pr-1")}>
      <div
        ref={gridRef}
        onPointerDown={handlePointerDown}
        onPointerMove={handlePointerMove}
        onPointerUp={handlePointerUp}
        onPointerCancel={handlePointerUp}
        onPointerLeave={() => {
          if (!dragState) setHoverMs(null);
        }}
        className={cn("relative", flexible && "select-none touch-none cursor-pointer")}
        style={{ height: y(close) + TOP }}
      >
        {/* Outside-hours manual shading */}
        {flexible && open < baseOpen ? (
          <div
            className="pointer-events-none absolute left-14 right-0 border-b border-[var(--color-border)]"
            style={{
              top: y(open),
              height: y(baseOpen) - y(open),
              background: "repeating-linear-gradient(-45deg, var(--color-hover) 0 6px, transparent 6px 12px)",
            }}
          >
            <span className="absolute right-2 top-1 text-[10px] font-medium text-[var(--color-muted)]">Outside hours · manual</span>
          </div>
        ) : null}
        {flexible && close > baseClose ? (
          <div
            className="pointer-events-none absolute left-14 right-0 border-t border-[var(--color-border)]"
            style={{
              top: y(baseClose),
              height: y(close) - y(baseClose),
              background: "repeating-linear-gradient(-45deg, var(--color-hover) 0 6px, transparent 6px 12px)",
            }}
          >
            <span className="absolute bottom-1 right-2 text-[10px] font-medium text-[var(--color-muted)]">Outside hours · manual</span>
          </div>
        ) : null}

        {/* Hour and 30-min gridlines */}
        {hours.map((at) => (
          <div key={at} className="pointer-events-none absolute inset-x-0 border-t border-[var(--color-border)]" style={{ top: y(at) }}>
            <span className="absolute -top-2 left-0 w-12 text-[11px] tabular-nums text-[var(--color-muted)]">
              {clock(at, timezone).replace(":00", "")}
            </span>
          </div>
        ))}
        {halfHours.map((at) => (
          <div
            key={at}
            className="pointer-events-none absolute left-14 right-0 border-t border-dashed border-[var(--color-border)] opacity-45"
            style={{ top: y(at) }}
          />
        ))}

        {/* Flexible drive + buffer limit bands (clean, no lock icons) */}
        {flexible
          ? flexWalls.map((wall) => {
              const isHit = hitWallId === wall.id;
              return (
                <div
                  key={wall.id}
                  className={cn(
                    "pointer-events-none absolute left-14 right-0 flex items-center rounded-[var(--radius-control)] px-2.5 transition-colors",
                    isHit && "ring-1 ring-[var(--tag-red-text)]",
                  )}
                  style={{
                    top: y(wall.start),
                    height: Math.max(18, y(wall.end) - y(wall.start)),
                    background: isHit
                      ? "repeating-linear-gradient(135deg, var(--color-surface-2) 0 6px, var(--tag-red-bg) 6px 12px)"
                      : `repeating-linear-gradient(135deg, var(--color-surface-2) 0 6px, var(--tag-${wall.drive > 0 ? driveTone(wall.drive) : "yellow"}-bg) 6px 12px)`,
                  }}
                >
                  <span
                    className={cn(
                      "truncate text-[11px] font-semibold",
                      isHit ? "text-[var(--tag-red-text)]" : wall.drive > 0 && wall.drive <= 15 ? "text-[var(--tag-green-text)]" : "text-[var(--tag-yellow-text)]",
                    )}
                  >
                    {wallLabel(wall)}
                  </span>
                </div>
              );
            })
          : bands
              .filter((band) => band.minutes > 0)
              .map((band) => (
                <div
                  key={band.key}
                  className="pointer-events-none absolute left-14 right-0 flex items-center rounded-[var(--radius-control)] pl-2.5"
                  style={{
                    top: y(band.at) + 1,
                    height: Math.max(MIN_BAND, y(band.at + band.minutes * 60_000) - y(band.at)),
                    background: `repeating-linear-gradient(135deg, var(--color-surface-2) 0 6px, var(--tag-${driveTone(band.minutes)}-bg) 6px 12px)`,
                  }}
                >
                  <Tag tone={driveTone(band.minutes)} className="gap-1.5 font-semibold ring-2 ring-[var(--color-surface)]">
                    <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" className="h-3.5 w-3.5">
                      <path d={CAR} />
                    </svg>
                    {driveLabel(band.minutes, band.meters)}
                  </Tag>
                </div>
              ))}

        {/* Existing visits */}
        {day.visits.map((visit, index) => {
          const offered = visit.title?.startsWith("Offered to ");
          const theirs = visit.title?.startsWith("Held for ");
          const takeable = offered && onTakeHeld;
          const Box = takeable ? "button" : "div";
          const col = visitLayout.colOf.get(index) ?? 0;
          const cols = visitLayout.totalOf.get(index) ?? 1;
          const h = Math.max(MIN_BAND, y(ms(visit.end)) - y(ms(visit.start)) - 2);
          const compact = h < 36;
          const laneStyle =
            cols > 1
              ? {
                  left: `calc(3.5rem + ${(col / cols) * 100}% - ${(col / cols) * 3.5}rem + ${col > 0 ? 2 : 0}px)`,
                  width: `calc((100% - 3.5rem) / ${cols} - ${cols > 1 ? 2 : 0}px)`,
                }
              : {};
          return (
            <Box
              key={`${visit.start}-${index}`}
              {...(takeable
                ? {
                    type: "button" as const,
                    "data-held-btn": "true",
                    onClick: () => onTakeHeld({ start: visit.start, end: visit.end, label: visit.title ?? "" }),
                  }
                : {})}
              className={cn(
                "absolute overflow-hidden rounded-[var(--radius-control)] border-l-4 px-3 text-left",
                compact ? "flex items-center justify-between gap-2 py-0.5" : "py-1.5",
                cols === 1 && "left-14 right-0",
                !takeable && flexible && "pointer-events-none",
                theirs
                  ? "border-[var(--color-brand)] bg-[var(--color-brand-soft)]"
                  : offered
                    ? "border-[var(--tag-yellow-text)] bg-[var(--tag-yellow-bg)]"
                    : "border-[var(--color-faint)] bg-[var(--color-hover)]",
                takeable && "group outline-none hover:brightness-95 focus-visible:shadow-[var(--focus-ring)]",
              )}
              style={{
                top: y(ms(visit.start)) + 1,
                height: h,
                ...laneStyle,
              }}
            >
              <span className="flex min-w-0 items-baseline gap-2">
                <span className="min-w-0 flex-1 truncate text-[13px] font-semibold text-[var(--color-heading)]">{visit.title ?? "Busy"}</span>
                {takeable ? <span className="shrink-0 text-xs font-medium text-[var(--tag-yellow-text)] underline-offset-2 group-hover:underline">Use this time</span> : null}
              </span>
              <span className={cn("truncate text-xs text-[var(--color-muted)]", compact ? "shrink-0" : "block")}>
                {timeRange(visit.start, visit.end, timezone)}
                {!compact && visit.address ? ` · ${place(visit.address)}` : ""}
              </span>
            </Box>
          );
        })}

        {/* Held slots */}
        {heldNow.map((hold) => {
          const Box = onTakeHeld ? "button" : "div";
          return (
            <Box
              key={`held-${hold.start}`}
              {...(onTakeHeld ? { type: "button" as const, "data-held-btn": "true", onClick: () => onTakeHeld(hold) } : {})}
              className={cn(
                "absolute left-14 right-0 flex items-center justify-between gap-3 overflow-hidden rounded-[var(--radius-control)] border border-[var(--tag-yellow-border,var(--color-border))] px-3 text-left",
                onTakeHeld && "group outline-none hover:brightness-95 focus-visible:shadow-[var(--focus-ring)]",
              )}
              style={{
                top: y(ms(hold.start)) + 2,
                height: Math.max(MIN_BAND, y(ms(hold.end)) - y(ms(hold.start)) - 4),
                background: "repeating-linear-gradient(135deg, var(--color-surface) 0 6px, var(--tag-yellow-bg) 6px 12px)",
              }}
            >
              <span className="truncate text-sm font-semibold text-[var(--tag-yellow-text)]">{hold.label}</span>
              <span className="shrink-0 text-xs tabular-nums text-[var(--tag-yellow-text)]">
                {onTakeHeld ? <span className="mr-2 font-medium group-hover:underline">Use this time</span> : null}
                {timeRange(hold.start, hold.end, timezone)}
              </span>
            </Box>
          );
        })}

        {/* Flexible mode: prominent In-draft blocks, hover ghost, and active draggable/resizable block */}
        {flexible ? (
          <>
            {draftNow.map((draft, idx) => {
              const ds = ms(draft.start);
              const de = ms(draft.end);
              const overlapsActive = activeStartMs !== null && activeEndMs !== null && activeStartMs < de && activeEndMs > ds;
              if (overlapsActive) return null;
              const prominent = activeStartMs === null;
              const h = Math.max(24, y(de) - y(ds) - 4);
              const compact = h < 38;
              return (
                <div
                  key={`draft-${draft.start}-${idx}`}
                  data-draft-start={ds}
                  data-draft-end={de}
                  className={cn(
                    "absolute left-14 right-0 z-10 rounded-[var(--radius-control)] px-3 transition-shadow",
                    compact ? "flex items-center justify-between gap-2 py-0.5" : "flex flex-col justify-between py-1.5",
                    prominent
                      ? "cursor-grab border border-[var(--color-brand)] bg-[var(--color-brand)] text-[var(--color-brand-ink)] shadow-[0_2px_10px_rgba(47,107,255,0.28)] active:cursor-grabbing"
                      : "cursor-pointer border-[1.5px] border-dashed border-[var(--color-brand)] bg-[var(--color-brand-soft)] text-[var(--color-brand-strong)]",
                  )}
                  style={{ top: y(ds) + 2, height: h }}
                >
                  <div className="pointer-events-none flex min-w-0 items-center justify-between gap-2">
                    <span className="truncate text-[13px] font-semibold">{prominent ? "In draft · This appointment" : "Also in draft"}</span>
                    <span className="shrink-0 text-xs font-semibold tabular-nums">{timeRange(ds, de, timezone)}</span>
                  </div>
                  {!compact && prominent ? (
                    <span className="pointer-events-none text-[11px] opacity-85">Click or drag to move · pull edge to resize</span>
                  ) : null}
                </div>
              );
            })}

            {hoverGhost ? (
              <>
                <div
                  className={cn(
                    "pointer-events-none absolute left-0 z-20 -translate-y-1/2 rounded px-1 py-0.5 text-[11px] font-semibold tabular-nums",
                    hoverGhost.outside
                      ? "bg-[var(--tag-yellow-text)] text-[var(--color-surface)]"
                      : "bg-[var(--color-brand)] text-[var(--color-brand-ink)]",
                  )}
                  style={{ top: y(hoverGhost.start) }}
                >
                  {clock(hoverGhost.start, timezone).replace(/\s+[AP]M$/, "")}
                </div>
                <div
                  className={cn(
                    "pointer-events-none absolute left-14 right-0 z-10 flex items-center justify-between gap-2 rounded-[var(--radius-control)] border-[1.5px] border-dashed px-3",
                    hoverGhost.outside
                      ? "border-[var(--tag-yellow-text)] bg-[var(--tag-yellow-bg)] text-[var(--tag-yellow-text)]"
                      : "border-[var(--color-brand)] bg-[var(--color-brand-soft)] text-[var(--color-brand-strong)]",
                  )}
                  style={{ top: y(hoverGhost.start) + 1, height: Math.max(22, y(hoverGhost.end) - y(hoverGhost.start) - 2) }}
                >
                  <span className="text-xs font-semibold tabular-nums">{timeRange(hoverGhost.start, hoverGhost.end, timezone)}</span>
                  <span className="truncate text-[11px] font-medium">{hoverGhost.outside ? "Manual · outside hours" : "Click or drag"}</span>
                </div>
              </>
            ) : null}

            {activeStartMs !== null && activeEndMs !== null ? (() => {
              const durMin = Math.round((activeEndMs - activeStartMs) / 60_000);
              const outside = activeStartMs < baseOpen || activeEndMs > baseClose;
              const bTop = y(activeStartMs) + 1;
              const bH = Math.max(24, y(activeEndMs) - y(activeStartMs) - 2);
              const compact = bH < 38;
              return (
                <>
                  <div
                    data-active-block="true"
                    className={cn(
                      "absolute left-14 right-0 z-20 cursor-grab rounded-[var(--radius-control)] border border-[var(--color-brand)] bg-[var(--color-brand)] px-3 text-[var(--color-brand-ink)] active:cursor-grabbing",
                      compact ? "flex items-center justify-between gap-2 py-0.5" : "flex flex-col justify-between py-1.5",
                      outside
                        ? "ring-2 ring-[var(--tag-yellow-text)] shadow-[0_3px_14px_rgba(47,107,255,0.28)]"
                        : "shadow-[0_3px_14px_rgba(47,107,255,0.34)]",
                    )}
                    style={{ top: bTop, height: bH }}
                  >
                    <div data-resize="top" className="group absolute -top-1.5 left-2 right-2 flex h-3 cursor-ns-resize items-center justify-center">
                      <span className="h-1 w-9 rounded-full bg-current opacity-55 transition-opacity group-hover:opacity-100" />
                    </div>
                    <div className="pointer-events-none flex min-w-0 items-center justify-between gap-2">
                      <span className="truncate text-[13px] font-semibold">This appointment</span>
                      <span className="shrink-0 text-xs font-semibold tabular-nums">{timeRange(activeStartMs, activeEndMs, timezone)}</span>
                    </div>
                    {!compact ? (
                      <div className="pointer-events-none flex items-center justify-between gap-2 text-[11px] opacity-90">
                        <span>
                          {fmtDuration(durMin)}
                          {outside ? " · Outside hours" : ""}
                        </span>
                        <span className="opacity-85">Drag · pull edge</span>
                      </div>
                    ) : null}
                    <div data-resize="bottom" className="group absolute -bottom-1.5 left-2 right-2 flex h-3 cursor-ns-resize items-center justify-center">
                      <span className="h-1 w-9 rounded-full bg-current opacity-60 transition-opacity group-hover:opacity-100" />
                    </div>
                  </div>
                  {dragState && dragState.moved ? (
                    <div
                      className="pointer-events-none absolute right-2 z-30 rounded-md border border-[var(--color-border-strong)] bg-[var(--color-surface)] px-2 py-0.5 text-xs font-semibold tabular-nums text-[var(--color-heading)] shadow-[var(--shadow-pop)]"
                      style={{ top: dragState.type === "bottom" ? bTop + bH + 4 : Math.max(4, bTop - 26) }}
                    >
                      {fmtDuration(durMin)} · {timeRange(activeStartMs, activeEndMs, timezone)}
                    </div>
                  ) : null}
                </>
              );
            })() : null}
          </>
        ) : (
          /* Legacy clickable blocks for SuggestTimes dialog */
          day.blocks
            .filter((block) => !isHeld(block) || isPicked(block))
            .map((block) => {
              const picked = isPicked(block);
              return (
                <button
                  key={block.start}
                  type="button"
                  aria-pressed={picked}
                  onClick={() => onPick(block)}
                  className={cn(
                    "absolute left-14 right-0 flex items-center justify-between gap-3 rounded-[var(--radius-control)] px-3 text-left outline-none focus-visible:shadow-[var(--focus-ring)]",
                    picked
                      ? "border border-[var(--color-brand)] bg-[var(--color-brand)] text-[var(--color-brand-ink)] shadow-[0_2px_8px_rgba(47,107,255,0.3)]"
                      : "border-[1.5px] border-dashed border-[var(--color-brand)] bg-[var(--color-brand-soft)] text-[var(--color-brand-strong)] hover:bg-[var(--color-surface)]",
                  )}
                  style={{ top: y(ms(block.start)) + 2, height: y(ms(block.end)) - y(ms(block.start)) - 4 }}
                >
                  <span className="text-sm font-semibold">{picked ? "This appointment" : "Open"}</span>
                  <span className="text-xs tabular-nums">{timeRange(block.start, block.end, timezone)}</span>
                </button>
              );
            })
        )}
      </div>
      </div>
    </div>
  );
}

/**
 * The appointment dialog's suggested times: the days the person it's assigned
 * to (or anyone who takes appointments) has room over the next two weeks, best
 * first. Opening a day draws it to scale: the visits already in it, the drive
 * between each, and open blocks one appointment long. Picking a block fills in
 * the date and start, and the person when the days are split between several.
 */
export function SuggestTimes({
  search,
  startOpen,
  chosen,
  onPick,
}: {
  search: Search;
  startOpen: boolean;
  /** The picked time's start and person (null when nobody is assigned), to mark it. */
  chosen: { start: string; userId: string | null } | null;
  /** `userId` null leaves the assignee as it is. */
  onPick: (pick: { start: string; userId: string | null }) => void;
}) {
  const [open, setOpen] = useState(startOpen);
  const [showAll, setShowAll] = useState(false);
  // With who it was for: picking a time for anyone sets the person.
  const [result, setResult] = useState<(SuggestedTimes & { forUser: string | null }) | null>(null);
  const [error, setError] = useState("");
  const [expanded, setExpanded] = useState<string | null>(null);
  const [, startTransition] = useTransition();
  // Only the latest search's times are shown.
  const latest = useRef(0);
  const address = search.address.trim();

  // The dialog changes `userId` only when someone is chosen by hand, never by picking a time.
  const userKey = search.userId;
  const searchKey = JSON.stringify([address, search.minutes, search.appointmentId, userKey]);
  useEffect(() => {
    latest.current += 1;
    setResult(null);
    setError("");
    setShowAll(false);
    setExpanded(null);
    if (!open || !address) return;
    const timer = setTimeout(find, SEARCH_DELAY_MS);
    return () => clearTimeout(timer);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open, searchKey]);

  function find() {
    const ticket = ++latest.current;
    startTransition(async () => {
      const found = await suggestTimes(search);
      if (ticket !== latest.current) return;
      if ("error" in found) setError(found.error);
      else setResult({ ...found, forUser: search.userId });
    });
  }

  if (!open) {
    return (
      <button
        type="button"
        className="text-[13px] font-medium text-[var(--color-brand-strong)] hover:underline"
        onClick={() => setOpen(true)}
      >
        Suggest times
      </button>
    );
  }

  // With nobody chosen, each day is one row: whoever's closest that day (the
  // least driving to and from their other visits; a day with none counts as
  // the usual drive). The row names them, and picking a time books them.
  const named = !result?.forUser;
  const closeness = (day: DrawnDay) => blockDrive(bestBlock(day)) ?? result?.fallbackDriveMinutes ?? 30;
  const closest = new Map<string, DrawnDay>();
  if (named) {
    for (const day of result?.days ?? []) {
      const current = closest.get(day.date);
      if (!current || closeness(day) < closeness(current)) closest.set(day.date, day);
    }
  }
  const days = (result?.days ?? []).filter((day) => !named || closest.get(day.date) === day);
  const isPicked = (day: DrawnDay, block: DayBlock) =>
    chosen !== null && (!chosen.userId || chosen.userId === day.userId) && ms(chosen.start) === ms(block.start);

  const row = (day: DrawnDay, timezone: string) => {
    const key = `${day.date}-${day.userId}`;
    const opened = expanded === key;
    const picked = day.blocks.find((block) => isPicked(day, block));
    const shownBlock = picked ?? bestBlock(day);
    const drive = blockDrive(shownBlock);
    const label = dayPart(day.date, { weekday: "short", month: "short", day: "numeric" });
    const summary = `${day.visits.length ? `${plural(day.visits.length, "visit")} booked` : "Nothing booked"} · ${plural(day.blocks.length, "open block")}`;
    return (
      <li
        key={key}
        className={cn(
          "rounded-[var(--radius)] border bg-[var(--color-surface)] transition-colors",
          picked
            ? "border-[var(--color-brand)] shadow-[0_0_0_1px_var(--color-brand)]"
            : opened
              ? "border-[var(--color-border-strong)]"
              : "border-[var(--color-border)] hover:border-[var(--color-border-strong)]",
        )}
      >
        <button
          type="button"
          aria-expanded={opened}
          onClick={() => setExpanded(opened ? null : key)}
          className="flex min-h-12 w-full items-center gap-3 rounded-[var(--radius)] px-3 py-2.5 text-left outline-none focus-visible:shadow-[var(--focus-ring)]"
        >
          <span className="min-w-0 flex-1">
            <span className="block truncate text-sm font-semibold text-[var(--color-heading)]">
              {named && day.name ? `${label} · ${day.name}` : label}
            </span>
            <span className="block truncate text-xs text-[var(--color-muted)]">{summary}</span>
          </span>
          <span className="flex shrink-0 flex-col items-end gap-1">
            <span
              className={cn(
                "text-sm font-semibold tabular-nums",
                picked ? "text-[var(--color-brand-strong)]" : "text-[var(--color-heading)]",
              )}
            >
              {picked ? "Picked " : ""}
              {clock(shownBlock.start, timezone)}
            </span>
            {drive === null ? (
              <Tag tone="gray">No other visits</Tag>
            ) : (
              <Tag tone={driveTone(drive)}>{drive} min drive</Tag>
            )}
          </span>
          <svg
            aria-hidden="true"
            viewBox="0 0 24 24"
            fill="none"
            stroke="currentColor"
            strokeWidth="2"
            strokeLinecap="round"
            strokeLinejoin="round"
            className="h-4 w-4 shrink-0 text-[var(--color-muted)]"
          >
            <path d={opened ? OPEN : CLOSED} />
          </svg>
        </button>
        {opened ? (
          <DayDrawing
            day={day}
            timezone={timezone}
            isPicked={(block) => isPicked(day, block)}
            onPick={(block) => onPick({ start: block.start, userId: result?.forUser ? null : day.userId })}
          />
        ) : null}
      </li>
    );
  };

  const shown = showAll ? days : days.slice(0, SHOWN);
  return (
    <div>
      <span className="mb-1 block text-xs font-medium text-[var(--color-muted)]">When</span>
      {!address ? (
        <p className="text-[13px] text-[var(--color-muted)]">Add the location to see open times.</p>
      ) : error ? (
        <p role="alert" className="text-[13px] text-[var(--color-bad)]">
          {error}
        </p>
      ) : result?.reason === "no_hours" ? (
        <p className="text-[13px] text-[var(--color-muted)]">
          {result.forUser ? "This person doesn't take appointments yet." : "Nobody takes appointments yet."} Set hours in{" "}
          <Link href={settingsHref("availability")} className="font-medium text-[var(--color-brand-strong)] hover:underline">
            Settings › Availability
          </Link>
          .
        </p>
      ) : result ? (
        <div className="space-y-2">
          {days.length ? (
            <ul className="space-y-2">{shown.map((day) => row(day, result.timezone))}</ul>
          ) : (
            <p className="text-[13px] text-[var(--color-muted)]">Nothing open in the next two weeks.</p>
          )}
          {days.length > shown.length ? (
            <button
              type="button"
              className="text-xs font-medium text-[var(--color-brand-strong)] hover:underline"
              onClick={() => setShowAll(true)}
            >
              Show more days
            </button>
          ) : null}
          {result.driveTimes ? null : (
            <p className="text-xs text-[var(--color-muted)]">
              Drive times are a {result.fallbackDriveMinutes} min estimate until Google Maps is set up.
            </p>
          )}
        </div>
      ) : (
        <p className="flex items-center gap-2 text-[13px] text-[var(--color-muted)]">
          <Spinner className="h-3.5 w-3.5" />
          Finding times…
        </p>
      )}
    </div>
  );
}
