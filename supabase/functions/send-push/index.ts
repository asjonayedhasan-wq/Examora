// Examelia gm: FCM push sender (Supabase Edge Function).
// Notification row বসলেই DB trigger এই function ডাকে
// {id} দিয়ে; function নিজে service-role দিয়ে row পড়ে
// শুধু ওই notification-এর মালিকের (user_id) token-এই
// push পাঠায় — অন্য কারো কাছে যাওয়ার পথ নেই।
//
// Setup (একবার): Supabase Dashboard → Edge Functions →
// send-push নামে এই code deploy, Verify JWT OFF, আর
// Secret-এ FCM_SERVICE_ACCOUNT = Firebase service account
// JSON (পুরোটা)। SUPABASE_URL / SUPABASE_SERVICE_ROLE_KEY
// Supabase নিজেই দেয়।

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";

function b64url(data: Uint8Array | string): string {
  const bytes = typeof data === "string"
    ? new TextEncoder().encode(data)
    : data;
  let bin = "";
  for (const b of bytes) bin += String.fromCharCode(b);
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

async function fcmAccessToken(sa: {
  client_email: string;
  private_key: string;
}): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claim = b64url(JSON.stringify({
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  }));
  const pem = sa.private_key
    .replace(/-----BEGIN PRIVATE KEY-----/, "")
    .replace(/-----END PRIVATE KEY-----/, "")
    .replace(/\s/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey(
    "pkcs8",
    der,
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sig = new Uint8Array(
    await crypto.subtle.sign(
      "RSASSA-PKCS1-v1_5",
      key,
      new TextEncoder().encode(`${header}.${claim}`),
    ),
  );
  const jwt = `${header}.${claim}.${b64url(sig)}`;
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: jwt,
    }),
  });
  const json = await res.json();
  if (!json.access_token) throw new Error("oauth failed");
  return json.access_token as string;
}

async function rest(path: string, init: RequestInit = {}): Promise<Response> {
  return fetch(`${SUPABASE_URL}/rest/v1/${path}`, {
    ...init,
    headers: {
      apikey: SERVICE_KEY,
      Authorization: `Bearer ${SERVICE_KEY}`,
      "Content-Type": "application/json",
      ...(init.headers ?? {}),
    },
  });
}

function headBody(n: Record<string, string>): [string, string] {
  const name = (n.student_name ?? "").trim();
  const title = (n.title ?? "").trim();
  const body = (n.body ?? "").trim();
  switch (n.kind) {
    case "live_started":
      return [`${name} পরীক্ষা শুরু করেছে`, title];
    case "live_submitted":
      return [`${name} পরীক্ষা শেষ করেছে`, title];
    case "author_message":
      return [title || "Examelia থেকে বার্তা", body];
    case "formula_download_request":
      return [`${name} সূত্র download-এর অনুমতি চেয়েছে`, title];
    case "formula_download_approved":
      return ["সূত্র download-এর অনুমতি পেয়েছো", body];
    case "formula_download_rejected":
      return ["সূত্র download-এর অনুমতি দেওয়া হয়নি", body];
    case "premium_granted":
      return ["Premium চালু হয়েছে", body];
    case "premium_revoked":
      return ["Premium বন্ধ হয়েছে", body];
    default:
      return [title || "নতুন notification", body];
  }
}

Deno.serve(async (req: Request) => {
  try {
    const { id } = await req.json().catch(() => ({ id: "" }));
    if (!id) return new Response("no id", { status: 400 });

    const nRes = await rest(
      `examelia_notifications?id=eq.${encodeURIComponent(id)}&select=*`,
    );
    const rows = await nRes.json();
    const n = Array.isArray(rows) ? rows[0] : null;
    if (!n) return new Response("not found", { status: 404 });

    const tRes = await rest(
      `examelia_push_tokens?user_id=eq.${n.user_id}&select=token,sound_enabled`,
    );
    const tokens = await tRes.json();
    if (!Array.isArray(tokens) || tokens.length === 0) {
      return new Response("no tokens", { status: 200 });
    }

    const saRaw = Deno.env.get("FCM_SERVICE_ACCOUNT") ?? "";
    if (!saRaw) return new Response("no fcm secret", { status: 200 });
    const sa = JSON.parse(saRaw);
    const access = await fcmAccessToken(sa);
    const [head, body] = headBody(n);

    let sent = 0;
    for (const t of tokens) {
      const sound = t.sound_enabled !== false;
      const msg = {
        message: {
          token: t.token,
          notification: { title: head, body },
          data: {
            kind: String(n.kind ?? ""),
            exam_code: String(n.exam_code ?? ""),
            student_id: String(n.student_id ?? ""),
            student_name: String(n.student_name ?? ""),
            notification_id: String(n.id ?? ""),
          },
          android: {
            priority: "high",
            notification: {
              channel_id: sound
                ? "examelia_notifications"
                : "examelia_notifications_silent",
              ...(sound ? { sound: "default" } : {}),
              click_action: "FLUTTER_NOTIFICATION_CLICK",
            },
          },
        },
      };
      const r = await fetch(
        `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`,
        {
          method: "POST",
          headers: {
            Authorization: `Bearer ${access}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify(msg),
        },
      );
      if (r.ok) {
        sent++;
      } else {
        const err = await r.text();
        // মরা token মুছে ফেলা — পরেরবার আর চেষ্টা নয়।
        if (err.includes("UNREGISTERED") || err.includes("INVALID_ARGUMENT")) {
          await rest(
            `examelia_push_tokens?token=eq.${encodeURIComponent(t.token)}`,
            { method: "DELETE" },
          );
        }
      }
    }
    return new Response(JSON.stringify({ sent }), {
      headers: { "Content-Type": "application/json" },
    });
  } catch (e) {
    return new Response(`error: ${e}`, { status: 500 });
  }
});
