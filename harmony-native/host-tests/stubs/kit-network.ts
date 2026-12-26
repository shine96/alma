// Stand-in for @kit.NetworkKit (http / webSocket). The tests never make a
// network call; Backend.ets only needs the symbols to exist at import time.

export const http = {
  RequestMethod: { GET: 'GET', POST: 'POST', PUT: 'PUT', DELETE: 'DELETE', HEAD: 'HEAD', OPTIONS: 'OPTIONS' },
  HttpDataType: { STRING: 0, OBJECT: 1, ARRAY_BUFFER: 2 },
  createHttp: () => {
    throw new Error('http is not available in host tests');
  },
};

export const webSocket = {
  createWebSocket: () => {
    throw new Error('webSocket is not available in host tests');
  },
};
