// POST /ai-generate-breakdown
// Body: { project_id: string, prompt: string, breakdown_id?: string }
// Calls Groq → returns a hierarchical breakdown tree → inserts nodes.

import { handleOptions, json } from "../_shared/cors.ts";
import { groqJSON, ChatMessage } from "../_shared/groq.ts";
import { adminClient } from "../_shared/supabase.ts";

interface GeneratedNode {
  name: string;
  value?: number;
  formula?: string;
  node_type?: "leaf" | "group" | "formula";
  children?: GeneratedNode[];
}

interface GeneratedBreakdown {
  name: string;
  root_nodes: GeneratedNode[];
}

const SYSTEM_PROMPT = `You design hierarchical project cost & revenue breakdowns for a business operating system.

Given a user prompt, return JSON with this exact shape:
{
  "name": "Breakdown name",
  "root_nodes": [
    {
      "name": "Revenue",
      "node_type": "group",
      "children": [
        {
          "name": "Raw Materials",
          "node_type": "group",
          "children": [
            { "name": "Item A", "value": 50000, "node_type": "leaf" },
            { "name": "Item B", "value": 20000, "node_type": "leaf" }
          ]
        },
        { "name": "Profit", "value": 40000, "node_type": "leaf" }
      ]
    },
    { "name": "Total", "formula": "sum:Revenue", "node_type": "formula" },
    { "name": "Ask Client", "formula": "Total * 1.07", "node_type": "formula" }
  ]
}

Rules:
- "leaf" nodes have a numeric "value"; never "children".
- "group" nodes have "children"; "value" is computed by sum of children.
- "formula" nodes have a "formula" string; the app evaluates it.
- Use Indian Rupee scale (₹) — values are plain numbers, no currency symbol.
- Output STRICT JSON, no commentary.`;

Deno.serve(async (req) => {
  const opt = handleOptions(req);
  if (opt) return opt;

  try {
    const { project_id, prompt, breakdown_id } = await req.json();

    if (!project_id || !prompt) {
      return json({ error: "project_id and prompt are required" }, 400);
    }

    // 1. Ask Groq for the tree structure
    const messages: ChatMessage[] = [
      { role: "system", content: SYSTEM_PROMPT },
      { role: "user", content: prompt },
    ];
    const tree = await groqJSON<GeneratedBreakdown>(messages, { temperature: 0.3 });

    // 2. Create / reuse a breakdown row
    const supa = adminClient();
    let actualBreakdownId = breakdown_id;

    if (!actualBreakdownId) {
      const { data: bd, error: bdErr } = await supa
        .from("breakdowns")
        .insert({ project_id, name: tree.name ?? "Breakdown" })
        .select("id")
        .single();
      if (bdErr) throw bdErr;
      actualBreakdownId = bd.id;
    }

    // 3. Recursively insert nodes
    async function insertNodes(
      nodes: GeneratedNode[],
      parentId: string | null,
      basePosition = 0
    ): Promise<void> {
      for (let i = 0; i < nodes.length; i++) {
        const n = nodes[i];
        const { data: row, error } = await supa
          .from("breakdown_nodes")
          .insert({
            breakdown_id: actualBreakdownId,
            parent_id: parentId,
            name: n.name,
            value: n.value ?? null,
            formula: n.formula ?? null,
            node_type: n.node_type ?? (n.children?.length ? "group" : "leaf"),
            position: basePosition + i,
          })
          .select("id")
          .single();
        if (error) throw error;
        if (n.children?.length) {
          await insertNodes(n.children, row.id, 0);
        }
      }
    }

    await insertNodes(tree.root_nodes ?? [], null);

    return json({ breakdown_id: actualBreakdownId, name: tree.name });
  } catch (err) {
    console.error(err);
    return json({ error: String(err) }, 500);
  }
});
