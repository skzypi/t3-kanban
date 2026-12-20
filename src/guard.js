// Blocks requests that do not come from this machine's own board page
// (DNS rebinding via Host, cross-site POSTs via Origin / non-JSON bodies).

const LOCAL_HOSTS = ['localhost', '127.0.0.1'];

export function isAllowedRequest({ method, host, origin, contentType }, port) {
  const allowedHosts = LOCAL_HOSTS.map((h) => `${h}:${port}`);
  if (!allowedHosts.includes(String(host || '').toLowerCase())) return false;
  if (method === 'GET' || method === 'HEAD') return true;
  if (!String(contentType || '').toLowerCase().startsWith('application/json')) return false;
  if (origin === undefined) return true;
  return allowedHosts.some((h) => origin === `http://${h}`);
}
