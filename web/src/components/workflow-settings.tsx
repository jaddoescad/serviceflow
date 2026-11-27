"use client";

import { useRouter } from "next/navigation";
import { useState, useTransition } from "react";
import { saveAvailability } from "@/lib/actions/booking";
import dynamic from "next/dynamic";
import { lookUpAreaAddress, removeWorkflowAiOff, saveWorkflowArea, saveWorkflowOptions } from "@/lib/actions/workflows";
import type { CalendarConnection } from "@/lib/actions/calendar";
import type { BookingPerson } from "@/lib/booking-types";
import { AI_OFF_CATEGORIES, insideOutline, type WorkflowAiOff, type WorkflowSettings } from "@/lib/workflow-types";
import type { Outline, TriedPlace } from "./workflow-area-map";
import { PersonHours, hoursSummary } from "./settings/availability-settings";
import { SaveStatus, SettingsSection } from "./settings/settings-section";
import { Button, Field, Input, Select, Tag, buttonClassName } from "./ui";

const LENGTHS = [30, 45, 60, 90, 120];
/** How long a time texted to someone is kept from other customers. */
const HOLDS: [number, string][] = [
  [0, "Don't hold"],
  [30, "30 min"],
  [60, "1 hour"],
  [120, "2 hours"],
  [240, "4 hours"],
  [1440, "24 hours"],
];

// Leaflet needs the browser.
const AreaMap = dynamic(() => import("./workflow-area-map").then((module) => module.AreaMap), {
  ssr: false,
  loading: () => <div className="h-96 rounded-[var(--radius)] border border-[var(--color-border)] bg-[var(--color-surface-2)]" />,
});

/** A starting outline: Ottawa about 40 km out from downtown, along the Ontario shore of the river, so Gatineau is out. Rough: adjust it on the map. */
const OTTAWA_OUTLINE: Outline = [
  [45.465, -76.21], [45.49, -76.1], [45.42, -75.98], [45.368, -75.88], [45.358, -75.83], [45.3665, -75.8045],
  [45.3955, -75.7605], [45.405, -75.735], [45.415, -75.716], [45.425, -75.7], [45.443, -75.694], [45.4585, -75.6755],
  [45.4605, -75.643], [45.468, -75.6], [45.487, -75.53], [45.504, -75.488], [45.518, -75.405], [45.545, -75.29],
  [45.555, -75.19], [45.4, -75.17], [45.25, -75.25], [45.12, -75.45], [45.06, -75.7], [45.12, -75.95],
  [45.25, -76.15], [45.38, -76.22],
];
// Google sends you back to this tab.
const CONNECT_URL = "/api/google-calendar/connect?from=workflows";

/** Appointment workflows › Settings: the salespeople it books and their hours, the service area, ignored numbers, the visit length. Asmaa's prompts are on the Flows tab. */
export function WorkflowSettingsForm({
  settings,
  team,
  me,
  myCalendar,
  calendarFailed,
  aiOff,
}: {
  settings: WorkflowSettings;
  /** Everyone, with their hours (get_booking_settings). */
  team: BookingPerson[];
  /** The signed-in person. */
  me: string;
  myCalendar: CalendarConnection;
  /** Google came back without connecting. */
  calendarFailed: boolean;
  /** Numbers Asmaa never reads. */
  aiOff: WorkflowAiOff[];
}) {
  const router = useRouter();
  const [minutes, setMinutes] = useState(settings.minutes);
  const [followUps, setFollowUps] = useState(settings.followUpMax ?? 3);
  const [holdMinutes, setHoldMinutes] = useState(settings.holdMinutes ?? 60);
  const [status, setStatus] = useState<{ error?: string; message?: string }>({});
  const [pending, startTransition] = useTransition();

  function save() {
    startTransition(async () => {
      const result = await saveWorkflowOptions(minutes, followUps, holdMinutes);
      setStatus(result.ok ? { message: "Saved" } : { error: result.error ?? "Couldn't save." });
      if (result.ok) router.refresh();
    });
  }

  return (
    <div className="mx-auto flex max-w-3xl flex-col gap-4">
      <Salespeople settings={settings} team={team} me={me} myCalendar={myCalendar} calendarFailed={calendarFailed} />

      <ServiceArea settings={settings} />

      <AiOffList numbers={aiOff} />

      <SettingsSection
        id="length"
        title="Estimate length and follow-ups"
        description="How long a booked estimate takes, how long a time we texted someone is kept from everyone else, and how many texts in a row can go unanswered before a card closes. Follow-up wording and timing are in the Follow-up step on the Flows tab."
        footer={
          <>
            <SaveStatus {...status} />
            <Button type="button" className="ml-auto" disabled={pending} onClick={save}>
              Save
            </Button>
          </>
        }
      >
        <div className="grid gap-3 sm:grid-cols-2">
          <Field label="Estimate length">
            <Select value={minutes} onChange={(event) => setMinutes(Number(event.target.value))}>
              {LENGTHS.map((value) => (
                <option key={value} value={value}>
                  {value < 60 ? `${value} min` : value === 60 ? "1 hour" : `${value / 60} hours`}
                </option>
              ))}
            </Select>
          </Field>
          <Field label="Hold a texted time for">
            <Select value={holdMinutes} onChange={(event) => setHoldMinutes(Number(event.target.value))}>
              {HOLDS.map(([value, label]) => (
                <option key={value} value={value}>
                  {label}
                </option>
              ))}
            </Select>
          </Field>
          <Field label="Texts without a reply before closing">
            <Select value={followUps} onChange={(event) => setFollowUps(Number(event.target.value))}>
              {[1, 2, 3, 4, 5, 6].map((value) => (
                <option key={value} value={value}>
                  {value === 1 ? "1 text (no follow-ups)" : `${value} texts (${value - 1} follow-up${value === 2 ? "" : "s"})`}
                </option>
              ))}
            </Select>
          </Field>
        </div>
      </SettingsSection>
    </div>
  );
}

const RADII = [25, 40, 60, 80, 100, 150];

/**
 * Where the company works. Every lead's address is looked up near here; one
 * found farther out than the radius gets no times (the AI asks for the full
 * address, or hands it to you when it's clearly elsewhere).
 */
function ServiceArea({ settings }: { settings: WorkflowSettings }) {
  const router = useRouter();
  const [name, setName] = useState(settings.area?.name ?? "");
  const [radius, setRadius] = useState(settings.area?.radiusKm ?? 60);
  const [outline, setOutline] = useState<Outline>(settings.area?.polygon ?? []);
  const [drawing, setDrawing] = useState(false);
  const [status, setStatus] = useState<{ error?: string; message?: string }>({});
  const [pending, startTransition] = useTransition();
  const [tryText, setTryText] = useState("");
  const [tried, setTried] = useState<(TriedPlace & { formatted: string }) | null>(null);
  const [tryError, setTryError] = useState("");
  const [trying, startTrying] = useTransition();
  const center = settings.area ? { lat: settings.area.lat, lng: settings.area.lng } : { lat: 45.4215, lng: -75.6972 };
  const drawn = outline.length >= 3;

  // The pin's colour follows the outline as it's redrawn.
  const insideNow = (place: { lat: number; lng: number }) =>
    drawn ? insideOutline(place, outline) : kmFrom(center, place) <= radius;
  const pin = tried ? { ...tried, inside: insideNow(tried) } : null;

  function edit(next: Outline) {
    setOutline(next);
    setStatus({});
  }

  function save() {
    if (outline.length && !drawn) {
      setStatus({ error: "Finish the outline: it needs at least 3 points." });
      return;
    }
    setDrawing(false);
    startTransition(async () => {
      const result = await saveWorkflowArea(name, radius, drawn ? outline : null);
      setStatus(result.ok ? { message: "Saved" } : { error: result.error ?? "Couldn't save." });
      if (result.ok) router.refresh();
    });
  }

  function tryAddress() {
    setTryError("");
    startTrying(async () => {
      const result = await lookUpAreaAddress(tryText, center);
      if (!result.ok) {
        setTried(null);
        setTryError(result.error);
        return;
      }
      setTried({ ...result.place, label: result.place.formatted, inside: false });
    });
  }

  return (
    <SettingsSection
      id="area"
      title="Service area"
      description="Where you book estimates. An address outside it gets no times: Asmaa asks where the project is, and once it's clear the project is outside, kindly says we don't work there. Addresses with no city are looked up near the city below."
      footer={
        <>
          <SaveStatus {...status} />
          <Button type="button" className="ml-auto" disabled={pending} onClick={save}>
            Save area
          </Button>
        </>
      }
    >
      <div className="grid gap-3 sm:grid-cols-[minmax(0,1fr)_200px]">
        <Field label="City or area">
          <Input value={name} maxLength={120} onChange={(event) => setName(event.target.value)} placeholder="Ottawa, ON" />
        </Field>
        {drawn ? null : (
          <Field label="How far out">
            <Select value={radius} onChange={(event) => setRadius(Number(event.target.value))}>
              {RADII.map((value) => (
                <option key={value} value={value}>
                  {value} km
                </option>
              ))}
            </Select>
          </Field>
        )}
      </div>

      <div className="mt-4 flex flex-col gap-2">
        <div className="flex flex-wrap items-center gap-2">
          <Button type="button" variant={drawing ? "primary" : "secondary"} onClick={() => setDrawing(!drawing)} disabled={drawing && outline.length > 0 && !drawn}>
            {drawing ? "Done drawing" : drawn ? "Add points" : "Draw outline"}
          </Button>
          {drawing && outline.length ? (
            <Button type="button" variant="secondary" onClick={() => edit(outline.slice(0, -1))}>
              Undo last point
            </Button>
          ) : null}
          {!outline.length && !drawing ? (
            <Button type="button" variant="secondary" onClick={() => edit(OTTAWA_OUTLINE)}>
              Start from Ottawa, 40 km, Ontario side
            </Button>
          ) : null}
          {outline.length ? (
            <Button
              type="button"
              variant="secondary"
              className="ml-auto"
              onClick={() => {
                edit([]);
                setDrawing(false);
              }}
            >
              Clear outline
            </Button>
          ) : null}
        </div>
        <p className="text-[13px] text-[var(--color-muted)]">
          {drawing
            ? "Click the map to add points around the area, then Done drawing."
            : drawn
              ? "Drag a point to move it, drag a small dot between two points to add one, double-click a point to remove it. Save area when it looks right."
              : `No outline: anywhere within ${radius} km of ${name || "the city"} (dashed circle). Draw an outline to follow a river or skip a town.`}
        </p>
        <AreaMap center={center} radiusKm={radius} outline={outline} drawing={drawing} tried={pin} onChange={edit} />
        <form
          className="flex flex-wrap items-center gap-2"
          onSubmit={(event) => {
            event.preventDefault();
            tryAddress();
          }}
        >
          <Input
            value={tryText}
            onChange={(event) => setTryText(event.target.value)}
            placeholder="Try an address, like 25 Rue Laurier, Gatineau"
            className="min-w-0 flex-1"
          />
          <Button type="submit" variant="secondary" disabled={trying || !tryText.trim()}>
            {trying ? "Checking…" : "Check"}
          </Button>
        </form>
        {tryError ? <p className="text-[13px] text-[var(--color-bad)]">{tryError}</p> : null}
        {pin ? (
          <p className={pin.inside ? "text-[13px] text-[var(--color-good)]" : "text-[13px] text-[var(--color-bad)]"}>
            {pin.formatted} is {pin.inside ? "inside" : "outside"} the area{drawn || !outline.length ? "" : " (finish the outline to check against it)"}.
          </p>
        ) : null}
      </div>
    </SettingsSection>
  );
}

/** Straight-line km between two points. */
function kmFrom(a: { lat: number; lng: number }, b: { lat: number; lng: number }) {
  const rad = Math.PI / 180;
  const h = Math.sin(((b.lat - a.lat) * rad) / 2) ** 2 + Math.cos(a.lat * rad) * Math.cos(b.lat * rad) * Math.sin(((b.lng - a.lng) * rad) / 2) ** 2;
  return 12_742 * Math.asin(Math.sqrt(h));
}

/** "(555) 555-0138" from "5555550138". */
const phoneLabel = (digits: string) =>
  digits.length === 10 ? `(${digits.slice(0, 3)}) ${digits.slice(3, 6)}-${digits.slice(6)}` : digits;

/** Numbers marked not a customer (crew, suppliers…): their texts and calls don't make cards. */
function AiOffList({ numbers }: { numbers: WorkflowAiOff[] }) {
  const router = useRouter();
  const [error, setError] = useState("");
  const [removing, startRemoving] = useTransition();

  function remove(phone: string) {
    setError("");
    startRemoving(async () => {
      const result = await removeWorkflowAiOff(phone);
      if (!result.ok) setError(result.error ?? "Couldn't remove it.");
      else router.refresh();
    });
  }

  return (
    <SettingsSection
      id="ai-off"
      title="Ignored numbers"
      description="Numbers Asmaa never reads: crew, subcontractors, suppliers, job applicants, spam. Their texts and calls still show in the communication panel and the Inbox, but they never make a card. The team's own phones are always off. Add one with “Ignore this number” under ⋯ on a Maybe lead card."
    >
      {numbers.length ? (
        <ul className="divide-y divide-[var(--color-border)]">
          {numbers.map((number) => (
            <li key={number.phone} className="flex items-center gap-3 py-2 text-[13px]">
              <span className="min-w-0 flex-1">
                <span className="block font-medium text-[var(--color-heading)]">
                  {number.name ?? phoneLabel(number.phone)}
                  {number.name ? <span className="font-normal text-[var(--color-muted)]"> · {phoneLabel(number.phone)}</span> : null}
                </span>
                <span className="block truncate text-xs text-[var(--color-muted)]">
                  {AI_OFF_CATEGORIES.find((category) => category.id === number.category)?.name ?? "Other"}
                  {number.note ? ` · ${number.note}` : ""}
                </span>
              </span>
              <Button type="button" variant="secondary" disabled={removing} onClick={() => remove(number.phone)}>
                Turn AI back on
              </Button>
            </li>
          ))}
        </ul>
      ) : (
        <p className="text-[13px] text-[var(--color-muted)]">None yet.</p>
      )}
      {error ? <p className="mt-2 text-[13px] text-[var(--color-bad)]">{error}</p> : null}
    </SettingsSection>
  );
}

/**
 * The people the AI books: their hours, and their own Google Calendar (busy
 * times come from it). You connect your own calendar here; everyone else
 * connects theirs when signed in.
 */
function Salespeople({
  settings,
  team,
  me,
  myCalendar,
  calendarFailed,
}: {
  settings: WorkflowSettings;
  team: BookingPerson[];
  me: string;
  myCalendar: CalendarConnection;
  calendarFailed: boolean;
}) {
  const router = useRouter();
  const [editing, setEditing] = useState<string | null>(null);
  const [adding, setAdding] = useState("");
  const [error, setError] = useState("");
  const [removing, startRemoving] = useTransition();

  // Keeps their hours, in case they're added back.
  function remove(person: BookingPerson) {
    setError("");
    startRemoving(async () => {
      const result = await saveAvailability({ userId: person.id, takesBookings: false, hours: person.hours, maxPerDay: person.maxPerDay });
      if (!result.ok) setError(result.error ?? "Couldn't remove them.");
      else router.refresh();
    });
  }
  const calendars = new Map(settings.people.map((person) => [person.id, person]));
  const selling = team.filter((person) => person.takesBookings);
  const others = team.filter((person) => !person.takesBookings);
  const added = others.find((person) => person.id === adding);

  return (
    <SettingsSection
      id="salespeople"
      title="Salespeople"
      description="The AI only offers times for these people, within their hours, when their Google Calendar shows them free."
    >
      {error ? (
        <p role="alert" className="mb-3 text-[13px] text-[var(--color-bad)]">
          {error}
        </p>
      ) : null}
      {calendarFailed ? (
        <p role="alert" className="mb-3 text-[13px] text-[var(--color-bad)]">
          Google Calendar wasn&apos;t connected. Try again.
        </p>
      ) : null}
      <ul className="divide-y divide-[var(--color-border)] border-y border-[var(--color-border)]">
        {selling.map((person) => {
          const calendar = calendars.get(person.id);
          const mine = person.id === me;
          return (
            <li key={person.id}>
              <div className="flex min-h-12 flex-wrap items-center gap-x-3 gap-y-1 py-2">
                <div className="min-w-0 flex-1">
                  <div className="truncate text-[13px] font-medium text-[var(--color-heading)]">
                    {person.name}
                    {mine ? <span className="font-normal text-[var(--color-muted)]"> (you)</span> : null}
                  </div>
                  <div className="truncate text-xs text-[var(--color-muted)]">{hoursSummary(person.hours) || "No hours set"}</div>
                </div>
                {calendar?.connected ? (
                  <span className="flex min-w-0 items-center gap-2 text-xs text-[var(--color-muted)]">
                    <span className="truncate">{calendar.calendar}</span>
                    <Tag tone="green">Calendar connected</Tag>
                  </span>
                ) : calendar?.calendarError ? (
                  <Tag tone="red">Calendar needs reconnecting</Tag>
                ) : mine ? (
                  <a href={CONNECT_URL} className={buttonClassName({ variant: "secondary", size: "sm" })}>
                    Connect my calendar
                  </a>
                ) : (
                  <span title="They connect it when they sign in, in Appointment workflows › Settings.">
                    <Tag tone="yellow">No calendar yet</Tag>
                  </span>
                )}
                {editing === person.id ? null : (
                  <span className="flex items-center gap-1">
                    <Button type="button" variant="ghost" size="sm" onClick={() => setEditing(person.id)}>
                      Edit hours
                    </Button>
                    <Button type="button" variant="ghost" size="sm" disabled={removing} onClick={() => remove(person)}>
                      Remove
                    </Button>
                  </span>
                )}
              </div>
              {editing === person.id ? <PersonHours person={person} onDone={() => setEditing(null)} /> : null}
            </li>
          );
        })}
        {!selling.length ? (
          <li className="py-3 text-[13px] text-[var(--color-muted)]">Nobody yet. Add the people who go out to estimates.</li>
        ) : null}
      </ul>

      {added ? (
        <div className="mt-3">
          <p className="mb-2 text-[13px] font-medium text-[var(--color-heading)]">{added.name}</p>
          <PersonHours person={{ ...added, takesBookings: true }} onDone={() => setAdding("")} />
        </div>
      ) : others.length ? (
        <div className="mt-3">
          <Select aria-label="Add salesperson" value="" onChange={(event) => setAdding(event.target.value)}>
            <option value="">Add salesperson…</option>
            {others.map((person) => (
              <option key={person.id} value={person.id}>
                {person.name}
                {person.id === me ? " (you)" : ""}
              </option>
            ))}
          </Select>
        </div>
      ) : null}

      {myCalendar.connected && !selling.some((person) => person.id === me) ? (
        <p className="mt-3 text-xs text-[var(--color-muted)]">
          Your calendar ({myCalendar.googleEmail}) is connected, but you aren&apos;t a salesperson, so it isn&apos;t used.
        </p>
      ) : null}
    </SettingsSection>
  );
}
