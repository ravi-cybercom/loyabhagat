import { assertEquals, assertThrows } from 'jsr:@std/assert@1';
import { BadRequest, banDuration, parseRequest } from './validate.ts';

Deno.test('invite: normalises email and removes duplicate roles', () => {
  assertEquals(
    parseRequest({ action: 'invite', email: ' A@Example.org ', display_name: 'Asha', roles: ['editor', 'editor'] }),
    { action: 'invite', email: 'a@example.org', displayName: 'Asha', roles: ['editor'] },
  );
});

Deno.test('invite: rejects a bad email or role code', () => {
  assertThrows(() => parseRequest({ action: 'invite', email: 'nope' }), BadRequest);
  assertThrows(() => parseRequest({ action: 'invite', email: 'a@b.org', roles: ['Admin; drop'] }), BadRequest);
});

Deno.test('set_active: needs a uuid and a boolean', () => {
  const id = '00000000-0000-0000-0000-0000000000a1';
  assertEquals(parseRequest({ action: 'set_active', user_id: id, active: false, reason: 'left' }), {
    action: 'set_active',
    userId: id,
    active: false,
    reason: 'left',
  });
  assertThrows(() => parseRequest({ action: 'set_active', user_id: 'x', active: false }), BadRequest);
  assertThrows(() => parseRequest({ action: 'set_active', user_id: id, active: 'no' }), BadRequest);
});

Deno.test('mark_deceased: needs a devotee uuid and a date', () => {
  const id = '00000000-0000-0000-0000-0000000000B1';
  const body = { action: 'mark_deceased', devotee_id: id, date_of_death: '2026-11-01' };
  assertEquals(parseRequest({ ...body, is_approximate: true, location: ' Ahmedabad ' }), {
    action: 'mark_deceased',
    devoteeId: id.toLowerCase(),
    dateOfDeath: '2026-11-01',
    isApproximate: true,
    location: 'Ahmedabad',
    notes: null,
  });
  assertThrows(() => parseRequest({ ...body, devotee_id: 'x' }), BadRequest);
  assertThrows(() => parseRequest({ ...body, date_of_death: undefined }), BadRequest);
  assertThrows(() => parseRequest({ ...body, date_of_death: '01/11/2026' }), BadRequest);
  assertThrows(() => parseRequest({ ...body, is_approximate: 'yes' }), BadRequest);
});

Deno.test('unknown action and non-object bodies are rejected', () => {
  assertThrows(() => parseRequest({ action: 'delete_everyone' }), BadRequest);
  assertThrows(() => parseRequest([]), BadRequest);
  assertThrows(() => parseRequest(null), BadRequest);
});

Deno.test('ban duration', () => {
  assertEquals(banDuration(true), 'none');
  assertEquals(banDuration(false), '876000h');
});
