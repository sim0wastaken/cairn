import { randomUUID } from "node:crypto";
import { createServer, type IncomingMessage } from "node:http";
import { networkInterfaces } from "node:os";
import { z } from "zod";
import { configSchema, previewKey, prompt, skiKey } from "./providers.ts";
import { editor, phoneRequest, revision, type settings } from "./phone.ts";
import defaults from "./quick.json" with { type: "json" };
import { Deliveries } from "./delivery.ts";
import { Follow } from "./storage.ts";
import { matches, Pairing } from "./pairing.ts";
import { Launches } from "./launches.ts";
import { createT3, note, request, type ThreadProviders } from "./t3.ts";

type Config = z.infer<typeof configSchema>;
type Providers = ThreadProviders & Pick<typeof import("./providers.ts"), "ask">;
const minute = 60_000;

export function createService(
  config: Config,
  providers: Providers,
  now = Date.now,
  scope = () => config,
  launches = new Launches(),
  isLocal = (client: string) =>
    Object.values(networkInterfaces())
      .flat()
      .some((entry) => entry?.address === client),
  save?: ReturnType<typeof settings>["save"],
  follow = new Follow(),
  pairing = new Pairing(config.watchKey),
  deliveries = new Deliveries(),
) {
  const ski = skiKey(config.watchKey);
  const preview = "Bearer " + previewKey(config.watchKey);
  const skiPreview = "Bearer " + previewKey(config.watchKey, "ski");
  const host = new URL(config.origin).host;
  let latest:
    { text: string; until: number; reply: string; turns: { question: string; answer: string }[] } | undefined;
  let draft: { text: string; until: number } | undefined;
  const t3 = createT3(scope, providers, now, launches, follow, deliveries);
  // An installer check or simulator refresh on the Mac must never count as a phone sync.
  const syncs: { board?: number; ski?: number; revision?: string } = {};

  function age(time?: number) {
    return time === undefined ? null : Math.max(0, Math.floor((now() - time) / 1000));
  }
  let asking = false;
  let requests: number[] = [];
  let questions: number[] = [];

  function stage(text: string) {
    draft = { text, until: now() + 15 * minute };
    return note("Draft ready for 15 minutes. Review it on your watch.");
  }

  async function ask(text: string, reply?: string) {
    if (reply && (reply !== latest?.reply || latest.until <= now())) {
      return note("The conversation changed. Open Last answer.", "Expired");
    }
    const turns = reply && latest ? latest.turns : [];
    questions = questions.filter((ts) => ts > now() - minute);
    if (asking || questions.length >= 5) return note("Give it a moment and try again.", "Busy");
    asking = true;
    questions.push(now());
    try {
      const answer = await providers.ask(turns.length ? JSON.stringify({ turns, question: text }) : text);
      latest = {
        text: answer,
        until: now() + 30 * minute,
        reply: randomUUID(),
        turns: [...turns.slice(-2), { question: text, answer }],
      };
      return { ...note(answer, "Reply"), reply: latest.reply };
    } catch {
      return note("Claude did not respond. Try again shortly.", "Error");
    } finally {
      asking = false;
    }
  }

  async function watch(input: z.infer<typeof request>) {
    switch (input.op) {
      case "ask":
        return ask(input.text, input.reply);
      case "latest":
        return latest
          ? { ...note(latest.text, "Reply"), reply: latest.reply }
          : note("No answer in the last 30 minutes.");
      default:
        return t3(input, draft, (text) => {
          if (draft?.text === text) draft = undefined;
        });
    }
  }

  return createServer({ requestTimeout: 10_000, headersTimeout: 5000 }, async (req, res) => {
    const voice = req.url === "/ask" || req.url === "/draft" || req.url === "/brief";
    const finish = (status: number, result: object) => {
      res.writeHead(status, {
        "Cache-Control": "no-store",
        "Content-Type": voice ? "text/plain; charset=utf-8" : "application/json",
      });
      res.end(voice && "text" in result ? String(result.text) : JSON.stringify(result));
    };
    // Already-imported Siri shortcuts and earlier installers use the original header.
    const source = req.headers["x-cairn"] ?? req.headers["x-simo"];
    const phone = req.url === "/phone";
    const pair = req.url === "/pair/watch" ? "watch" : req.url === "/pair/ski" ? "ski" : undefined;
    const home = req.method === "GET" && req.url === "/";
    if (!home && (req.method !== "POST" || (!voice && !phone && !pair && req.url !== "/watch" && req.url !== "/ski")))
      return finish(404, note("Route not found."));
    const client = String(req.headers["x-forwarded-for"]).split(",").at(-1)?.trim();
    if (
      req.headers.host !== host ||
      req.headers["tailscale-user-login"] !== config.login ||
      !client ||
      !config.clients.includes(client)
    ) {
      return finish(403, note("This device does not have access."));
    }
    const simulator = (req.url === "/watch" || req.url === "/ski") &&
      matches(req.headers.authorization ?? "", req.url === "/ski" ? skiPreview : preview) && isLocal(client);
    if (home) return editor(res);
    if (phone) {
      if (req.headers.origin !== config.origin || source !== "phone" ||
          req.headers["content-type"] !== "application/json") {
        return finish(403, note("Open Cairn on this device."));
      }
    } else if (!pair) {
      // The custom voice header forces a preflight for cross-origin browser requests.
      const role = req.url === "/ski" ? "ski" : "watch";
      const header = req.headers.authorization ?? "";
      const valid = simulator || (voice ? source === "shortcut" :
        matches(header, "Bearer " + (role === "ski" ? ski : config.watchKey)) || pairing.accepts(role, header));
      if (!valid) return finish(401, note("Access denied."));
    }
    if (latest && latest.until <= now()) latest = undefined;
    if (draft && draft.until <= now()) draft = undefined;
    requests = requests.filter((ts) => ts > now() - minute);
    if (requests.length >= 40) return finish(429, note("Try again in a minute."));
    requests.push(now());
    try {
      const body = await readBody(req, phone ? 8192 : 4096);
      if (pair) {
        const result = pairing.exchange(pair, req.headers.authorization ?? "",
          typeof source === "string" ? source : undefined, isLocal(client), now());
        return result ? finish(200, result) : finish(401, note("Get a new pairing code on your Mac."));
      }
      if (phone) {
        const input = phoneRequest.safeParse(JSON.parse(body));
        if (!input.success) return finish(400, note("Check the shortcut titles and prompts."));
        if (input.data.op === "draft") return finish(200, stage(input.data.text));
        const current = scope();
        let quick = current.quick ?? defaults;
        if (input.data.op === "save") {
          if (!save) return finish(503, note("Saving is unavailable."));
          if (revision(quick) !== input.data.revision)
            return finish(409, note("Your shortcuts changed on another device. Copy your edits before reloading."));
          quick = input.data.quick;
          save(current, quick);
        }
        const id = revision(quick);
        return finish(200, {
          quick, revision: id, current: syncs.revision === id,
          boardAge: age(syncs.board), skiAge: age(syncs.ski),
        });
      }
      if (req.url === "/brief" || req.url === "/ski") {
        const result = await watch({ op: "pulse" });
        if (!("total" in result)) return finish(200, note("Cairn could not read threads on your Mac."));
        if (req.url === "/ski") {
          if (!isLocal(client)) syncs.ski = now();
          return finish(200, {
            running: result.running, waiting: result.waiting, total: result.total, focus: result.focus, partial: result.partial,
          });
        }
        if (result.partial) return finish(200, note(`Some projects are unavailable. ${result.waiting} waiting in the rest.`));
        const waiting = result.waiting === 0 ? "Nothing needs you." :
          result.waiting === 1 ? "1 thread needs you." : result.waiting + " threads need you.";
        const summary = result.total ? waiting + " " + result.running + " running." : "No open threads.";
        return finish(200, note(summary + (draft ? " A draft is ready on your watch." : "")));
      }
      if (voice) {
        const data = prompt.safeParse(body);
        if (!data.success) return finish(200, note("Dictate a message up to 500 characters."));
        if (req.url === "/ask") return finish(200, await ask(data.data));
        return finish(200, stage(data.data));
      }
      const parsed = request.safeParse(JSON.parse(body));
      if (!parsed.success) return finish(400, note("Invalid request."));
      if (simulator && !["board", "history", "pulse"].includes(parsed.data.op)) {
        return finish(200, note("Use your watch to make changes.", "Read-only preview"));
      }
      const result = await watch(parsed.data);
      if (parsed.data.op === "board" && "total" in result && "quick" in result && "missingMachines" in result) {
        if (source === "diagnostic") {
          return finish(200, {
            total: result.total,
            running: result.running,
            waiting: result.waiting,
            partial: result.partial,
            missingMachines: result.missingMachines,
            boardAge: age(syncs.board),
            skiAge: age(syncs.ski),
          });
        }
        if (!isLocal(client)) {
          syncs.board = now();
          syncs.revision = revision(result.quick);
        }
        const { missingMachines, ...board } = result;
        return finish(200, board);
      }
      return finish(200, result);
    } catch (e) {
      if (e instanceof SyntaxError || e instanceof RangeError)
        return finish(400, note("Invalid request."));
      if (pair) return finish(503, note("Pairing unavailable."));
      if (phone) return finish(503, note("Settings unavailable. Try again shortly."));
      return finish(200, note("Check the connection to your Mac.", "Mac offline"));
    }
  });
}

async function readBody(req: IncomingMessage, limit: number) {
  const chunks: Buffer[] = [];
  let length = 0;
  for await (const chunk of req) {
    length += chunk.length;
    if (length > limit) throw new RangeError();
    chunks.push(chunk);
  }
  return Buffer.concat(chunks).toString("utf8");
}
