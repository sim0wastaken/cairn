import { homedir } from "node:os";
import { join } from "node:path";
import { listVisible, readHistory } from "./machines.ts";
import * as providers from "./providers.ts";
import { Deliveries } from "./delivery.ts";
import { Pairing } from "./pairing.ts";
import { Follow } from "./storage.ts";
import { Launches } from "./launches.ts";
import { settings } from "./phone.ts";
import { createService } from "./service.ts";

process.chdir(join(homedir(), "Library/Application Support/Cairn"));
const { read, save } = settings("config.json");
const config = read();
const backend = { ...providers, listThreads: listVisible, history: readHistory };
createService(config, backend, Date.now, read, new Launches("launches.json"), undefined, save, new Follow("follow.json"),
  new Pairing(config.watchKey, "devices.json"), new Deliveries("deliveries.json"))
  .listen(47387, "127.0.0.1");
