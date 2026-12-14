import { createHash, randomUUID } from "node:crypto";
import { basename, join } from "node:path";
import { homedir } from "node:os";
import { z } from "zod";
import {
  eligible,
  idle,
  models,
  prompt,
  shorten,
  threadId,
  type Thread,
  type configSchema,
} from "./providers.ts";
import type { listVisible, Machines } from "./machines.ts";
import { identity, Launches } from "./launches.ts";
import { Deliveries, checkDelivery } from "./delivery.ts";
import { Follow } from "./storage.ts";
import defaults from "./quick.json" with { type: "json" };

export type ThreadProviders = Pick<typeof import("./providers.ts"), "history" | "start" | "send"> & { listThreads: typeof listVisible };
type Scope = Pick<z.infer<typeof configSchema>, "projects" | "catalog" | "quick" | "browseAll" | "chatProjectId" | "machines">;
type Draft = { text: string; until: number };
const scratch = join(homedir(), ".t3", "scratch");

function access(config: Scope) {
  const { projects, browseAll, chatProjectId } = config;
  const visible = browseAll && config.catalog ? Object.keys(config.catalog) : [...projects];
  const catalog = config.catalog && chatProjectId
    ? { ...config.catalog, [scratch]: chatProjectId }
    : config.catalog;
  if (chatProjectId && catalog) visible.push(scratch);
  const machines = browseAll && catalog ? config.machines : undefined;
  return { visible, catalog, writable: projects, quick: config.quick, machines };
}

const project = z.string().min(1).max(60);
const reference = z.union([threadId, z.string().regex(/^linked:[0-9a-f]{64}$/)]);
function ref(t: Thread) {
  return t.environmentId ? "linked:" + identity(t) : t.threadId;
}

const actions = z.discriminatedUnion("op", [
  z.strictObject({ op: z.literal("board"), project: project.optional(), offset: z.int().min(0).optional() }),
  z.strictObject({ op: z.literal("pulse") }),
  z.strictObject({ op: z.literal("history"), id: reference, project }),
  z.strictObject({ op: z.literal("follow"), id: reference, project, enabled: z.boolean() }),
  z.strictObject({ op: z.literal("new"), project, model: z.enum(["default", "opus", "sol"]), text: prompt }),
  z.strictObject({
    op: z.literal("reply"),
    id: threadId,
    project,
    revision: z.hex().length(24),
    text: prompt,
  }),
  z.strictObject({ op: z.literal("receipt"), ticket: z.uuid() }),
  z.strictObject({ op: z.literal("send"), ticket: z.uuid() }),
  // Installed first builds can still operate on pinned, idle threads only.
  z.strictObject({ op: z.literal("list") }),
  z.strictObject({ op: z.literal("read"), id: threadId }),
  z.strictObject({ op: z.literal("prepare"), id: threadId, text: prompt.optional() }),
]);
export const request = z.discriminatedUnion("op", [
  actions,
  z.strictObject({ op: z.literal("ask"), text: prompt, reply: z.uuid().optional() }),
  z.strictObject({ op: z.literal("latest") }),
]);
export const note = (text: string, title = "Cairn") => ({ title, text });

function phase(t: Thread) {
  if (t.waitingForInput || t.status === "waiting") return "waiting";
  if (t.status === "running") return "running";
  if (idle(t)) return "ready";
  if (["starting", "preparing", "queued"].includes(t.status)) return "starting";
  return "stopped";
}

const order = { waiting: 0, running: 1, starting: 1, stopped: 2, ready: 3 };

function modelLabel(model: string) {
  return model
    .replace(/^claude-/, "")
    .replace(/^gpt-/, "GPT ")
    .replace(/(\d)-(\d)/, "$1.$2")
    .replace(/-/g, " ")
    .replace(/\b[a-z]/g, (c) => c.toUpperCase());
}

function revision(t: Thread) {
  const signature = [
    t.threadId,
    t.projectId,
    t.project,
    t.title,
    t.runtimeMode,
    t.interactionMode,
    t.providerInstanceId,
    t.model,
    t.latestRunId,
    t.status,
    t.pinned,
    t.waitingForInput,
    t.updatedAt,
  ];
  return createHash("sha256").update(JSON.stringify(signature)).digest("hex").slice(0, 24);
}

function tag(value: string) {
  return createHash("sha256").update(value).digest("hex").slice(0, 12);
}

function stamp(t: Thread) {
  const current = phase(t);
  const kind = current === "waiting" ? "w" : current === "ready" ? "d" : current === "stopped" ? "e" : "r";
  return kind + tag(t.latestRunId ?? "");
}

function snapshot(all: Thread[], followed?: Thread) {
  // A turn keeps its identity while streaming. Metadata changes alone must not wake the wearer.
  const states: Record<string, string> = {};
  for (const t of all.slice(0, 40)) {
    states[tag(ref(t))] = stamp(t);
  }
  return {
    total: all.length,
    running: all.filter((t) => order[phase(t)] === 1).length,
    waiting: all.filter((t) => phase(t) === "waiting").length,
    ...(followed && { focus: phase(followed), focusKey: tag(ref(followed)) }),
    states,
  };
}

function card(t: Thread) {
  return {
    id: ref(t),
    key: tag(ref(t)),
    stamp: stamp(t),
    prs: t.openPullRequestCount ?? 0,
    project: t.project,
    name: shorten(t.title, 90),
    state: phase(t),
    pinned: t.pinned,
    model: shorten(modelLabel(t.model), 22),
    updated: Math.floor(Date.parse(t.updatedAt) / 1000),
    revision: revision(t),
  };
}

function canWrite(t: Thread) {
  // The CLI can turn a queued instruction into an answer if the running turn asks a question.
  return !t.environmentId && !t.readOnly && idle(t);
}

function phoneLink(t: Thread) {
  if (!t.link) return "";
  if (t.environmentId) {
    const path = t.environmentId + "/" + encodeURIComponent(t.threadId);
    if (t.link.endsWith("](t3-thread://v2/" + path + ")")) return "https://app.t3.codes/threads/" + path;
  }
  const url = URL.parse(t.link);
  return url?.origin === "https://app.t3.codes" &&
    !url.search &&
    !url.hash &&
    /^\/threads\/[a-f0-9-]{36}\/[^/]+$/.test(url.pathname) &&
    (!t.environmentId || url.pathname.startsWith("/threads/" + t.environmentId + "/")) &&
    url.pathname.endsWith("/" + encodeURIComponent(t.threadId))
    ? url.origin + url.pathname
    : "";
}

type Job = { ticket: string; text: string; until: number } & (
  { kind: "new"; path: string; ref: string; model: keyof typeof models } | { kind: "reply"; thread: Thread }
);

export function createT3(scope: () => Scope, providers: ThreadProviders, now: () => number, launches: Launches, follow: Follow, deliveries: Deliveries) {
  function target() {
    const { visible, catalog, machines } = access(scope());
    return follow.target(now(), [...visible, ...Object.keys(machines ?? {})], catalog);
  }

  const polls = new Map<string, ReturnType<ThreadProviders["listThreads"]>>();
  function poll(paths: string[], catalog: Scope["catalog"], machines?: Machines) {
    const key = JSON.stringify([paths, catalog, machines]);
    const current = polls.get(key);
    if (current) return current;
    const fresh = providers.listThreads(paths, catalog, machines).finally(() => polls.delete(key));
    polls.set(key, fresh);
    return fresh;
  }

  let pending: Job | undefined;
  let sending: string | undefined;
  let receipt: { ticket: string; until: number; result: ReturnType<typeof note> } | undefined;
  const changed = note("This thread changed. Open it again before sending.", "Not sent");
  const unavailable = note("Check enabled projects in Cairn on your Mac.", "Project missing");

  async function threads(paths: string[], catalog: Scope["catalog"], required = paths, list = providers.listThreads, machines?: Machines) {
    const { rows, missing, linkedProjects = [] } = await list(paths, catalog, machines);
    if (missing.some(path => required.includes(path))) throw new Error("Project unavailable");
    const all = rows.filter((t) => {
      if (t.environmentId) return !!machines?.[t.environmentId] && eligible(t);
      const launched = launches.includes(t);
      if (t.projectId === catalog?.[scratch] && !launched) return false;
      return eligible(t, launched);
    });
    return { all, missing, linkedProjects };
  }

  function prioritize(all: Thread[]) {
    const id = target();
    const followed = id ? all.find((t) => identity(t) === id) : undefined;
    all.sort(
      (a, b) =>
        Number(phase(b) === "waiting") - Number(phase(a) === "waiting") ||
        Number(b === followed) - Number(a === followed) ||
        order[phase(a)] - order[phase(b)] ||
        Number(b.pinned) - Number(a.pinned) ||
        b.updatedAt.localeCompare(a.updatedAt),
    );
    return followed;
  }

  return async (
    input: z.infer<typeof actions>,
    draft: Draft | undefined,
    clearDraft: (text: string) => void,
  ) => {
    const { visible, writable, catalog, quick, machines } = access(scope());
    if (input.op === "receipt" || input.op === "send") {
      if (sending === input.ticket) {
        return { ...note("Cairn will check again on the next refresh.", "Still sending"), pending: true };
      }
      if (receipt?.ticket === input.ticket && receipt.until > now()) return receipt.result;
      const saved = deliveries.receipt(input.ticket, now());
      if (saved) return saved;
      if (input.op === "receipt") return note("No confirmation. Check the thread on your phone before sending again.", "Check delivery");
    }
    const names = visible.map((path) => basename(path));
    const allowed = visible.includes(scratch) ? [...writable, scratch] : writable;
    const selected = "project" in input ? input.project : undefined;
    const browsing = ["board", "pulse", "history", "follow"].includes(input.op);
    const source = browsing ? visible : allowed;
    const paths = selected ? source.filter((path) => basename(path) === selected) : source;
    const remote = browsing && !!selected && !paths.length && !!machines;
    if ((selected && paths.length !== 1 && !remote) || new Set(names).size !== names.length) return unavailable;
    if (pending && pending.until <= now()) pending = undefined;
    if (receipt && receipt.until <= now()) receipt = undefined;
    switch (input.op) {
      case "pulse":
      case "board": {
        const result = selected && !remote
          ? await threads(paths, catalog, paths, poll)
          : await threads(visible, catalog, remote ? [] : writable, poll, machines);
        if (selected && remote && !result.linkedProjects.includes(selected)) return unavailable;
        const all = selected ? result.all.filter(t => t.project === selected) : result.all;
        const missing = selected ? result.missing.filter(p => paths.includes(p)) : result.missing;
        const followed = prioritize(all);
        const summary = { ...snapshot(all, followed), partial: missing.length > 0 || undefined };
        if (input.op === "pulse") {
          const question = all.find(t => phase(t) === "waiting");
          return question ? { ...summary, waitProject: shorten(question.project, 20) } : summary;
        }
        const offset = (input.offset ?? 0) < all.length ? (input.offset ?? 0) : 0;
        return {
          ...summary,
          missingMachines: missing.length ? missing.flatMap(id => machines?.[id] ?? []) : undefined,
          projects: [...visible.filter(p => p !== scratch).map(p => basename(p)), ...result.linkedProjects],
          writableProjects: writable.map(p => basename(p)),
          chatProject: visible.includes(scratch) && !missing.includes(scratch) ? basename(scratch) : undefined,
          items: all.slice(offset, offset + 10).map(card),
          offset,
          quick: quick ?? defaults,
          draft: draft && draft.until > now() ? draft.text : "",
        };
      }
      case "list": {
        const { all } = await threads(paths, catalog);
        prioritize(all);
        const items = all
          .filter((t) => t.pinned)
          .slice(0, 6)
          .map((t) => ({
            id: t.threadId,
            name: shorten(t.title, 90),
            project: t.project,
            idle: idle(t),
          }));
        return items.length
          ? { items, draft: !!draft }
          : note("Pin an open thread on your Mac.", "No threads");
      }
      case "new": {
        const path = paths[0];
        if (!path || sending) return unavailable;
        const ticket = randomUUID();
        pending = {
          kind: "new",
          path,
          ref: catalog?.[path] ?? path,
          model: input.model,
          text: input.text,
          ticket,
          until: now() + 180000,
        };
        return {
          ticket,
          title: path === scratch ? "Quick chat" : "New thread",
          text:
            (path === scratch ? "No project" : input.project) +
            " · " +
            models[input.model].label +
            "\nProject permissions may include full access.\n" +
            input.text,
        };
      }
      case "follow":
      case "history":
      case "read":
      case "reply":
      case "prepare": {
        const legacy = input.op === "read" || input.op === "prepare";
        const candidates = remote ? await threads(visible, catalog, [], poll, machines) : await threads(paths, catalog);
        const t = candidates.all.find(row => ref(row) === input.id && (!selected || row.project === selected));
        if (!t || (legacy && !t.pinned)) return note("This thread is no longer available.");
        if (input.op === "follow") {
          const path = t.environmentId ?? paths[0];
          const current = access(scope());
          if (!path || (t.environmentId ? !current.machines?.[t.environmentId] :
            !current.visible.includes(path) || (current.catalog && current.catalog[path] !== t.projectId))) return unavailable;
          if (!input.enabled) {
            const id = target();
            if (id && id !== identity(t)) return note("You’re following a different thread.", "No change");
            follow.clear();
            return note("Ski will show your totals again.", "Unfollowed");
          }
          follow.set(path, current.catalog?.[path], identity(t), now());
          return note("Cairn Ski shows this thread’s status. Turn on alerts under More.", "Following 8h");
        }
        if (input.op === "history" || input.op === "read") {
          if (t.environmentId && !access(scope()).machines?.[t.environmentId]) return unavailable;
          const messages = await providers.history(t);
          if (t.environmentId && !access(scope()).machines?.[t.environmentId]) return unavailable;
          if (input.op === "read")
            return {
              ...note(
                messages.find((m) => m.role === "assistant")?.text ?? "No recent reply.",
                idle(t) ? "Reply" : "Running",
              ),
              thread: idle(t),
            };
          return {
            detail: card(t),
            messages,
            link: phoneLink(t),
            followed: target() === identity(t),
            writable: paths.some(path => allowed.includes(path)) && canWrite(t),
            draft: draft && draft.until > now() ? draft.text : "",
          };
        }
        if (input.op === "reply" && input.revision !== revision(t)) return changed;
        if (sending || !canWrite(t)) return note("Open this thread on your phone.", "Busy");
        const text = input.text ?? (draft && draft.until > now() ? draft.text : undefined);
        if (!text) return note("Dictate a new draft and try again.", "Draft expired");
        const ticket = randomUUID();
        pending = { kind: "reply", thread: t, text, ticket, until: now() + 180000 };
        const permissions = t.runtimeMode === "full-access" ? "Full access" : t.runtimeMode;
        return {
          ticket,
          title: "Reply",
          text:
            t.project +
            " / " +
            shorten(t.title, 120) +
            "\n" +
            modelLabel(t.model) +
            " · " +
            permissions +
            "\n" +
            text,
        };
      }
      case "send": {
        const job = pending;
        if (!job || job.ticket !== input.ticket || sending)
          return note("Reopen the thread and review your message again.", "Review expired");
        pending = undefined;
        const key = createHash("sha256")
          .update(JSON.stringify([job.kind, job.kind === "new" ? job.ref : job.thread.threadId, job.text]))
          .digest("hex");
        const claim = () => deliveries.begin(job.ticket, key, now());
        sending = job.ticket;
        let result: ReturnType<typeof note> & { delivered?: boolean; opened?: { id: string; project: string } };
        try {
          if (job.kind === "new") {
            if (!allowed.includes(job.path) || (catalog?.[job.path] ?? job.path) !== job.ref)
              return unavailable;
            const blocked = claim();
            if (blocked) return blocked;
            const launched = await providers.start(job.ref, job.model, job.text);
            launches.add(launched);
            deliveries.confirm(job.ticket, "started");
            result = {
              ...note((job.path === scratch ? "Quick chat" : basename(job.path)) + " · " + models[job.model].label, "Thread started"),
              opened: { id: launched.threadId, project: basename(job.path) },
            };
          } else {
            const path = allowed.find((path) => basename(path) === job.thread.project);
            if (!path) return unavailable;
            const t = (await threads([path], catalog)).all.find((row) => row.threadId === job.thread.threadId);
            const current = access(scope());
            if (
              !t ||
              !canWrite(t) ||
              revision(t) !== revision(job.thread) ||
              job.until <= now() ||
              !current.visible.includes(path) ||
              (path !== scratch && !current.writable.includes(path)) ||
              current.catalog?.[path] !== catalog?.[path]
            )
              return changed;
            const blocked = claim();
            if (blocked) return blocked;
            const delivery = await providers.send(t, job.text);
            deliveries.confirm(job.ticket, delivery === "answered" || delivery === "queued" ? delivery : "sent");
            result =
              delivery === "answered"
                ? note(
                    "Your message answered a question. Check the thread on your phone.",
                    "Answered",
                  )
                : note(shorten(t.title, 120), delivery === "queued" ? "Queued" : "Sent");
          }
        } catch {
          result = checkDelivery;
        } finally {
          sending = undefined;
        }
        if (result !== checkDelivery) {
          clearDraft(job.text);
          result.delivered = true;
        }
        receipt = { ticket: job.ticket, result, until: now() + 180000 };
        return result;
      }
    }
  };
}
