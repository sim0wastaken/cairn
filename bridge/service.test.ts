import { request } from "node:http";
import { test, type TestContext } from "node:test";
import { once } from "node:events";
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { settings } from "./phone.ts";
import { Deliveries } from "./delivery.ts";
import { createT3 } from "./t3.ts";
import { Launches } from "./launches.ts";
import { Pairing } from "./pairing.ts";
import { Follow, digest } from "./storage.ts";
import { mkdtempSync, readFileSync, writeFileSync, rmSync, statSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { createService } from "./service.ts";
import { collect } from "./machines.ts";
import { forWatch, previewKey, skiKey, type Thread } from "./providers.ts";

async function setup(t: TestContext, uncertainStart = false, file?: string) {
  let now = 0;
  let thread: Thread = {
    project: "example",
    title: "Test",
    providerInstanceId: "claudeAgent",
    interactionMode: "default",
    threadId: randomUUID(),
    runtimeMode: "full-access",
    updatedAt: "2026-12-10T09:00:00Z",
    projectId: "alpha",
    latestRunId: "turn",
    model: "claude-opus-5-5",
    waitingForInput: false,
    pinned: true,
    status: "completed",
    settled: false,
    snoozed: false,
    parentThreadId: null,
    createdBy: "user",
  };
  const prompts: string[] = [];
  const sent: string[] = [];
  const others: Thread[] = [];
  const linked: Thread[] = [];
  const offline = new Set<string>();
  const config = {
    origin: "https://example.test",
    clients: ["100.64.0.2"],
    login: "owner",
    watchKey: "a".repeat(64),
    projects: ["/example"],
  };
  if (file) writeFileSync(file, JSON.stringify(config));
  const store = file ? settings(file) : undefined;
  const server = createService(
    config,
    {
      ask: async (text) => {
        prompts.push(text);
        return "Sul Garmin";
      },
      listThreads: async (paths, catalog, machines) => {
        if (catalog && machines) {
          return collect(async (name, args) => {
            const id = args.environmentId;
            if (typeof id === "string" && offline.has(id)) throw new Error("Machine offline");
            const rows = id ? linked.filter(r => r.environmentId === id) : [thread];
            return name === "t3_project_list" ? {
              projects: rows.map(r => ({ id: r.projectId, title: r.project, workspaceRoot: "/" + r.project })),
              nextCursor: null,
            } : { threads: rows, nextCursor: null };
          }, paths, catalog, machines);
        }
        return {
          rows: [thread, ...others].filter(row => paths.some(p => !offline.has(p) && p.endsWith("/"+row.project))),
          missing: paths.filter(path => offline.has(path)),
        };
      },
      history: async () => [{ role: "assistant", text: "Pronto" }],
      start: async (path, model, text) => {
        sent.push([path, model, text].join("|"));
        if (uncertainStart) throw new Error("timeout");
        return { threadId: thread.threadId, projectId: thread.projectId };
      },
      send: async (dest, text) => {
        sent.push(dest.threadId + "/" + text);
        return dest.status === "running" ? "queued" : "sent";
      },
    },
    () => now,
    store?.read,
    undefined,
    (client) => client === "127.0.0.1",
    store?.save,
    undefined,
    new Pairing(config.watchKey, file && file + ".devices"),
    new Deliveries(file && file + ".delivery"),
  );
  server.listen(0, "127.0.0.1");
  t.after(() => server.close());
  await once(server, "listening");
  const addr = server.address();
  assert(addr && typeof addr !== "string");
  const post = (body: string, url = "/watch", headers: Record<string, string> = {}) =>
    new Promise<Response>((resolve, reject) => {
      const req = request(
        {
          hostname: "127.0.0.1",
          port: addr.port,
          path: url,
          method: "POST",
          headers: {
            host: "example.test",
            "tailscale-user-login": "owner",
            "x-forwarded-for": "100.64.0.2",
            ...(url === "/watch" ? { authorization: "Bearer " + config.watchKey } : { "x-cairn": "shortcut" }),
            ...headers,
          },
        },
        (res) => {
          let data = "";
          res.setEncoding("utf8").on("data", (chunk) => (data += chunk));
          res.on("end", () => resolve(new Response(data, { status: res.statusCode })));
        },
      );
      req.on("error", reject).end(body);
    });
  const watch = async (input: object) => {
    const res = await post(JSON.stringify(input));
    assert.equal(res.status, 200);
    return res.json() as Promise<Record<string, unknown>>;
  };
  return {
    watch,
    post,
    offline,
    sent,
    prompts,
    config,
    projects: config.projects,
    id: thread.threadId,
    link: (patch: Partial<Thread>) => linked.push({ ...thread, ...patch }),
    add: (patch: Partial<Thread>) => others.push({ ...thread, threadId: randomUUID(), ...patch }),
    advance: (ms: number) => (now += ms),
    update: (patch: Partial<Thread>) => (thread = { ...thread, ...patch }),
  };
}

test("only allowlisted clients with the watch credential can read or send", async (t) => {
  const { post, prompts, sent } = await setup(t);
  const list = JSON.stringify({ op: "list" });
  assert.equal((await post("idea", "/ask", { host: "untrusted.test" })).status, 403);
  assert.equal((await post(list, "/watch", { "x-forwarded-for": "100.64.0.2, 100.64.0.3" })).status, 403);
  assert.equal((await post(list, "/watch", { "tailscale-user-login": "stranger" })).status, 403);
  assert.equal((await post(list, "/watch", { authorization: "", "x-cairn": "shortcut" })).status, 401);
  assert.equal((await post("idea", "/ask", { "x-cairn": "" })).status, 401);
  assert.equal((await post(JSON.stringify({ op: "ask", text: "x".repeat(501) }))).status, 400);
  assert.equal((await post(JSON.stringify({ op: "send", id: randomUUID(), text: "x" }))).status, 400);
  assert.deepEqual([prompts, sent], [[], []]);
});

test("voice stages only, confirmation sends the exact reviewed text once, including concurrent replay", async (t) => {
  const { post, watch, sent, id } = await setup(t);
  await post("Caffè e tè?", "/draft");
  assert.equal((await watch({ op: "list" })).draft, true);
  const review = await watch({ op: "prepare", id });
  assert.match(String(review.text), /Full access[\s\S]+Caffè e tè\?/);
  await post("Different message", "/draft");
  assert.deepEqual(sent, []);
  await Promise.all([1, 2].map(() => watch({ op: "send", ticket: review.ticket })));
  assert.deepEqual(sent, [id + "/Caffè e tè?"]);
});

test("a stale, changed, busy or unpinned thread cannot accept confirmation", async (t) => {
  const { watch, sent, id, update, advance, post } = await setup(t);
  const review = () => watch({ op: "prepare", id, text: "test" });
  const send = (ticket: unknown) => watch({ op: "send", ticket });
  const first = await review();
  advance(180001);
  await send(first.ticket);
  for (const patch of [
    { updatedAt: "new" },
    { status: "running" },
    { waitingForInput: true },
    { pinned: false },
    { runtimeMode: "approval-required" },
    { settled: true },
    { parentThreadId: randomUUID() },
  ]) {
    update({
      updatedAt: "first",
      status: "completed",
      waitingForInput: false,
      pinned: true,
      runtimeMode: "full-access",
      settled: false,
      parentThreadId: null,
    });
    const { ticket } = await review();
    update(patch);
    await send(ticket);
  }
  await post("bozza", "/draft");
  advance(900001);
  update({ parentThreadId: null });
  assert.equal((await watch({ op: "prepare", id })).ticket, undefined);
  assert.deepEqual(sent, []);
});

test("follow-ups use the displayed answer, never a newer conversation or an expired one", async (t) => {
  const { watch, post, prompts, advance } = await setup(t);
  await post("Dove?", "/ask");
  const { reply } = await watch({ op: "latest" });
  const follow = await watch({ op: "ask", text: "Dimmi di più", reply });
  assert.deepEqual(JSON.parse(prompts[1]!), {
    turns: [{ question: "Dove?", answer: "Sul Garmin" }],
    question: "Dimmi di più",
  });
  await watch({ op: "ask", text: "Stale", reply });
  advance(1800001);
  await watch({ op: "ask", text: "Expired", reply: follow.reply });
  assert.equal(prompts.length, 2);
});

test("the board includes unpinned work, hides children, and always leaves questions to the phone", async (t) => {
  const { watch, id, update, sent } = await setup(t);
  const target = { project: "example", id };
  const link = "https://app.t3.codes/threads/" + randomUUID() + "/" + id;
  update({ pinned: false, status: "running", waitingForInput: true, link });
  assert.equal((await watch({ op: "list" })).items, undefined);
  const board = await watch({ op: "board" });
  assert.equal(board.waiting, 1);
  assert.equal(board.running, 0);
  assert.equal(board.total, 1);
  const detail = await watch({ op: "history", ...target });
  assert.equal(detail.writable, false);
  assert.equal(detail.link, link);
  const revision = (detail.detail as { revision: string }).revision;
  assert.equal((await watch({ op: "reply", ...target, revision, text: "ok" })).ticket, undefined);
  update({ link: "https://another.test/" + id });
  assert.equal((await watch({ op: "history", ...target })).link, "");
  update({ parentThreadId: randomUUID() });
  assert.equal((await watch({ op: "board" })).total, 0);
  assert.deepEqual(sent, []);
});

test("a running thread cannot consume a queued reply as an answer", async (t) => {
  const { watch, id, update, sent } = await setup(t);
  const target = { project: "example", id };
  update({ status: "running" });
  const history = await watch({ op: "history", ...target });
  assert.equal(history.writable, false);
  const revision = (history.detail as { revision: string }).revision;
  assert.equal((await watch({ op: "reply", ...target, revision, text: "go" })).ticket, undefined);
  assert.deepEqual(sent, []);
});

test("new work is scoped to enabled projects and models, reviewed, and launched once", async (t) => {
  const { watch, post, sent, projects } = await setup(t);
  const action = { op: "new", project: "example", model: "sol", text: "test --flag" };
  assert.equal((await watch({ ...action, project: "../elsewhere" })).ticket, undefined);
  assert.equal((await post(JSON.stringify({ ...action, model: "other" }))).status, 400);
  const first = await watch(action);
  assert.match(String(first.text), /example.*GPT-6.2 Sol[\s\S]+full access[\s\S]+test --flag/);
  assert.deepEqual(sent, []);
  projects[0] = "/replaced";
  await watch({ op: "send", ticket: first.ticket });
  assert.deepEqual(sent, []);
  projects[0] = "/example";
  const review = await watch(action);
  const confirm = () => watch({ op: "send", ticket: review.ticket });
  await Promise.all([confirm(), confirm()]);
  assert.equal((await confirm()).title, "Thread started");
  assert.deepEqual(sent, ["/example|sol|test --flag"]);
});

test("user forks count, background agents stay hidden and browsing grants no send access", async (t) => {
  const { config, watch, update, add, sent, id } = await setup(t);
  const extra = randomUUID();
  const projectId = randomUUID();
  Object.assign(config, { catalog: { "/example": randomUUID(), "/extra": projectId }, browseAll: true });
  update({ parentThreadId: randomUUID(), relationshipToParent: "fork", status: "running" });
  add({ parentThreadId: randomUUID(), relationshipToParent: "subagent", status: "running" });
  add({ threadId: extra, project: "extra", projectId, status: "completed", parentThreadId: null, relationshipToParent: null });
  const board = await watch({ op: "board" });
  assert.deepEqual(board.projects, ["example", "extra"]);
  assert.deepEqual(board.writableProjects, ["example"]);
  assert.equal(board.running, 1);
  assert.equal(board.total, 2);
  const target = { id: extra, project: "extra" };
  const detail = await watch({ op: "history", ...target });
  assert.equal(detail.writable, false);
  const revision = (detail.detail as { revision: string }).revision;
  assert.equal((await watch({ op: "reply", ...target, revision, text: "go" })).ticket, undefined);
  assert.equal((await watch({ op: "new", project: "extra", model: "default", text: "go" })).ticket, undefined);
  assert.equal((await watch({ op: "prepare", id: extra, text: "go" })).ticket, undefined);
  update({ readOnly: true });
  assert.equal((await watch({ op: "history", id, project: "example" })).writable, false);
  Object.assign(config, { browseAll: false });
  assert.equal((await watch({ op: "board" })).total, 1);
  assert.equal((await watch({ op: "history", ...target })).detail, undefined);
  assert.deepEqual(sent, []);
});

test("a missing read-only project marks partial totals and preserves running work", async (t) => {
  const { config, watch, update, offline, post } = await setup(t);
  Object.assign(config, { catalog: { "/example": randomUUID(), "/extra": randomUUID() }, browseAll: true });
  update({ status: "running" });
  offline.add("/extra");
  const board = await watch({ op: "board" });
  assert.equal(board.running, 1);
  assert.equal(board.partial, true);
  assert.equal(board.chatProject, undefined);
  assert.equal((await watch({ op: "board", project: "extra" })).items, undefined);
  const ski = await post("{}", "/ski", { authorization: "Bearer " + skiKey(config.watchKey) });
  assert.equal((await ski.json()).partial, true);
  offline.add("/example");
  assert.equal((await watch({ op: "board" })).total, undefined);
});

test("Quick chat opens only its confirmed session in the configured scratch project", async (t) => {
  const { config, update, watch, id, sent } = await setup(t);
  const projectId = randomUUID();
  Object.assign(config, { catalog: { "/example": randomUUID() }, chatProjectId: projectId });
  update({ project: "scratch", projectId, createdBy: "agent" });
  const before = await watch({ op: "board" });
  assert.equal(before.chatProject, "scratch");
  assert.equal(before.total, 0);
  const action = { op: "new", project: "scratch", model: "default", text: "hey" };
  const first = await watch(action);
  assert.match(String(first.text), /No project.*Default model/);
  Object.assign(config, { chatProjectId: randomUUID() });
  assert.equal((await watch({ op: "send", ticket: first.ticket })).delivered, undefined);
  Object.assign(config, { chatProjectId: projectId });
  const { ticket } = await watch(action);
  assert.deepEqual(sent, []);
  const result = await watch({ op: "send", ticket });
  assert.deepEqual(result.opened, { id, project: "scratch" });
  assert.equal((await watch({ op: "board" })).total, 1);
  assert.equal((await watch({ op: "history", id, project: "scratch" })).writable, true);
  await watch({ op: "send", ticket });
  assert.deepEqual(sent, [projectId + "|default|hey"]);
});

test("watch copy keeps paragraphs and list items, omitting link targets and attachment metadata", () => {
  const sample = "## Result\n\n**Tests passed**. See [diff](https://example.test/abc).\n- One\n- Two\n<t3_context version=\"1\">\nprivate\n</t3_context>";
  assert.equal(forWatch(sample), "Result\nTests passed. See diff.\n• One\n• Two");
  assert.ok(Array.from(forWatch("👋".repeat(900))).length <= 700);
});

test("an uncertain start blocks the same prompt even under a newly reviewed ticket", async (t) => {
  const { watch, sent, advance } = await setup(t, true);
  const action = { op: "new", project: "example", model: "opus", text: "build" };
  async function submit() {
    const { ticket } = await watch(action);
    return watch({ op: "send", ticket });
  }
  assert.equal((await submit()).title, "Check delivery");
  assert.equal((await submit()).title, "Check delivery");
  assert.equal(sent.length, 1);
  advance(180001);
  await submit();
  assert.equal(sent.length, 2);
});

test("approval and plan mode turns are read-only while running, and a remapped project invalidates a launch", async (t) => {
  const { watch, id, update, config, sent } = await setup(t);
  const history = () => watch({ op: "history", project: "example", id });
  update({ status: "running", runtimeMode: "approval-required" });
  assert.equal((await history()).writable, false);
  update({ runtimeMode: "full-access", interactionMode: "plan" });
  assert.equal((await history()).writable, false);
  const catalog = { "/example": randomUUID() };
  Object.assign(config, { catalog });
  const review = await watch({ op: "new", project: "example", model: "opus", text: "build" });
  catalog["/example"] = randomUUID();
  await watch({ op: "send", ticket: review.ticket });
  assert.deepEqual(sent, []);
});

test("Ski and Siri expose only counts and cannot dispatch watch operations", async (t) => {
  const { config, post, watch, update, sent, prompts } = await setup(t);
  const review = await watch({ op: "new", project: "example", model: "opus", text: "private" });
  const payload = JSON.stringify({ op: "send", ticket: review.ticket });
  const auth = { authorization: "Bearer " + skiKey(config.watchKey) };
  update({ waitingForInput: true, title: "private title" });
  assert.equal((await watch({ op: "pulse" })).waitProject, "example");
  assert.equal((await post(payload, "/watch", auth)).status, 401);
  assert.equal((await post(payload, "/ski")).status, 401);
  assert.deepEqual(await (await post(payload, "/ski", auth)).json(), { running: 0, waiting: 1, total: 1 });
  assert.equal((await post(payload, "/brief", { "x-cairn": "" })).status, 401);
  assert.equal(
    await (await post(payload, "/brief")).text(),
    "1 thread needs you. 0 running.",
  );
  assert.deepEqual([sent, prompts], [[], []]);
});

for (const [kind, id] of [
  ["standard", "mcp:" + randomUUID()],
  ["keyed", "mcp:launch:" + "a".repeat(64)],
] as const) {
  test(`only exact ${kind} project-thread pairs launched by this watch join user work`, async (t) => {
    const { update, watch, sent } = await setup(t);
    const link = "https://app.t3.codes/threads/" + randomUUID() + "/" + encodeURIComponent(id);
    update({ createdBy: "agent", threadId: id, link });
    assert.equal((await watch({ op: "board" })).total, 0);
    const { ticket } = await watch({ op: "new", project: "example", model: "sol", text: "test" });
    assert.equal((await watch({ op: "send", ticket })).delivered, true);
    assert.equal((await watch({ op: "board" })).total, 1);
    const target = { id, project: "example" };
    const detail = await watch({ op: "history", ...target });
    assert.equal(detail.link, link);
    const revision = (detail.detail as { revision: string }).revision;
    const reply = await watch({ op: "reply", ...target, revision, text: "follow up" });
    await watch({ op: "send", ticket: reply.ticket });
    assert.equal(sent.at(-1), id + "/follow up");
    update({ threadId: randomUUID() });
    assert.equal((await watch({ op: "board" })).total, 0);
    update({ threadId: id, projectId: "unrelated" });
    assert.equal((await watch({ op: "board" })).total, 0);
  });
}

test("pulse identifies each turn and phase without exposing private thread content", async (t) => {
  const { update, watch, id } = await setup(t);
  update({ status: "running", title: "privateTitle" });
  const pulse = () => watch({ op: "pulse" });
  const first = await pulse();
  assert.ok(!JSON.stringify(first).includes(id));
  assert.ok(!JSON.stringify(first).includes("privateTitle"));
  update({ updatedAt: "2026-12-10T09:05:00Z", title: "renamed" });
  assert.deepEqual(await pulse(), first);
  update({ status: "completed" });
  const done = await pulse();
  assert.notDeepEqual(first.states, done.states);
  update({ latestRunId: "turn-2" });
  assert.notDeepEqual(done.states, (await pulse()).states);
});

test("one eight-hour follow surfaces a thread below questions and shares only its state with Ski", async (t) => {
  const { watch, post, update, config, id, add, sent, advance, projects } = await setup(t);
  const target = { id, project: "example" };
  const other = randomUUID();
  add({ threadId: other, status: "running" });
  const auth = { authorization: "Bearer " + skiKey(config.watchKey) };
  const ski = async () => (await post("{}", "/ski", auth)).json();
  const board = async () => (await watch({ op: "board" })).items as { id: string; key: string }[];
  const follow = (enabled: boolean, thread = id) => watch({ op: "follow", ...target, id: thread, enabled });
  assert.equal((await board())[0]?.id, other);
  await follow(true);
  assert.equal((await board())[0]?.id, id);
  assert.equal((await watch({ op: "history", ...target })).followed, true);
  assert.equal((await watch({ op: "pulse" })).focusKey, (await board())[0]?.key);
  assert.deepEqual(await ski(), { running: 1, total: 2, waiting: 0, focus: "ready" });
  update({ waitingForInput: true });
  assert.equal((await ski()).focus, "waiting");
  await follow(true, other);
  assert.equal((await follow(false)).title, "No change");
  assert.equal((await board())[0]?.id, id);
  assert.equal((await ski()).focus, "running");
  advance(8 * 3600000);
  assert.equal((await ski()).focus, undefined);
  await follow(true);
  await follow(false);
  assert.equal((await ski()).focus, undefined);
  await follow(true);
  projects[0] = "/different";
  assert.equal((await ski()).focus, undefined);
  assert.deepEqual(sent, []);
});

test("restarting preserves the original follow deadline and project identity", (t) => {
  const dir = mkdtempSync(join(tmpdir(), "cairn-test-"));
  t.after(() => rmSync(dir, { recursive: true }));
  const file = join(dir, "follow.json");
  const thread = digest(["project", "thread"]);
  const catalog = { "/example": "project" };
  const begin = () => new Follow(file).set("/example", "project", thread, 0);
  const current = (ms: number, scope = catalog) => new Follow(file).target(ms, ["/example"], scope);
  begin();
  assert.equal(statSync(file).mode & 0o777, 0o600);
  assert.equal(current(8 * 3600000 - 1), thread);
  assert.equal(current(8 * 3600000), undefined);
  begin();
  assert.equal(current(100, { "/example": "replacement" }), undefined);
  assert.equal(current(200), undefined);
});

test("Mac checks and failed requests cannot masquerade as successful phone syncs", async (t) => {
  const { post, config, advance, watch } = await setup(t);
  config.clients.push("127.0.0.1");
  const board = JSON.stringify({ op: "board" });
  const mac = { "x-forwarded-for": "127.0.0.1" };
  const status = async () => (await post(board, "/watch", { ...mac, "x-cairn": "diagnostic" })).json();
  const auth = { authorization: "Bearer " + skiKey(config.watchKey) };
  await post(board, "/watch", mac);
  await post("{}", "/ski", { ...mac, ...auth });
  await post("{}", "/ski");
  await post(board, "/watch", { authorization: "wrong" });
  const counts = { total: 1, running: 0, waiting: 0 };
  assert.deepEqual(await status(), { ...counts, boardAge: null, skiAge: null });
  await watch({ op: "board" });
  advance(3000);
  assert.deepEqual(await status(), { ...counts, boardAge: 3, skiAge: null });
  await post("{}", "/ski", auth);
  advance(2000);
  assert.deepEqual(await status(), { ...counts, boardAge: 5, skiAge: 2 });
});

test("phone edits are private, versioned and picked up by the installed app without sending", async (t) => {
  const dir = mkdtempSync(join(tmpdir(), "cairn-test-"));
  t.after(() => rmSync(dir, { recursive: true }));
  const file = join(dir, "config.json");
  const { config, post, watch, sent, prompts, advance } = await setup(t, false, file);
  const phone = (data: object, headers = {}) => post(JSON.stringify(data), "/phone", {
    origin: config.origin, "x-cairn": "phone", "content-type": "application/json", ...headers,
  });
  const load = { op: "load" };
  for (const bad of [{ origin: "https://other.test" }, { "x-cairn": "" }, { "x-forwarded-for": "bad" }]) {
    assert.equal((await phone(load, bad)).status, 403);
  }
  const first = await (await phone(load)).json();
  assert.deepEqual(Object.keys(first).sort(), ["boardAge", "current", "quick", "revision", "skiAge"]);
  assert.equal(first.current, false);
  const quick = first.quick.map(() => ({ title: "Test", text: "山".repeat(500) }));
  const edit = { op: "save", quick, revision: first.revision };
  for (const bad of [{ ...edit, projects: ["/bad"] }, { ...edit, quick: [] }, { op: "send", ticket: randomUUID() }]) {
    assert.equal((await phone(bad)).status, 400);
  }
  assert.equal((await phone(edit)).status, 200);
  assert.equal((await phone(edit)).status, 409);
  assert.deepEqual(settings(file).read(), { ...config, quick });
  assert.equal(statSync(file).mode & 0o777, 0o600);
  assert.equal((await (await phone(load)).json()).current, false);
  await phone({ op: "draft", text: "Idea" });
  const board = await watch({ op: "board" });
  assert.deepEqual(board.quick, quick);
  assert.equal(board.draft, "Idea");
  assert.equal((await (await phone(load)).json()).current, true);
  advance(900001);
  assert.equal((await watch({ op: "board" })).draft, "");
  assert.deepEqual([sent, prompts], [[], []]);
});

test("only the Mac issues single-use pairing codes, scoped, replaceable and revocable across restarts", async (t) => {
  const dir = mkdtempSync(join(tmpdir(), "cairn-test-"));
  t.after(() => rmSync(dir, { recursive: true }));
  const file = join(dir, "config.json");
  const { config, post, advance } = await setup(t, false, file);
  config.clients.push("127.0.0.1");
  const mac = { authorization: "Bearer " + config.watchKey, "x-forwarded-for": "127.0.0.1", "x-cairn": "issue" };
  const issue = async (role: string) => (await (await post("", "/pair/" + role, mac)).json()).code;
  const redeem = (role: string, code: string) => post("{}", "/pair/" + role, { authorization: "Pair " + code });
  assert.equal((await post("", "/pair/watch", { ...mac, "x-forwarded-for": "100.64.0.2" })).status, 401);
  assert.equal((await post("", "/pair/watch", { ...mac, authorization: "" })).status, 401);
  const expired = await issue("watch");
  advance(600000);
  assert.equal((await redeem("watch", expired)).status, 401);
  const code = await issue("watch");
  assert.match(code, /^[a-f0-9]{32}$/);
  assert.equal((await redeem("ski", code)).status, 401);
  const replies = await Promise.all([redeem("watch", code), redeem("watch", code)]);
  assert.deepEqual(replies.map(r => r.status).sort(), [200,401]);
  const key = (await replies.find(r=>r.ok)!.json()).key;
  const watch = { authorization: "Bearer " + key };
  const ski = { authorization: "Bearer " + (await (await redeem("ski", await issue("ski"))).json()).key };
  const board = JSON.stringify({ op: "board" });
  assert.equal((await post(board, "/watch", ski)).status, 401);
  assert.equal((await post(board, "/ski", watch)).status, 401);
  assert.equal((await post(board, "/watch", watch)).status, 200);
  assert.equal((await post("", "/pair/ski", { ...mac, ...watch })).status, 401);
  assert.equal(statSync(file + ".devices").mode & 0o777, 0o600);
  assert.ok(!readFileSync(file + ".devices", "utf8").includes(key));
  const next = await setup(t, false, file);
  next.config.clients.push("127.0.0.1");
  assert.equal((await next.post(board, "/watch", watch)).status, 200);
  assert.equal((await next.post("", "/pair/watch", { ...mac, "x-cairn": "revoke" })).status, 200);
  assert.equal((await next.post(board, "/watch", watch)).status, 401);
  assert.equal((await next.post("{}", "/ski", ski)).status, 200);
  const replacement = (await (await next.post("", "/pair/ski", mac)).json()).code;
  await next.post("", "/pair/ski", { authorization: "Pair " + replacement });
  assert.equal((await next.post("{}", "/ski", ski)).status, 401);
});

test("receipt recovery and uncertain send protection survive restarts without storing prompts", async t => {
  const dir = mkdtempSync(join(tmpdir(), "cairn-test-"));
  t.after(() => rmSync(dir, { recursive: true }));
  const file = join(dir, "config.json");
  const good = await setup(t, false, file);
  const action = { op: "new", project: "example", model: "default", text: "private-message" };
  const { ticket } = await good.watch(action);
  await good.watch({ op: "send", ticket });
  const lost = await setup(t, true, file);
  assert.equal((await lost.watch({ op: "receipt", ticket })).delivered, true);
  assert.equal((await lost.watch({ op: "send", ticket })).delivered, true);
  const different = { ...action, text: "a different private prompt" };
  const unknown = await lost.watch(different);
  await lost.watch({ op: "send", ticket: unknown.ticket });
  assert.equal(lost.sent.length, 1);
  const next = await setup(t, false, file);
  assert.equal((await next.watch({ op: "receipt", ticket: unknown.ticket })).title, "Check delivery");
  for (const item of [action, different]) {
    const review = await next.watch(item);
    assert.equal((await next.watch({ op: "send", ticket: review.ticket })).title,
      item === action ? "Already sent" : "Check delivery");
  }
  assert.deepEqual(next.sent, []);
  const saved = readFileSync(file + ".delivery", "utf8");
  assert.ok(!saved.includes(String(ticket)) && !saved.includes("private"));
  next.advance(900000);
  assert.equal((await next.watch({ op: "receipt", ticket })).delivered, undefined);
});

test("simultaneous board and pulse reads share a fetch, never stale results", async () => {
  let lists = 0;
  const gate = Promise.withResolvers<void>();
  const unexpected = () => { throw new Error("Unexpected operation"); };
  const board = createT3(() => ({ projects: ["/example"] }), {
    async listThreads() { lists++; await gate.promise; return { rows: [], missing: [] }; },
    start: unexpected, send: unexpected, history: unexpected,
  }, Date.now, new Launches(), new Follow(), new Deliveries());
  const read = (op: "board" | "pulse") => board({ op }, undefined, unexpected);
  const reads = [read("board"), read("pulse")];
  assert.equal(lists, 1);
  gate.resolve();
  await Promise.all(reads);
  await read("pulse");
  assert.equal(lists, 2);
});

test("a receipt remains pending until the CLI finishes, then confirms without a retry", async () => {
  const started = Promise.withResolvers<void>();
  const finish = Promise.withResolvers<void>();
  const unexpected = () => { throw new Error("Unexpected operation"); };
  const dispatch = createT3(() => ({ projects: ["/example"] }), {
    async start() {
      started.resolve();
      await finish.promise;
      return { projectId: randomUUID(), threadId: randomUUID() };
    },
    send: unexpected, history: unexpected, listThreads: unexpected,
  }, Date.now, new Launches(), new Follow(), new Deliveries());
  const review = await dispatch({ op: "new", project: "example", model: "default", text: "example" }, undefined, unexpected);
  assert.ok("ticket" in review && review.ticket);
  const ticket = review.ticket;
  const delivery = dispatch({ op: "send", ticket }, undefined, () => {});
  await started.promise;
  const pending = await dispatch({ op: "receipt", ticket }, undefined, unexpected);
  assert.ok("pending" in pending && pending.pending);
  finish.resolve();
  await delivery;
  const receipt = await dispatch({ op: "receipt", ticket }, undefined, unexpected);
  assert.ok("delivered" in receipt && receipt.delivered);
});

test("linked copies of the same project and thread stay distinct, readable, followable and read-only", async t => {
  const { config, watch, post, update, link, offline, id, sent } = await setup(t);
  const a = randomUUID(), b = randomUUID(), projectId = randomUUID();
  Object.assign(config, { catalog: { "/example": projectId }, browseAll: true, machines: { [a]: "north", [b]: "south" } });
  update({ projectId });
  link({ environmentId: a, link: "[Test](t3-thread://v2/" + a + "/" + id + ")" });
  link({ environmentId: b, status: "running", projectId: "mcp:" + randomUUID() });
  link({ environmentId: b, threadId: randomUUID(), relationshipToParent: "subagent", status: "running" });
  const board = await watch({ op: "board" });
  const items = board.items as { id: string; project: string; key: string; revision: string }[];
  assert.equal(board.running, 1);
  assert.equal(board.total, 3);
  assert.deepEqual(board.writableProjects, ["example"]);
  assert.equal(new Set(items.map(i => i.key)).size, 3);
  const north = items.find(i => i.project === "example · north")!;
  const target = { id: north.id, project: north.project };
  const detail = await watch({ op: "history", ...target });
  assert.equal(detail.writable, false);
  assert.equal(detail.link, "https://app.t3.codes/threads/" + a + "/" + id);
  assert.equal((await watch({ op: "board", project: north.project })).total, 1);
  assert.equal((await watch({ op: "history", ...target, project: "example" })).detail, undefined);
  const reply = { op: "reply", ...target, text: "go", revision: north.revision };
  assert.equal((await post(JSON.stringify(reply))).status, 400);
  assert.equal((await watch({ ...reply, id })).ticket, undefined);
  assert.equal((await watch({ op: "new", project: north.project, text: "go", model: "default" })).ticket, undefined);
  await watch({ op: "follow", ...target, enabled: true });
  assert.equal((await watch({ op: "pulse" })).focusKey, north.key);
  offline.add(a);
  const partial = await watch({ op: "board" });
  assert.equal(partial.partial, true);
  assert.equal(partial.total, 2);
  assert.equal(partial.focus, undefined);
  const diagnostic = await post(JSON.stringify({ op: "board" }), "/watch", { "x-cairn": "diagnostic" });
  assert.deepEqual((await diagnostic.json()).missingMachines, ["north"]);
  assert.equal(partial.missingMachines, undefined);
  assert.equal((await watch({ op: "board", project: "example" })).partial, undefined);
  offline.clear();
  assert.equal((await watch({ op: "pulse" })).focusKey, north.key);
  Object.assign(config, { browseAll: false });
  assert.equal((await watch({ op: "board" })).total, 1);
  assert.equal((await watch({ op: "history", ...target })).detail, undefined);
  assert.deepEqual(sent, []);
});

test("preview is confined to local reads and leaves pending sends and phone sync timestamps intact", async t => {
  const { config, post, watch, id, sent } = await setup(t);
  const headers = { authorization: "Bearer " + previewKey(config.watchKey) };
  config.clients.push("127.0.0.1");
  const board = JSON.stringify({ op: "board" });
  assert.equal((await post(board, "/watch", headers)).status, 401);
  const skiHeaders = { authorization: "Bearer " + previewKey(config.watchKey, "ski") };
  assert.equal((await post("{}", "/ski", skiHeaders)).status, 401);
  const local = { "x-forwarded-for": "127.0.0.1" };
  assert.equal((await post(board, "/watch", { ...local, ...skiHeaders })).status, 401);
  const ski = await post("{}", "/ski", { ...local, ...skiHeaders });
  assert.deepEqual(await ski.json(), { total: 1, running: 0, waiting: 0 });
  const preview = async (input: object) => (await post(JSON.stringify(input), "/watch", {
    ...headers, "x-forwarded-for": "127.0.0.1",
  })).json();
  assert.equal((await preview({ op: "board" })).total, 1);
  assert.equal((await preview({ op: "history", id, project: "example" })).detail.id, id);
  const check = await post(board, "/watch", { "x-cairn": "diagnostic" });
  assert.equal((await check.json()).boardAge, null);
  const action = { op: "new", project: "example", model: "default", text: "run" };
  const { ticket } = await watch(action);
  for (const input of [action, { op: "send", ticket }, { op: "follow", id, project: "example", enabled: true }]) {
    assert.equal((await preview(input)).title, "Read-only preview");
  }
  assert.deepEqual(sent, []);
  assert.equal((await watch({ op: "send", ticket })).delivered, true);
});
