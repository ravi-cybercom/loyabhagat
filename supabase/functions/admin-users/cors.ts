// Lets the website call this function: a browser first asks (OPTIONS) whether
// another origin may, and hides any answer without these headers. Any origin
// is fine, because every request still needs the caller's own access token,
// which browsers never attach by themselves.
const headers = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Access-Control-Allow-Headers':
    'authorization, x-client-info, apikey, content-type, x-region, x-supabase-api-version',
  'Access-Control-Max-Age': '3600',
};

export function preflight(): Response {
  return new Response(null, { status: 204, headers });
}

export function withCors(response: Response): Response {
  for (const [name, value] of Object.entries(headers)) response.headers.set(name, value);
  return response;
}
