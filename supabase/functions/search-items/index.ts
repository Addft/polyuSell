// supabase/functions/search-items/index.ts
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const NOMIC_KEY   = Deno.env.get("NOMIC_API_KEY")!;
const SUPA_URL    = Deno.env.get("SUPABASE_URL")!;
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

Deno.serve(async (req) => {
  const { query, image_base64 } = await req.json();

  if (!query && !image_base64) {
    return new Response("Provide query or image_base64", { status: 400 });
  }

  let embedding: number[];

  if (query) {
    // ── TEXT QUERY → search_query task type ──[reference:5]
    const res = await fetch(
      "https://api-atlas.nomic.ai/v1/embedding/text",
      {
        method: "POST",
        headers: {
          Authorization: `Bearer ${NOMIC_KEY}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          texts:       [query],
          model:       "nomic-embed-text-v1.5",
          task_type:   "search_query",   // ← critical: queries use search_query
          dimensionality: 768,
        }),
      },
    );
    if (!res.ok) {
      console.error("nomic text", res.status, await res.text());
      return new Response("Embed failed", { status: 502 });
    }
    embedding = (await res.json()).embeddings[0];
  } else {
    // ── IMAGE QUERY → vision embed ──
    const binary = Uint8Array.from(atob(image_base64!), c => c.charCodeAt(0));
    const blob   = new Blob([binary], { type: "image/jpeg" });

    const form = new FormData();
    form.append("model", "nomic-embed-vision-v1.5");
    form.append("images", blob, "query.jpeg");

    const res = await fetch(
      "https://api-atlas.nomic.ai/v1/embedding/image",
      {
        method: "POST",
        headers: { Authorization: `Bearer ${NOMIC_KEY}` },
        body: form,
      },
    );
    if (!res.ok) {
      console.error("nomic image", res.status, await res.text());
      return new Response("Embed failed", { status: 502 });
    }
    embedding = (await res.json()).embeddings[0];
  }

  if (!embedding || embedding.length !== 768) {
    return new Response("Bad embedding", { status: 502 });
  }

  // ── Vector search via RPC ──
  const supabase = createClient(SUPA_URL, SERVICE_KEY);
  const { data, error } = await supabase.rpc("match_items_by_embedding", {
    query_embedding: embedding,
    match_threshold: 0.10,
    match_count:     30,
  });

  if (error) {
    console.error("rpc", error);
    return new Response("Search failed", { status: 500 });
  }

  return Response.json({ results: data });   // [{ item_id, similarity }, ...]
});