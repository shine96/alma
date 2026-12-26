// Minimal stand-ins for the @kit.* modules the pure-logic .ets files import.
// Only what those files touch at import time (or in the paths under test).

import { randomUUID } from 'node:crypto';

export const util = {
  generateRandomUUID: (_entropyCache?: boolean): string => randomUUID(),
};
