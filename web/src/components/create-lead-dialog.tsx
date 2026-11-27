"use client";

import { useState, useTransition } from "react";
import { createWorkflowLead, type WorkflowNewLead } from "@/lib/actions/workflows";
import { AddressInput } from "./address-input";
import { ModalFooter, ProjectModal } from "./project-profile-panel";
import { Button, Field, Input, Textarea } from "./ui";

/** A phone number as its 10 digits: "(555) 555-0142" and "+1 555…" both become 5555550142. */
function digitsOnly(value: string): string {
  const digits = value.replace(/\D/g, "");
  return (digits.length === 11 && digits.startsWith("1") ? digits.slice(1) : digits).slice(0, 10);
}

/** Create lead: a Maybe lead becomes a contact and a deal, filled from what we know. */
export function CreateLeadDialog({
  cardId,
  initial,
  onClose,
  onCreated,
}: {
  cardId: string;
  initial: WorkflowNewLead;
  onClose: () => void;
  onCreated: () => void;
}) {
  const [lead, setLead] = useState({ ...initial, phone: digitsOnly(initial.phone) });
  const [error, setError] = useState("");
  const [pending, startTransition] = useTransition();
  const set = (field: keyof WorkflowNewLead) => (value: string) => setLead((current) => ({ ...current, [field]: value }));
  // Digits only; a number must be 10 digits (or none).
  const phoneOk = !lead.phone || lead.phone.length === 10;
  const ready = Boolean(lead.name.trim() && lead.email.trim() && phoneOk);

  function save() {
    setError("");
    startTransition(async () => {
      const result = await createWorkflowLead(cardId, lead);
      if (!result.ok) setError(result.error ?? "Could not create the lead.");
      else onCreated();
    });
  }

  return (
    <ProjectModal title="Create lead" subtitle="Moves to Warm leads with a new deal." narrow onClose={() => !pending && onClose()}>
      <form
        onSubmit={(event) => {
          event.preventDefault();
          if (ready) save();
        }}
      >
        <div className="space-y-3 p-5">
          <Field label="Name">
            <Input required maxLength={160} value={lead.name} onChange={(event) => set("name")(event.target.value)} />
          </Field>
          <div className="grid gap-3 sm:grid-cols-2">
            <Field label="Email">
              <Input type="email" required maxLength={200} value={lead.email} onChange={(event) => set("email")(event.target.value)} />
            </Field>
            <Field label="Phone">
              <Input
                type="tel"
                inputMode="numeric"
                placeholder="5555550100"
                value={lead.phone}
                onChange={(event) => set("phone")(digitsOnly(event.target.value))}
              />
            </Field>
          </div>
          <Field label="Address">
            <AddressInput maxLength={300} value={lead.address} onChange={set("address")} />
          </Field>
          <Field label="What they want">
            <Textarea rows={3} maxLength={4000} value={lead.request} onChange={(event) => set("request")(event.target.value)} />
          </Field>
          {!phoneOk ? <p className="text-xs text-[var(--tag-red-text)]">A phone number is 10 digits.</p> : null}
          <p className="text-xs text-[var(--color-muted)]">
            If another Maybe lead has this phone or email, it&apos;s the same person: the two join into this lead.
          </p>
          {error ? (
            <p role="alert" className="text-xs text-[var(--tag-red-text)]">
              {error}
            </p>
          ) : null}
        </div>
        <ModalFooter>
          <Button type="button" variant="secondary" disabled={pending} onClick={onClose}>
            Cancel
          </Button>
          <Button type="submit" disabled={pending || !ready}>
            {pending ? "Creating…" : "Create lead"}
          </Button>
        </ModalFooter>
      </form>
    </ProjectModal>
  );
}
