import { AppointmentsCalendar } from "@/components/appointments-calendar";
import { LiveRefresh } from "@/components/live-refresh";
import { FilterPills } from "@/components/table-ui";
import { WorkflowBoard } from "@/components/workflow-board";
import { WorkflowFlowEditor } from "@/components/workflow-flow-editor";
import { WorkflowFlows } from "@/components/workflow-flows";
import { WorkflowLabels } from "@/components/workflow-labels";
import { WorkflowMetrics } from "@/components/workflow-metrics";
import { WorkflowSettingsForm } from "@/components/workflow-settings";
import { getBookingSettings } from "@/lib/actions/booking";
import { getMyCalendarConnection } from "@/lib/actions/calendar";
import { staffRead } from "@/lib/actions/rpc";
import { getWorkflowDayMetrics, getWorkflowFlow, getWorkflowScoreboard } from "@/lib/actions/workflows";
import { getAppointmentsCalendarData, type CalendarQuery } from "@/lib/appointments-calendar-data";
import { getHomeOrgId, requireStaff } from "@/lib/auth";
import type {
  WorkflowAiOff,
  WorkflowCardSummary,
  WorkflowLabelDef,
  WorkflowPanelItem,
  WorkflowPrompt,
  WorkflowPromptKey,
  WorkflowSettings,
} from "@/lib/workflow-types";

export const dynamic = "force-dynamic";

const TITLE = "Appointment workflows";
const TABS = ["board", "flow", "metrics", "flows", "labels", "calendar", "settings"] as const;
type Tab = (typeof TABS)[number];

/**
 * Sales › Appointment workflows: the board with the communication panel
 * (default; ?card= opens a card), ?tab=flow for the visual Flow canvas
 * (stages, steps, waits, rules and AI paths), ?tab=flows for the Playbook
 * (tone & wording prompts, general prompts, results), ?tab=labels, ?tab=calendar
 * for the team's appointments, ?tab=settings for salespeople, the service area
 * and the AI off list.
 */
export default async function WorkflowsPage({
  searchParams,
}: {
  searchParams: Promise<CalendarQuery & { tab?: string; calendar?: string; card?: string; prompt?: string }>;
}) {
  const query = await searchParams;
  const tab: Tab = TABS.includes(query.tab as Tab) ? (query.tab as Tab) : "board";
  const card = query.card && /^[0-9a-f-]{36}$/i.test(query.card) ? query.card : null;
  const tabs = (
    <FilterPills
      label="View"
      value={tab}
      options={[
        { value: "board", label: "Board", href: "/workflows" },
        { value: "flow", label: "Flow", href: "/workflows?tab=flow" },
        { value: "metrics", label: "Metrics", href: "/workflows?tab=metrics" },
        { value: "flows", label: "Prompts", href: "/workflows?tab=flows" },
        { value: "labels", label: "Labels", href: "/workflows?tab=labels" },
        { value: "calendar", label: "Calendar", href: "/workflows?tab=calendar" },
        { value: "settings", label: "Settings", href: "/workflows?tab=settings" },
      ]}
    />
  );
  const header = (
    <header className="flex min-h-14 shrink-0 flex-wrap items-center gap-3 border-b border-[var(--color-border)] px-[var(--gutter)] py-2.5">
      <h1 className="mr-auto text-base font-semibold text-[var(--color-heading)]">{TITLE}</h1>
      {tabs}
    </header>
  );
  const shell = (children: React.ReactNode) => (
    <div data-app-content="full-bleed" className="flex h-[calc(100dvh-3rem)] min-h-0 flex-col bg-[var(--color-bg)] md:h-dvh">
      {header}
      {children}
    </div>
  );

  if (tab === "calendar") {
    const [, data] = await Promise.all([requireStaff(), getAppointmentsCalendarData(query)]);
    return <AppointmentsCalendar {...data} newFor={null} basePath="/workflows?tab=calendar" title={TITLE} tabs={tabs} />;
  }

  if (tab === "flow") {
    await requireStaff();
    const [flow, prompts] = await Promise.all([
      getWorkflowFlow(),
      staffRead<Partial<Record<WorkflowPromptKey, WorkflowPrompt>>>("workflow_prompts").catch(() => ({})),
    ]);
    return shell(<WorkflowFlowEditor initial={flow} prompts={prompts ?? {}} />);
  }

  if (tab === "metrics") {
    await requireStaff();
    const today = await getWorkflowDayMetrics();
    return shell(<WorkflowMetrics initialDay={today} />);
  }

  if (tab === "flows") {
    await requireStaff();
    const prompts = await staffRead<Partial<Record<WorkflowPromptKey, WorkflowPrompt>>>("workflow_prompts").catch(() => ({}));
    return shell(<WorkflowFlows prompts={prompts ?? {}} initialPrompt={query.prompt} />);
  }

  if (tab === "labels") {
    await requireStaff();
    const labels = await staffRead<WorkflowLabelDef[]>("workflow_labels");
    return shell(
      <div className="min-h-0 flex-1 overflow-y-auto px-[var(--gutter)] py-6">
        <WorkflowLabels labels={labels ?? []} />
      </div>,
    );
  }

  const [profile, orgId] = await Promise.all([requireStaff(), getHomeOrgId()]);
  if (tab === "board") {
    const [cards, panel, labels, settings, scoreboard, flow] = await Promise.all([
      staffRead<WorkflowCardSummary[]>("workflow_board"),
      staffRead<WorkflowPanelItem[]>("workflow_panel", { requested_limit: 150 }),
      staffRead<WorkflowLabelDef[]>("workflow_labels"),
      staffRead<WorkflowSettings>("get_workflow_settings"),
      getWorkflowScoreboard(),
      getWorkflowFlow(),
    ]);
    const connected = settings.people.filter((person) => person.connected).length;
    return (
      <div data-app-content="full-bleed" className="flex h-[calc(100dvh-3rem)] min-h-0 flex-col bg-[var(--color-bg)] md:h-dvh">
        {orgId ? <LiveRefresh orgId={orgId} tables={["leads"]} /> : null}
        {header}
        <WorkflowBoard
          cards={cards ?? []}
          panel={panel ?? []}
          labels={labels ?? []}
          flow={flow.graph}
          calendarsConnected={connected}
          health={scoreboard?.health ?? null}
          initialCard={card}
          // Asmaa reads in the background (app/api/workflows/draft) once its keys are set.
          backgroundDrafting={Boolean(process.env.SUPABASE_SERVICE_ROLE_KEY && process.env.WORKFLOW_CRON_SECRET)}
        />
      </div>
    );
  }

  const [settings, myCalendar, booking, aiOff] = await Promise.all([
    staffRead<WorkflowSettings>("get_workflow_settings"),
    getMyCalendarConnection(),
    getBookingSettings(),
    staffRead<WorkflowAiOff[]>("workflow_ai_off_list"),
  ]);
  return shell(
    <div className="min-h-0 flex-1 overflow-y-auto px-[var(--gutter)] py-6">
      <WorkflowSettingsForm
        settings={settings}
        team={booking?.people ?? []}
        me={profile.user_id}
        myCalendar={myCalendar ?? { connected: false }}
        calendarFailed={query.calendar === "error"}
        aiOff={aiOff ?? []}
      />
    </div>,
  );
}
