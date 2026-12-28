// Background worker: Gmail polling (every 5 minutes) and per-user jobs started by the API.
import { runJob } from "./integrations/routes.js";
import { liveServices } from "./live.js";

export const handler = async (event: Record<string, unknown>) => {
  const r = await runJob(liveServices(), event ?? {});
  console.log("job done", JSON.stringify({ kind: event?.kind ?? "scheduled", ...r }));
  return r;
};
