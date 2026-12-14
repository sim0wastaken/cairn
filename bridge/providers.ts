import { createHmac } from "node:crypto";
import { execFile } from "node:child_process";
import { basename } from "node:path";
import { z } from "zod";

export const skiKey = (key: string) =>
  createHmac("sha256", key).update("simo-garmin/ski-counts/v1").digest("hex");

export const previewKey = (key: string, role: "watch" | "ski" = "watch") =>
  createHmac("sha256", key).update("cairn/local-preview/v1/" + role).digest("hex");

export const prompt = z
  .string()
  .trim()
  .min(1)
  .max(500)
  .refine((t) => !/[\p{Cc}\p{Cf}]/u.test(t));
export const quick = z
  .array(z.strictObject({ title: prompt.refine((value) => value.length <= 18), text: prompt }))
  .length(3);

export const projectId = z.union([z.uuid(), z.templateLiteral(["mcp:", z.uuidv4()])]);
export const configSchema = z
  .strictObject({
    origin: z.url({ protocol: /^https$/ }),
    watchKey: z.hex().length(64),
    login: z.string().min(1),
    clients: z.array(z.string()).min(1),
    projects: z.array(z.string().startsWith("/")).min(1),
    browseAll: z.boolean().optional(),
    machines: z.record(z.uuid(), z.string().trim().min(1).max(64)).optional(),
    chatProjectId: projectId.optional(),
    quick: quick.optional(),
    catalog: z.record(z.string().startsWith("/"), projectId).optional(),
  })
  .refine(({ catalog, projects }) => !catalog || projects.every((path) => catalog[path]));

function run(command: string, args: string[], input = "", timeout = 6000) {
  return new Promise<string>((resolve, reject) => {
    const child = execFile(
      command,
      args,
      {
        timeout,
        maxBuffer: 2_000_000,
        killSignal: "SIGKILL",
        encoding: "utf8",
      },
      (error, stdout) => {
        if (error) reject(new Error(command + " failed"));
        else resolve(stdout.trim());
      },
    );
    child.stdin?.on("error", () => {});
    child.stdin?.end(input);
  });
}

const system = [
  "Write for a watch screen. Use up to 300 characters of plain text.",
  "Answer first. Use the language of the question, defaulting to English.",
  "You have no access to files, tools, Garmin data or live information.",
  "Never claim you took action. To start work, tell the user to tap New on the watch.",
].join(" ");

export async function ask(prompt: string) {
  const text = await run(
    "claude",
    [
      "--print",
      "--model",
      "claude-opus-5-5",
      "--effort",
      "low",
      "--safe-mode",
      "--restricted",
      "--strict-mcp-config",
      "--tools",
      "",
      "--disable-slash-commands",
      "--no-session-persistence",
      "--system-prompt",
      system,
    ],
    prompt,
    22000,
  );
  if (!text) throw new Error("empty reply");
  return shorten(text, 600);
}

export function shorten(text: string, limit: number) {
  const chars = Array.from(text.replace(/\s+/gu, " ").trim());
  return chars.length <= limit ? chars.join("") : chars.slice(0, limit - 1).join("") + "…";
}

// T3 uses a fresh MCP UUID for ordinary launches and a digest for keyed launches.
export const threadId = z.union([
  z.uuid(),
  z.templateLiteral(["mcp:", z.uuidv4()]),
  z.string().regex(/^mcp:launch:[0-9a-f]{64}$/),
]);

export const row = z.object({
  threadId: z.string(),
  title: z.string(),
  updatedAt: z.iso.datetime(),
  status: z.string(),
  projectId: z.string(),
  link: z.string().nullish(),
  latestRunId: z.string().nullable(),
  model: z.string(),
  providerInstanceId: z.string(),
  interactionMode: z.string(),
  openPullRequestCount: z.number().optional(),
  pinned: z.boolean(),
  settled: z.boolean(),
  snoozed: z.boolean(),
  parentThreadId: z.string().nullable(),
  relationshipToParent: z.string().nullish(),
  readOnly: z.boolean().optional(),
  createdBy: z.string(),
  waitingForInput: z.boolean(),
  runtimeMode: z.string(),
});

export type Thread = z.infer<typeof row> & { project: string; environmentId?: string };

export function eligible(t: Thread, launched = false) {
  return (
    threadId.safeParse(t.threadId).success &&
    !t.settled &&
    !t.snoozed &&
    t.relationshipToParent !== "subagent" &&
    (!t.parentThreadId || (t.createdBy === "user" && t.relationshipToParent === "fork")) &&
    (t.createdBy === "user" || (launched && t.createdBy === "agent"))
  );
}

export function idle(t: Thread) {
  return !t.waitingForInput && ["idle", "completed"].includes(t.status);
}

async function projectThreads(path: string, catalog?: Record<string, string>) {
  const id = catalog?.[path];
  if (catalog && !id) throw new Error("Unknown project");
  const raw = await run("t3", ["thread", "list", "--project", id ?? path, "--json"]);
  const project = basename(path);
  const rows = row.array().parse(JSON.parse(raw));
  if (id && rows.some((t) => t.projectId !== id)) throw new Error("Project mismatch");
  return rows.filter(t => !t.settled && !t.snoozed).map((t) => ({ ...t, project }));
}

export async function listThreads(projects: string[], catalog?: Record<string, string>) {
  const rows: Thread[] = [];
  const missing: string[] = [];
  // Bound simultaneous CLI processes when browsing the entire catalog.
  for (let i = 0; i < projects.length; i += 6) {
    const batch = projects.slice(i, i + 6);
    const results = await Promise.allSettled(batch.map(path => projectThreads(path, catalog)));
    for (const [index, result] of results.entries()) {
      if (result.status === "fulfilled") rows.push(...result.value);
      else missing.push(batch[index]!);
    }
  }
  return { rows, missing };
}

export function forWatch(text: string) {
  const plain = text
    .replace(/<t3_context\b[^>]*>[\s\S]*?<\/t3_context>/g, "")
    .replace(/^\[Attached (?:image|file) .* is saved at: .*\]$/gm, "")
    .replace(/!?\[([^\]\n]+)\]\((?:[^()\s]|\([^()]*\))+\)/g, "$1")
    .replace(/^[ \t]*(?:```|~~~)[^\n]*/gm, "")
    .replace(/^#{1,6}[ \t]+/gm, "")
    .replace(/\*\*([^*\n]+)\*\*/g, "$1")
    .replace(/`([^`\n]+)`/g, "$1")
    .replace(/^[ \t]*[-*][ \t]+/gm, "• ")
    .replace(/[ \t]+/g, " ")
    .replace(/ *[\r\n]+\s*/g, "\n")
    .trim();
  const chars = Array.from(plain);
  if (chars.length <= 700) return plain;
  const head = chars.slice(0, 699).join("");
  const boundary = Math.max(head.lastIndexOf(" "), head.lastIndexOf("\n"));
  return (boundary > head.length - 80 ? head.slice(0, boundary) : head).trimEnd() + "…";
}

const detail = z.object({
  thread: z.object({
    threadId,
    projectId: z.string(),
    archived: z.boolean(),
    settled: z.boolean(),
  }),
  messages: z.array(z.object({ role: z.string(), text: z.string() })),
});

export async function history(t: Thread) {
  const raw = await run("t3", ["thread", "show", t.threadId, "--messages", "6", "--json"]);
  const data = detail.parse(JSON.parse(raw));
  if (
    data.thread.threadId !== t.threadId ||
    data.thread.projectId !== t.projectId ||
    data.thread.archived ||
    data.thread.settled
  )
    throw new Error("Thread mismatch");
  return recentMessages(data.messages);
}

export function recentMessages(messages: { role: string; text: string }[]) {
  return messages
    .toReversed()
    .filter((m) => ["assistant", "user"].includes(m.role))
    .map((m) =>
      m.role === "assistant"
        ? { ...m, text: m.text.replace(/^[ \t]*::browser-complete\{[^\n]*\}[ \t]*$/gm, "") }
        : m,
    )
    .filter((m) => m.text.trim())
    .slice(0, 4)
    .map((m) => ({ role: m.role, text: forWatch(m.text) }));
}

export const models = {
  default: { label: "Default model" },
  opus: { label: "Opus 5.5", provider: "claudeAgent", model: "claude-opus-5-5", option: "effort=high" },
  sol: { label: "GPT-6.2 Sol", provider: "codex", model: "gpt-6.2-sol", option: "reasoningEffort=high" },
} as const;

export async function start(project: string, model: keyof typeof models, text: string) {
  const target = models[model];
  // Omitting the entire selection lets the T3 server resolve its own project and user defaults.
  const selection = "provider" in target
    ? ["--provider", target.provider, "--model", target.model, "--option", target.option]
    : [];
  const raw = await run(
    "t3",
    [
      "thread",
      "start",
      project,
      "-",
      "--json",
      ...selection,
    ],
    text,
    12000,
  );
  const launched = z.object({ threadId, projectId }).parse(JSON.parse(raw));
  if (project !== launched.projectId && !project.startsWith("/")) throw new Error("Launch mismatch");
  return launched;
}

export async function send(t: Thread, text: string) {
  const raw = await run("t3", ["thread", "send", t.threadId, "-", "--json"], text, 12000);
  const receipt = z.object({ threadId: z.literal(t.threadId), delivery: z.string() }).parse(JSON.parse(raw));
  return receipt.delivery;
}
