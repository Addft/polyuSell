// supabase/functions/embed-photo/index.ts
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const NOMIC_KEY   = Deno.env.get("NOMIC_API_KEY")!;
const SUPA_URL    = Deno.env.get("SUPABASE_URL")!;
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

Deno.serve(async (req) => {
  try {
    // 1) Parse the Database Webhook payload (Supabase sends application/json)
    const payload = await req.json();
    const record = payload.record;

    if (!record?.id || !record?.storage_path || !record?.item_id) {
      console.error("Bad webhook payload", payload);
      return new Response("Bad webhook payload", { status: 400 });
    }

    const supabase = createClient(SUPA_URL, SERVICE_KEY);

    // 2) Download the image from Storage
    const { data: file, error: dlErr } = await supabase
      .storage.from("item-photos").download(record.storage_path);

    if (dlErr || !file) {
      console.error("Download failed", dlErr);
      return new Response("Download failed", { status: 500 });
    }

    // 3) Rebuild the Blob for multipart/form-data
    const arrayBuffer = await file.arrayBuffer();
    const blob = new Blob([arrayBuffer], { type: "image/jpeg" });

    const form = new FormData();
    form.append("model", "nomic-embed-vision-v1.5");
    form.append("images", blob, "photo.jpeg");

    // 4) Call Nomic
    const nomicRes = await fetch("https://api-atlas.nomic.ai/v1/embedding/image", {
      method: "POST",
      headers: { Authorization: `Bearer ${NOMIC_KEY}` }, // ONLY Authorization
      body: form,
    });

    if (!nomicRes.ok) {
      const errBody = await nomicRes.text();
      console.error("Nomic error", nomicRes.status, errBody);
      return new Response(`Nomic embed failed: ${errBody}`, { status: 502 });
    }

    const json = await nomicRes.json();
    const embedding: number[] = json.embeddings?.[0];

    if (!embedding || embedding.length !== 768) {
      console.error("Unexpected embedding dimension", embedding?.length);
      return new Response("Bad embedding", { status: 502 });
    }

    // 5) Write to DB
    const { error: upErr } = await supabase
      .from("item_photo_embeddings")
      .upsert({
        photo_id: record.id,
        item_id: record.item_id,
        embedding: embedding,
        model: "nomic-embed-vision-v1.5",
      }, { onConflict: "photo_id" });

    if (upErr) {
      console.error("Upsert failed", upErr);
      return new Response("DB write failed", { status: 500 });
    }

    console.log("Successfully embedded", record.id);
    return Response.json({ ok: true });

  } catch (err) {
    console.error("Uncaught error:", err);
    return new Response("Internal Server Error", { status: 500 });
  }
});