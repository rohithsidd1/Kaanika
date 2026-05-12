// POST /ai-search
// Body: { query: string, entity_type?: string, limit?: number }
// Embeds query (Gemini) → pgvector cosine search → optional Groq rerank.

import { handleOptions, json } from "../_shared/cors.ts";
import { geminiEmbed } from "../_shared/gemini.ts";
import { adminClient } from "../_shared/supabase.ts";

Deno.serve(async (req) => {
  const opt = handleOptions(req);
  if (opt) return opt;

  try {
    const { query, entity_type, limit = 10 } = await req.json();
    if (!query) return json({ error: "query is required" }, 400);

    const embedding = await geminiEmbed(query);
    const supa = adminClient();

    const { data, error } = await supa.rpc("match_embeddings", {
      query_embedding: embedding,
      match_count: limit,
      filter_entity_type: entity_type ?? null,
    });
    if (error) throw error;

    return json({ results: data ?? [] });
  } catch (err) {
    console.error(err);
    return json({ error: String(err) }, 500);
  }
});
