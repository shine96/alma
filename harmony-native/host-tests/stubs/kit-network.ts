// Stand-in for @kit.NetworkKit (http / webSocket). The tests never make a
// network call; Backend.ets only needs the symbols to exist at import time.
// RelayTunnel tests install a fake transport with setWebSocketFactory.

export const http = {
  RequestMethod: { GET: 'GET', POST: 'POST', PUT: 'PUT', DELETE: 'DELETE', HEAD: 'HEAD', OPTIONS: 'OPTIONS' },
  HttpDataType: { STRING: 0, OBJECT: 1, ARRAY_BUFFER: 2 },
  createHttp: () => {
    throw new Error('http is not available in host tests');
  },
};

type Factory = () => Object;
let factory: Factory = () => {
  throw new Error('webSocket is not available in host tests');
};

/** Install (or clear, with null) the fake WebSocket factory for a test. */
export function setWebSocketFactory(fn: Factory | null): void {
  factory = fn ?? (() => {
    throw new Error('webSocket is not available in host tests');
  });
}

export const webSocket = {
  createWebSocket: (): Object => factory(),
};
