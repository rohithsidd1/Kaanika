// POST /ai-generate-breakdown
//
// Body shape:
//   {
//     prompt: string,                  // required: the user instruction
//     project_id?: string,             // required for mode=create
//     breakdown_id?: string,           // required for mode=edit / mode=replace
//     mode?: "create" | "edit" | "replace"
//                                      // - create:  new breakdown from scratch (default when no breakdown_id)
//                                      // - edit:    smart patch — update / add / delete specific nodes
//                                      // - replace: wipe existing nodes, rebuild a fresh tree
//                                      // (legacy alias: "add" → "edit")
//   }
//
// Business context: this app serves a GIFTING COMPANY. Each breakdown
// represents an order of N pieces at a fixed price/piece (revenue side),
// with raw-material costs that are either per-piece (multiplied by quantity)
// or fixed lump sums. AI is expected to output per-piece costs where
// natural, and to set the breakdown's quantity + price_per_piece.

import { handleOptions, json } from "../_shared/cors.ts";
import { groqJSON, ChatMessage } from "../_shared/groq.ts";
import { adminClient } from "../_shared/supabase.ts";

// ────────────────────────────────────────────────────────────
// Generated tree (used by create / replace)
// ────────────────────────────────────────────────────────────
interface GeneratedNode {
  name: string;
  value?: number;            // fixed lump-sum (one-time)
  value_per_piece?: number;  // multiplied by breakdown.quantity
  formula?: string;
  node_type?: "leaf" | "group" | "formula";
  children?: GeneratedNode[];
}

interface GeneratedBreakdown {
  name?: string;
  quantity?: number;
  price_per_piece?: number;
  root_nodes: GeneratedNode[];
}

// ────────────────────────────────────────────────────────────
// Edit operations (used by edit)
// ────────────────────────────────────────────────────────────
interface EditOp {
  type: "update" | "add" | "delete" | "breakdown_meta";
  // breakdown_meta: adjust order-level fields
  quantity?: number;
  price_per_piece?: number | null;
  // node ops
  node?: number;            // 1-based seq ref, used by update / delete
  parent?: number | null;   // 1-based seq ref, used by add (null = root)
  name?: string;
  value?: number | null;
  value_per_piece?: number | null;
  formula?: string | null;
  node_type?: "leaf" | "group" | "formula";
}

interface EditResponse {
  ops: EditOp[];
}

// ────────────────────────────────────────────────────────────
// Prompts
// ────────────────────────────────────────────────────────────
const TREE_SYSTEM = `You design cost breakdowns for a GIFTING COMPANY.

Each breakdown represents one client order with these economics:
  - quantity: how many pieces the client is buying
  - price_per_piece: what the client pays for ONE piece
  - revenue = quantity × price_per_piece          (computed by the app)
  - cost   = sum of per-piece costs × quantity   (raw materials)
           + sum of fixed costs                   (one-time expenses)
  - profit = revenue − cost                       (computed by the app)

Your job: extract quantity + price_per_piece from the prompt, and produce a
clean list of cost rows (mostly per-piece raw materials, plus any fixed costs).
DO NOT generate Revenue / Profit nodes — those are derived.

Output STRICT JSON with this exact shape (no markdown, no commentary):
{
  "name": "Wedding Hampers",
  "quantity": 100,
  "price_per_piece": 2500,
  "root_nodes": [
    {
      "name": "Per-piece materials",
      "node_type": "group",
      "children": [
        { "name": "Wooden box",   "value_per_piece": 120, "node_type": "leaf" },
        { "name": "Chocolate set", "value_per_piece": 200, "node_type": "leaf" },
        { "name": "Ribbon",       "value_per_piece": 15,  "node_type": "leaf" }
      ]
    },
    {
      "name": "Fixed costs",
      "node_type": "group",
      "children": [
        { "name": "Design",      "value": 5000, "node_type": "leaf" },
        { "name": "Photography", "value": 2000, "node_type": "leaf" }
      ]
    }
  ]
}

STRICT RULES:
1. quantity: integer ≥ 1. If the user doesn't mention it, default to 1.
2. price_per_piece: positive number. If the user doesn't mention it, OMIT
   the field entirely (don't set it to 0).
3. Top-level groups should be exactly TWO:
     a. "Per-piece materials" — leaves use "value_per_piece" only (multiplied by quantity).
     b. "Fixed costs"          — leaves use "value" only (one-time lump sum).
   Omit "Fixed costs" if there are no fixed costs in the prompt.
4. Leaf nodes: pick EITHER value OR value_per_piece, never both, never neither.
5. NEVER generate root groups named "Revenue", "Profit", "Total", "Margin",
   "Net Profit", "Ask Client", "Final Total" — these are computed.
6. Use specific descriptive names ("Pearls Belts", not "Item A").
7. Values are plain Indian Rupee numbers — no symbols, no commas, no decimals
   unless the user specified them.
8. Output STRICT JSON only — no commentary, no markdown fences.`;

const EDIT_SYSTEM = `You edit a GIFTING COMPANY cost breakdown.

You will receive:
  - the breakdown's order info (quantity + price_per_piece)
  - the current cost-row tree as a numbered list
  - a user request describing changes

Each cost row is either:
  - per-piece (multiplied by order quantity to get total)
  - fixed     (one-time lump sum)

Return STRICT JSON with a list of operations:
{
  "ops": [
    { "type": "breakdown_meta", "quantity": 150, "price_per_piece": 2800 },
    { "type": "update", "node": 4, "value_per_piece": 140 },
    { "type": "update", "node": 1, "name": "Premium materials" },
    { "type": "add",    "parent": 3, "name": "Tax stamp",  "value_per_piece": 5 },
    { "type": "add",    "parent": null, "name": "Shipping", "value": 3000 },
    { "type": "delete", "node": 8 }
  ]
}

Operations:
- "breakdown_meta" — change order-level quantity and/or price_per_piece.
  Use when the user says things like:
  "we're now doing 200 pieces", "client agreed to ₹3000 per piece".
  Omit either field if it isn't changing.
- "update" — patch fields on node #N: name, value, value_per_piece, formula, node_type.
  When switching cost kind (per-piece ↔ fixed), set the OTHER field to null.
- "add" — insert a new child under parent #N (or null for root).
  For per-piece costs: use value_per_piece. For fixed costs: use value.
- "delete" — remove node #N and all its descendants.

Interpretation rules:
- "make it 200 pieces" / "we're delivering 150" / "qty 50" → breakdown_meta with quantity.
- "client pays ₹3000 each" / "price per piece ₹2500" / "sell at ₹X" → breakdown_meta with price_per_piece.
- "add chocolate at ₹200 each" / "add chocolate ₹200 per piece" → add per-piece leaf.
- "add shipping ₹3000" / "design fee 5000 total" / "one-time photo ₹2000" → add fixed leaf.
- "increase ribbon to ₹20" (in per-piece context) → update with new value_per_piece.
- "rename X to Y" → update name only.
- "remove X" / "delete X" → delete.
- "increase X by 10%" → update with computed value.
- Multiple changes in one request → emit multiple ops.

Hard rules:
- Reference nodes ONLY by the seq number shown (e.g. "node": 4).
- Per-piece leaves use "value_per_piece"; fixed leaves use "value". Never both.
- NEVER duplicate a row that already exists with the same name — use update.
- NEVER touch unchanged rows.
- If the request is impossible to express as ops, return { "ops": [] }.
- Output STRICT JSON only — no commentary, no markdown.`;

// ────────────────────────────────────────────────────────────
// Tree flattening helpers
// ────────────────────────────────────────────────────────────
interface DbNode {
  id: string;
  breakdown_id: string;
  parent_id: string | null;
  name: string;
  value: number | null;
  value_per_piece: number | null;
  formula: string | null;
  node_type: "leaf" | "group" | "formula";
  position: number;
}

interface DbBreakdown {
  id: string;
  name: string;
  quantity: number;
  price_per_piece: number | null;
}

function buildChildrenMap(nodes: DbNode[]): Map<string | null, DbNode[]> {
  const m = new Map<string | null, DbNode[]>();
  for (const n of nodes) {
    const k = n.parent_id ?? null;
    if (!m.has(k)) m.set(k, []);
    m.get(k)!.push(n);
  }
  for (const list of m.values()) {
    list.sort((a, b) => (a.position ?? 0) - (b.position ?? 0));
  }
  return m;
}

/// Walk the tree DFS in display order, numbering each node 1, 2, 3, ...
function describeTree(
  nodes: DbNode[],
): { seqMap: Map<number, DbNode>; dump: string } {
  const byParent = buildChildrenMap(nodes);
  const seqMap = new Map<number, DbNode>();
  const lines: string[] = [];
  let counter = 0;
  function walk(parentId: string | null, depth: number) {
    for (const n of byParent.get(parentId) ?? []) {
      counter++;
      seqMap.set(counter, n);
      const indent = "  ".repeat(depth);
      const tag = `[${n.node_type}]`;
      let detail = "";
      if (n.value_per_piece != null) {
        detail = `  value_per_piece=${n.value_per_piece}`;
      } else if (n.value != null) {
        detail = `  value=${n.value} (fixed)`;
      } else if (n.formula) {
        detail = `  formula="${n.formula}"`;
      }
      lines.push(`#${counter}  ${indent}${n.name}  ${tag}${detail}`);
      walk(n.id, depth + 1);
    }
  }
  walk(null, 0);
  return { seqMap, dump: lines.join("\n") };
}

// ────────────────────────────────────────────────────────────
// Handler
// ────────────────────────────────────────────────────────────
Deno.serve(async (req) => {
  const opt = handleOptions(req);
  if (opt) return opt;

  try {
    const body = await req.json();
    const project_id: string | undefined = body.project_id;
    const prompt: string | undefined = body.prompt;
    const breakdown_id: string | undefined = body.breakdown_id;

    // Legacy alias.
    const rawMode = body.mode === "add" ? "edit" : body.mode;
    const mode: "create" | "edit" | "replace" =
      rawMode ?? (breakdown_id ? "edit" : "create");

    if (!prompt) return json({ error: "prompt is required" }, 400);
    if (mode === "create" && !project_id) {
      return json({ error: "project_id required when creating" }, 400);
    }
    if ((mode === "edit" || mode === "replace") && !breakdown_id) {
      return json({ error: `breakdown_id required for ${mode}` }, 400);
    }

    const supa = adminClient();

    // ────────── EDIT MODE ──────────
    if (mode === "edit") {
      const { data: existing, error } = await supa
        .from("breakdown_nodes")
        .select(
          "id, breakdown_id, parent_id, name, value, value_per_piece, formula, node_type, position",
        )
        .eq("breakdown_id", breakdown_id);
      if (error) throw error;
      const flat = (existing ?? []) as DbNode[];

      const { data: bdRow } = await supa
        .from("breakdowns")
        .select("id, name, quantity, price_per_piece")
        .eq("id", breakdown_id)
        .single();
      const bd = bdRow as DbBreakdown | null;

      if (flat.length === 0) {
        // No existing nodes — generate fresh structure.
        const messages: ChatMessage[] = [
          { role: "system", content: TREE_SYSTEM },
          { role: "user", content: prompt },
        ];
        const tree = await groqJSON<GeneratedBreakdown>(messages, {
          temperature: 0.3,
        });
        await applyMeta(supa, breakdown_id!, tree);
        await insertTree(supa, breakdown_id!, tree.root_nodes ?? [], null, 0);
        return json({
          breakdown_id,
          mode,
          applied: tree.root_nodes?.length ?? 0,
        });
      }

      const { seqMap, dump } = describeTree(flat);
      const orderInfo = bd
        ? `Order: quantity=${bd.quantity}, price_per_piece=${bd.price_per_piece ?? "unset"}\n`
        : "";
      const messages: ChatMessage[] = [
        { role: "system", content: EDIT_SYSTEM },
        {
          role: "user",
          content:
            `${orderInfo}Current cost tree:\n${dump}\n\nUser request: ${prompt}`,
        },
      ];
      const editRes = await groqJSON<EditResponse>(messages, {
        temperature: 0.2,
      });
      const ops = Array.isArray(editRes?.ops) ? editRes.ops : [];
      const applied = await applyOps(supa, breakdown_id!, seqMap, flat, ops);
      return json({
        breakdown_id,
        mode,
        applied: applied.length,
        ops: applied,
      });
    }

    // ────────── REPLACE MODE ──────────
    if (mode === "replace") {
      await supa
        .from("breakdown_nodes")
        .delete()
        .eq("breakdown_id", breakdown_id);
      const messages: ChatMessage[] = [
        { role: "system", content: TREE_SYSTEM },
        { role: "user", content: prompt },
      ];
      const tree = await groqJSON<GeneratedBreakdown>(messages, {
        temperature: 0.3,
      });
      await applyMeta(supa, breakdown_id!, tree);
      await insertTree(supa, breakdown_id!, tree.root_nodes ?? [], null, 0);
      return json({
        breakdown_id,
        mode,
        applied: tree.root_nodes?.length ?? 0,
      });
    }

    // ────────── CREATE MODE ──────────
    const messages: ChatMessage[] = [
      { role: "system", content: TREE_SYSTEM },
      { role: "user", content: prompt },
    ];
    const tree = await groqJSON<GeneratedBreakdown>(messages, {
      temperature: 0.3,
    });
    const { data: bd, error: bdErr } = await supa
      .from("breakdowns")
      .insert({
        project_id,
        name: tree.name ?? "Breakdown",
        quantity: tree.quantity ?? 1,
        price_per_piece: tree.price_per_piece ?? null,
      })
      .select("id")
      .single();
    if (bdErr) throw bdErr;

    await insertTree(supa, bd.id as string, tree.root_nodes ?? [], null, 0);
    return json({
      breakdown_id: bd.id,
      mode,
      applied: tree.root_nodes?.length ?? 0,
    });
  } catch (err) {
    console.error(err);
    return json({ error: String(err) }, 500);
  }
});

// ────────────────────────────────────────────────────────────
// Apply breakdown-level fields from the AI response
// ────────────────────────────────────────────────────────────
async function applyMeta(
  // deno-lint-ignore no-explicit-any
  supa: any,
  breakdownId: string,
  tree: GeneratedBreakdown,
): Promise<void> {
  // deno-lint-ignore no-explicit-any
  const patch: Record<string, any> = {};
  if (tree.name) patch.name = tree.name;
  if (typeof tree.quantity === "number" && tree.quantity >= 1) {
    patch.quantity = Math.round(tree.quantity);
  }
  if (typeof tree.price_per_piece === "number" && tree.price_per_piece > 0) {
    patch.price_per_piece = tree.price_per_piece;
  }
  if (Object.keys(patch).length === 0) return;
  await supa.from("breakdowns").update(patch).eq("id", breakdownId);
}

// ────────────────────────────────────────────────────────────
// Tree insertion (used by create / replace / empty-edit fallback)
// ────────────────────────────────────────────────────────────
async function insertTree(
  // deno-lint-ignore no-explicit-any
  supa: any,
  breakdownId: string,
  nodes: GeneratedNode[],
  parentId: string | null,
  startPos: number,
): Promise<void> {
  for (let i = 0; i < nodes.length; i++) {
    const n = nodes[i];
    const isLeaf = n.node_type === "leaf" ||
      (!n.children?.length && (n.value != null || n.value_per_piece != null));
    const { data: row, error } = await supa
      .from("breakdown_nodes")
      .insert({
        breakdown_id: breakdownId,
        parent_id: parentId,
        name: n.name,
        value: n.value ?? null,
        value_per_piece: n.value_per_piece ?? null,
        formula: n.formula ?? null,
        node_type: n.node_type ??
          (n.children?.length ? "group" : (isLeaf ? "leaf" : "group")),
        position: startPos + i,
      })
      .select("id")
      .single();
    if (error) throw error;
    if (n.children?.length) {
      await insertTree(supa, breakdownId, n.children, row.id, 0);
    }
  }
}

// ────────────────────────────────────────────────────────────
// Apply a list of edit ops
// ────────────────────────────────────────────────────────────
async function applyOps(
  // deno-lint-ignore no-explicit-any
  supa: any,
  breakdownId: string,
  seqMap: Map<number, DbNode>,
  flat: DbNode[],
  ops: EditOp[],
): Promise<EditOp[]> {
  const applied: EditOp[] = [];
  const childCounts = new Map<string | null, number>();
  for (const n of flat) {
    const k = n.parent_id ?? null;
    childCounts.set(k, (childCounts.get(k) ?? 0) + 1);
  }

  for (const op of ops) {
    try {
      if (op.type === "breakdown_meta") {
        // deno-lint-ignore no-explicit-any
        const patch: Record<string, any> = {};
        if (typeof op.quantity === "number" && op.quantity >= 1) {
          patch.quantity = Math.round(op.quantity);
        }
        if (op.price_per_piece !== undefined) {
          patch.price_per_piece = op.price_per_piece;
        }
        if (Object.keys(patch).length === 0) continue;
        const { error } = await supa
          .from("breakdowns")
          .update(patch)
          .eq("id", breakdownId);
        if (error) throw error;
        applied.push(op);
      } else if (op.type === "update" && op.node != null) {
        const target = seqMap.get(op.node);
        if (!target) continue;
        // deno-lint-ignore no-explicit-any
        const patch: Record<string, any> = {};
        if (op.name !== undefined) patch.name = op.name;
        if (op.value !== undefined) patch.value = op.value;
        if (op.value_per_piece !== undefined) {
          patch.value_per_piece = op.value_per_piece;
        }
        if (op.formula !== undefined) patch.formula = op.formula;
        if (op.node_type !== undefined) patch.node_type = op.node_type;
        // Switching kinds: clear the other field automatically.
        if (op.value_per_piece != null && op.value === undefined) {
          patch.value = null;
        }
        if (op.value != null && op.value_per_piece === undefined) {
          patch.value_per_piece = null;
        }
        if (Object.keys(patch).length === 0) continue;
        const { error } = await supa
          .from("breakdown_nodes")
          .update(patch)
          .eq("id", target.id);
        if (error) throw error;
        applied.push(op);
      } else if (op.type === "add") {
        const parentSeq = op.parent ?? null;
        const parentId =
          parentSeq == null ? null : seqMap.get(parentSeq)?.id ?? null;
        const pos = childCounts.get(parentId) ?? 0;
        childCounts.set(parentId, pos + 1);
        const isPerPiece = op.value_per_piece != null;
        const isFixed = op.value != null && !isPerPiece;
        const { error } = await supa.from("breakdown_nodes").insert({
          breakdown_id: breakdownId,
          parent_id: parentId,
          name: op.name ?? "Untitled",
          value: isFixed ? op.value : null,
          value_per_piece: isPerPiece ? op.value_per_piece : null,
          formula: op.formula ?? null,
          node_type: op.node_type ??
            (op.formula
              ? "formula"
              : (isPerPiece || isFixed)
                ? "leaf"
                : "group"),
          position: pos,
        });
        if (error) throw error;
        applied.push(op);
      } else if (op.type === "delete" && op.node != null) {
        const target = seqMap.get(op.node);
        if (!target) continue;
        const { error } = await supa
          .from("breakdown_nodes")
          .delete()
          .eq("id", target.id);
        if (error) throw error;
        applied.push(op);
      }
    } catch (e) {
      console.error("op failed", op, e);
    }
  }
  return applied;
}
