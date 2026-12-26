import { assertEquals } from 'jsr:@std/assert@1';
import { preflight, withCors } from './cors.ts';

Deno.test('preflight allows the website to POST with a token', () => {
  const res = preflight();
  assertEquals(res.status, 204);
  assertEquals(res.headers.get('access-control-allow-origin'), '*');
  const allowed = res.headers.get('access-control-allow-headers')!.split(', ');
  for (const name of ['authorization', 'apikey', 'content-type', 'x-client-info']) {
    assertEquals(allowed.includes(name), true, name);
  }
});

Deno.test('withCors keeps the status, body and type', async () => {
  const res = withCors(
    new Response('{"error":"no"}', { status: 403, headers: { 'content-type': 'application/json' } }),
  );
  assertEquals(res.status, 403);
  assertEquals(res.headers.get('content-type'), 'application/json');
  assertEquals(res.headers.get('access-control-allow-origin'), '*');
  assertEquals(await res.json(), { error: 'no' });
});
