import { createClient } from "npm:@supabase/supabase-js@2.49.4";

const url = Deno.env.get("SUPABASE_URL")!;
const serverKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const admin = createClient(url, serverKey, { auth: { persistSession: false, autoRefreshToken: false } });
const encoder = new TextEncoder();
const hashKey = crypto.subtle.importKey("raw", encoder.encode(serverKey), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
async function bucket(value: string) {
  const bytes = new Uint8Array(await crypto.subtle.sign("HMAC", await hashKey, encoder.encode(value)));
  return Array.from(bytes, b => b.toString(16).padStart(2, "0")).join("");
}

function reply(status: number, body: Record<string, unknown>) {
  return Response.json(body, { status, headers: { "Cache-Control": "no-store" } });
}

async function bodyOf(request: Request) {
  const reader = request.body?.getReader();
  if (!reader) return null;
  const bytes = new Uint8Array(4096);
  let length = 0;
  while (true) {
    const { done, value } = await reader.read();
    if (done) break;
    if (length + value.length > bytes.length) { await reader.cancel(); return null; }
    bytes.set(value, length);
    length += value.length;
  }
  try { return JSON.parse(new TextDecoder().decode(bytes.subarray(0, length))); } catch { return null; }
}

Deno.serve(async request => {
  if (request.method !== "POST") return reply(405, { code: "method_unavailable" });
  try {
    const body = await bodyOf(request);
    const email = typeof body?.email === "string" ? body.email.trim().toLowerCase() : "";
    if (email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return reply(400, { code: "invalid_email" });
    const creating = body.action === "register";
    if (!creating && body.action !== "prepare") return reply(400, { code: "invalid_request" });
    if (creating) {
      if (typeof body.ticket !== "string" || !/^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/i.test(body.ticket)) {
        return reply(400, { code: "expired" });
      }
      if (typeof body.password !== "string" || body.password.length < 6 || encoder.encode(body.password).length > 72) {
        return reply(422, { code: "invalid_password" });
      }
    }
    const network = request.headers.get("cf-connecting-ip") || request.headers.get("x-forwarded-for")?.split(",").pop()?.trim() || "shared";
    const { data, error } = await admin.rpc("tata_registration_gate", {
      p_email: email, p_address_key: await bucket("email/" + email), p_network_key: await bucket("net/" + network),
      p_ticket: creating ? body.ticket : null,
    });
    if (error) return reply(503, { code: "unavailable" });
    if (data.status === "limited") return reply(429, { code: "limited" });
    if (data.status === "expired") return reply(409, { code: "expired" });
    if (data.status === "existing") return reply(409, { code: creating ? "already_registered" : "invalid_login" });
    if (!creating && data.status === "offer") return reply(200, { ticket: data.ticket });
    if (!creating || data.status !== "permitted") return reply(503, { code: "unavailable" });

    const settings = await fetch(url + "/auth/v1/settings", { headers: { apikey: Deno.env.get("SUPABASE_ANON_KEY")! } });
    if (!settings.ok) return reply(503, { code: "unavailable" });
    const config = await settings.json();
    if (config.disable_signup !== false || config.external?.email !== true) return reply(403, { code: "signup_closed" });
    // Provision a new password login only. Never confirm or change an existing account.
    const result = await admin.auth.admin.createUser({ email, password: body.password, email_confirm: true });
    if (result.error) {
      if (["email_exists", "user_already_exists"].includes(result.error.code ?? "")) return reply(409, { code: "already_registered" });
      if (result.error.status === 422 || result.error.status === 400) return reply(422, { code: "registration_rejected" });
      return reply(503, { code: "unavailable" });
    }
    if (!result.data.user?.id) return reply(503, { code: "unavailable" });
    return reply(201, { id: result.data.user.id });
  } catch {
    return reply(503, { code: "unavailable" });
  }
});
