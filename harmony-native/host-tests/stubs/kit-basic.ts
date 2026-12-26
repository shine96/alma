export class BusinessError extends Error {
  code: number = 0;
}

export const pasteboard = {
  MIMETYPE_TEXT_PLAIN: 'text/plain',
  createData: (_mime: string, _value: string) => ({}),
  getSystemPasteboard: () => ({ setData: async () => {} }),
};
