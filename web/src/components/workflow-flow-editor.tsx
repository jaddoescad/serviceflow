"use client";

import Link from "next/link";
import { useCallback, useEffect, useMemo, useRef, useState, useTransition } from "react";
import {
  Background,
  BackgroundVariant,
  BaseEdge,
  EdgeLabelRenderer,
  Handle,
  MarkerType,
  Position,
  ReactFlow,
  ReactFlowProvider,
  addEdge,
  getSmoothStepPath,
  useReactFlow,
  type Connection,
  type Edge,
  type EdgeChangeset,
  type EdgeProps,
  type Node,
  type NodeChangeset,
  type NodeProps,
} from "@xyflow/react";
import "@xyflow/react/dist/style.css";
import { restoreWorkflowFlow, saveWorkflowFlow, saveWorkflowPrompt } from "@/lib/actions/workflows";
import { fmtRelativeTime } from "@/lib/format";
import { findDeadEndNodeIds } from "@/lib/workflow-flow-engine";
import {
  ACTOR_LABEL,
  FLOW_ACTORS,
  FLOW_STAGE_IDS,
  NODE_KIND_LABEL,
  STAGE_DISPLAY,
  autoLayoutStage,
  examplesForNode,
  formatWaitSummary,
  type FlowActor,
  type FlowEdge,
  type FlowMessageExample,
  type FlowNode,
  type FlowNodeKind,
  type FlowPathOption,
  type FlowStageId,
  type FlowStageRule,
  type FlowWaitMode,
  type WorkflowFlowGraph,
  type WorkflowFlowRecord,
} from "@/lib/workflow-flow-schema";
import {
  CLOSE_REASONS,
  WORKFLOW_PROMPT_NAMES,
  WORKFLOW_STAGES,
  type WorkflowCloseReason,
  type WorkflowPrompt,
  type WorkflowPromptKey,
  type WorkflowStage,
  type WorkflowStep,
} from "@/lib/workflow-types";
import { Button, Input, Select, Spinner, Textarea, cn } from "./ui";

const STEP_PROMPTS: WorkflowStep[] = ["first_text", "follow_up", "lead_replies", "sort", "maybe_reply", "after_call"];

type FlowNodeData = {
  node: FlowNode;
  isDeadEnd?: boolean;
  attachedWait?: FlowNode;
};

type RfNode = Node<FlowNodeData, "flowBlock">;
type RfEdge = Edge<{ label?: string; pathId?: string }>;

function NodeIcon({ kind }: { kind: FlowNodeKind }) {
  const cls = "h-3.5 w-3.5 shrink-0 text-[var(--color-muted)]";
  if (kind === "call") {
    return (
      <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" className={cls}>
        <path d="M22 16.92v3a2 2 0 0 1-2.18 2 19.79 19.79 0 0 1-8.63-3.07 19.5 19.5 0 0 1-6-6 19.79 19.79 0 0 1-3.07-8.67A2 2 0 0 1 4.11 2h3a2 2 0 0 1 2 1.72c.127.96.361 1.903.7 2.81a2 2 0 0 1-.45 2.11L8.09 9.91a16 16 0 0 0 6 6l1.27-1.27a2 2 0 0 1 2.11-.45c.907.339 1.85.573 2.81.7A2 2 0 0 1 22 16.92z" />
      </svg>
    );
  }
  if (kind === "text") {
    return (
      <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" className={cls}>
        <path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z" />
      </svg>
    );
  }
  if (kind === "wait") {
    return (
      <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" className={cls}>
        <circle cx="12" cy="12" r="9" />
        <path d="M12 7v5l3 2" />
      </svg>
    );
  }
  if (kind === "rule") {
    return (
      <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" className={cls}>
        <path d="M6 3v12" />
        <circle cx="18" cy="6" r="3" />
        <circle cx="6" cy="18" r="3" />
        <path d="M18 9a9 9 0 0 1-9 9" />
      </svg>
    );
  }
  if (kind === "exit") {
    return (
      <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" className={cls}>
        <path d="M9 18l6-6-6-6" />
      </svg>
    );
  }
  return (
    <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" className={cls}>
      <polygon points="13 2 3 14 12 14 11 22 21 10 12 10 13 2" />
    </svg>
  );
}

function ActorBadge({ actor }: { actor: FlowActor }) {
  const style =
    actor === "you"
      ? "bg-[var(--color-primary)] text-[var(--color-primary-ink)]"
      : actor === "asmaa"
        ? "bg-[var(--tag-purple-bg)] text-[var(--tag-purple-text)]"
        : "bg-[var(--tag-blue-bg)] text-[var(--tag-blue-text)]";
  return <span className={cn("inline-flex shrink-0 items-center rounded-full px-2 py-0.5 text-[11px] font-medium leading-none", style)}>{ACTOR_LABEL[actor]}</span>;
}

function FlowBlockNode({ data, selected }: NodeProps<RfNode>) {
  const node = data.node;
  const isExitStage = node.kind === "exit" && node.config.exitKind !== "close";
  const isExitClose = node.kind === "exit" && node.config.exitKind === "close";
  const isTrigger = node.kind === "trigger";

  if (isTrigger) {
    return (
      <div
        className={cn(
          "flex min-w-[180px] items-center justify-center gap-2 rounded-full border bg-[var(--color-surface-2)] px-4 py-2 text-[13px] font-medium text-[var(--color-heading)] shadow-[0_1px_2px_rgb(16_24_40/0.05)] transition",
          selected ? "border-[var(--color-brand)] ring-2 ring-[var(--color-brand)]/20" : "border-[var(--color-border-strong)]",
        )}
      >
        <NodeIcon kind="trigger" />
        <span>{node.label}</span>
        <Handle type="source" position={Position.Bottom} className="!h-2.5 !w-2.5 !border-2 !border-[var(--color-surface)] !bg-[var(--color-border-strong)] hover:!bg-[var(--color-brand)]" />
      </div>
    );
  }

  if (isExitStage || isExitClose) {
    return (
      <div
        className={cn(
          "flex min-w-[160px] items-center justify-center gap-1.5 rounded-full border px-4 py-2 text-[13px] font-medium shadow-[0_1px_2px_rgb(16_24_40/0.05)] transition",
          isExitStage
            ? "border-[var(--tag-green-text)]/25 bg-[var(--tag-green-bg)] text-[var(--tag-green-text)]"
            : "border-[var(--color-border-strong)] bg-[var(--tag-gray-bg)] text-[var(--tag-gray-text)]",
          selected && "ring-2 ring-[var(--color-brand)]",
        )}
      >
        <Handle type="target" position={Position.Top} className="!h-2.5 !w-2.5 !border-2 !border-[var(--color-surface)] !bg-[var(--color-border-strong)] hover:!bg-[var(--color-brand)]" />
        <span>{isExitStage ? "→" : "•"}</span>
        <span>{node.label}</span>
      </div>
    );
  }

  const pathCount = node.config.paths?.length ?? 0;

  return (
    <div
      className={cn(
        "min-w-[200px] max-w-[250px] rounded-[10px] border bg-[var(--color-surface)] px-3 py-2.5 text-left shadow-[0_1px_3px_rgb(16_24_40/0.06)] transition",
        selected
          ? "border-[var(--color-brand)] ring-2 ring-[var(--color-brand)]/20"
          : data.isDeadEnd
            ? "border-[var(--tag-yellow-text)]/60 hover:border-[var(--tag-yellow-text)]"
            : "border-[var(--color-border-strong)] hover:border-[var(--color-muted)]",
      )}
    >
      <Handle type="target" position={Position.Top} className="!h-2.5 !w-2.5 !border-2 !border-[var(--color-surface)] !bg-[var(--color-border-strong)] hover:!bg-[var(--color-brand)]" />
      {data.attachedWait ? (
        <div className="mb-1.5 inline-flex items-center gap-1 rounded-full border border-[var(--color-border)] bg-[var(--color-surface-2)] px-2 py-0.5 text-[10.5px] font-medium text-[var(--color-muted)]">
          <NodeIcon kind="wait" />
          <span>{formatWaitSummary(data.attachedWait.config.wait)}</span>
        </div>
      ) : null}
      <div className="flex items-center gap-2">
        <NodeIcon kind={node.kind} />
        <span className="min-w-0 flex-1 truncate text-[13px] font-medium text-[var(--color-heading)]">{node.label}</span>
        <ActorBadge actor={node.actor} />
      </div>
      {(node.kind === "text" || node.kind === "wait" || (node.kind === "rule" && pathCount > 0)) ? (
        <div className="mt-1.5 flex items-center gap-1.5 text-[11px] text-[var(--color-muted)]">
          {node.kind === "text" ? (
            <>
              <span className={cn("h-1.5 w-1.5 shrink-0 rounded-full", node.config.autoSend ? "bg-[var(--color-good)]" : "bg-[var(--color-faint)]")} />
              <span className="shrink-0">{node.config.autoSend ? "Auto-send" : "Approval"}</span>
              {node.config.promptKey ? (
                <span className="truncate text-[var(--color-faint)]">· {WORKFLOW_PROMPT_NAMES[node.config.promptKey]}</span>
              ) : null}
            </>
          ) : null}
          {node.kind === "wait" ? <span>{formatWaitSummary(node.config.wait)}</span> : null}
          {node.kind === "rule" && pathCount > 0 ? (
            <span>{node.config.ruleMode === "ai_router" ? `AI · ${pathCount} paths` : `${pathCount} paths`}</span>
          ) : null}
        </div>
      ) : null}
      {data.isDeadEnd ? (
        <div className="mt-1.5 inline-flex items-center gap-1 rounded bg-[var(--tag-yellow-bg)] px-1.5 py-0.5 text-[10px] font-medium text-[var(--tag-yellow-text)]">
          <span>Dead end · add Wait or Exit</span>
        </div>
      ) : null}
      <Handle type="source" position={Position.Bottom} className="!h-2.5 !w-2.5 !border-2 !border-[var(--color-surface)] !bg-[var(--color-border-strong)] hover:!bg-[var(--color-brand)]" />
    </div>
  );
}

function LabeledSmoothEdge({
  id,
  sourceX,
  sourceY,
  targetX,
  targetY,
  sourcePosition,
  targetPosition,
  markerEnd,
  style,
  data,
  selected,
}: EdgeProps<RfEdge>) {
  const isLoop = sourceY > targetY + 20;
  let edgePath: string;
  let labelX: number;
  let labelY: number;

  if (isLoop) {
    const dir = sourceX >= targetX ? 1 : -1;
    const loopX = dir === 1 ? Math.max(sourceX, targetX) + 165 : Math.min(sourceX, targetX) - 165;
    const bottomY = sourceY + 26;
    const topY = targetY - 26;
    const r = 12;
    edgePath = [
      `M ${sourceX} ${sourceY}`,
      `L ${sourceX} ${bottomY - r}`,
      `Q ${sourceX} ${bottomY} ${sourceX + dir * r} ${bottomY}`,
      `L ${loopX - dir * r} ${bottomY}`,
      `Q ${loopX} ${bottomY} ${loopX} ${bottomY - r}`,
      `L ${loopX} ${topY + r}`,
      `Q ${loopX} ${topY} ${loopX - dir * r} ${topY}`,
      `L ${targetX + dir * r} ${topY}`,
      `Q ${targetX} ${topY} ${targetX} ${topY + r}`,
      `L ${targetX} ${targetY}`,
    ].join(" ");
    labelX = loopX;
    labelY = (bottomY + topY) / 2;
  } else {
    [edgePath, labelX, labelY] = getSmoothStepPath({
      sourceX,
      sourceY,
      targetX,
      targetY,
      sourcePosition,
      targetPosition,
      borderRadius: 12,
    });
  }

  return (
    <>
      <BaseEdge
        id={id}
        path={edgePath}
        markerEnd={markerEnd}
        style={{
          ...style,
          stroke: selected ? "var(--color-brand)" : "var(--color-border-strong)",
          strokeWidth: selected ? 2.2 : 1.6,
          ...(isLoop ? { strokeDasharray: "5 4" } : {}),
        }}
      />
      {data?.label ? (
        <EdgeLabelRenderer>
          <div
            style={{ transform: `translate(-50%, -50%) translate(${labelX}px,${labelY}px)` }}
            className={cn(
              "nodrag nopan pointer-events-auto absolute rounded-full border px-2 py-0.5 text-[11px] font-medium shadow-xs",
              selected
                ? "border-[var(--color-brand)] bg-[var(--color-brand-soft)] text-[var(--color-brand-strong)]"
                : "border-[var(--color-border-strong)] bg-[var(--color-surface)] text-[var(--color-text)]",
            )}
          >
            {isLoop ? `↺ ${data.label}` : data.label}
          </div>
        </EdgeLabelRenderer>
      ) : null}
    </>
  );
}

const NODE_TYPES = { flowBlock: FlowBlockNode };
const EDGE_TYPES = { labeled: LabeledSmoothEdge };

type NodeMetric = { width: number; height: number };

type CompressedFlowView = {
  nodes: FlowNode[];
  edges: FlowEdge[];
  attachedWaitByTarget: Map<string, FlowNode>;
  yOffsetByNode: Map<string, number>;
};

/**
 * Visually folds single-path Wait nodes directly onto the next node and compresses
 * vertical spacing so flows aren't twice as tall as they need to be.
 * Underlying graph nodes/edges remain intact for the flow engine.
 */
function compressWaitNodes(nodes: FlowNode[], edges: FlowEdge[]): CompressedFlowView {
  const byId = new Map(nodes.map((n) => [n.id, n]));
  const outgoing = new Map<string, FlowEdge[]>();
  for (const edge of edges) {
    const list = outgoing.get(edge.source) ?? [];
    list.push(edge);
    outgoing.set(edge.source, list);
  }

  const foldedWaitIds = new Set<string>();
  const waitToTarget = new Map<string, string>();
  const attachedWaitByTarget = new Map<string, FlowNode>();

  for (const node of nodes) {
    if (node.kind !== "wait") continue;
    const outs = outgoing.get(node.id) ?? [];
    if (outs.length !== 1) continue;
    const target = byId.get(outs[0].target);
    if (!target || target.kind === "trigger" || target.kind === "wait") continue;
    if (attachedWaitByTarget.has(target.id)) continue;
    foldedWaitIds.add(node.id);
    waitToTarget.set(node.id, target.id);
    attachedWaitByTarget.set(target.id, node);
  }

  // Pull nodes below folded waits upward to eliminate empty vertical gaps.
  const foldedYs = [...foldedWaitIds]
    .map((id) => byId.get(id)?.position.y ?? 0)
    .sort((a, b) => a - b);
  const yOffsetByNode = new Map<string, number>();
  for (const node of nodes) {
    if (foldedWaitIds.has(node.id)) continue;
    const above = foldedYs.filter((wy) => wy < node.position.y).length;
    yOffsetByNode.set(node.id, above * 95);
  }

  const visibleNodes = nodes.filter((n) => !foldedWaitIds.has(n.id));
  const visibleEdges: FlowEdge[] = [];
  for (const edge of edges) {
    // Drop the internal Wait -> Target edge; rewire X -> Wait to X -> Target.
    if (foldedWaitIds.has(edge.source)) continue;
    const redirectedTarget = waitToTarget.get(edge.target);
    visibleEdges.push(redirectedTarget ? { ...edge, target: redirectedTarget } : edge);
  }

  return { nodes: visibleNodes, edges: visibleEdges, attachedWaitByTarget, yOffsetByNode };
}

function toRfNodes(
  nodes: FlowNode[],
  metrics: Record<string, NodeMetric>,
  dragPos: Record<string, { x: number; y: number }>,
  selectedId: string | null,
  deadEndIds: Set<string>,
  attachedWaitByTarget?: Map<string, FlowNode>,
  yOffsetByNode?: Map<string, number>,
): RfNode[] {
  return nodes.map((node) => {
    const m = metrics[node.id];
    const yOff = yOffsetByNode?.get(node.id) ?? 0;
    const pos = dragPos[node.id] ?? { x: node.position.x, y: Math.max(0, node.position.y - yOff) };
    return {
      id: node.id,
      type: "flowBlock",
      position: pos,
      selected: node.id === selectedId,
      ...(m ? { measured: { width: m.width, height: m.height } } : {}),
      data: {
        node,
        isDeadEnd: deadEndIds.has(node.id),
        attachedWait: attachedWaitByTarget?.get(node.id),
      },
    };
  });
}

function toRfEdges(edges: FlowEdge[], selectedId: string | null): RfEdge[] {
  return edges.map((edge) => ({
    id: edge.id,
    source: edge.source,
    target: edge.target,
    selected: edge.id === selectedId,
    type: "labeled",
    data: { label: edge.label, pathId: edge.pathId },
    markerEnd: { type: MarkerType.ArrowClosed, width: 16, height: 16, color: "#9b9ba3" },
  }));
}

const PALETTE: { kind: FlowNodeKind; label: string; defaultActor: FlowActor }[] = [
  { kind: "rule", label: "Rule (If → Then)", defaultActor: "asmaa" },
  { kind: "text", label: "Text / Prompt", defaultActor: "asmaa" },
  { kind: "call", label: "Call", defaultActor: "you" },
  { kind: "exit", label: "Move / Close", defaultActor: "auto" },
];

export function WorkflowFlowEditor({
  initial,
  prompts,
}: {
  initial: WorkflowFlowRecord;
  prompts: Partial<Record<WorkflowPromptKey, WorkflowPrompt>>;
}) {
  return (
    <ReactFlowProvider>
      <StudioCanvas initial={initial} prompts={prompts} />
    </ReactFlowProvider>
  );
}

function StudioCanvas({
  initial,
  prompts,
}: {
  initial: WorkflowFlowRecord;
  prompts: Partial<Record<WorkflowPromptKey, WorkflowPrompt>>;
}) {
  const { fitView, zoomIn, zoomOut, getZoom, screenToFlowPosition } = useReactFlow();
  const [graph, setGraph] = useState<WorkflowFlowGraph>(initial.graph);
  const [savedSnapshot, setSavedSnapshot] = useState<string>(() => JSON.stringify(initial.graph));
  const [version, setVersion] = useState<number>(initial.version);
  const [versions, setVersions] = useState(initial.versions);
  const [stageId, setStageId] = useState<FlowStageId>("cold");
  const [selectedNodeId, setSelectedNodeId] = useState<string | null>(null);
  const [selectedEdgeId, setSelectedEdgeId] = useState<string | null>(null);
  const [toolMode, setToolMode] = useState<"select" | "pan">("select");
  const [zoomPct, setZoomPct] = useState(100);
  const [showRulesPop, setShowRulesPop] = useState(false);
  const [showVersionsPop, setShowVersionsPop] = useState(false);
  const [versionNote, setVersionNote] = useState("");
  const [statusMsg, setStatusMsg] = useState<{ tone: "ok" | "err"; text: string } | null>(null);
  const [promptMap, setPromptMap] = useState<Partial<Record<WorkflowPromptKey, WorkflowPrompt>>>(prompts);
  const [showStepSettings, setShowStepSettings] = useState(false);
  const [pending, startTransition] = useTransition();

  useEffect(() => {
    setShowStepSettings(false);
  }, [selectedNodeId]);

  // Undo / Redo stacks + ReactFlow measured dimensions & live drag positions
  const [past, setPast] = useState<WorkflowFlowGraph[]>([]);
  const [future, setFuture] = useState<WorkflowFlowGraph[]>([]);
  const [nodeMetrics, setNodeMetrics] = useState<Record<string, NodeMetric>>({});
  const [dragPos, setDragPos] = useState<Record<string, { x: number; y: number }>>({});
  const dragPosRef = useRef<Record<string, { x: number; y: number }>>({});
  const fittedStageRef = useRef<string | null>(null);
  const canvasWrapRef = useRef<HTMLDivElement>(null);

  const stage = graph.stages[stageId];
  const isDirty = useMemo(() => JSON.stringify(graph) !== savedSnapshot, [graph, savedSnapshot]);

  const deadEndIds = useMemo(() => findDeadEndNodeIds(stage), [stage]);

  const compressed = useMemo(() => compressWaitNodes(stage.nodes, stage.edges), [stage.nodes, stage.edges]);

  const rfNodes = useMemo(
    () =>
      toRfNodes(
        compressed.nodes,
        nodeMetrics,
        dragPos,
        selectedNodeId,
        deadEndIds,
        compressed.attachedWaitByTarget,
        compressed.yOffsetByNode,
      ),
    [compressed, nodeMetrics, dragPos, selectedNodeId, deadEndIds],
  );
  const rfEdges = useMemo(
    () => toRfEdges(compressed.edges, selectedEdgeId),
    [compressed.edges, selectedEdgeId],
  );

  const selectedNode = useMemo(
    () => stage.nodes.find((n) => n.id === selectedNodeId) ?? null,
    [stage.nodes, selectedNodeId],
  );
  const selectedEdge = useMemo(
    () => stage.edges.find((e) => e.id === selectedEdgeId) ?? null,
    [stage.edges, selectedEdgeId],
  );

  const commitGraph = useCallback((updater: (prev: WorkflowFlowGraph) => WorkflowFlowGraph, recordHistory = true) => {
    setGraph((prev) => {
      const next = updater(prev);
      if (recordHistory) {
        setPast((p) => [...p.slice(-39), prev]);
        setFuture([]);
      }
      return next;
    });
  }, []);

  const updateStage = useCallback(
    (updater: (prev: typeof stage) => typeof stage, recordHistory = true) => {
      commitGraph(
        (prev) => ({
          ...prev,
          stages: {
            ...prev.stages,
            [stageId]: updater(prev.stages[stageId]),
          },
        }),
        recordHistory,
      );
    },
    [commitGraph, stageId],
  );

  const handleUndo = useCallback(() => {
    setPast((p) => {
      if (!p.length) return p;
      const previous = p[p.length - 1];
      setFuture((f) => [graph, ...f.slice(0, 39)]);
      setGraph(previous);
      return p.slice(0, -1);
    });
  }, [graph]);

  const handleRedo = useCallback(() => {
    setFuture((f) => {
      if (!f.length) return f;
      const next = f[0];
      setPast((p) => [...p.slice(-39), graph]);
      setGraph(next);
      return f.slice(1);
    });
  }, [graph]);

  // Fit view once nodes for the current stage have been measured
  const allMeasured = stage.nodes.length > 0 && stage.nodes.every((n) => Boolean(nodeMetrics[n.id]));
  useEffect(() => {
    if (!allMeasured) return;
    if (fittedStageRef.current === stageId) return;
    fittedStageRef.current = stageId;
    const id = window.setTimeout(() => {
      void fitView({ padding: 0.2, duration: 220 });
      setZoomPct(Math.round(getZoom() * 100));
    }, 20);
    return () => window.clearTimeout(id);
  }, [allMeasured, stageId, fitView, getZoom]);

  // Keyboard shortcuts (Cmd/Ctrl+Z, Shift+Cmd+Z)
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === "z") {
        const tag = (e.target as HTMLElement | null)?.tagName;
        if (tag === "INPUT" || tag === "TEXTAREA" || tag === "SELECT") return;
        e.preventDefault();
        if (e.shiftKey) handleRedo();
        else handleUndo();
      }
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [handleUndo, handleRedo]);

  const onNodesChange = useCallback(
    (changes: NodeChangeset<RfNode>) => {
      const list = changes.toArray();
      const dimUpdates: Record<string, NodeMetric> = {};
      const livePosUpdates: Record<string, { x: number; y: number }> = {};
      const finalPosUpdates: Record<string, { x: number; y: number }> = {};
      const removedIds = new Set<string>();

      for (const change of list) {
        if (change.type === "dimensions" && change.dimensions && change.dimensions.width > 0 && change.dimensions.height > 0) {
          dimUpdates[change.id] = {
            width: change.dimensions.width,
            height: change.dimensions.height,
          };
        } else if (change.type === "position") {
          if (change.position) {
            livePosUpdates[change.id] = change.position;
            if (change.dragging === false) {
              finalPosUpdates[change.id] = change.position;
            }
          } else if (change.dragging === false) {
            const last = dragPosRef.current[change.id];
            if (last) finalPosUpdates[change.id] = last;
          }
        } else if (change.type === "remove") {
          removedIds.add(change.id);
        }
      }

      if (Object.keys(dimUpdates).length) {
        setNodeMetrics((prev) => {
          let changed = false;
          for (const [id, m] of Object.entries(dimUpdates)) {
            if (prev[id]?.width !== m.width || prev[id]?.height !== m.height) {
              changed = true;
              break;
            }
          }
          return changed ? { ...prev, ...dimUpdates } : prev;
        });
      }

      if (Object.keys(livePosUpdates).length) {
        dragPosRef.current = { ...dragPosRef.current, ...livePosUpdates };
        setDragPos(dragPosRef.current);
      }

      if (Object.keys(finalPosUpdates).length || removedIds.size > 0) {
        updateStage((prev) => {
          const nextNodes = prev.nodes
            .filter((n) => !removedIds.has(n.id))
            .map((n) => (finalPosUpdates[n.id] ? { ...n, position: finalPosUpdates[n.id] } : n));
          const nextEdges = removedIds.size
            ? prev.edges.filter((e) => !removedIds.has(e.source) && !removedIds.has(e.target))
            : prev.edges;
          return { ...prev, nodes: nextNodes, edges: nextEdges };
        }, true);

        if (Object.keys(finalPosUpdates).length) {
          const next = { ...dragPosRef.current };
          for (const id of Object.keys(finalPosUpdates)) delete next[id];
          dragPosRef.current = next;
          setDragPos(next);
        }
        if (removedIds.size > 0 && selectedNodeId && removedIds.has(selectedNodeId)) {
          setSelectedNodeId(null);
        }
      }
    },
    [selectedNodeId, updateStage],
  );

  const onEdgesChange = useCallback(
    (changes: EdgeChangeset<RfEdge>) => {
      const removed = new Set(
        changes
          .toArray()
          .filter((c) => c.type === "remove")
          .map((c) => c.id),
      );
      if (!removed.size) return;
      updateStage((prev) => ({
        ...prev,
        edges: prev.edges.filter((e) => !removed.has(e.id)),
      }), true);
      if (selectedEdgeId && removed.has(selectedEdgeId)) setSelectedEdgeId(null);
    },
    [selectedEdgeId, updateStage],
  );

  const onConnect = useCallback(
    (connection: Connection) => {
      if (!connection.source || !connection.target) return;
      updateStage((prev) => {
        const nextRf = addEdge(
          {
            ...connection,
            id: `e_${Date.now().toString(36)}`,
            type: "labeled",
          },
          toRfEdges(prev.edges, null),
        );
        const created = nextRf[nextRf.length - 1];
        const sourceNode = prev.nodes.find((n) => n.id === connection.source);
        const usedPaths = new Set(prev.edges.filter((e) => e.source === connection.source && e.pathId).map((e) => e.pathId));
        const nextUnusedPath = sourceNode?.config.paths?.find((p) => !usedPaths.has(p.id));
        const newEdge: FlowEdge = {
          id: created.id,
          source: connection.source!,
          target: connection.target!,
          ...(nextUnusedPath ? { pathId: nextUnusedPath.id, label: nextUnusedPath.label } : {}),
        };
        return { ...prev, edges: [...prev.edges, newEdge] };
      });
    },
    [updateStage],
  );

  const addBlock = useCallback(
    (kind: FlowNodeKind, actor: FlowActor, dropPos?: { x: number; y: number }) => {
      const id = `${stageId}_${kind}_${Date.now().toString(36).slice(-4)}`;
      const fallbackY = Math.max(80, ...stage.nodes.map((n) => n.position.y)) + 110;
      const position = dropPos ?? { x: 260, y: fallbackY };
      const defaults: Record<FlowNodeKind, Pick<FlowNode, "label" | "config">> = {
        trigger: { label: "New trigger", config: {} },
        call: {
          label: "Call lead",
          config: {
            when: "Manual call step",
            paths: [
              { id: "answered", label: "Answered" },
              { id: "no_answer", label: "No answer" },
            ],
          },
        },
        text: {
          label: "AI text",
          config: { when: "After previous step", promptKey: "follow_up", autoSend: false },
        },
        wait: {
          label: "Wait 1 day",
          config: { wait: { mode: "days", value: 1, respectQuietHours: true } },
        },
        rule: {
          label: "If / Rule",
          config: {
            ruleMode: actor === "asmaa" ? "ai_router" : "deterministic",
            promptKey: actor === "asmaa" ? "lead_replies" : undefined,
            paths: [
              { id: "path_1", label: "Path A" },
              { id: "path_2", label: "Path B" },
            ],
          },
        },
        exit: {
          label: "Move to Warm leads",
          config: { exitKind: "stage", targetStage: "warm" },
        },
      };

      const created: FlowNode = {
        id,
        kind,
        actor,
        position,
        ...defaults[kind],
      };

      updateStage((prev) => ({
        ...prev,
        nodes: [...prev.nodes, created],
      }));
      setSelectedNodeId(id);
      setSelectedEdgeId(null);
    },
    [stage.nodes, stageId, updateStage],
  );

  const patchSelectedNode = useCallback(
    (patch: Partial<FlowNode> | ((prev: FlowNode) => FlowNode)) => {
      if (!selectedNodeId) return;
      updateStage((prev) => ({
        ...prev,
        nodes: prev.nodes.map((n) => (n.id === selectedNodeId ? (typeof patch === "function" ? patch(n) : { ...n, ...patch }) : n)),
      }));
    },
    [selectedNodeId, updateStage],
  );

  const deleteSelectedNode = useCallback(() => {
    if (!selectedNodeId) return;
    updateStage((prev) => ({
      ...prev,
      nodes: prev.nodes.filter((n) => n.id !== selectedNodeId),
      edges: prev.edges.filter((e) => e.source !== selectedNodeId && e.target !== selectedNodeId),
    }));
    setSelectedNodeId(null);
  }, [selectedNodeId, updateStage]);

  const handleAutoArrange = () => {
    updateStage((prev) => autoLayoutStage(prev));
    window.setTimeout(() => {
      void fitView({ padding: 0.22, duration: 240 });
      setZoomPct(Math.round(getZoom() * 100));
    }, 30);
  };

  const handleSave = () => {
    setStatusMsg(null);
    startTransition(async () => {
      const res = await saveWorkflowFlow(graph, versionNote);
      if (!res.ok) {
        setStatusMsg({ tone: "err", text: res.error ?? "Couldn't save flow." });
        return;
      }
      const nextVersion = res.version ?? version + 1;
      setVersion(nextVersion);
      setSavedSnapshot(JSON.stringify(graph));
      setVersions((prev) => [
        { version: nextVersion, note: versionNote.trim() || null, at: new Date().toISOString(), by: "You" },
        ...prev,
      ]);
      setVersionNote("");
      setStatusMsg({ tone: "ok", text: `Saved as v${nextVersion}` });
    });
  };

  const handleRestore = (targetVersion: number) => {
    setStatusMsg(null);
    startTransition(async () => {
      const res = await restoreWorkflowFlow(targetVersion);
      if (!res.ok) {
        setStatusMsg({ tone: "err", text: res.error ?? "Couldn't restore version." });
        return;
      }
      window.location.reload();
    });
  };

  const enabledRules = stage.stageRules.filter((r) => r.enabled);
  const topRule = enabledRules[0];

  return (
    <div className="flex min-h-0 flex-1 flex-col md:flex-row">
      {/* Left Rail: Stages + Add Block */}
      <aside className="flex shrink-0 flex-row gap-4 overflow-x-auto border-b border-[var(--color-border)] bg-[var(--color-surface)] p-3 md:w-[228px] md:flex-col md:overflow-y-auto md:border-b-0 md:border-r">
        <div className="flex shrink-0 flex-row gap-1 md:flex-col">
          <p className="hidden px-2 pb-1 text-[11px] font-semibold uppercase tracking-wide text-[var(--color-faint)] md:block">
            Stages
          </p>
          {FLOW_STAGE_IDS.map((id) => {
            const active = stageId === id;
            return (
              <button
                key={id}
                type="button"
                onClick={() => {
                  setStageId(id);
                  setSelectedNodeId(null);
                  setSelectedEdgeId(null);
                  setShowRulesPop(false);
                }}
                className={cn(
                  "flex items-center gap-2 rounded-md px-2.5 py-1.5 text-left text-[13px] outline-none transition hover:bg-[var(--color-hover)]",
                  active ? "bg-[var(--color-hover)] font-medium text-[var(--color-heading)]" : "text-[var(--color-text)]",
                )}
              >
                <span className="h-2 w-2 shrink-0 rounded-full" style={{ background: STAGE_DISPLAY[id].dot }} />
                <span className="whitespace-nowrap">{STAGE_DISPLAY[id].name}</span>
              </button>
            );
          })}
        </div>

        <div className="hidden flex-col gap-1.5 border-t border-[var(--color-border)] pt-4 md:flex">
          <p className="px-2 pb-0.5 text-[11px] font-semibold uppercase tracking-wide text-[var(--color-faint)]">
            Add block
          </p>
          {PALETTE.map((item) => (
            <button
              key={item.kind}
              type="button"
              draggable
              onDragStart={(e) => {
                e.dataTransfer.setData("application/serviceflow-block", JSON.stringify(item));
                e.dataTransfer.effectAllowed = "move";
              }}
              onClick={() => addBlock(item.kind, item.defaultActor)}
              className="flex items-center gap-2 rounded-lg border border-[var(--color-border-strong)] bg-[var(--color-surface)] px-2.5 py-2 text-left text-[13px] text-[var(--color-heading)] transition hover:border-[var(--color-muted)] hover:bg-[var(--color-hover)]"
            >
              <NodeIcon kind={item.kind} />
              <span className="truncate">{item.label}</span>
            </button>
          ))}
        </div>

        {statusMsg ? (
          <div
            className={cn(
              "mt-auto hidden rounded-md px-2.5 py-2 text-xs md:block",
              statusMsg.tone === "ok"
                ? "bg-[var(--tag-green-bg)] text-[var(--tag-green-text)]"
                : "bg-[var(--tag-red-bg)] text-[var(--tag-red-text)]",
            )}
          >
            {statusMsg.text}
          </div>
        ) : null}
      </aside>

      {/* Center Canva-style Interactive Canvas */}
      <div
        ref={canvasWrapRef}
        className="relative h-full min-h-[520px] min-w-0 flex-1 bg-[var(--color-surface-2)]"
        onDragOver={(e) => {
          e.preventDefault();
          e.dataTransfer.dropEffect = "move";
        }}
        onDrop={(e) => {
          e.preventDefault();
          const raw = e.dataTransfer.getData("application/serviceflow-block");
          if (!raw) return;
          try {
            const parsed = JSON.parse(raw) as { kind: FlowNodeKind; defaultActor: FlowActor };
            const pos = screenToFlowPosition({ x: e.clientX, y: e.clientY });
            addBlock(parsed.kind, parsed.defaultActor, { x: Math.round(pos.x - 100), y: Math.round(pos.y - 24) });
          } catch {
            // ignore
          }
        }}
      >
        {/* Top-left floating Stage Objective & Version card */}
        <div className="pointer-events-auto absolute left-3 top-3 z-10 max-w-[340px] rounded-[10px] border border-[var(--color-border-strong)] bg-[var(--color-surface)] px-3 py-2 shadow-[0_2px_8px_rgb(16_24_40/0.06)]">
          <div className="flex items-center gap-2">
            <span className="h-2 w-2 shrink-0 rounded-full" style={{ background: STAGE_DISPLAY[stageId].dot }} />
            <span className="text-[13px] font-semibold text-[var(--color-heading)]">{STAGE_DISPLAY[stageId].name}</span>
            <button
              type="button"
              onClick={() => setShowVersionsPop((v) => !v)}
              className="ml-auto rounded-full bg-[var(--color-surface-2)] px-2 py-0.5 text-[11px] font-medium text-[var(--color-muted)] hover:bg-[var(--color-hover)] hover:text-[var(--color-heading)]"
            >
              {version > 0 ? `v${version} · Published` : "Default · v0"}
              {isDirty ? " *" : ""}
            </button>
          </div>
          <div className="mt-1 flex items-center gap-1.5 text-xs text-[var(--color-muted)]">
            <span className="shrink-0 font-medium">Objective:</span>
            <input
              aria-label="Stage objective"
              value={stage.objective}
              onChange={(e) => updateStage((prev) => ({ ...prev, objective: e.target.value }), false)}
              className="min-w-0 flex-1 bg-transparent text-xs text-[var(--color-heading)] outline-none focus:underline"
            />
          </div>

          {showVersionsPop ? (
            <div className="mt-2 border-t border-[var(--color-border)] pt-2">
              <div className="mb-1 flex items-center justify-between text-[11px] font-semibold uppercase tracking-wide text-[var(--color-faint)]">
                <span>Saved versions</span>
                <button type="button" onClick={() => setShowVersionsPop(false)} className="text-[var(--color-muted)] hover:text-[var(--color-heading)]">
                  Close
                </button>
              </div>
              {versions.length ? (
                <ul className="max-h-44 space-y-1 overflow-y-auto text-xs">
                  {versions.map((v) => (
                    <li key={v.version} className="flex items-center gap-2 rounded px-1.5 py-1 hover:bg-[var(--color-hover)]">
                      <span className="font-medium text-[var(--color-heading)]">v{v.version}</span>
                      <span className="min-w-0 flex-1 truncate text-[var(--color-muted)]">{v.note ?? fmtRelativeTime(v.at)}</span>
                      {v.version !== version ? (
                        <button
                          type="button"
                          disabled={pending}
                          onClick={() => handleRestore(v.version)}
                          className="text-[11px] font-medium text-[var(--color-brand)] hover:underline"
                        >
                          Restore
                        </button>
                      ) : (
                        <span className="text-[11px] text-[var(--color-good)]">Active</span>
                      )}
                    </li>
                  ))}
                </ul>
              ) : (
                <p className="text-xs text-[var(--color-muted)]">No saved versions yet. Edit and save to create v1.</p>
              )}
            </div>
          ) : null}
        </div>

        {/* Top-right floating Stage Rules pill (replaces Playbook's Rules section) */}
        <div className="pointer-events-auto absolute right-3 top-3 z-10 flex flex-col items-end gap-2">
          <div className="flex items-center gap-2">
            {isDirty ? (
              <Button size="sm" variant="primary" disabled={pending} onClick={handleSave}>
                {pending ? <Spinner className="h-3.5 w-3.5" /> : null}
                Save as v{version + 1}
              </Button>
            ) : null}
            <button
              type="button"
              onClick={() => setShowRulesPop((v) => !v)}
              className="flex items-center gap-2 rounded-[10px] border border-[var(--tag-orange-text)]/25 bg-[var(--tag-orange-bg)] px-3 py-2 text-xs font-medium text-[var(--color-heading)] shadow-[0_2px_8px_rgb(16_24_40/0.06)] hover:brightness-95"
            >
              <span className="h-3 w-1 rounded-full bg-[var(--tag-orange-text)]" />
              <span className="max-w-[260px] truncate">
                {topRule ? `${topRule.when} → ${topRule.then}` : "Stage rules"}
              </span>
              {enabledRules.length > 1 ? (
                <span className="rounded-full bg-[var(--color-surface)]/80 px-1.5 py-0.5 text-[10px] text-[var(--color-muted)]">
                  +{enabledRules.length - 1}
                </span>
              ) : null}
            </button>
          </div>

          {showRulesPop ? (
            <div className="w-[340px] rounded-[10px] border border-[var(--color-border-strong)] bg-[var(--color-surface)] p-3 shadow-[var(--shadow-pop)]">
              <div className="mb-2 flex items-center justify-between">
                <h3 className="text-xs font-semibold uppercase tracking-wide text-[var(--color-muted)]">
                  Stage-wide rules ({STAGE_DISPLAY[stageId].name})
                </h3>
                <button type="button" onClick={() => setShowRulesPop(false)} className="text-xs text-[var(--color-muted)] hover:text-[var(--color-heading)]">
                  Done
                </button>
              </div>
              <div className="max-h-72 space-y-2 overflow-y-auto">
                {stage.stageRules.map((rule) => (
                  <div key={rule.id} className="rounded-lg border border-[var(--color-border)] bg-[var(--color-surface-2)] p-2 text-xs">
                    <div className="flex items-center gap-2">
                      <input
                        type="checkbox"
                        checked={rule.enabled}
                        onChange={(e) =>
                          updateStage((prev) => ({
                            ...prev,
                            stageRules: prev.stageRules.map((r) => (r.id === rule.id ? { ...r, enabled: e.target.checked } : r)),
                          }))
                        }
                        aria-label={`Enable rule ${rule.when}`}
                      />
                      <input
                        value={rule.when}
                        onChange={(e) =>
                          updateStage((prev) => ({
                            ...prev,
                            stageRules: prev.stageRules.map((r) => (r.id === rule.id ? { ...r, when: e.target.value } : r)),
                          }), false)
                        }
                        placeholder="If this happens..."
                        className="min-w-0 flex-1 bg-transparent font-medium text-[var(--color-heading)] outline-none"
                      />
                      <button
                        type="button"
                        onClick={() =>
                          updateStage((prev) => ({
                            ...prev,
                            stageRules: prev.stageRules.filter((r) => r.id !== rule.id),
                          }))
                        }
                        className="text-[11px] text-[var(--color-faint)] hover:text-[var(--color-bad)]"
                      >
                        Remove
                      </button>
                    </div>
                    <div className="mt-1 flex items-center gap-1.5 pl-5 text-[var(--color-muted)]">
                      <span>→</span>
                      <input
                        value={rule.then}
                        onChange={(e) =>
                          updateStage((prev) => ({
                            ...prev,
                            stageRules: prev.stageRules.map((r) => (r.id === rule.id ? { ...r, then: e.target.value } : r)),
                          }), false)
                        }
                        placeholder="Then this happens..."
                        className="min-w-0 flex-1 bg-transparent text-[var(--color-text)] outline-none"
                      />
                    </div>
                  </div>
                ))}
              </div>
              <button
                type="button"
                onClick={() => {
                  const nextRule: FlowStageRule = {
                    id: `rule_${Date.now().toString(36)}`,
                    when: "When something happens",
                    then: "Do this automatically",
                    trigger: "custom",
                    enabled: true,
                  };
                  updateStage((prev) => ({ ...prev, stageRules: [...prev.stageRules, nextRule] }));
                }}
                className="mt-2 w-full rounded-md border border-dashed border-[var(--color-border-strong)] py-1.5 text-xs font-medium text-[var(--color-muted)] hover:bg-[var(--color-hover)] hover:text-[var(--color-heading)]"
              >
                + Add stage rule
              </button>
            </div>
          ) : null}
        </div>

        {/* ReactFlow Infinite Dotted Canvas */}
        <ReactFlow
          className="h-full w-full"
          nodes={rfNodes}
          edges={rfEdges}
          nodeTypes={NODE_TYPES}
          edgeTypes={EDGE_TYPES}
          onNodesChange={onNodesChange}
          onEdgesChange={onEdgesChange}
          onConnect={onConnect}
          onNodeClick={(_, node) => {
            setSelectedNodeId(node.id);
            setSelectedEdgeId(null);
          }}
          onEdgeClick={(_, edge) => {
            setSelectedEdgeId(edge.id);
            setSelectedNodeId(null);
          }}
          onPaneClick={() => {
            setSelectedNodeId(null);
            setSelectedEdgeId(null);
            setShowRulesPop(false);
            setShowVersionsPop(false);
          }}
          onMoveEnd={() => setZoomPct(Math.round(getZoom() * 100))}
          snapToGrid
          snapGrid={[16, 16]}
          panOnDrag={toolMode === "pan" ? true : [1, 2]}
          selectionOnDrag={toolMode === "select"}
          panOnScroll
          fitView
          fitViewOptions={{ padding: 0.22 }}
          proOptions={{ hideAttribution: true }}
        >
          <Background variant={BackgroundVariant.Dots} gap={20} size={1.2} color="#d4d4d8" />
        </ReactFlow>

        {/* Bottom-center Canva-style Floating Toolbar */}
        <div className="pointer-events-auto absolute bottom-4 left-1/2 z-10 flex -translate-x-1/2 items-center gap-1 rounded-xl border border-[var(--color-border-strong)] bg-[var(--color-surface)] px-2 py-1.5 shadow-[var(--shadow-pop)]">
          <button
            type="button"
            title="Select & drag blocks"
            onClick={() => setToolMode("select")}
            className={cn(
              "rounded-md p-1.5 text-xs transition",
              toolMode === "select" ? "bg-[var(--color-selected)] text-[var(--color-heading)]" : "text-[var(--color-muted)] hover:bg-[var(--color-hover)]",
            )}
          >
            <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" className="h-4 w-4">
              <path d="M3 3l7.07 16.97 2.51-7.39 7.39-2.51L3 3z" />
            </svg>
          </button>
          <button
            type="button"
            title="Pan canvas"
            onClick={() => setToolMode("pan")}
            className={cn(
              "rounded-md p-1.5 text-xs transition",
              toolMode === "pan" ? "bg-[var(--color-selected)] text-[var(--color-heading)]" : "text-[var(--color-muted)] hover:bg-[var(--color-hover)]",
            )}
          >
            <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" className="h-4 w-4">
              <path d="M18 11V6a2 2 0 0 0-4 0v4M14 10V4a2 2 0 0 0-4 0v6M10 10.5V6a2 2 0 0 0-4 0v8l-1.5-1.5a2 2 0 0 0-2.83 2.83L7 20.66A4 4 0 0 0 9.83 22H16a4 4 0 0 0 4-4v-5a2 2 0 0 0-2-2z" />
            </svg>
          </button>

          <span className="mx-1 h-4 w-px bg-[var(--color-border)]" />

          <button
            type="button"
            title="Zoom out"
            onClick={() => {
              void zoomOut({ duration: 150 });
              window.setTimeout(() => setZoomPct(Math.round(getZoom() * 100)), 160);
            }}
            className="rounded-md px-1.5 py-1 text-xs font-medium text-[var(--color-muted)] hover:bg-[var(--color-hover)] hover:text-[var(--color-heading)]"
          >
            −
          </button>
          <span className="w-10 text-center text-xs tabular-nums text-[var(--color-heading)]">{zoomPct}%</span>
          <button
            type="button"
            title="Zoom in"
            onClick={() => {
              void zoomIn({ duration: 150 });
              window.setTimeout(() => setZoomPct(Math.round(getZoom() * 100)), 160);
            }}
            className="rounded-md px-1.5 py-1 text-xs font-medium text-[var(--color-muted)] hover:bg-[var(--color-hover)] hover:text-[var(--color-heading)]"
          >
            +
          </button>

          <span className="mx-1 h-4 w-px bg-[var(--color-border)]" />

          <button
            type="button"
            title="Fit view"
            onClick={() => {
              void fitView({ padding: 0.22, duration: 220 });
              window.setTimeout(() => setZoomPct(Math.round(getZoom() * 100)), 230);
            }}
            className="rounded-md px-2 py-1 text-xs font-medium text-[var(--color-muted)] hover:bg-[var(--color-hover)] hover:text-[var(--color-heading)]"
          >
            Fit
          </button>
          <button
            type="button"
            title="Auto-arrange layout"
            onClick={handleAutoArrange}
            className="rounded-md px-2 py-1 text-xs font-medium text-[var(--color-muted)] hover:bg-[var(--color-hover)] hover:text-[var(--color-heading)]"
          >
            Arrange
          </button>

          <span className="mx-1 h-4 w-px bg-[var(--color-border)]" />

          <button
            type="button"
            title="Undo (Cmd+Z)"
            disabled={!past.length}
            onClick={handleUndo}
            className="rounded-md px-1.5 py-1 text-xs font-medium text-[var(--color-muted)] hover:bg-[var(--color-hover)] hover:text-[var(--color-heading)] disabled:opacity-35"
          >
            ↶
          </button>
          <button
            type="button"
            title="Redo (Shift+Cmd+Z)"
            disabled={!future.length}
            onClick={handleRedo}
            className="rounded-md px-1.5 py-1 text-xs font-medium text-[var(--color-muted)] hover:bg-[var(--color-hover)] hover:text-[var(--color-heading)] disabled:opacity-35"
          >
            ↷
          </button>
        </div>
      </div>

      {/* Right Slide-Over Inspector (only visible when a block or connection is selected) */}
      {selectedNode ? (() => {
        const isActualCall =
          selectedNode.kind === "call" &&
          (Boolean(selectedNode.config.slaMinutes) || Boolean(selectedNode.config.paths?.length) || /call/i.test(selectedNode.label));
        const resolvedExamples = selectedNode.kind === "text" ? examplesForNode(selectedNode) : [];
        const promptKey: WorkflowStep = selectedNode.config.promptKey ?? "lead_replies";
        const hasStepSettings = selectedNode.kind !== "trigger" && selectedNode.kind !== "exit";

        const updateExamples = (mutate: (list: FlowMessageExample[]) => FlowMessageExample[]) => {
          patchSelectedNode((n) => {
            const base = examplesForNode(n).map((item) => ({ ...item }));
            return { ...n, config: { ...n.config, examples: mutate(base) } };
          });
        };

        const attachedWait = compressed.attachedWaitByTarget.get(selectedNode.id) ?? null;
        const patchAttachedWait = (patchWait: (w: NonNullable<FlowNode["config"]["wait"]>) => NonNullable<FlowNode["config"]["wait"]>) => {
          if (!attachedWait) return;
          commitGraph((prev) => ({
            ...prev,
            stages: {
              ...prev.stages,
              [stageId]: {
                ...prev.stages[stageId],
                nodes: prev.stages[stageId].nodes.map((n) =>
                  n.id === attachedWait.id
                    ? {
                        ...n,
                        config: {
                          ...n.config,
                          wait: patchWait(n.config.wait ?? { mode: "days", value: 1, respectQuietHours: true }),
                        },
                      }
                    : n,
                ),
              },
            },
          }));
        };

        return (
        <aside className="flex w-full shrink-0 flex-col border-t border-[var(--color-border)] bg-[var(--color-surface)] md:w-[380px] md:border-l md:border-t-0">
          {/* Compact Single-Row Header */}
          <div className="flex items-center gap-2.5 border-b border-[var(--color-border)] px-4 py-3">
            <NodeIcon kind={selectedNode.kind} />
            <input
              aria-label="Step name"
              value={selectedNode.label}
              onChange={(e) => patchSelectedNode({ label: e.target.value })}
              className="min-w-0 flex-1 bg-transparent text-[15px] font-semibold text-[var(--color-heading)] outline-none focus:underline"
            />
            {selectedNode.kind === "text" ? (
              <button
                type="button"
                role="switch"
                aria-checked={Boolean(selectedNode.config.autoSend)}
                onClick={() =>
                  patchSelectedNode((n) => ({ ...n, config: { ...n.config, autoSend: !n.config.autoSend } }))
                }
                className="flex shrink-0 items-center gap-1.5 text-[12px] text-[var(--color-muted)] hover:text-[var(--color-heading)]"
              >
                <span
                  className={cn(
                    "relative inline-flex h-[18px] w-8 items-center rounded-full transition-colors",
                    selectedNode.config.autoSend ? "bg-[var(--color-brand)]" : "bg-[var(--color-border-strong)]",
                  )}
                >
                  <span
                    className={cn(
                      "inline-block h-3.5 w-3.5 rounded-full bg-white shadow-xs transition-transform",
                      selectedNode.config.autoSend ? "translate-x-[15px]" : "translate-x-[2px]",
                    )}
                  />
                </span>
                <span>Auto-send</span>
              </button>
            ) : (
              <ActorBadge actor={selectedNode.actor} />
            )}
            <button
              type="button"
              onClick={() => setSelectedNodeId(null)}
              className="shrink-0 rounded p-1 text-xs text-[var(--color-faint)] hover:bg-[var(--color-hover)] hover:text-[var(--color-heading)]"
              aria-label="Close inspector"
            >
              ✕
            </button>
          </div>

          <div className="min-h-0 flex-1 divide-y divide-[var(--color-border)] overflow-y-auto text-xs">
            {attachedWait ? (
              <section className="space-y-2 px-4 py-3">
                <div className="flex items-center justify-between gap-2">
                  <span className="inline-flex items-center gap-1.5 text-[12.5px] font-semibold text-[var(--color-heading)]">
                    <NodeIcon kind="wait" />
                    Wait before this step
                  </span>
                  <span className="text-[11px] text-[var(--color-muted)]">{formatWaitSummary(attachedWait.config.wait)}</span>
                </div>
                <div className="flex items-center gap-2">
                  {(attachedWait.config.wait?.mode === "minutes" ||
                    attachedWait.config.wait?.mode === "hours" ||
                    attachedWait.config.wait?.mode === "days" ||
                    !attachedWait.config.wait?.mode) ? (
                    <Input
                      type="number"
                      min={1}
                      max={365}
                      value={attachedWait.config.wait?.value ?? 1}
                      onChange={(e) => patchAttachedWait((w) => ({ ...w, value: Math.max(1, Number(e.target.value) || 1) }))}
                      className="h-8 w-20 text-xs"
                    />
                  ) : null}
                  <Select
                    value={attachedWait.config.wait?.mode ?? "days"}
                    onChange={(e) => {
                      const mode = e.target.value as FlowWaitMode;
                      patchAttachedWait((w) => ({
                        ...w,
                        mode,
                        value: mode === "minutes" ? 15 : mode === "hours" ? 3 : mode === "days" ? 1 : undefined,
                        weekdayHour: mode === "next_day" || mode === "next_weekday" ? 9 : undefined,
                      }));
                    }}
                    className="h-8 flex-1 text-xs"
                  >
                    <option value="minutes">Minutes</option>
                    <option value="hours">Hours</option>
                    <option value="days">Days</option>
                    <option value="next_day">Next day</option>
                    <option value="next_weekday">Next weekday</option>
                  </Select>
                </div>
              </section>
            ) : null}
            {/* Prompt — always visible at the top for Asmaa steps */}
            {selectedNode.actor === "asmaa" ? (
              <section className="space-y-2.5 px-4 py-4">
                <div className="flex items-center gap-2">
                  <label className="text-[13px] font-semibold text-[var(--color-heading)]">Prompt</label>
                  <select
                    aria-label="Prompt template"
                    value={promptKey}
                    onChange={(e) =>
                      patchSelectedNode((n) => ({
                        ...n,
                        config: { ...n.config, promptKey: e.target.value as WorkflowStep },
                      }))
                    }
                    className="ml-auto max-w-[140px] truncate rounded-md border border-[var(--color-border-strong)] bg-[var(--color-surface)] px-2 py-1 text-[12px] font-medium text-[var(--color-heading)] outline-none hover:border-[var(--color-muted)] focus:border-[var(--color-brand)]"
                  >
                    {STEP_PROMPTS.map((key) => (
                      <option key={key} value={key}>
                        {WORKFLOW_PROMPT_NAMES[key]}
                      </option>
                    ))}
                  </select>
                  <Link
                    href={`/workflows?tab=flows&prompt=${promptKey}`}
                    className="shrink-0 text-[12px] text-[var(--color-muted)] hover:text-[var(--color-heading)]"
                  >
                    All prompts ↗
                  </Link>
                </div>
                <InlinePromptEditor
                  key={promptKey}
                  promptKey={promptKey}
                  prompt={promptMap[promptKey] ?? null}
                  onSaved={(key, updated) => setPromptMap((prev) => ({ ...prev, [key]: updated }))}
                />
              </section>
            ) : null}

            {/* Sample messages — always visible right below Prompt for text nodes */}
            {selectedNode.kind === "text" ? (
              <section className="space-y-2.5 px-4 py-4">
                <div className="flex items-center justify-between gap-2">
                  <div className="flex items-center gap-2">
                    <h4 className="text-[13px] font-semibold text-[var(--color-heading)]">Sample messages</h4>
                    {resolvedExamples.length > 0 ? (
                      <span className="inline-flex h-5 min-w-5 items-center justify-center rounded-full bg-[var(--color-surface-2)] px-1.5 text-[11px] font-medium text-[var(--color-muted)]">
                        {resolvedExamples.length}
                      </span>
                    ) : null}
                  </div>
                  <button
                    type="button"
                    onClick={() =>
                      updateExamples((list) => [
                        ...list,
                        {
                          id: `ex_${Date.now().toString(36).slice(-5)}`,
                          scenario: "",
                          text: "",
                        },
                      ])
                    }
                    className="rounded-md border border-[var(--color-border-strong)] bg-[var(--color-surface)] px-2.5 py-1 text-[12px] font-medium text-[var(--color-heading)] transition hover:bg-[var(--color-hover)]"
                  >
                    + Add
                  </button>
                </div>

                {resolvedExamples.length ? (
                  <div className="space-y-2">
                    {resolvedExamples.map((example, idx) => (
                      <div
                        key={example.id}
                        className="group rounded-lg border border-[var(--color-border)] bg-[var(--color-surface-2)] px-3 py-2.5 transition focus-within:border-[var(--color-border-strong)] focus-within:bg-[var(--color-surface)]"
                      >
                        <div className="flex items-center gap-2">
                          <input
                            aria-label="Sample scenario"
                            value={example.scenario}
                            onChange={(e) => {
                              const scenario = e.target.value;
                              updateExamples((list) => list.map((item, i) => (i === idx ? { ...item, scenario } : item)));
                            }}
                            placeholder="When to use this…"
                            className="min-w-0 flex-1 bg-transparent text-[12px] text-[var(--color-muted)] outline-none placeholder:text-[var(--color-faint)] focus:text-[var(--color-heading)]"
                          />
                          <button
                            type="button"
                            aria-label="Remove sample message"
                            onClick={() => updateExamples((list) => list.filter((_, i) => i !== idx))}
                            className="shrink-0 rounded p-0.5 text-[11px] text-[var(--color-faint)] opacity-70 transition hover:text-[var(--color-bad)] group-hover:opacity-100"
                          >
                            ✕
                          </button>
                        </div>
                        <SampleTextarea
                          aria-label="Sample message wording"
                          value={example.text}
                          onChange={(text) =>
                            updateExamples((list) => list.map((item, i) => (i === idx ? { ...item, text } : item)))
                          }
                          placeholder="Write a sample message…"
                        />
                      </div>
                    ))}
                  </div>
                ) : (
                  <p className="rounded-lg border border-dashed border-[var(--color-border-strong)] px-3 py-3 text-center text-[12px] text-[var(--color-muted)]">
                    No sample messages yet.
                  </p>
                )}
              </section>
            ) : null}

            {/* Rule / Call paths */}
            {(selectedNode.kind === "rule" || isActualCall) ? (
              <section className="space-y-2.5 px-4 py-4">
                <div className="flex items-center justify-between">
                  <label className="text-[13px] font-semibold text-[var(--color-heading)]">Paths</label>
                  <button
                    type="button"
                    onClick={() => {
                      const nextPath: FlowPathOption = {
                        id: `path_${Date.now().toString(36).slice(-4)}`,
                        label: "New path",
                      };
                      patchSelectedNode((n) => ({
                        ...n,
                        config: { ...n.config, paths: [...(n.config.paths ?? []), nextPath] },
                      }));
                    }}
                    className="rounded-md border border-[var(--color-border-strong)] bg-[var(--color-surface)] px-2.5 py-1 text-[12px] font-medium text-[var(--color-heading)] hover:bg-[var(--color-hover)]"
                  >
                    + Add
                  </button>
                </div>
                <div className="space-y-1.5">
                  {(selectedNode.config.paths ?? []).map((path) => (
                    <div key={path.id} className="rounded-lg border border-[var(--color-border)] bg-[var(--color-surface-2)] px-3 py-2">
                      <div className="flex items-center gap-1.5">
                        <input
                          value={path.label}
                          onChange={(e) => {
                            const label = e.target.value;
                            patchSelectedNode((n) => ({
                              ...n,
                              config: {
                                ...n.config,
                                paths: (n.config.paths ?? []).map((p) => (p.id === path.id ? { ...p, label } : p)),
                              },
                            }));
                            updateStage(
                              (prev) => ({
                                ...prev,
                                edges: prev.edges.map((edge) =>
                                  edge.source === selectedNode.id && edge.pathId === path.id ? { ...edge, label } : edge,
                                ),
                              }),
                              false,
                            );
                          }}
                          className="min-w-0 flex-1 bg-transparent text-[12.5px] font-medium text-[var(--color-heading)] outline-none"
                        />
                        <button
                          type="button"
                          onClick={() =>
                            patchSelectedNode((n) => ({
                              ...n,
                              config: {
                                ...n.config,
                                paths: (n.config.paths ?? []).filter((p) => p.id !== path.id),
                              },
                            }))
                          }
                          className="text-[11px] text-[var(--color-faint)] hover:text-[var(--color-bad)]"
                          aria-label={`Remove ${path.label}`}
                        >
                          ✕
                        </button>
                      </div>
                      {selectedNode.kind === "rule" && selectedNode.actor === "asmaa" && selectedNode.config.promptKey !== "sort" ? (
                        <label className="mt-1.5 flex items-center gap-1.5 text-[11.5px] text-[var(--color-muted)]">
                          <input
                            type="checkbox"
                            checked={Boolean(path.allowCustomerTime)}
                            onChange={(e) =>
                              patchSelectedNode((n) => ({
                                ...n,
                                config: {
                                  ...n.config,
                                  paths: (n.config.paths ?? []).map((p) =>
                                    p.id === path.id ? { ...p, allowCustomerTime: e.target.checked } : p,
                                  ),
                                },
                              }))
                            }
                          />
                          Customer may name a date/time
                        </label>
                      ) : null}
                    </div>
                  ))}
                </div>
              </section>
            ) : null}

            {/* Wait timing config */}
            {selectedNode.kind === "wait" ? (
              <section className="space-y-2.5 px-4 py-4">
                <label className="block text-[13px] font-semibold text-[var(--color-heading)]">Wait rule</label>
                <Select
                  value={selectedNode.config.wait?.mode ?? "days"}
                  onChange={(e) => {
                    const mode = e.target.value as FlowWaitMode;
                    patchSelectedNode((n) => ({
                      ...n,
                      config: {
                        ...n.config,
                        wait: {
                          mode,
                          value: mode === "days" ? 2 : mode === "hours" ? 24 : mode === "minutes" ? 30 : undefined,
                          weekdayHour: mode === "next_day" || mode === "next_weekday" ? 9 : undefined,
                          respectQuietHours: n.config.wait?.respectQuietHours ?? true,
                        },
                      },
                    }));
                  }}
                >
                  <option value="minutes">Wait X minutes</option>
                  <option value="hours">Wait X hours</option>
                  <option value="days">Wait X days</option>
                  <option value="next_day">Until next day morning</option>
                  <option value="next_weekday">Until next weekday morning</option>
                  <option value="customer_named">Until customer&apos;s named date</option>
                </Select>

                {(selectedNode.config.wait?.mode === "minutes" ||
                  selectedNode.config.wait?.mode === "hours" ||
                  selectedNode.config.wait?.mode === "days") ? (
                  <div className="flex items-center gap-2">
                    <Input
                      type="number"
                      min={1}
                      max={365}
                      className="w-24"
                      value={selectedNode.config.wait?.value ?? 1}
                      onChange={(e) =>
                        patchSelectedNode((n) => ({
                          ...n,
                          config: {
                            ...n.config,
                            wait: { ...(n.config.wait ?? { mode: "days", respectQuietHours: true }), value: Math.max(1, Number(e.target.value) || 1) },
                          },
                        }))
                      }
                    />
                    <span className="text-[var(--color-muted)]">{selectedNode.config.wait?.mode}</span>
                  </div>
                ) : null}

                {(selectedNode.config.wait?.mode === "next_day" || selectedNode.config.wait?.mode === "next_weekday") ? (
                  <div className="flex items-center gap-2">
                    <span className="text-[var(--color-muted)]">At hour (24h):</span>
                    <Input
                      type="number"
                      min={6}
                      max={20}
                      className="w-20"
                      value={selectedNode.config.wait?.weekdayHour ?? 9}
                      onChange={(e) =>
                        patchSelectedNode((n) => ({
                          ...n,
                          config: {
                            ...n.config,
                            wait: {
                              ...(n.config.wait ?? { mode: "next_day", respectQuietHours: true }),
                              weekdayHour: Math.min(20, Math.max(6, Number(e.target.value) || 9)),
                            },
                          },
                        }))
                      }
                    />
                  </div>
                ) : null}

                <label className="flex items-center gap-2 text-[var(--color-text)]">
                  <input
                    type="checkbox"
                    checked={selectedNode.config.wait?.respectQuietHours ?? true}
                    onChange={(e) =>
                      patchSelectedNode((n) => ({
                        ...n,
                        config: {
                          ...n.config,
                          wait: { ...(n.config.wait ?? { mode: "days", respectQuietHours: true }), respectQuietHours: e.target.checked },
                        },
                      }))
                    }
                  />
                  Respect quiet hours (8 PM–8 AM)
                </label>
              </section>
            ) : null}

            {/* Exit destination */}
            {selectedNode.kind === "exit" ? (
              <section className="space-y-2.5 px-4 py-4">
                <label className="block text-[13px] font-semibold text-[var(--color-heading)]">Destination</label>
                <Select
                  value={selectedNode.config.exitKind ?? "stage"}
                  onChange={(e) => {
                    const exitKind = e.target.value as "stage" | "close";
                    patchSelectedNode((n) => ({
                      ...n,
                      config: {
                        ...n.config,
                        exitKind,
                        targetStage: exitKind === "stage" ? (n.config.targetStage ?? "warm") : undefined,
                        closeReason: exitKind === "close" ? (n.config.closeReason ?? "no_reply") : undefined,
                      },
                    }));
                  }}
                >
                  <option value="stage">Move to another stage</option>
                  <option value="close">Close card</option>
                </Select>
                {(selectedNode.config.exitKind ?? "stage") === "stage" ? (
                  <Select
                    value={selectedNode.config.targetStage ?? "warm"}
                    onChange={(e) =>
                      patchSelectedNode((n) => ({
                        ...n,
                        config: { ...n.config, targetStage: e.target.value as WorkflowStage },
                      }))
                    }
                  >
                    {WORKFLOW_STAGES.filter((s) => s.id !== "closed").map((s) => (
                      <option key={s.id} value={s.id}>
                        {s.name}
                      </option>
                    ))}
                  </Select>
                ) : (
                  <Select
                    value={selectedNode.config.closeReason ?? "no_reply"}
                    onChange={(e) =>
                      patchSelectedNode((n) => ({
                        ...n,
                        config: { ...n.config, closeReason: e.target.value as WorkflowCloseReason },
                      }))
                    }
                  >
                    {CLOSE_REASONS.map((r) => (
                      <option key={r.id} value={r.id}>
                        {r.name}
                      </option>
                    ))}
                  </Select>
                )}
              </section>
            ) : null}

            {/* Expandable step settings (kept quiet so Prompt & Sample messages stay primary) */}
            {hasStepSettings && showStepSettings ? (
              <section className="space-y-3 bg-[var(--color-surface-2)]/60 px-4 py-3.5">
                <div>
                  <label className="mb-1.5 block font-medium text-[var(--color-heading)]">Owner</label>
                  <div className="grid grid-cols-3 gap-1 rounded-lg bg-[var(--color-surface-2)] p-1 ring-1 ring-[var(--color-border)]">
                    {FLOW_ACTORS.map((actor) => (
                      <button
                        key={actor}
                        type="button"
                        onClick={() => patchSelectedNode({ actor })}
                        className={cn(
                          "rounded-md py-1 text-xs font-medium transition",
                          selectedNode.actor === actor
                            ? "bg-[var(--color-surface)] text-[var(--color-heading)] shadow-xs"
                            : "text-[var(--color-muted)] hover:text-[var(--color-heading)]",
                        )}
                      >
                        {ACTOR_LABEL[actor]}
                      </button>
                    ))}
                  </div>
                </div>

                <div>
                  <label className="mb-1.5 block font-medium text-[var(--color-heading)]">When</label>
                  <Input
                    value={selectedNode.config.when ?? ""}
                    placeholder="e.g. Immediately after No answer"
                    onChange={(e) =>
                      patchSelectedNode((n) => ({ ...n, config: { ...n.config, when: e.target.value } }))
                    }
                  />
                </div>

                {isActualCall ? (
                  <div className="flex items-center gap-2">
                    <span className="text-[var(--color-muted)]">Target within</span>
                    <Input
                      type="number"
                      min={1}
                      max={1440}
                      className="w-20"
                      value={selectedNode.config.slaMinutes ?? ""}
                      placeholder="5"
                      onChange={(e) =>
                        patchSelectedNode((n) => ({
                          ...n,
                          config: { ...n.config, slaMinutes: e.target.value ? Number(e.target.value) : undefined },
                        }))
                      }
                    />
                    <span className="text-[var(--color-muted)]">min</span>
                  </div>
                ) : null}
              </section>
            ) : null}
          </div>

          {/* Quiet Step Settings & Delete row */}
          {selectedNode.kind !== "trigger" ? (
            <div className="flex items-center justify-between gap-2 border-t border-[var(--color-border)] px-4 py-2.5 text-[12px]">
              {hasStepSettings ? (
                <button
                  type="button"
                  onClick={() => setShowStepSettings((v) => !v)}
                  className="flex min-w-0 items-center gap-1 text-left text-[var(--color-muted)] hover:text-[var(--color-heading)]"
                >
                  <span className="truncate">
                    Step settings · {ACTOR_LABEL[selectedNode.actor]}
                    {selectedNode.config.when ? (
                      <>
                        {" · "}
                        <span className="text-[var(--color-heading)]">{selectedNode.config.when}</span>
                      </>
                    ) : null}
                  </span>
                  <span className="shrink-0 text-[10px]">{showStepSettings ? "▴" : "▾"}</span>
                </button>
              ) : (
                <span />
              )}
              <button
                type="button"
                onClick={deleteSelectedNode}
                className="shrink-0 font-medium text-[var(--color-bad)] hover:underline"
              >
                Delete
              </button>
            </div>
          ) : null}

          {/* Save Footer */}
          <div className="space-y-2 border-t border-[var(--color-border)] px-4 py-3">
            {isDirty ? (
              <Input
                value={versionNote}
                onChange={(e) => setVersionNote(e.target.value)}
                placeholder="Optional note for this version..."
                className="text-xs"
              />
            ) : null}
            <Button
              variant="primary"
              className="w-full justify-center"
              disabled={!isDirty || pending}
              onClick={handleSave}
            >
              {pending ? <Spinner className="h-3.5 w-3.5" /> : null}
              {isDirty ? `Save as v${version + 1}` : version > 0 ? `Saved (v${version})` : "No changes"}
            </Button>
          </div>
        </aside>
        );
      })() : selectedEdge ? (
        <aside className="flex w-full shrink-0 flex-col border-t border-[var(--color-border)] bg-[var(--color-surface)] p-4 md:w-[300px] md:border-l md:border-t-0">
          <div className="flex items-center justify-between">
            <h3 className="text-sm font-semibold text-[var(--color-heading)]">Connection</h3>
            <button type="button" onClick={() => setSelectedEdgeId(null)} className="text-xs text-[var(--color-faint)] hover:text-[var(--color-heading)]">
              ✕
            </button>
          </div>
          <div className="mt-4 space-y-3 text-xs">
            <div>
              <label className="mb-1 block font-medium text-[var(--color-heading)]">Branch label</label>
              <Input
                value={selectedEdge.label ?? ""}
                placeholder="e.g. No answer, Answered"
                onChange={(e) => {
                  const label = e.target.value;
                  updateStage((prev) => ({
                    ...prev,
                    edges: prev.edges.map((edge) => (edge.id === selectedEdge.id ? { ...edge, label } : edge)),
                  }), false);
                }}
              />
            </div>
            <button
              type="button"
              onClick={() => {
                updateStage((prev) => ({
                  ...prev,
                  edges: prev.edges.filter((edge) => edge.id !== selectedEdge.id),
                }));
                setSelectedEdgeId(null);
              }}
              className="font-medium text-[var(--color-bad)] hover:underline"
            >
              Delete connection
            </button>
          </div>
        </aside>
      ) : null}
    </div>
  );
}

/** Seamless auto-growing textarea for inline sample message cards. */
function SampleTextarea({
  value,
  onChange,
  placeholder,
  "aria-label": ariaLabel,
}: {
  value: string;
  onChange: (value: string) => void;
  placeholder?: string;
  "aria-label": string;
}) {
  const ref = useRef<HTMLTextAreaElement>(null);
  useEffect(() => {
    const el = ref.current;
    if (!el) return;
    el.style.height = "auto";
    el.style.height = `${el.scrollHeight}px`;
  }, [value]);
  return (
    <textarea
      ref={ref}
      aria-label={ariaLabel}
      rows={2}
      value={value}
      onChange={(e) => onChange(e.target.value)}
      placeholder={placeholder}
      className="mt-1 block w-full resize-none overflow-hidden bg-transparent text-[12.5px] leading-[18.5px] text-[var(--color-heading)] outline-none placeholder:text-[var(--color-faint)]"
    />
  );
}

/** Edit and save a step's prompt inline right inside the Flow inspector sidebar. */
function InlinePromptEditor({
  promptKey,
  prompt,
  onSaved,
}: {
  promptKey: WorkflowStep;
  prompt: WorkflowPrompt | null;
  onSaved: (key: WorkflowStep, updated: WorkflowPrompt) => void;
}) {
  const [body, setBody] = useState(prompt?.body ?? "");
  const [note, setNote] = useState("");
  const [pending, startTransition] = useTransition();
  const dirty = body.trim() !== (prompt?.body ?? "").trim();

  const handleSavePrompt = () => {
    setNote("");
    startTransition(async () => {
      const res = await saveWorkflowPrompt(promptKey, body);
      if (!res.ok) {
        setNote(res.error ?? "Couldn't save prompt.");
        return;
      }
      const nextVersion = res.version ?? (prompt?.version ?? 0) + 1;
      onSaved(promptKey, {
        version: nextVersion,
        body: body.trim(),
        at: new Date().toISOString(),
        by: "You",
      });
      setNote(`Saved v${nextVersion}`);
    });
  };

  return (
    <div className="space-y-1.5">
      <Textarea
        aria-label={`${WORKFLOW_PROMPT_NAMES[promptKey]} prompt`}
        value={body}
        onChange={(e) => setBody(e.target.value)}
        rows={6}
        placeholder="Instructions for AI..."
        className="text-[12.5px] leading-[19px]"
      />
      <div className="flex items-center justify-between gap-2 text-[11.5px]">
        <span className="truncate text-[var(--color-muted)]">
          {note || (prompt ? `v${prompt.version} · ${fmtRelativeTime(prompt.at)}` : "Not saved yet")}
        </span>
        {dirty ? (
          <div className="flex shrink-0 items-center gap-2">
            <button
              type="button"
              disabled={pending}
              onClick={() => setBody(prompt?.body ?? "")}
              className="text-[var(--color-muted)] hover:text-[var(--color-heading)]"
            >
              Undo
            </button>
            <Button size="sm" variant="primary" disabled={!body.trim() || pending} onClick={handleSavePrompt}>
              {pending ? <Spinner className="h-3 w-3" /> : null}
              Save prompt
            </Button>
          </div>
        ) : null}
      </div>
    </div>
  );
}
