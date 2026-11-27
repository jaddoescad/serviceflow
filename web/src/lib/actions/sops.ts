"use server";

import { revalidatePath } from "next/cache";
import { requireMember, requireStaff } from "@/lib/auth";
import { createClient } from "@/lib/supabase/server";
import type { DocumentTemplate } from "@/lib/project-document-types";
import { sanitizeRichText } from "@/lib/rich-text";
import type { ActionResult } from "./project-documents";

export type SopSummary = {
  id: string;
  name: string;
  updatedAt: string;
};

export async function getSops(): Promise<SopSummary[]> {
  await requireMember();
  const supabase = await createClient();
  const { data, error } = await supabase
    .from("sops")
    .select("id,name,updated_at")
    .order("updated_at", { ascending: false });
  if (error) throw new Error(`sops: ${error.message}`);
  return (data ?? []).map((row) => ({
    id: row.id,
    name: row.name,
    updatedAt: row.updated_at,
  }));
}

export async function getSop(sopId: string): Promise<DocumentTemplate | null> {
  await requireMember();
  const supabase = await createClient();
  const { data, error } = await supabase
    .from("sops")
    .select("id,name,body_html,updated_at")
    .eq("id", sopId)
    .maybeSingle();
  if (error) throw new Error(`sop: ${error.message}`);
  if (!data) return null;
  return {
    id: data.id,
    name: data.name,
    bodyHtml: sanitizeRichText(data.body_html),
    updatedAt: data.updated_at,
  };
}

/** Create an empty SOP and return its id so the editor can open it. */
export async function createSop(): Promise<ActionResult & { sopId?: string }> {
  await requireStaff();
  const supabase = await createClient();
  const { data, error } = await supabase
    .from("sops")
    .insert({ name: "Untitled SOP" })
    .select("id")
    .single();
  if (error) return { ok: false, error: error.message };
  revalidatePath("/sops");
  return { ok: true, sopId: data.id };
}

/** Save an SOP's body unless someone else saved since `expectedUpdatedAt`. */
export async function saveSop(input: {
  sopId: string;
  bodyHtml: string;
  expectedUpdatedAt: string;
}): Promise<ActionResult & { updatedAt?: string; conflict?: boolean }> {
  await requireStaff();
  const bodyHtml = sanitizeRichText(input.bodyHtml);
  if (bodyHtml.length > 1_000_000) return { ok: false, error: "This SOP is too long to save." };
  const supabase = await createClient();
  const { data, error } = await supabase
    .from("sops")
    .update({ body_html: bodyHtml })
    .eq("id", input.sopId)
    .eq("updated_at", input.expectedUpdatedAt)
    .select("updated_at")
    .maybeSingle();
  if (error) return { ok: false, error: error.message };
  if (!data) {
    return {
      ok: false,
      conflict: true,
      error: "Someone else changed this SOP. Reload to see the latest version.",
    };
  }
  revalidatePath("/sops");
  return { ok: true, updatedAt: data.updated_at };
}

export async function renameSop(input: {
  sopId: string;
  name: string;
}): Promise<ActionResult & { updatedAt?: string }> {
  const name = input.name.trim();
  if (!name || name.length > 200) return { ok: false, error: "Enter an SOP title." };
  await requireStaff();
  const supabase = await createClient();
  const { data, error } = await supabase
    .from("sops")
    .update({ name })
    .eq("id", input.sopId)
    .select("updated_at")
    .maybeSingle();
  if (error) return { ok: false, error: error.message };
  if (!data) return { ok: false, error: "SOP not found." };
  revalidatePath("/sops");
  return { ok: true, updatedAt: data.updated_at };
}

export async function deleteSop(sopId: string): Promise<ActionResult> {
  await requireStaff();
  const supabase = await createClient();
  const { data, error } = await supabase
    .from("sops")
    .delete()
    .eq("id", sopId)
    .select("id")
    .maybeSingle();
  if (error) return { ok: false, error: error.message };
  if (!data) return { ok: false, error: "SOP not found." };
  revalidatePath("/sops");
  return { ok: true };
}
