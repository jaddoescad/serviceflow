type AccountActor = { id: string; role: string; orgId: string };
import {
  createClient,
  type SupabaseClient,
} from "https://esm.sh/@supabase/supabase-js@2.45.4";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS")
    return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  const url = Deno.env.get("SUPABASE_URL") || "";
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") || "";
  if (!url || !key)
    return json({ error: "Missing Supabase service environment" }, 500);
  const supabase = createClient(url, key, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  try {
    const body = await req.json().catch(() => ({}));
    const actor = await authorize(req, supabase, optional(body.orgId));
    const action = String(body.action || "");
    if (action === "createEmployee")
      return json(await createEmployee(supabase, body, actor));
    if (action === "setRole") return json(await setRole(supabase, body, actor));
    if (action === "setActive")
      return json(await setActive(supabase, body, actor));
    return json({ error: `Unsupported action: ${action}` }, 400);
  } catch (error) {
    const value = error as Error & { status?: number };
    return json(
      { error: value.message || "Employee request failed" },
      value.status || 500,
    );
  }
});

async function authorize(req: Request, supabase: SupabaseClient, requestedOrg: string | null): Promise<AccountActor> {
  const token = (req.headers.get("Authorization") || "").replace(/^Bearer\s+/i, "").trim();
  if (!token) throw httpError("Missing manager authorization", 401);
  const { data, error } = await supabase.auth.getUser(token);
  if (error || !data.user) throw httpError("Invalid manager authorization", 401);
  let query = supabase.from("org_members").select("org_id,role")
    .eq("user_id", data.user.id).eq("is_active", true).order("created_at").order("org_id");
  if (requestedOrg) query = query.eq("org_id", requestedOrg);
  const { data: memberships, error: membershipError } = await query.limit(1);
  if (membershipError) throw httpError("Could not verify company access", 500);
  const member = memberships?.[0];
  if (!member || !["owner", "admin", "manager"].includes(member.role))
    throw httpError("Company manager access required", 403);
  return { id: data.user.id, orgId: member.org_id, role: member.role === "owner" ? "admin" : member.role };
}

async function createEmployee(
  supabase: SupabaseClient,
  body: Record<string, unknown>,
  actor: AccountActor,
) {
  if (!actor.orgId) throw httpError("Company context is required", 403);
  const email = required(body.email, "email").toLowerCase();
  const fullName = required(body.fullName ?? body.full_name, "fullName");
  const role = roleValue(body.role);
  if (role === "admin" && actor.role !== "admin")
    throw httpError("Only admins can create admins", 403);
  const suppliedPassword = optional(body.password);
  const password = suppliedPassword || generateTemporaryPassword();
  const { data: authData, error: authError } =
    await supabase.auth.admin.createUser({
      email,
      password,
      email_confirm: true,
      user_metadata: { full_name: fullName },
    });
  if (authError || !authData.user)
    throw httpError(authError?.message || "User creation failed", 400);
  const { data: employee, error } = await supabase
    .from("employees")
    .upsert(
      {
        id: authData.user.id,
        email,
        full_name: fullName,
        role,
        is_active: true,
        updated_at: new Date().toISOString(),
      },
      { onConflict: "id" },
    )
    .select("id,email,full_name,role,is_active")
    .single();
  if (error) {
    await supabase.auth.admin.deleteUser(authData.user.id).catch(() => {});
    throw httpError(error.message, 500);
  }
  const { error: membershipError } = await supabase.from("org_members").insert({
    org_id: actor.orgId, user_id: employee.id, role: role === "painter" ? "crew" : role, is_active: true,
  });
  if (membershipError) {
    await supabase.auth.admin.deleteUser(authData.user.id).catch(() => {});
    throw httpError(membershipError.message, 500);
  }
  if (role === "painter") {
    const { error: payRateError } = await supabase
      .from("employee_pay_rates")
      .insert({
        employee_id: employee.id,
        org_id: actor.orgId,
        hourly_rate_cents: 3000,
        effective_from: authData.user.created_at.slice(0, 10),
      });
    if (payRateError) {
      await supabase.auth.admin.deleteUser(authData.user.id).catch(() => {});
      throw httpError(payRateError.message, 500);
    }
  }
  return {
    employee: { ...employee, user_id: employee.id },
    temporaryPassword: suppliedPassword ? null : password,
  };
}

async function setRole(
  supabase: SupabaseClient,
  body: Record<string, unknown>,
  actor: AccountActor,
) {
  const id = required(body.userId ?? body.user_id, "userId");
  const role = roleValue(body.role);
  return changeAccount(supabase, actor.id, id, { requested_role: role });
}

async function setActive(
  supabase: SupabaseClient,
  body: Record<string, unknown>,
  actor: AccountActor,
) {
  const id = required(body.userId ?? body.user_id, "userId");
  const isActive = body.isActive ?? body.is_active;
  if (typeof isActive !== "boolean")
    throw httpError("Invalid account status", 400);
  return changeAccount(supabase, actor.id, id, { requested_active: isActive });
}

async function changeAccount(
  supabase: SupabaseClient,
  actor: string,
  target: string,
  change: { requested_role?: string; requested_active?: boolean },
) {
  const { data, error } = await supabase.rpc("manage_team_account", {
    requested_actor: actor,
    requested_user: target,
    ...change,
  });
  if (error)
    throw httpError(
      error.message,
      error.code === "42501" ? 403 : error.code === "P0002" ? 404 : 400,
    );
  return { employee: data };
}

function generateTemporaryPassword() {
  const words = [
    "Amber", "Apple", "Aspen", "Badge", "Baker", "Birch", "Bloom", "Brook",
    "Brush", "Cabin", "Cedar", "Chalk", "Cider", "Cliff", "Cloud", "Clover",
    "Coast", "Coral", "Craft", "Creek", "Crest", "Crown", "Daisy", "Delta",
    "Dune", "Eagle", "Ember", "Fern", "Field", "Finch", "Flame", "Flint",
    "Flora", "Frost", "Grove", "Haven", "Hazel", "Heron", "Honey", "Ivory",
    "Larch", "Lemon", "Linen", "Maple", "Marsh", "Meadow", "Mint", "Moss",
    "North", "Ochre", "Olive", "Otter", "Pebble", "Pine", "Plum", "Porch",
    "Quail", "Quartz", "Ridge", "River", "Robin", "Sage", "Slate", "Spruce",
    "Stone", "Storm", "Sunny", "Swift", "Thorn", "Timber", "Trail", "Tulip",
    "Vale", "Walnut", "Willow", "Wren",
  ];
  const bytes = new Uint32Array(3);
  crypto.getRandomValues(bytes);
  const first = words[bytes[0] % words.length];
  const second = words[bytes[1] % words.length];
  const digits = 1000 + (bytes[2] % 9000);
  return `${first}-${second}-${digits}`;
}

function roleValue(value: unknown) {
  const role = String(value || "painter");
  if (!["admin", "manager", "painter"].includes(role))
    throw httpError("Invalid role", 400);
  return role;
}
function required(value: unknown, name: string) {
  const text = optional(value);
  if (!text) throw httpError(`Missing ${name}`, 400);
  return text;
}
function optional(value: unknown) {
  const text = String(value ?? "").trim();
  return text || null;
}
function httpError(message: string, status: number) {
  const error = new Error(message) as Error & { status: number };
  error.status = status;
  return error;
}
function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}
