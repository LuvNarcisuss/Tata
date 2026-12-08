import { createClient } from "npm:@supabase/supabase-js@2.49.4";
import jpeg from "npm:jpeg-js@0.4.4";

const url = Deno.env.get("SUPABASE_URL")!;
const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
  auth: { persistSession: false, autoRefreshToken: false },
});
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
class Invalid extends Error {}
function field(value: unknown, max: number, required = true): string {
  if (typeof value !== "string" || value.length > max || (required && !value.trim())) throw new Invalid();
  return value;
}
function base64(bytes: Uint8Array): string {
  let text = "";
  for (let p = 0; p < bytes.length; p += 8192) text += String.fromCharCode(...bytes.subarray(p, p + 8192));
  return btoa(text);
}
function image(input: string, size: number) {
  let decoded;
  try {
    const bytes = Uint8Array.from(atob(input), c => c.charCodeAt(0));
    decoded = jpeg.decode(bytes, { useTArray: true, maxResolutionInMP: 5, maxMemoryUsageInMB: 64, tolerantDecoding: false });
  } catch { throw new Invalid(); }
  const scale = Math.min(1, size / Math.max(decoded.width, decoded.height));
  const width = Math.max(1, Math.round(decoded.width * scale));
  const height = Math.max(1, Math.round(decoded.height * scale));
  const data = new Uint8Array(width * height * 4);
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const source = (Math.floor(y / scale) * decoded.width + Math.floor(x / scale)) * 4;
      const dest = (y * width + x) * 4;
      for (let c = 0; c < 4; c++) data[dest + c] = decoded.data[source + c];
    }
  }
  return { preview: base64(jpeg.encode({ width, height, data }, 76).data), decoded };
}
async function payload(request: Request) {
  const reader = request.body?.getReader();
  if (!reader) throw new Invalid();
  const chunks: Uint8Array[] = [];
  let length = 0;
  while (true) {
    const { value, done } = await reader.read();
    if (done) break;
    length += value.length;
    if (length > 8_000_000) { await reader.cancel(); throw new Invalid(); }
    chunks.push(value);
  }
  const bytes = new Uint8Array(length);
  let offset = 0;
  for (const chunk of chunks) { bytes.set(chunk, offset); offset += chunk.length; }
  try { return JSON.parse(new TextDecoder().decode(bytes)); } catch { throw new Invalid(); }
}
async function hash(parts: unknown[]) {
  const bytes = new TextEncoder().encode(JSON.stringify(parts));
  const digest = new Uint8Array(await crypto.subtle.digest("SHA-256", bytes));
  return Array.from(digest, n => n.toString(16).padStart(2, "0")).join("");
}
const reply = (message: string, status: number) => Response.json({ message }, { status });

const categories = ["Painting", "Portraits", "Manga"];
async function removeFolder(bucket: string, folder: string) {
  const storage = admin.storage.from(bucket);
  while (true) {
    const { data, error } = await storage.list(folder, { limit: 100 });
    if (error) throw error;
    if (!data?.length) return;
    const files = [];
    for (const item of data) {
      const path = folder + "/" + item.name;
      if (item.id) files.push(path);
      else await removeFolder(bucket, path);
    }
    if (files.length) {
      const { error } = await storage.remove(files);
      if (error) throw error;
    }
  }
}

async function publishFilm(owner: string, body: Record<string, unknown>) {
  const id = field(body.clientID, 36).toLowerCase();
  if (!uuid.test(id)) throw new Invalid();
  const title = field(body.title, 120);
  const caption = field(body.caption, 500, false);
  const path = owner + "/" + id + ".mp4";
  const { data: file, error } = await admin.storage.from("tata-films").download(path);
  if (error || !file) return reply("Upload the movie first.", 409);
  const header = new Uint8Array(await file.slice(0, 16).arrayBuffer());
  if (String.fromCharCode(...header.slice(4, 8)) !== "ftyp") throw new Invalid();
  const thumbnail = image(field(body.thumbnail, 1900000), 440).preview;
  const row = { id, author: owner, title, caption, object_path: path, thumbnail };
  const result = await admin.from("tata_films").insert(row);
  if (result.error) {
    if (result.error.code !== "23505") throw result.error;
    const { data } = await admin.from("tata_films").select("author,title,caption,object_path").eq("id", id).single();
    if (data?.author !== owner || data.title !== title || data.caption !== caption || data.object_path !== path)
      return reply("This film ID is already in use.", 409);
  }
  return Response.json({ clientID: id, id, status: "published" });
}

Deno.serve(async request => {
  if (request.method !== "POST") return reply("Method unavailable.", 405);
  const token = request.headers.get("Authorization")?.match(/^Bearer (.+)$/i)?.[1];
  if (!token) return reply("Sign in to continue.", 401);
  try {
    const { data: { user }, error: authError } = await admin.auth.getUser(token);
    if (authError || !user) return reply("Sign in to continue.", 401);
    const route = new URL(request.url).pathname.split("/tata-community/").pop();
    if (route === "delete-account") {
      const body = await payload(request);
      if (!user.email || typeof body?.password !== "string" || !body.password) throw new Invalid();
      const verifier = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, { auth: { persistSession: false, autoRefreshToken: false } });
      const { data, error } = await verifier.auth.signInWithPassword({ email: user.email, password: body.password });
      if (error || data.user?.id !== user.id) return reply("Check your password.", 403);
      await removeFolder("tata-artwork", user.id);
      await removeFolder("tata-films", user.id);
      const removed = await admin.auth.admin.deleteUser(user.id);
      if (removed.error) throw removed.error;
      return Response.json({ deleted: true });
    }
    if (route === "films") return await publishFilm(user.id, await payload(request));
    const work = route === "works";
    const thread = route?.match(/^threads\/([^/]+)\/messages$/)?.[1]?.toLowerCase();
    if (!work && (!thread || (thread !== "circle" && (!uuid.test(thread) || thread === user.id)))) {
      return reply("Conversation unavailable.", 404);
    }
    const body = await payload(request);
    if (!body || typeof body.clientID !== "string" || !uuid.test(body.clientID) ||
        request.headers.get("Idempotency-Key")?.toLowerCase() !== body.clientID.toLowerCase()) throw new Invalid();
    const clientID = body.clientID.toLowerCase();
    const table = work ? "tata_works" : "tata_messages";
    let fingerprint: string;
    if (work) {
      if (body.category != null && !categories.includes(body.category)) throw new Invalid();
      fingerprint = await hash([...(body.category != null ? [body.category] : []), field(body.title, 120), field(body.caption, 500, false), field(body.medium, 32), field(body.imageJPEG, 7600000)]);
    } else {
      const a = body.attachment;
      field(body.text, 4000, false);
      if (!body.text.trim() && !a) throw new Invalid();
      fingerprint = await hash([thread, body.text, a ? [field(a.workID, 100), field(a.title, 120), field(a.medium, 32), field(a.imageJPEG, 7600000), ...(a.artist ? [field(a.artist, 64), field(a.caption, 500, false), field(a.category, 32)] : [])] : null]);
    }
    const read = async () => {
      const { data, error } = await admin.from(table).select("id,digest").eq("author", user.id).eq("client_id", clientID).maybeSingle();
      if (error) throw error;
      return data;
    };
    const receipt = (row: { id: string; digest: string }) => row.digest === fingerprint
      ? Response.json({ clientID, id: row.id, status: work ? "published" : "accepted" })
      : reply("This request ID belongs to another revision.", 409);
    const prior = await read();
    if (prior) return receipt(prior);
    const { data: artist, error: artistError } = await admin.from("tata_artists").select("id").eq("id", user.id).maybeSingle();
    if (artistError) throw artistError;
    if (!artist) return reply("Set up your artist profile first.", 409);
    let row: Record<string, unknown> = { author: user.id, client_id: clientID, digest: fingerprint };
    if (work) {
      const { preview, decoded } = image(body.imageJPEG, 440);
      const path = user.id + "/" + clientID + "/" + fingerprint + ".jpg";
      const result = await admin.storage.from("tata-artwork").upload(path, jpeg.encode(decoded, 89).data, {
        contentType: "image/jpeg", upsert: false,
      });
      if (result.error && !/already exists|duplicate/i.test(result.error.message)) throw result.error;
      row = { ...row, title: body.title, caption: body.caption, medium: body.medium, preview, image_path: path, category: body.category ?? "Painting" };
    } else {
      const a = body.attachment;
      let attachment = null;
      if (a) {
        let artist = user.id, caption = a.caption ?? "", category = a.category ?? "Painting";
        let title = a.title, medium = a.medium;
        if (a.workID.startsWith("published-")) {
          const reader = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, {
            global: { headers: { Authorization: "Bearer " + token } },
            auth: { persistSession: false, autoRefreshToken: false },
          });
          const { data: work } = await reader.from("tata_works").select("author,caption,category,title,medium").eq("id", a.workID.slice(10)).maybeSingle();
          if (!work) return reply("Artwork unavailable.", 404);
          artist = work.author; caption = work.caption; category = work.category; title = work.title; medium = work.medium;
        } else {
          const credits: Record<string, string> = { "the-long-way": "jun", pinewater: "theo", "lemon-check": "nora", "red-collar": "alma", "poppy-study": "nora", "red-chair": "nora", "studio-light": "jun" };
          artist = credits[a.workID] ?? user.id;
        }
        attachment = { workID: a.workID, title, medium, artist, caption, category, imageJPEG: image(a.imageJPEG, 900).preview };
      }
      row = { ...row, recipient: thread === "circle" ? null : thread, body: body.text, attachment };
    }
    const result = await admin.from(table).insert(row).select("id,digest").single();
    if (!result.error) return receipt(result.data);
    if (!work && result.error.code === "PT403") {
      return Response.json({ code: "mutual_follow_required" }, { status: 403 });
    }
    if (result.error.code === "23505") {
      const concurrent = await read();
      if (concurrent) return receipt(concurrent);
    }
    if (result.error.code === "23503") return reply("The artist is unavailable.", 404);
    throw result.error;
  } catch (error) {
    return error instanceof Invalid ? reply("Check the text and JPEG attachment.", 400) : reply("The request could not be completed.", 503);
  }
});
