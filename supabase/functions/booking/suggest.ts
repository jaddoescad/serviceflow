import type { SupabaseClient } from "https://esm.sh/@supabase/supabase-js@2.45.4";
import { addDays, instant, isDay, wall, weekday } from "../_shared/zoned.ts";
import { addressKey, type Booked, type Candidate, type Context, type DayPlan, dayPlans, openTimes, openWindows, type Preference } from "./slots.ts";

// Suggested times for a company, shared by the booking function (managers in
// the appointment dialog) and the lead-agent function (an AI agent with a key).
// See index.ts for the request and reply.

type BookingContext = Context & { travelMinutes: number; appointments: Booked[] };

type Distances = (from: string | null, to: string | null) => { minutes: number; meters: number | null };

const SEARCH_DAYS = 21;
const MAX_WINDOWS = 48;
/** At least this many days of open times; "Show more dates" asks for the next ones from `from`. */
const LIST_DAYS = 14;
const MAX_DAYS = 14;
const MAX_DESTINATIONS = 100;
const ROUTES = "https://routes.googleapis.com/distanceMatrix/v2:computeRouteMatrix";
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export async function suggest(admin: SupabaseClient, org: string, body: Record<string, unknown>) {
  // Lightweight drive-time lookup for consecutive appointments on the Appointments calendar.
  if (Array.isArray(body.legs)) {
    return await lookupDriveLegs(admin, body.legs);
  }

  const address = text(body.address, 300);
  const minutes = typeof body.minutes === "number" && body.minutes >= 15 && body.minutes <= 480 ? Math.round(body.minutes) : 60;
  const userId = typeof body.userId === "string" && UUID.test(body.userId) ? body.userId : null;
  const exclude = typeof body.appointmentId === "string" && UUID.test(body.appointmentId) ? body.appointmentId : null;
  const window = body.window === "morning" || body.window === "afternoon" ? body.window : "any";
  const asked = Array.isArray(body.days) ? [...new Set(body.days.filter(isDay))].sort().slice(0, 14) : [];
  // "Show more dates": the next LIST_DAYS days from this day, nothing earlier.
  const later = isDay(body.from) ? body.from : null;

  // Read a month from yesterday (UTC); the company's own today is within it.
  const utcToday = new Date().toISOString().slice(0, 10);
  const context = await rpc<BookingContext>(admin, "booking_context", {
    requested_org: org,
    requested_from: `${addDays(utcToday, -2)}T00:00:00Z`,
    requested_to: `${addDays([utcToday, ...asked, ...(later ? [later] : [])].sort().at(-1)!, SEARCH_DAYS + 2)}T00:00:00Z`,
    requested_user: userId,
    requested_exclude: exclude,
  });
  // Times offered to other customers who may still take them (sent by
  // Appointment workflows): kept clear like visits, drives included.
  const people = new Set(context.people.map((person) => person.id));
  const holds: Booked[] = (Array.isArray(body.holds) ? body.holds : []).slice(0, 50).flatMap((hold: unknown) => {
    if (!hold || typeof hold !== "object") return [];
    const item = hold as Record<string, unknown>;
    const startsAt = typeof item.startsAt === "string" ? Date.parse(item.startsAt) : NaN;
    const endsAt = typeof item.endsAt === "string" ? Date.parse(item.endsAt) : NaN;
    if (typeof item.userId !== "string" || !people.has(item.userId) || !(endsAt > startsAt)) return [];
    return [{
      userId: item.userId,
      startsAt: new Date(startsAt).toISOString(),
      endsAt: new Date(endsAt).toISOString(),
      location: text(item.location, 300),
      title: text(item.title, 120),
      held: true,
    }];
  });
  context.appointments = [...context.appointments, ...holds];
  const zone = context.timezone;
  const today = wall(Date.now(), zone).day;
  const days = asked.filter((day) => day >= today);
  const preference: Preference = { days, window };
  // From a few days before the first asked-for day to a week past the last,
  // and always at least LIST_DAYS days; or, for more dates, LIST_DAYS days from `later`.
  const from = later && later > today ? later : days.length ? [addDays(days[0], -3), today].sort().at(-1)! : today;
  const to = later
    ? addDays(from, LIST_DAYS - 1)
    : [addDays(from, SEARCH_DAYS - 1), [days.length ? addDays(days.at(-1)!, 7) : today, addDays(from, LIST_DAYS - 1)].sort().at(-1)!].sort()[0];

  const reply = {
    timezone: zone,
    minutes,
    windows: [] as Record<string, unknown>[],
    days: [] as Record<string, unknown>[],
    // Read by the site deployed before free stretches; remove once the new panel is live.
    best: [] as Record<string, unknown>[],
    other: [] as Record<string, unknown>[],
    driveTimes: Boolean(Deno.env.get("GOOGLE_MAPS_API_KEY")),
    fallbackDriveMinutes: context.travelMinutes,
  };
  if (!context.people.length) return { ...reply, reason: "no_hours" };

  const locations = context.appointments.map((item) => item.location);
  const nearby = await travelTimes(admin, address, locations, context.travelMinutes, []);
  const travel = (a: string | null, b: string | null) => nearby(a, b).minutes;
  const open = [];
  for (let day = from; day <= to; day = addDays(day, 1)) {
    open.push({ day, times: openTimes(context, day, minutes, address, Date.now(), travel) });
  }
  const ranked = openWindows(open, preference, zone, context.travelMinutes);
  const windows = ranked.slice(0, MAX_WINDOWS);
  // The drawn days, and the drive between each visit and the next in them.
  const plans: DayPlan[] = dayPlans(context, ranked, minutes).slice(0, MAX_DAYS);
  // When a manager opens a specific single day for manual booking (including outside working hours
  // or on a fully booked day), make sure each bookable person's day is still drawn with their visits.
  if (body.includeDay === true && asked.length === 1) {
    const targetDay = asked[0];
    const dayStart = instant(targetDay, 0, zone);
    const dayEnd = instant(targetDay, 24 * 60, zone);
    const toMins = (time: string) => {
      const [h, m] = time.split(":").map(Number);
      return h * 60 + m;
    };
    for (const person of context.people) {
      if (plans.some((plan) => plan.day === targetDay && plan.userId === person.id)) continue;
      const hours = person.hours.filter((item) => item.day === weekday(targetDay));
      const openAt = hours.length ? Math.min(...hours.map((item) => instant(targetDay, toMins(item.start), zone))) : instant(targetDay, 10 * 60, zone);
      const closeAt = hours.length ? Math.max(...hours.map((item) => instant(targetDay, toMins(item.end), zone))) : instant(targetDay, 15 * 60, zone);
      const seen = new Set<string>();
      const visits = context.appointments
        .filter((item) => item.userId === person.id || item.userId === null)
        .map((item) => ({
          start: Date.parse(item.startsAt),
          end: Date.parse(item.endsAt),
          title: item.title?.trim() || null,
          location: item.location?.trim() || null,
        }))
        .filter((item) => item.start < dayEnd && item.end > dayStart && item.end - item.start < 20 * 3_600_000)
        .sort((a, b) => a.start - b.start || a.end - b.end)
        .filter((item) => {
          const key = `${item.start}|${item.end}|${item.location ? addressKey(item.location) : ""}`;
          if (seen.has(key)) return false;
          seen.add(key);
          return true;
        });
      plans.push({ day: targetDay, userId: person.id, open: openAt, close: closeAt, visits, blocks: [] });
    }
  }
  const legs = plans.flatMap((plan) =>
    plan.visits.slice(1).flatMap((item, index) => {
      const from = plan.visits[index].location;
      return from && item.location ? [[from, item.location] as [string, string]] : [];
    }),
  );
  const distances = legs.length ? await travelTimes(admin, address, locations, context.travelMinutes, legs) : nearby;
  const names = new Map(context.people.map((person) => [person.id, person.name]));
  const iso = (ms: number) => new Date(ms).toISOString();
  // The visit just before the stretch (when it ends) and the one just after it (when it starts), that day.
  const visit = (location: string | null, drive: number | null, at: number | null) =>
    location !== null && drive !== null && at !== null
      ? { address: location, minutes: drive, meters: distances(address, location).meters, at: iso(at) }
      : null;
  const described = windows.map((window) => {
    const first = window.starts[0];
    const last = window.starts.at(-1)!;
    return {
      date: window.day,
      userId: window.userId,
      name: names.get(window.userId) ?? null,
      start: iso(first.start),
      end: iso(last.end),
      starts: window.starts.map((candidate) => iso(candidate.start)),
      suggested: iso(window.suggested.start),
      matchesDay: window.matchesDay,
      matchesTime: window.matchesTime,
      daysAway: window.daysAway,
      before: visit(first.beforeLocation, first.driveBefore, first.beforeEnd),
      after: visit(last.afterLocation, last.driveAfter, last.afterStart),
    };
  });
  // The old panel's rows: each stretch's suggested start.
  const legacy = windows.map((window, index) => {
    const pick: Candidate = window.suggested;
    const near = described[index].before ?? described[index].after;
    return {
      start: iso(pick.start),
      end: iso(pick.end),
      date: window.day,
      userId: window.userId,
      name: names.get(window.userId) ?? null,
      matchesDay: window.matchesDay,
      matchesTime: window.matchesTime,
      daysAway: window.daysAway,
      nearby: near ? { ...near, side: described[index].before ? "before" : "after" } : null,
    };
  });
  const drive = (from: string | null, to: string | null) => {
    if (!from || !to) return null;
    const leg = distances(from, to);
    return { minutes: leg.minutes, meters: leg.meters };
  };
  const drawn = plans.map((plan) => ({
    date: plan.day,
    userId: plan.userId,
    name: names.get(plan.userId) ?? null,
    open: iso(plan.open),
    close: iso(plan.close),
    bufferMinutes: context.bufferMinutes,
    visits: plan.visits.map((item, index) => ({
      start: iso(item.start),
      end: iso(item.end),
      title: item.title,
      address: item.location,
      // The drive on to the next visit; null for the last one.
      next: index + 1 < plan.visits.length ? drive(item.location, plan.visits[index + 1].location) : null,
      // Drive between this visit and the appointment being scheduled (for flexible calendar limits).
      driveFrom: drive(item.location, address) ?? (address ? { minutes: context.travelMinutes, meters: null } : null),
      driveTo: drive(address, item.location) ?? (address ? { minutes: context.travelMinutes, meters: null } : null),
    })),
    blocks: plan.blocks.map((block) => {
      // Visits at the same time (one time offered to several customers): show the longest drive, the one that sets the gap.
      const farthest = (index: number, toward: boolean) => {
        const same = plan.visits
          .map((item, at) => ({ item, at }))
          .filter(({ item }) => item.start === plan.visits[index].start && item.end === plan.visits[index].end);
        const legs = same.map(({ item, at }) => ({ at, leg: (toward ? drive(address, item.location) : drive(item.location, address)) ?? { minutes: context.travelMinutes, meters: null } }));
        return legs.reduce((longest, leg) => (leg.leg.minutes > longest.leg.minutes ? leg : longest));
      };
      const before = block.before === null ? null : farthest(block.before, false);
      const after = block.after === null ? null : farthest(block.after, true);
      return {
        start: iso(block.start),
        end: iso(block.end),
        before: before ? { visit: before.at, ...before.leg } : null,
        after: after ? { visit: after.at, ...after.leg } : null,
      };
    }),
  }));
  return { ...reply, windows: described, best: legacy, days: drawn };
}

/**
 * Drive minutes and metres between `address` and the appointments'
 * addresses, and between each pair in `legs`: cached, else from Google, else
 * the company's fallback minutes. Same address: no drive. Driving is taken to
 * be the same both ways.
 */
async function travelTimes(
  admin: SupabaseClient,
  address: string | null,
  locations: (string | null)[],
  fallback: number,
  legs: [string, string][],
): Promise<Distances> {
  const known = new Map<string, { seconds: number; meters: number | null }>();
  const pair = (a: string, b: string) => (a < b ? `${a}\n${b}` : `${b}\n${a}`);
  const spelled = new Map<string, string>();
  const wanted = new Map<string, [string, string]>();
  const want = (from: string, to: string) => {
    const a = addressKey(from);
    const b = addressKey(to);
    if (a === b) return;
    spelled.set(a, from);
    spelled.set(b, to);
    if (!wanted.has(pair(a, b))) wanted.set(pair(a, b), [a, b]);
  };
  if (address) {
    for (const location of locations) if (location) want(address, location);
  }
  for (const [from, to] of legs) want(from, to);

  const pairs = [...wanted.values()].slice(0, MAX_DESTINATIONS * 2);
  if (pairs.length) {
    const cached = await rpc<{ from: string; to: string; seconds: number; meters: number | null }[]>(
      admin,
      "cached_travel_times",
      { requested_pairs: pairs.flatMap(([a, b]) => [{ from_key: a, to_key: b }, { from_key: b, to_key: a }]) },
    );
    for (const row of cached) known.set(pair(row.from, row.to), { seconds: row.seconds, meters: row.meters });
    const apiKey = Deno.env.get("GOOGLE_MAPS_API_KEY");
    const missing = pairs.filter(([a, b]) => !known.has(pair(a, b)));
    if (missing.length && apiKey) {
      // One request per starting address.
      const byOrigin = new Map<string, string[]>();
      for (const [a, b] of missing) byOrigin.set(a, [...(byOrigin.get(a) ?? []), b]);
      const results = await Promise.all(
        [...byOrigin].slice(0, 40).map(async ([origin, keys]) => {
          const fetched = await routeMatrix(apiKey, spelled.get(origin)!, keys.map((key) => spelled.get(key)!));
          return keys.flatMap((key) => {
            const route = fetched.get(spelled.get(key)!);
            return route ? [{ from_key: origin, to_key: key, seconds: route.seconds, meters: route.meters }] : [];
          });
        }),
      );
      const rows = results.flat();
      for (const row of rows) known.set(pair(row.from_key, row.to_key), { seconds: row.seconds, meters: row.meters });
      if (rows.length) await rpc(admin, "save_travel_times", { requested_rows: rows });
    }
  }

  return (from, to) => {
    if (!from || !to) return { minutes: fallback, meters: null };
    const a = addressKey(from);
    const b = addressKey(to);
    if (a === b) return { minutes: 0, meters: 0 };
    const route = known.get(pair(a, b));
    return route ? { minutes: Math.ceil(route.seconds / 60), meters: route.meters } : { minutes: fallback, meters: null };
  };
}

/**
 * Look up cached or Google Routes drive times for specific address pairs (used
 * to display travel time between consecutive visits on the Appointments calendar).
 * Unknown / non-geocodable locations are omitted instead of faking a fallback.
 */
async function lookupDriveLegs(admin: SupabaseClient, rawLegs: unknown[]) {
  const pair = (a: string, b: string) => (a < b ? `${a}\n${b}` : `${b}\n${a}`);
  const known = new Map<string, { seconds: number; meters: number | null }>();
  const spelled = new Map<string, string>();
  const wanted = new Map<string, [string, string]>();
  const samePairs = new Set<string>();

  for (const item of rawLegs.slice(0, 80)) {
    if (!Array.isArray(item) || item.length < 2) continue;
    const from = text(item[0], 300);
    const to = text(item[1], 300);
    if (!from || !to) continue;
    const a = addressKey(from);
    const b = addressKey(to);
    if (!a || !b) continue;
    if (a === b) {
      samePairs.add(pair(a, b));
      continue;
    }
    spelled.set(a, from);
    spelled.set(b, to);
    const key = pair(a, b);
    if (!wanted.has(key)) wanted.set(key, [a, b]);
  }

  const pairs = [...wanted.values()].slice(0, 80);
  if (pairs.length) {
    const cached = await rpc<{ from: string; to: string; seconds: number; meters: number | null }[]>(
      admin,
      "cached_travel_times",
      { requested_pairs: pairs.flatMap(([a, b]) => [{ from_key: a, to_key: b }, { from_key: b, to_key: a }]) },
    );
    for (const row of cached) known.set(pair(row.from, row.to), { seconds: row.seconds, meters: row.meters });
    const apiKey = Deno.env.get("GOOGLE_MAPS_API_KEY");
    const missing = pairs.filter(([a, b]) => !known.has(pair(a, b)));
    if (missing.length && apiKey) {
      const byOrigin = new Map<string, string[]>();
      for (const [a, b] of missing) byOrigin.set(a, [...(byOrigin.get(a) ?? []), b]);
      const results = await Promise.all(
        [...byOrigin].slice(0, 30).map(async ([origin, keys]) => {
          const fetched = await routeMatrix(apiKey, spelled.get(origin)!, keys.map((key) => spelled.get(key)!));
          return keys.flatMap((key) => {
            const route = fetched.get(spelled.get(key)!);
            return route ? [{ from_key: origin, to_key: key, seconds: route.seconds, meters: route.meters }] : [];
          });
        }),
      );
      const rows = results.flat();
      for (const row of rows) known.set(pair(row.from_key, row.to_key), { seconds: row.seconds, meters: row.meters });
      if (rows.length) await rpc(admin, "save_travel_times", { requested_rows: rows });
    }
  }

  const drives: Record<string, { minutes: number; meters: number | null }> = {};
  for (const key of samePairs) drives[key] = { minutes: 0, meters: 0 };
  for (const [key, route] of known) {
    drives[key] = { minutes: Math.ceil(route.seconds / 60), meters: route.meters };
  }
  return { drives };
}

/** The drive from `origin` to each destination Google found a route to. */
async function routeMatrix(
  apiKey: string,
  origin: string,
  destinations: string[],
): Promise<Map<string, { seconds: number; meters: number | null }>> {
  const result = new Map<string, { seconds: number; meters: number | null }>();
  // Google takes at most 50 addresses per request.
  for (let index = 0; index < destinations.length; index += 49) {
    const chunk = destinations.slice(index, index + 49);
    try {
      const response = await fetch(ROUTES, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "X-Goog-Api-Key": apiKey,
          "X-Goog-FieldMask": "destinationIndex,duration,distanceMeters,condition",
        },
        body: JSON.stringify({
          origins: [{ waypoint: { address: origin } }],
          destinations: chunk.map((address) => ({ waypoint: { address } })),
          travelMode: "DRIVE",
          routingPreference: "TRAFFIC_UNAWARE",
        }),
        signal: AbortSignal.timeout(8_000),
      });
      if (!response.ok) {
        console.error(JSON.stringify({ message: "routes failed", status: response.status, body: await response.text() }));
        break;
      }
      const elements = (await response.json()) as {
        destinationIndex?: number;
        duration?: string;
        distanceMeters?: number;
        condition?: string;
      }[];
      for (const element of elements) {
        const seconds = Number.parseInt(element.duration ?? "", 10);
        // Google leaves out a zero index.
        const destination = chunk[element.destinationIndex ?? 0];
        if (element.condition === "ROUTE_EXISTS" && Number.isFinite(seconds) && destination) {
          result.set(destination, { seconds, meters: element.distanceMeters ?? null });
        }
      }
    } catch (reason) {
      console.error(JSON.stringify({ message: "routes failed", error: String(reason) }));
      break;
    }
  }
  return result;
}

async function rpc<T = unknown>(client: SupabaseClient, fn: string, args: Record<string, unknown>): Promise<T> {
  const { data, error } = await client.rpc(fn, args);
  if (error) throw new Error(`${fn}: ${error.message}`);
  return data as T;
}

function text(value: unknown, max: number): string | null {
  return typeof value === "string" && value.trim() ? value.trim().slice(0, max) : null;
}
