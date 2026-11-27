import { strict as assert } from "node:assert";
import { instant } from "../_shared/zoned.ts";
import { addressKey, type Context, dayPlans, openTimes, openWindows, type Travel } from "./slots.ts";

const zone = "America/Toronto";
// Tuesday, November 3, 2026 (Eastern Standard Time).
const day = "2026-11-03";
const at = (hour: number, minute = 0) => instant(day, hour * 60 + minute, zone);
const iso = (hour: number, minute = 0) => new Date(at(hour, minute)).toISOString();
const clock = (ms: number) => new Date(ms).toLocaleTimeString("en-US", { timeZone: zone, hour: "numeric", minute: "2-digit" });

const scott = { id: "scott", name: "Scott", hours: [{ day: 2, start: "09:00", end: "13:00" }], maxPerDay: null };
const jad = { id: "jad", name: "Jad", hours: [{ day: 2, start: "09:00", end: "13:00" }], maxPerDay: null };
const base: Context = { timezone: zone, bufferMinutes: 0, people: [scott], appointments: [], busy: [] };
const flat = (minutes: number): Travel => (from, to) => (from && to && from === to ? 0 : minutes);
const starts = (map: Map<number, unknown[]>) => [...map.keys()].map(clock);

Deno.test("hours give a start every quarter hour that fits the appointment", () => {
  const times = openTimes(base, day, 60, "1 Main St", 0, flat(30));
  assert.deepEqual(starts(times), [
    "9:00 AM", "9:15 AM", "9:30 AM", "9:45 AM", "10:00 AM", "10:15 AM", "10:30 AM",
    "10:45 AM", "11:00 AM", "11:15 AM", "11:30 AM", "11:45 AM", "12:00 PM",
  ]);
  assert.equal(openTimes(base, "2026-11-04", 60, "1 Main St", 0, flat(30)).size, 0);
});

Deno.test("starts before the earliest allowed time are left out", () => {
  const times = openTimes(base, day, 60, "1 Main St", at(11, 15), flat(30));
  assert.deepEqual(starts(times), ["11:15 AM", "11:30 AM", "11:45 AM", "12:00 PM"]);
});

Deno.test("an appointment blocks its time plus the drive to and from it", () => {
  const context = {
    ...base,
    appointments: [{ userId: "scott", startsAt: iso(10), endsAt: iso(11), location: "9 Elm St" }],
  };
  // 20 minutes each way: free until 9:40, from 11:20 (next quarter hour 11:30).
  const times = openTimes(context, day, 30, "1 Main St", 0, flat(20));
  assert.deepEqual(starts(times), ["9:00 AM", "11:30 AM", "11:45 AM", "12:00 PM", "12:15 PM", "12:30 PM"]);
  const [after] = times.get(at(11, 30))!;
  assert.equal(after.driveBefore, 20);
  assert.equal(after.beforeEnd, at(11));
  assert.equal(after.driveAfter, null);
  const [before] = times.get(at(9))!;
  assert.equal(before.driveAfter, 20);
  assert.equal(before.afterStart, at(10));
});

Deno.test("the break between appointments applies to Google busy times too", () => {
  const context = {
    ...base,
    bufferMinutes: 30,
    busy: [{ userId: "scott", startsAt: iso(11), endsAt: iso(12) }],
  };
  const times = openTimes(context, day, 60, "1 Main St", 0, flat(0));
  assert.deepEqual(starts(times), ["9:00 AM", "9:15 AM", "9:30 AM"]);
});

Deno.test("a full day is left out", () => {
  const context = {
    ...base,
    people: [{ ...scott, maxPerDay: 1 }],
    appointments: [{ userId: "scott", startsAt: iso(9), endsAt: iso(10), location: "1 Main St" }],
  };
  assert.equal(openTimes(context, day, 60, "1 Main St", 0, flat(0)).size, 0);
});

Deno.test("the person with the shortest drive comes first", () => {
  const context = {
    ...base,
    people: [scott, jad],
    appointments: [
      { userId: "scott", startsAt: iso(9), endsAt: iso(10), location: "far" },
      { userId: "jad", startsAt: iso(9), endsAt: iso(10), location: "near" },
    ],
  };
  const travel: Travel = (from, to) => (from === "far" || to === "far" ? 45 : 5);
  const times = openTimes(context, day, 60, "1 Main St", 0, travel);
  assert.deepEqual(times.get(at(11))!.map((candidate) => candidate.userId), ["jad", "scott"]);
  // Only Jad is back in time for 10:30.
  assert.deepEqual(times.get(at(10, 30))!.map((candidate) => candidate.userId), ["jad"]);
});

Deno.test("a visit nobody is assigned to counts for everyone", () => {
  const context = {
    ...base,
    people: [scott, jad],
    appointments: [{ userId: null, startsAt: iso(10), endsAt: iso(11), location: "1 Main St" }],
  };
  const times = openTimes(context, day, 60, "1 Main St", 0, flat(30));
  // Next door to it, so right after it, for either person.
  assert.deepEqual(times.get(at(11))!.map((candidate) => [candidate.userId, candidate.driveBefore]), [
    ["scott", 0],
    ["jad", 0],
  ]);
  assert.equal(times.has(at(10)), false);
});

Deno.test("hours ending at midnight and split days both work", () => {
  const context = {
    ...base,
    people: [{ ...scott, hours: [{ day: 2, start: "08:00", end: "09:00" }, { day: 2, start: "23:00", end: "24:00" }] }],
  };
  assert.deepEqual(starts(openTimes(context, day, 60, null, 0, flat(30))), ["8:00 AM", "11:00 PM"]);
});

const span = (window: { starts: { start: number; end: number }[] }) =>
  `${clock(window.starts[0].start)}–${clock(window.starts.at(-1)!.end)}`;

Deno.test("free time comes as stretches around visits, asked-for ones first", () => {
  const context = {
    ...base,
    people: [{ ...scott, hours: [{ day: 2, start: "09:00", end: "17:00" }, { day: 3, start: "09:00", end: "17:00" }] }],
    appointments: [{ userId: "scott", startsAt: iso(14), endsAt: iso(15), location: "next door" }],
  };
  const travel: Travel = (from, to) => (from === "next door" || to === "next door" ? 5 : 30);
  const open = [day, "2026-11-04"].map((date) => ({ day: date, times: openTimes(context, date, 60, "1 Main St", 0, travel) }));
  const windows = openWindows(open, { days: [day], window: "afternoon" }, zone, 30);
  // Tuesday: free until the drive to the 2 PM visit, and again after it.
  assert.deepEqual(windows.map((window) => [window.day === day ? "Tue" : "Wed", span(window)]), [
    ["Tue", "9:00 AM–1:45 PM"],
    ["Tue", "3:15 PM–5:00 PM"],
    ["Wed", "9:00 AM–5:00 PM"],
  ]);
  // Before a visit, the afternoon start closest to it; after one, right after it.
  assert.equal(clock(windows[0].suggested.start), "12:45 PM");
  assert.equal(clock(windows[1].suggested.start), "3:15 PM");
  assert.equal(clock(windows[2].suggested.start), "12:00 PM");
  assert.deepEqual(windows.map((window) => window.daysAway), [0, 0, 1]);
});

Deno.test("an empty day is one stretch with the first start offered", () => {
  const context = { ...base, people: [{ ...scott, hours: [{ day: 2, start: "09:00", end: "17:00" }] }] };
  const open = [{ day, times: openTimes(context, day, 60, "1 Main St", 0, flat(30)) }];
  const [only, ...rest] = openWindows(open, { days: [], window: "any" }, zone, 30);
  assert.equal(rest.length, 0);
  assert.equal(span(only), "9:00 AM–5:00 PM");
  assert.equal(only.starts.length, 29);
  assert.equal(clock(only.suggested.start), "9:00 AM");
});

Deno.test("each person gets their own stretches", () => {
  const context = {
    ...base,
    people: [scott, { ...jad, hours: [{ day: 2, start: "11:00", end: "13:00" }] }],
  };
  const open = [{ day, times: openTimes(context, day, 60, "1 Main St", 0, flat(30)) }];
  const windows = openWindows(open, { days: [day], window: "morning" }, zone, 30);
  assert.deepEqual(windows.map((window) => [window.userId, span(window)]), [
    ["scott", "9:00 AM–1:00 PM"],
    ["jad", "11:00 AM–1:00 PM"],
  ]);
});

Deno.test("an empty day comes before a stretch a long drive from another visit", () => {
  const context = {
    ...base,
    people: [{ ...scott, hours: [{ day: 2, start: "10:00", end: "15:00" }, { day: 3, start: "10:00", end: "15:00" }] }],
    appointments: [{ userId: "scott", startsAt: iso(10), endsAt: iso(11), location: "far" }],
  };
  const travel: Travel = (from, to) => (from === "far" || to === "far" ? 50 : 30);
  const open = [day, "2026-11-04"].map((date) => ({ day: date, times: openTimes(context, date, 60, "1 Main St", 0, travel) }));
  const windows = openWindows(open, { days: [], window: "any" }, zone, 30);
  // Tuesday is free once the 50-minute drive from the 10 AM visit fits, but
  // Wednesday has no drive from another visit, so it comes first.
  assert.deepEqual(windows.map((window) => [window.day === day ? "Tue" : "Wed", span(window)]), [
    ["Wed", "10:00 AM–3:00 PM"],
    ["Tue", "12:00 PM–3:00 PM"],
  ]);
  assert.equal(clock(windows[1].suggested.start), "12:00 PM");
  assert.equal(windows[1].suggested.driveBefore, 50);
});

Deno.test("a visit hours away is not next to a time", () => {
  const context = {
    ...base,
    people: [{ ...scott, hours: [{ day: 2, start: "10:00", end: "15:00" }] }],
    appointments: [{ userId: "scott", startsAt: iso(18), endsAt: iso(19), location: "far" }],
  };
  const times = openTimes(context, day, 60, "1 Main St", 0, flat(25));
  // 2 PM ends at 3, three hours before the 6 PM visit: a separate trip.
  assert.equal(times.get(at(14))![0].driveAfter, null);
  const [only] = openWindows([{ day, times }], { days: [], window: "any" }, zone, 30);
  assert.equal(clock(only.suggested.start), "10:00 AM");
});

Deno.test("a stretch near another visit comes before an earlier one across town", () => {
  const context = {
    ...base,
    people: [{ ...scott, hours: [{ day: 2, start: "09:00", end: "17:00" }, { day: 3, start: "09:00", end: "17:00" }] }],
    appointments: [
      { userId: "scott", startsAt: iso(9), endsAt: iso(10), location: "across town" },
      { userId: "scott", startsAt: new Date(instant("2026-11-04", 9 * 60, zone)).toISOString(), endsAt: new Date(instant("2026-11-04", 10 * 60, zone)).toISOString(), location: "next door" },
    ],
  };
  const travel: Travel = (from, to) => (from === "next door" || to === "next door" ? 5 : 27);
  const open = [day, "2026-11-04"].map((date) => ({ day: date, times: openTimes(context, date, 60, "1 Main St", 0, travel) }));
  const windows = openWindows(open, { days: [], window: "any" }, zone, 30);
  // Wednesday, 5 minutes from that day's visit, first; Tuesday, 27 minutes away, still offered after it.
  assert.deepEqual(windows.map((window) => [window.day === day ? "Tue" : "Wed", clock(window.suggested.start)]), [
    ["Wed", "10:15 AM"],
    ["Tue", "10:30 AM"],
  ]);
});

Deno.test("a drawn day has its visits once each, the suggested time as a block, and hour blocks around it", () => {
  const context: Context = {
    ...base,
    people: [{ ...scott, hours: [{ day: 2, start: "09:00", end: "17:00" }] }],
    appointments: [
      { userId: "scott", startsAt: iso(14), endsAt: iso(15), location: "next door", title: "Laura" },
      // The same booking from the shared calendar, and one after hours.
      { userId: "scott", startsAt: iso(14), endsAt: iso(15), location: "Next  Door", title: "Laura" },
      { userId: "scott", startsAt: iso(18), endsAt: iso(19), location: "far", title: "Evening" },
    ],
  };
  // Drive times look addresses up the way the real ones do: "Next  Door" is next door.
  const near = (place: string | null) => place !== null && addressKey(place) === "next door";
  const travel: Travel = (from, to) => (near(from) || near(to) ? 5 : 30);
  const open = [{ day, times: openTimes(context, day, 60, "1 Main St", 0, travel) }];
  const windows = openWindows(open, { days: [], window: "any" }, zone, 30);
  const [plan, ...rest] = dayPlans(context, windows, 60);
  assert.equal(rest.length, 0);
  assert.equal(clock(plan.open), "9:00 AM");
  assert.equal(clock(plan.close), "5:00 PM");
  assert.deepEqual(plan.visits.map((item) => [item.title, clock(item.start)]), [
    ["Laura", "2:00 PM"],
    ["Evening", "6:00 PM"],
  ]);
  // The time offered before the visit hugs it (12:45, the drive fits after);
  // earlier hour blocks pack backward from it with no gap trapped in the middle,
  // and 3:15 after it.
  assert.equal(clock(windows.find((window) => window.starts[0].start < plan.visits[0].start)!.suggested.start), "12:45 PM");
  assert.deepEqual(plan.blocks.map((block) => [clock(block.start), block.before, block.after]), [
    ["9:45 AM", null, 0],
    ["10:45 AM", null, 0],
    ["11:45 AM", null, 0],
    ["12:45 PM", null, 0],
    ["3:15 PM", 0, 1],
  ]);
  // No two blocks overlap.
  plan.blocks.slice(1).forEach((block, index) => assert.ok(plan.blocks[index].end <= block.start));
});

Deno.test("blocks in a free stretch pack outward from the suggested time with no interior gap", () => {
  // 10 AM–3 PM with a 2 PM visit (5 min drive + 10 min break): free stretch is
  // 10:00 AM–1:45 PM. Anchored at 12:45, blocks pack back-to-back as 10:45,
  // 11:45, 12:45 instead of leaving a 45-minute hole from 12:00 to 12:45.
  const beforeVisit: Context = {
    ...base,
    bufferMinutes: 10,
    people: [{ ...scott, hours: [{ day: 2, start: "10:00", end: "15:00" }] }],
    appointments: [{ userId: "scott", startsAt: iso(14), endsAt: iso(15), location: "next door", title: "Catherine" }],
  };
  const open = [{ day, times: openTimes(beforeVisit, day, 60, "1 Main St", 0, flat(5)) }];
  const windows = openWindows(open, { days: [], window: "any" }, zone, 30);
  const [plan] = dayPlans(beforeVisit, windows, 60);
  assert.deepEqual(plan.blocks.map((block) => clock(block.start)), ["10:45 AM", "11:45 AM", "12:45 PM"]);

  // Suggested time in the middle of a stretch (afternoon on a 9:15 AM–3:00 PM
  // day -> 12:00 PM): packs cleanly backward and forward from 12:00 PM.
  const middleAnchor: Context = {
    ...base,
    people: [{ ...scott, hours: [{ day: 2, start: "09:15", end: "15:00" }] }],
  };
  const openMid = [{ day, times: openTimes(middleAnchor, day, 60, "1 Main St", 0, flat(15)) }];
  const windowsMid = openWindows(openMid, { days: [], window: "afternoon" }, zone, 30);
  const [planMid] = dayPlans(middleAnchor, windowsMid, 60);
  assert.deepEqual(planMid.blocks.map((block) => clock(block.start)), [
    "10:00 AM",
    "11:00 AM",
    "12:00 PM",
    "1:00 PM",
    "2:00 PM",
  ]);
});

Deno.test("dayPlans includes same-day visits at or after closing hours so the day view never looks empty", () => {
  // 10 AM–3 PM booking hours with a 3:00 PM–4:00 PM visit (e.g. Alex Loro at 3:00 PM).
  const afterClose: Context = {
    ...base,
    bufferMinutes: 15,
    people: [{ ...scott, hours: [{ day: 2, start: "10:00", end: "15:00" }] }],
    appointments: [
      { userId: "scott", startsAt: iso(15), endsAt: iso(16), location: "6333 Paddler Way", title: "Alex Loro - On-Site Estimate" },
    ],
  };
  const open = [{ day, times: openTimes(afterClose, day, 60, "1 Main St", 0, flat(30)) }];
  const windows = openWindows(open, { days: [], window: "any" }, zone, 30);
  const [plan] = dayPlans(afterClose, windows, 60);
  assert.equal(plan.visits.length, 1);
  assert.equal(plan.visits[0].title, "Alex Loro - On-Site Estimate");
  assert.equal(clock(plan.visits[0].start), "3:00 PM");
  // The suggested slot before 3:00 PM links its `after` drive band to that 3:00 PM visit.
  assert.equal(plan.blocks.at(-1)?.after, 0);
});
