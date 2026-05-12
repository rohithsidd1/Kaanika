// POST /ai-summarize
// Body: { entity_type: 'project'|'breakdown'|'task'|..., entity_id: string }
// Pulls the entity + related data, asks Groq to summarize, returns text.

import { handleOptions, json } from "../_shared/cors.ts";
import { groqChat, ChatMessage } from "../_shared/groq.ts";
import { adminClient } from "../_shared/supabase.ts";

async function gatherContext(
  supa: ReturnType<typeof adminClient>,
  entityType: string,
  entityId: string
): Promise<string> {
  if (entityType === "project") {
    const { data: project } = await supa
      .from("projects")
      .select("*")
      .eq("id", entityId)
      .single();
    const { data: tasks } = await supa
      .from("tasks")
      .select("title, status, priority, due_date")
      .eq("project_id", entityId)
      .limit(50);
    const { data: breakdowns } = await supa
      .from("breakdowns")
      .select("id, name")
      .eq("project_id", entityId);
    let breakdownText = "";
    for (const b of breakdowns ?? []) {
      const { data: nodes } = await supa
        .from("breakdown_nodes")
        .select("name, value, formula, parent_id")
        .eq("breakdown_id", b.id);
      breakdownText += `\nBreakdown "${b.name}": ${JSON.stringify(nodes)}`;
    }
    return [
      `Project: ${JSON.stringify(project)}`,
      `Tasks: ${JSON.stringify(tasks)}`,
      `Breakdowns: ${breakdownText}`,
    ].join("\n\n");
  }

  if (entityType === "breakdown") {
    const { data: bd } = await supa
      .from("breakdowns")
      .select("*")
      .eq("id", entityId)
      .single();
    const { data: nodes } = await supa
      .from("breakdown_nodes")
      .select("*")
      .eq("breakdown_id", entityId);
    return `Breakdown: ${JSON.stringify(bd)}\nNodes: ${JSON.stringify(nodes)}`;
  }

  // Fallback — fetch raw row
  const { data } = await supa.from(`${entityType}s`).select("*").eq("id", entityId).single();
  return JSON.stringify(data);
}

Deno.serve(async (req) => {
  const opt = handleOptions(req);
  if (opt) return opt;

  try {
    const { entity_type, entity_id } = await req.json();
    if (!entity_type || !entity_id) {
      return json({ error: "entity_type and entity_id required" }, 400);
    }

    const supa = adminClient();
    const context = await gatherContext(supa, entity_type, entity_id);

    const messages: ChatMessage[] = [
      {
        role: "system",
        content:
          "You summarize business records concisely for a 4-person team. Use short bullet points. Highlight money figures in ₹. Surface risks, deadlines, and what's blocking. Max 200 words.",
      },
      { role: "user", content: `Summarize this ${entity_type}:\n\n${context}` },
    ];

    const summary = await groqChat(messages, { temperature: 0.3, max_tokens: 600 });
    return json({ summary });
  } catch (err) {
    console.error(err);
    return json({ error: String(err) }, 500);
  }
});
