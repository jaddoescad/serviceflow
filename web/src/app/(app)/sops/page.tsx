import { requireMember } from "@/lib/auth";
import { getSops } from "@/lib/actions/sops";
import { SopsList } from "@/components/sops-list";

export default async function SopsPage() {
  const [sops, profile] = await Promise.all([getSops(), requireMember()]);
  return <SopsList sops={sops} canEdit={["admin", "manager"].includes(profile.role)} />;
}
