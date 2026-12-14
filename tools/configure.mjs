import { execFileSync } from "node:child_process";
import { randomBytes } from "node:crypto";
import { existsSync, mkdirSync, writeFileSync, readFileSync, symlinkSync } from "node:fs";
import { saveJson } from "../bridge/storage.ts";
import { z } from "zod";
import { configSchema, projectId, shorten } from "../bridge/providers.ts";
import { homedir } from "node:os";
import { join, basename } from "node:path";

const dir = join(homedir(), "Library/Application Support/Cairn");
const previous = join(homedir(), "Library/Application Support/Simo Garmin");
if (!existsSync(dir) && existsSync(join(previous, "config.json"))) {
  if (!existsSync(join(previous, "developer_key.der"))) throw new Error("Restore the original Garmin signing key first.");
  symlinkSync(previous, dir, "dir");
}
const file = join(dir, "config.json");
if (process.argv[2] === "--upgrade") {
  configSchema.parse(JSON.parse(readFileSync(file, "utf8")));
  if (!existsSync(join(dir, "developer_key.der"))) throw new Error("Restore the original Garmin signing key first.");
  console.log("Cairn will use your existing projects, credentials and Garmin signing key.");
  process.exit(0);
}
mkdirSync(dir, { recursive: true, mode: 0o700 });
if (process.argv[2] === "--machines") {
  const selection = process.argv.slice(3);
  const off = selection.length === 1 && selection[0] === "off";
  const link = z.object({ environmentId: z.uuid(), label: z.string().min(1), status: z.string() });
  const links = off ? [] : link.array()
    .parse(JSON.parse(execFileSync("t3", ["environment", "list", "--json"], { encoding: "utf8", timeout: 15000 })));
  const current = configSchema.parse(JSON.parse(readFileSync(file, "utf8")));
  if (!selection.length) {
    for (const link of links) console.log(link.label, link.status, current.machines?.[link.environmentId] ? (current.browseAll ? "included" : "hidden") : "off");
    console.log("Choose all, off, or a list of linked machine names.");
    process.exit(0);
  }
  const all = selection.length === 1 && selection[0] === "all";
  if (!off && !current.catalog) throw new Error("Run catalog before adding linked machines.");
  if (!off && !all && selection.some(name => links.filter(l => l.label === name).length !== 1))
    throw new Error("Use a unique linked machine name.");
  const chosen = off ? [] : links.filter(l => all || selection.includes(l.label));
  if (!off && !chosen.length) throw new Error("No linked machines found. Check T3 Code first.");
  const machines = off ? undefined : Object.fromEntries(chosen.map(l => [l.environmentId, shorten(l.label, 32)]));
  saveJson(file, configSchema.parse({ ...current, machines, browseAll: off ? current.browseAll : true }));
  console.log(off ? "Linked machines removed." : "Showing all catalog projects and " + chosen.length + " linked machines. Write access is unchanged.");
  process.exit(0);
}
if (["--catalog", "--discover"].includes(process.argv[2])) {
  const local = process.argv[2] === "--discover";
  const source = local ? { projects: JSON.parse(execFileSync("/usr/bin/sqlite3", [
    "-readonly", "-json", join(homedir(), ".t3/userdata/statev2.sqlite"),
    "SELECT project_id AS id, workspace_root AS workspaceRoot FROM projection_projects WHERE archived_at IS NULL AND deleted_at IS NULL ORDER BY workspace_root",
  ], { encoding: "utf8" }) || "[]") } : JSON.parse(readFileSync(0, "utf8"));
  const snapshot = z
    .object({
      projects: z.array(
        z.object({
          id: projectId,
          workspaceRoot: z.string().startsWith("/"),
          archivedAt: z.string().nullish(),
          deletedAt: z.string().nullish(),
        }),
      ),
    })
    .parse(source);
  const active = snapshot.projects.filter((p) => !p.deletedAt && !p.archivedAt);
  const scratch = join(homedir(), ".t3", "scratch");
  const chatProjectId = active.find(p => p.workspaceRoot === scratch)?.id;
  const entries = active.filter(p => p.workspaceRoot !== scratch);
  const roots = new Set(entries.map((p) => basename(p.workspaceRoot)));
  if (chatProjectId && roots.has(basename(scratch))) throw new Error("The name scratch is reserved for Quick chat.");
  if (roots.size !== entries.length || [...roots].some((name) => !name || name.length > 60)) {
    throw new Error("Use distinct project names of 1–60 characters");
  }
  const catalog = Object.fromEntries(entries.map((p) => [p.workspaceRoot, p.id]));
  const current = configSchema.parse(JSON.parse(readFileSync(file, "utf8")));
  if (
    current.projects.some((path) => !catalog[path] || (current.catalog && catalog[path] !== current.catalog[path]))
  ) {
    throw new Error("Catalog must preserve every enabled project and its ID");
  }
  if (current.chatProjectId && current.chatProjectId !== chatProjectId) {
    throw new Error("The Quick chat workspace changed. Check the T3 Code environment.");
  }
  const updated = configSchema.parse({ ...current, catalog, chatProjectId });
  saveJson(file, updated);
  console.log(entries.length, "projects available in Projects,", current.projects.length, "enabled");
  process.exit(0);
}
const info = JSON.parse(execFileSync("tailscale", ["status", "--json"], { encoding: "utf8" }));
const host = info.Self.DNSName.replace(/\.$/, "");
if (!host.endsWith(".ts.net")) throw new Error("Enable Tailscale MagicDNS");
const projects = process.argv.slice(2);
if (!projects.length) throw new Error("Specify at least one local project");
const names = projects.map(path => basename(path));
if (new Set(names).size !== names.length || names.some(name => !name || name.length>60 || name==="scratch")) {
  throw new Error("Use distinct project names of 1–60 characters. The name scratch is reserved for Quick chat.");
}
const phones = Object.values(info.Peer ?? {}).filter(p =>
  p.UserID === info.Self.UserID && p.OS === "iOS" &&
  (!process.env.CAIRN_PHONE || p.TailscaleIPs.includes(process.env.CAIRN_PHONE)));
if (phones.length !== 1) throw new Error("Set CAIRN_PHONE to your paired iPhone’s Tailscale IP. Sign in under the same account on both devices.");
const catalog = {};
for (const project of projects) {
  if (!project.startsWith("/")) throw new Error("Pass absolute project paths");
  const rows = JSON.parse(
    execFileSync("t3", ["thread", "list", "--project", project, "--json"], {
      encoding: "utf8",
      maxBuffer: 2_000_000,
    }),
  );
  if (rows.length) catalog[project] = projectId.parse(rows[0].projectId);
}
writeFileSync(
  file,
  JSON.stringify(
    configSchema.parse({
      origin: "https://" + host + ":8443",
      watchKey: randomBytes(32).toString("hex"),
      login: info.User[info.Self.UserID].LoginName,
      clients: [
        info.Self,
        ...phones,
      ].flatMap((p) => p.TailscaleIPs),
      projects,
      catalog: projects.every((path) => catalog[path]) ? catalog : undefined,
    }),
    null,
    2,
  ),
  { mode: 0o600, flag: "wx" },
);
