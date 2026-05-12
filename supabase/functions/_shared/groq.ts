// Groq API client. OpenAI-API-compatible.
// Model: llama-3.3-70b-versatile (default). Free tier, ~500 tok/s.

const GROQ_BASE = "https://api.groq.com/openai/v1";
const DEFAULT_MODEL = "llama-3.3-70b-versatile";

export interface ChatMessage {
  role: "system" | "user" | "assistant";
  content: string;
}

export interface GroqOptions {
  model?: string;
  temperature?: number;
  max_tokens?: number;
  response_format?: { type: "json_object" } | { type: "text" };
}

export async function groqChat(
  messages: ChatMessage[],
  options: GroqOptions = {}
): Promise<string> {
  const apiKey = Deno.env.get("GROQ_API_KEY");
  if (!apiKey) throw new Error("GROQ_API_KEY not set");

  const res = await fetch(`${GROQ_BASE}/chat/completions`, {
    method: "POST",
    headers: {
      "Authorization": `Bearer ${apiKey}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      model: options.model ?? DEFAULT_MODEL,
      messages,
      temperature: options.temperature ?? 0.4,
      max_tokens: options.max_tokens ?? 2048,
      ...(options.response_format && { response_format: options.response_format }),
    }),
  });

  if (!res.ok) {
    const text = await res.text();
    throw new Error(`Groq API ${res.status}: ${text}`);
  }

  const data = await res.json();
  return data.choices?.[0]?.message?.content ?? "";
}

export async function groqJSON<T = unknown>(
  messages: ChatMessage[],
  options: GroqOptions = {}
): Promise<T> {
  const content = await groqChat(messages, {
    ...options,
    response_format: { type: "json_object" },
  });
  return JSON.parse(content) as T;
}
