import { addDays, isDay, isMonth, monthWeeks } from "@/components/calendar-month-grid";
import { getDriveLegs } from "@/lib/actions/booking";
import { getMyCalendarConnection } from "@/lib/actions/calendar";
import { getBookingMessages } from "@/lib/actions/reminders";
import { isAppointmentKind, type Appointment, type CalendarEvent } from "@/lib/appointment-types";
import { getAppointmentTeam, getAppointments, getCalendarEvents } from "@/lib/appointments";
import { drivePairKey } from "@/lib/booking-types";
import { dayKey } from "@/lib/format";

export type CalendarQuery = { view?: string; month?: string; start?: string; type?: string; user?: string };

const ottawaDay = (iso: string) => new Date(iso).toLocaleDateString("en-CA", { timeZone: "America/Toronto" });

/** Unique consecutive same-day, same-person address pairs for drive-time lookup. */
function collectConsecutiveLegs(appointments: Appointment[], events: CalendarEvent[]): [string, string][] {
  type Stop = { day: string; person: string; startsAt: number; address: string };
  const stops: Stop[] = [];
  for (const item of appointments) {
    if (item.status === "cancelled") continue;
    const address = (item.location || item.projectAddress || "").trim();
    if (!address) continue;
    stops.push({
      day: ottawaDay(item.startsAt),
      person: item.assignedTo ?? "unassigned",
      startsAt: Date.parse(item.startsAt),
      address,
    });
  }
  for (const event of events) {
    if (event.allDay) continue;
    const address = (event.location || "").trim();
    if (!address) continue;
    stops.push({
      day: ottawaDay(event.startsAt),
      person: event.userId,
      startsAt: Date.parse(event.startsAt),
      address,
    });
  }

  const byBucket = new Map<string, Stop[]>();
  for (const stop of stops) {
    const key = `${stop.day}|${stop.person}`;
    byBucket.set(key, [...(byBucket.get(key) ?? []), stop]);
  }

  const seen = new Set<string>();
  const legs: [string, string][] = [];
  for (const list of byBucket.values()) {
    list.sort((a, b) => a.startsAt - b.startsAt);
    for (let i = 1; i < list.length; i += 1) {
      const from = list[i - 1].address;
      const to = list[i].address;
      const key = drivePairKey(from, to);
      if (seen.has(key)) continue;
      seen.add(key);
      legs.push([from, to]);
    }
  }
  return legs;
}

/** What the appointments calendar draws for ?view=, ?month=, ?start=, ?type= and ?user=
 * (Appointments, and Appointment workflows' Calendar tab). */
export async function getAppointmentsCalendarData(query: CalendarQuery, defaultView: "month" | "3day" = "month") {
  const today = dayKey(new Date());
  const view = query.view === "3day" || query.view === "month" ? query.view : defaultView;
  const start = isDay(query.start) ? query.start : today;
  const month = isMonth(query.month) ? query.month : (view === "3day" ? start : today).slice(0, 7);
  const weeks = monthWeeks(month);
  const [first, days] = view === "3day" ? [start, 3] : [weeks[0], weeks.length * 7];
  // Pad the range a day each side so the Ottawa offset never drops one.
  const rangeStart = new Date(`${addDays(first, -1)}T00:00:00Z`);
  const rangeEnd = new Date(`${addDays(first, days + 1)}T00:00:00Z`);
  const [appointments, events, team, messages, calendar] = await Promise.all([
    getAppointments(rangeStart, rangeEnd),
    getCalendarEvents(rangeStart, rangeEnd),
    getAppointmentTeam(),
    getBookingMessages(),
    getMyCalendarConnection(),
  ]);
  const legs = collectConsecutiveLegs(appointments, events);
  const driveLegs = legs.length ? await getDriveLegs(legs) : {};
  return {
    view,
    month,
    start,
    today,
    kind: isAppointmentKind(query.type) ? query.type : ("" as const),
    user: query.user ?? "",
    appointments,
    events,
    team,
    messages,
    calendar,
    driveLegs,
  };
}
