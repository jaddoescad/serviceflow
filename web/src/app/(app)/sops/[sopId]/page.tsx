import { notFound } from "next/navigation";
import { requireMember } from "@/lib/auth";
import { getSop } from "@/lib/actions/sops";
import { DocumentEditor } from "@/components/document-editor";

export default async function SopEditorPage({
  params,
}: {
  params: Promise<{ sopId: string }>;
}) {
  const { sopId } = await params;
  const [sop, profile] = await Promise.all([getSop(sopId), requireMember()]);
  if (!sop) notFound();
  return (
    <DocumentEditor
      document={sop}
      kind="sop"
      canEdit={["admin", "manager"].includes(profile.role)}
    />
  );
}
