"use client";

import { useRouter } from "next/navigation";
import { useState, useTransition } from "react";
import { deleteWorkflowLabel, saveWorkflowLabel } from "@/lib/actions/workflows";
import type { WorkflowLabelDef } from "@/lib/workflow-types";
import { Button, Field, Input, Select, Tag, Textarea, type TagTone } from "./ui";

const COLORS: TagTone[] = ["gray", "blue", "green", "yellow", "orange", "red", "purple"];

/**
 * Appointment workflows › Labels: what each label means and when it goes on
 * a card. Rules set some; Asmaa sets the others, going by their "when" line,
 * so a label added here is one she starts using on her next read.
 */
export function WorkflowLabels({ labels }: { labels: WorkflowLabelDef[] }) {
  const groups: { title: string; sub: string; items: WorkflowLabelDef[] }[] = [
    {
      title: "Set by Asmaa",
      sub: "She reads these \"when\" lines on every read and adds or removes them. Add your own and she starts using them.",
      items: labels.filter((label) => label.setBy === "asmaa"),
    },
    {
      title: "Set by the rules",
      sub: "No AI: these go on and come off as things happen.",
      items: labels.filter((label) => label.setBy === "rule" && !label.key.startsWith("closed_")),
    },
    {
      title: "Why it's closed",
      sub: "One goes on every closed card.",
      items: labels.filter((label) => label.key.startsWith("closed_")),
    },
  ];
  return (
    <div className="mx-auto flex max-w-3xl flex-col gap-8">
      {groups.map((group) => (
        <section key={group.title}>
          <h2 className="text-[15px] font-semibold text-[var(--color-heading)]">{group.title}</h2>
          <p className="mb-3 text-[13px] text-[var(--color-muted)]">{group.sub}</p>
          <ul className="divide-y divide-[var(--color-border)] rounded-[var(--radius)] border border-[var(--color-border)] bg-[var(--color-surface)]">
            {group.items.map((label) => (
              <LabelRow key={label.key} label={label} />
            ))}
          </ul>
          {group.title === "Set by Asmaa" ? <NewLabel /> : null}
        </section>
      ))}
    </div>
  );
}

function LabelRow({ label }: { label: WorkflowLabelDef }) {
  const router = useRouter();
  const [editing, setEditing] = useState(false);
  const [name, setName] = useState(label.name);
  const [color, setColor] = useState<TagTone>(label.color);
  const [when, setWhen] = useState(label.when);
  const [error, setError] = useState("");
  const [pending, startTransition] = useTransition();

  if (!editing) {
    return (
      <li className="flex items-start gap-3 px-4 py-3">
        <span className="w-40 shrink-0 pt-0.5">
          <Tag tone={label.color}>{label.name}</Tag>
        </span>
        <p className="min-w-0 flex-1 text-[13px] leading-5 text-[var(--color-text)]">{label.when || <span className="text-[var(--color-faint)]">No description</span>}</p>
        <Button type="button" variant="ghost" size="sm" onClick={() => setEditing(true)}>
          Edit
        </Button>
      </li>
    );
  }
  return (
    <li className="flex flex-col gap-3 px-4 py-3">
      <div className="grid gap-3 sm:grid-cols-[1fr_160px]">
        <Field label="Name">
          <Input value={name} maxLength={40} onChange={(event) => setName(event.target.value)} />
        </Field>
        <Field label="Colour">
          <Select value={color} onChange={(event) => setColor(event.target.value as TagTone)}>
            {COLORS.map((option) => (
              <option key={option} value={option}>
                {option[0].toUpperCase() + option.slice(1)}
              </option>
            ))}
          </Select>
        </Field>
      </div>
      <Field label={label.setBy === "asmaa" ? "When Asmaa uses it" : "What it means"}>
        <Textarea value={when} maxLength={300} rows={2} onChange={(event) => setWhen(event.target.value)} />
      </Field>
      {error ? <p className="text-[13px] text-[var(--color-bad)]">{error}</p> : null}
      <div className="flex items-center gap-2">
        {!label.builtin ? (
          <Button
            type="button"
            variant="danger"
            size="sm"
            disabled={pending}
            onClick={() => {
              if (!window.confirm(`Delete "${label.name}"? It comes off every card.`)) return;
              startTransition(async () => {
                const result = await deleteWorkflowLabel(label.key);
                if (!result.ok) setError(result.error ?? "Couldn't delete it.");
                else router.refresh();
              });
            }}
          >
            Delete
          </Button>
        ) : null}
        <span className="flex-1" />
        <Button type="button" variant="ghost" size="sm" onClick={() => setEditing(false)}>
          Cancel
        </Button>
        <Button
          type="button"
          size="sm"
          disabled={pending || !name.trim()}
          onClick={() =>
            startTransition(async () => {
              const result = await saveWorkflowLabel(label.key, name, color, when);
              if (!result.ok) setError(result.error ?? "Couldn't save.");
              else {
                setEditing(false);
                router.refresh();
              }
            })
          }
        >
          Save
        </Button>
      </div>
    </li>
  );
}

function NewLabel() {
  const router = useRouter();
  const [open, setOpen] = useState(false);
  const [name, setName] = useState("");
  const [color, setColor] = useState<TagTone>("blue");
  const [when, setWhen] = useState("");
  const [error, setError] = useState("");
  const [pending, startTransition] = useTransition();
  if (!open) {
    return (
      <Button type="button" variant="secondary" className="mt-3" onClick={() => setOpen(true)}>
        Add a label
      </Button>
    );
  }
  return (
    <div className="mt-3 flex flex-col gap-3 rounded-[var(--radius)] border border-[var(--color-border)] bg-[var(--color-surface)] p-4">
      <div className="grid gap-3 sm:grid-cols-[1fr_160px]">
        <Field label="Name">
          <Input value={name} maxLength={40} placeholder="Wants spring start" onChange={(event) => setName(event.target.value)} />
        </Field>
        <Field label="Colour">
          <Select value={color} onChange={(event) => setColor(event.target.value as TagTone)}>
            {COLORS.map((option) => (
              <option key={option} value={option}>
                {option[0].toUpperCase() + option.slice(1)}
              </option>
            ))}
          </Select>
        </Field>
      </div>
      <Field label="When Asmaa uses it">
        <Textarea value={when} maxLength={300} rows={2} placeholder="They want the work done in the spring, not now." onChange={(event) => setWhen(event.target.value)} />
      </Field>
      {error ? <p className="text-[13px] text-[var(--color-bad)]">{error}</p> : null}
      <div className="flex justify-end gap-2">
        <Button type="button" variant="ghost" size="sm" onClick={() => setOpen(false)}>
          Cancel
        </Button>
        <Button
          type="button"
          size="sm"
          disabled={pending || !name.trim() || !when.trim()}
          onClick={() =>
            startTransition(async () => {
              const result = await saveWorkflowLabel(null, name, color, when);
              if (!result.ok) setError(result.error ?? "Couldn't add it.");
              else {
                setOpen(false);
                setName("");
                setWhen("");
                router.refresh();
              }
            })
          }
        >
          Add label
        </Button>
      </div>
    </div>
  );
}
