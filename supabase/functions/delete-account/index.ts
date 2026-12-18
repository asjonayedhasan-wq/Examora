// Examelia — Delete account Edge Function.
//
// অ্যাপ থেকে login করা ব্যবহারকারী নিজের login (auth) অ্যাকাউন্ট
// মুছতে এটা ডাকে। Service role / secret key শুধু Supabase-এর
// ভিতরেই থাকে (Edge Functions-এ SUPABASE_SERVICE_ROLE_KEY /
// SUPABASE_SECRET_KEY নিজে নিজে পাওয়া যায়) — অ্যাপে, GitHub-এ
// বা chat-এ কখনো এই key বসাতে হয় না।
//
// Deploy: Supabase Dashboard -> Edge Functions -> Deploy a new
// function -> নাম ঠিক delete-account -> এই ফাইলের পুরো লেখা
// paste করে Deploy। "Verify JWT" চালু রাখবে (default)।
//
// নিরাপত্তা: কে ডাকছে সেটা তার নিজের login token (JWT) দিয়ে
// যাচাই হয়, আর শুধু তার নিজের অ্যাকাউন্টই মোছা যায়। Body-তে
// অন্য কারো id পাঠালেও সেটা উপেক্ষা করা হয়।

import { createClient } from "jsr:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: unknown, status: number): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return json({ error: "method not allowed" }, 405);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ??
    Deno.env.get("SUPABASE_SECRET_KEY") ?? "";
  if (!supabaseUrl || !serviceKey) {
    return json({ error: "server not configured" }, 500);
  }

  const authHeader = req.headers.get("Authorization") ?? "";
  if (!authHeader.startsWith("Bearer ")) {
    return json({ error: "not signed in" }, 401);
  }

  // ডাকছে কে — তার নিজের token দিয়ে যাচাই।
  const userClient = createClient(supabaseUrl, anonKey, {
    global: { headers: { Authorization: authHeader } },
  });
  const { data: userData, error: userError } =
    await userClient.auth.getUser();
  const user = userData?.user;
  if (userError || !user) {
    return json({ error: "not signed in" }, 401);
  }

  const admin = createClient(supabaseUrl, serviceKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  // Database-এর তথ্য আবার মুছে নিশ্চিত করা (অ্যাপ আগেই RPC দিয়ে
  // মোছে; এখানে আবার মোছা নিরাপদ, না থাকলে কিছু হয় না)।
  await admin.from("user_sets").delete().eq("user_id", user.id);
  await admin.from("user_marks").delete().eq("user_id", user.id);
  await admin.from("authors").delete().eq("user_id", user.id);
  await admin.from("profiles").delete().eq("id", user.id);

  // Login (auth) অ্যাকাউন্ট মোছা — শুধু service role দিয়েই হয়।
  const { error: deleteError } = await admin.auth.admin.deleteUser(user.id);
  if (deleteError) {
    return json({ error: "could not delete account" }, 500);
  }

  return json({ ok: true }, 200);
});
