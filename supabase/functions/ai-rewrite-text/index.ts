// POST /ai-rewrite-text
// Body: {
//   kind: 'project_description' | 'task_description' | 'note',
//   name?: string,         // optional context (project name, task title, etc.)
//   current?: string,      // existing text — AI improves it; empty = generate fresh
//   instruction?: string,  // optional user instruction ("make it shorter", etc.)
// }
// Returns: { text: "..." }

import { handleOptions, json } from "../_shared/cors.ts";
import { groqChat, ChatMessage } from "../_shared/groq.ts";

const PROMPTS: Record<string, string> = {
  project_description:
    "You write crisp 2-3 sentence project descriptions for a 4-person team's internal business tool. Focus on what the project delivers, for whom, and the headline deliverable. No fluff, no emojis.",
  task_description:
    "You write clear, actionable task descriptions for a team. Specify what done looks like in 1-2 sentences. No fluff.",
  note:
    "You polish short business notes. Keep the meaning, fix grammar, tighten phrasing. No fluff.",
};

Deno.serve(async (req) => {
  const opt = handleOptions(req);
  if (opt) return opt;
  try {
    const { kind, name, current, instruction } = await req.json();
    const sys = PROMPTS[kind] ?? PROMPTS.note;

    const parts: string[] = [];
    if (name) parts.push(`Topic: ${name}`);
    if (current && current.trim().length > 0) {
      parts.push(`Current text:\n${current}`);
      parts.push("Rewrite the current text to be sharper and clearer.");
    } else {
      parts.push("Write the description from scratch based on the topic.");
    }
    if (instruction) parts.push(`User instruction: ${instruction}`);

    const messages: ChatMessage[] = [
      { role: "system", content: sys },
      { role: "user", content: parts.join("\n\n") },
    ];

    const text = await groqChat(messages, {
      temperature: 0.4,
      max_tokens: 400,
    });

    return json({ text: text.trim() });
  } catch (err) {
    console.error(err);
    return json({ error: String(err) }, 500);
  }
});
