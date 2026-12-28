// Production wiring of the integration services (AWS SDK clients, real fetch).
import { defaultClient } from "./ai.js";
import {
  type GoogleConfig,
  invokeWorker,
  jsonSecret,
  KmsSealer,
  type MetaConfig,
  type Services,
} from "./integrations/services.js";
import { DynamoStore } from "./store.js";

let svc: Services | undefined;
export function liveServices(): Services {
  svc ??= {
    store: new DynamoStore(process.env.TABLE_NAME!),
    fetch: (input, init) => fetch(input, { ...init, signal: init?.signal ?? AbortSignal.timeout(25_000) }),
    sealer: new KmsSealer(process.env.TOKEN_KEY_ARN!),
    claude: defaultClient,
    google: () => jsonSecret<GoogleConfig>(process.env.GOOGLE_SECRET_ARN),
    meta: () => jsonSecret<MetaConfig>(process.env.META_SECRET_ARN),
    runLater: invokeWorker,
  };
  return svc;
}
