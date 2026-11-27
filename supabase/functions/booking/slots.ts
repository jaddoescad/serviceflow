import { instant, wall, weekday } from "../_shared/zoned.ts";

// Open times: each person's hours on the day, minus their appointments and
// Google busy times. Between two appointments there is the break plus the
// drive from one address to the other. Pure, so it can be tested.

export type Hours = { day: number; start: string; end: string };
export type Person = { id: string; name: string; hours: Hours[]; maxPerDay: number | null };
/** A visit nobody is assigned to (`userId` null) is on everyone's day: whoever takes it drives there. */
export type Booked = {
  userId: string | null;
  startsAt: string;
  endsAt: string;
  location: string | null;
  title?: string | null;
  /** A time offered to another customer who may still take it: kept clear, drives included, but not a visit that counts toward the day's maximum. */
  held?: boolean;
};
export type Busy = { userId: string; startsAt: string; endsAt: string };

export type Context = {
  timezone: string;
  bufferMinutes: number;
  people: Person[];
  appointments: Booked[];
  busy: Busy[];
};

/** Minutes to drive between two addresses (either may be unknown). */
export type Travel = (from: string | null, to: string | null) => number;

export type Candidate = {
  userId: string;
  start: number;
  end: number;
  /** Drive from the appointment before, that day; null when there is none. */
  driveBefore: number | null;
  /** Drive to the appointment after, that day; null when there is none. */
  driveAfter: number | null;
  beforeLocation: string | null;
  afterLocation: string | null;
  /** When the appointment before ends and the one after starts; null when there is none. */
  beforeEnd: number | null;
  afterStart: number | null;
  /** Their appointments that day. */
  dayCount: number;
};

/** Starts every quarter hour, so a visit can start as soon as the drive allows. */
export const STEP_MINUTES = 15;
/** Idle time between a visit and this one that still counts as next to it. */
export const NEAR_GAP_MINUTES = 60;
const NEAR_GAP = NEAR_GAP_MINUTES * 60_000;

const toMinutes = (time: string) => {
  const [hour, minute] = time.split(":").map(Number);
  return hour * 60 + minute;
};

/**
 * Every person who can take an appointment of `minutes` at `address`, by
 * start time, on one day; the best fit first (least driving, then the
 * quietest day). Starts before `earliest` are left out.
 */
export function openTimes(
  context: Context,
  day: string,
  minutes: number,
  address: string | null,
  earliest: number,
  travel: Travel,
): Map<number, Candidate[]> {
  const zone = context.timezone;
  const buffer = context.bufferMinutes * 60_000;
  const length = minutes * 60_000;
  const dayStart = instant(day, 0, zone);
  const dayEnd = instant(day, 24 * 60, zone);
  const byStart = new Map<number, Candidate[]>();

  for (const person of context.people) {
    const windows = person.hours.filter((hours) => hours.day === weekday(day));
    if (!windows.length) continue;
    const booked = context.appointments
      .filter((item) => item.userId === person.id || item.userId === null)
      .map((item) => ({ start: Date.parse(item.startsAt), end: Date.parse(item.endsAt), location: item.location, held: item.held ?? false }));
    const dayCount = booked.filter((item) => !item.held && wall(item.start, zone).day === day).length;
    if (person.maxPerDay && dayCount >= person.maxPerDay) continue;
    const busy = context.busy
      .filter((item) => item.userId === person.id)
      .map((item) => ({ start: Date.parse(item.startsAt), end: Date.parse(item.endsAt) }));
    // Drive times to and from this address, once per appointment.
    const drives = booked.map((item) => ({
      ...item,
      to: travel(item.location, address) * 60_000,
      from: travel(address, item.location) * 60_000,
    }));

    for (const window of windows) {
      const close = instant(day, toMinutes(window.end), zone);
      for (let at = toMinutes(window.start); ; at += STEP_MINUTES) {
        const start = instant(day, at, zone);
        const end = start + length;
        if (end > close) break;
        if (start < earliest) continue;
        const clear =
          drives.every((item) => item.end + buffer + item.to <= start || end + buffer + item.from <= item.start) &&
          busy.every((item) => item.end + buffer <= start || end + buffer <= item.start);
        if (!clear) continue;
        // The visit just before and just after, if it is close in time: one
        // hours away is a separate trip, not a drive this time adds. Of visits
        // at the same time (one time offered to several customers), the
        // longest drive, the one that sets the gap.
        const before = drives
          .filter((item) => item.end <= start && item.end > dayStart && start - item.end - item.to <= NEAR_GAP)
          .sort((a, b) => b.end - a.end || b.to - a.to)[0];
        const after = drives
          .filter((item) => item.start >= end && item.start < dayEnd && item.start - end - item.from <= NEAR_GAP)
          .sort((a, b) => a.start - b.start || b.from - a.from)[0];
        const candidate: Candidate = {
          userId: person.id,
          start,
          end,
          driveBefore: before ? Math.round(before.to / 60_000) : null,
          driveAfter: after ? Math.round(after.from / 60_000) : null,
          beforeLocation: before?.location ?? null,
          afterLocation: after?.location ?? null,
          beforeEnd: before?.end ?? null,
          afterStart: after?.start ?? null,
          dayCount,
        };
        byStart.set(start, [...(byStart.get(start) ?? []), candidate]);
      }
    }
  }

  const driving = (candidate: Candidate) => (candidate.driveBefore ?? 0) + (candidate.driveAfter ?? 0);
  for (const candidates of byStart.values()) {
    candidates.sort((a, b) => driving(a) - driving(b) || a.dayCount - b.dayCount);
  }
  return new Map([...byStart].sort((a, b) => a[0] - b[0]));
}

/** Lowercase with single spaces: how addresses are matched and cached. */
export const addressKey = (address: string) => address.trim().toLowerCase().replace(/\s+/g, " ");

export type Preference = {
  /** Days the customer asked for; none means any day. */
  days: string[];
  /** Part of the day: morning starts before noon. */
  window: "any" | "morning" | "afternoon";
};

/** A stretch of a day one person is free: back-to-back start times. */
export type Window = {
  day: string;
  userId: string;
  /** Every start in it, in order. */
  starts: Candidate[];
  /** The start to offer: right after the visit before, else right before the
   * visit after, else the first; in the asked-for part of the day when it can be. */
  suggested: Candidate;
  matchesDay: boolean;
  /** Some start in it is in the asked-for part of the day. */
  matchesTime: boolean;
  /** Days after (or, negative, before) the nearest asked-for day; 0 on one. */
  daysAway: number;
};

const dayNumber = (day: string) => Date.parse(`${day}T00:00:00Z`) / 86_400_000;

/** A stretch this close to another visit that day keeps the day tight; one farther out goes after them. */
export const TIGHT_DRIVE_MINUTES = 15;

/**
 * Each person's free stretches, ranked against what the customer asked for:
 * on an asked-for day and part of the day first. Then stretches within
 * TIGHT_DRIVE_MINUTES of another visit that day, so a visit five minutes
 * from another one on Thursday comes before one 27 minutes away on Tuesday.
 * Then stretches with no visit next to them (a free day), and last the ones
 * a long drive from another visit, still there to choose from. Within each,
 * the nearest other days, then by date and time. Between people at the same
 * time, the one closest to their other visits (a stretch next to none counts
 * as `fallbackDrive`).
 */
export function openWindows(
  open: { day: string; times: Map<number, Candidate[]> }[],
  preference: Preference,
  timeZone: string,
  fallbackDrive: number,
): Window[] {
  const inPart = (candidate: Candidate) => {
    if (preference.window === "any") return true;
    return (preference.window === "morning") === wall(candidate.start, timeZone).minutes < 12 * 60;
  };
  const windows: Window[] = [];
  for (const { day, times } of open) {
    const daysAway = preference.days
      .map((asked) => dayNumber(day) - dayNumber(asked))
      .reduce((nearest, gap) => (Math.abs(gap) < Math.abs(nearest) ? gap : nearest), preference.days.length ? Infinity : 0);
    const byPerson = new Map<string, Candidate[]>();
    for (const candidates of times.values()) {
      for (const candidate of candidates) byPerson.set(candidate.userId, [...(byPerson.get(candidate.userId) ?? []), candidate]);
    }
    for (const [userId, list] of byPerson) {
      list.sort((a, b) => a.start - b.start);
      const runs: Candidate[][] = [];
      for (const candidate of list) {
        const run = runs.at(-1);
        if (run && candidate.start - run.at(-1)!.start === STEP_MINUTES * 60_000) run.push(candidate);
        else runs.push([candidate]);
      }
      for (const starts of runs) {
        const fitting = starts.filter(inPart);
        const pool = fitting.length ? fitting : starts;
        const suggested = starts[0].driveBefore !== null || starts.at(-1)!.driveAfter === null ? pool[0] : pool.at(-1)!;
        windows.push({ day, userId, starts, suggested, matchesDay: daysAway === 0, matchesTime: fitting.length > 0, daysAway });
      }
    }
  }
  /** The shortest drive from a visit next to the stretch; null with no visit next to it. */
  const near = (window: Window) => {
    const drives = [window.starts[0].driveBefore, window.starts.at(-1)!.driveAfter].filter((drive): drive is number => drive !== null);
    return drives.length ? Math.min(...drives) : null;
  };
  const fits = (window: Window) => window.matchesDay && window.matchesTime;
  // Close to another visit first, then a stretch with nothing next to it
  // (a free day), and last one that means a long drive from another visit.
  const tier = (window: Window) => {
    const drive = near(window);
    return drive === null ? 1 : drive <= TIGHT_DRIVE_MINUTES ? 2 : 0;
  };
  const distance = (window: Window) => near(window) ?? fallbackDrive;
  return windows.sort(
    (a, b) =>
      Number(fits(b)) - Number(fits(a)) ||
      tier(b) - tier(a) ||
      Math.abs(a.daysAway) - Math.abs(b.daysAway) ||
      Number(b.matchesTime) - Number(a.matchesTime) ||
      a.starts[0].start - b.starts[0].start ||
      distance(a) - distance(b),
  );
}

/** A visit on a drawn day. */
export type PlanVisit = { start: number; end: number; title: string | null; location: string | null };

/** A pickable block: one appointment long, with the visits just before and after it that day (indexes into `visits`). */
export type PlanBlock = { start: number; end: number; before: number | null; after: number | null };

/** One person's day as the dialog draws it: their hours, visits, and the open blocks between them. */
export type DayPlan = { day: string; userId: string; open: number; close: number; visits: PlanVisit[]; blocks: PlanBlock[] };

/**
 * Each day and person with open stretches, in the order of their best stretch:
 * their working hours that day, the visits inside them (one per time and
 * address), and blocks one appointment long: each stretch's suggested time,
 * then back to back around it.
 */
export function dayPlans(context: Context, windows: Window[], minutes: number): DayPlan[] {
  const zone = context.timezone;
  const length = minutes * 60_000;
  const groups = new Map<string, Window[]>();
  for (const window of windows) {
    const key = `${window.day}|${window.userId}`;
    groups.set(key, [...(groups.get(key) ?? []), window]);
  }
  const plans: DayPlan[] = [];
  for (const group of groups.values()) {
    const { day, userId } = group[0];
    const person = context.people.find((item) => item.id === userId);
    const hours = person?.hours.filter((item) => item.day === weekday(day)) ?? [];
    if (!hours.length) continue;
    const open = Math.min(...hours.map((item) => instant(day, toMinutes(item.start), zone)));
    const close = Math.max(...hours.map((item) => instant(day, toMinutes(item.end), zone)));
    const dayStart = instant(day, 0, zone);
    const dayEnd = instant(day, 24 * 60, zone);
    const seen = new Set<string>();
    const visits: PlanVisit[] = context.appointments
      .filter((item) => item.userId === userId || item.userId === null)
      .map((item) => ({
        start: Date.parse(item.startsAt),
        end: Date.parse(item.endsAt),
        title: item.title?.trim() || null,
        location: item.location?.trim() || null,
      }))
      // Show all timed visits on this local calendar day (including ones before open or at/after close,
      // e.g. a 3:00 PM visit after 10 AM–3 PM booking hours) while skipping 24h all-day blocks.
      .filter((item) => item.start < dayEnd && item.end > dayStart && item.end - item.start < 20 * 3_600_000)
      .sort((a, b) => a.start - b.start || a.end - b.end)
      .filter((item) => {
        const key = `${item.start}|${item.end}|${item.location ? addressKey(item.location) : ""}`;
        if (seen.has(key)) return false;
        seen.add(key);
        return true;
      });
    // Each stretch's suggested time is a block exactly as offered (it hugs the
    // visit next to it); the other blocks pack outward from it in both
    // directions, so blocks stay back-to-back with any leftover time at the
    // outer edge instead of trapped as a hole in the middle.
    const taken: { start: number; end: number }[] = [];
    const fits = (start: number) => !taken.some((item) => start < item.end && item.start < start + length);
    const place = (start: number) => fits(start) && taken.push({ start, end: start + length });
    for (const window of group) place(window.suggested.start);
    for (const window of group) {
      const anchor = window.suggested.start;
      const ordered = [...window.starts].sort((a, b) => a.start - b.start);
      for (let index = ordered.length - 1; index >= 0; index -= 1) {
        if (ordered[index].start < anchor) place(ordered[index].start);
      }
      for (const candidate of ordered) {
        if (candidate.start > anchor) place(candidate.start);
      }
    }
    const blocks: PlanBlock[] = taken
      .sort((a, b) => a.start - b.start)
      .map(({ start, end }) => {
        const before = visits.reduce<number | null>((found, item, index) => (item.end <= start ? index : found), null);
        const after = visits.findIndex((item) => item.start >= end);
        return { start, end, before, after: after === -1 ? null : after };
      });
    plans.push({ day, userId, open, close, visits, blocks });
  }
  return plans;
}
