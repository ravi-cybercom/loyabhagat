import { assertEquals, assertThrows } from 'jsr:@std/assert@1';
import { BadRequest, banDuration, parseCleanup, parseRequest } from './validate.ts';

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

Deno.test('review_deletion: needs a request uuid, a known decision and a reason unless erasing', () => {
  const id = '00000000-0000-0000-0000-0000000000C1';
  assertEquals(parseRequest({ action: 'review_deletion', request_id: id, decision: 'erase' }), {
    action: 'review_deletion',
    requestId: id.toLowerCase(),
    decision: 'erase',
    note: null,
  });
  assertEquals(parseRequest({ action: 'review_deletion', request_id: id, decision: 'reject', note: ' Call us ' }), {
    action: 'review_deletion',
    requestId: id.toLowerCase(),
    decision: 'reject',
    note: 'Call us',
  });
  assertThrows(() => parseRequest({ action: 'review_deletion', request_id: id, decision: 'reject' }), BadRequest);
  assertThrows(() => parseRequest({ action: 'review_deletion', request_id: id, decision: 'drop' }), BadRequest);
  assertThrows(() => parseRequest({ action: 'review_deletion', request_id: 'x', decision: 'erase' }), BadRequest);
});

Deno.test('erase_devotee and finish_deletion', () => {
  const id = '00000000-0000-0000-0000-0000000000d1';
  assertEquals(parseRequest({ action: 'erase_devotee', devotee_id: id, reason: 'Letter 12' }), {
    action: 'erase_devotee',
    devoteeId: id,
    reason: 'Letter 12',
  });
  assertThrows(() => parseRequest({ action: 'erase_devotee', devotee_id: id }), BadRequest);
  assertEquals(parseRequest({ action: 'finish_deletion', request_id: id }), {
    action: 'finish_deletion',
    requestId: id,
  });
});

Deno.test('cleanup: accepts only photo object names and uuids', () => {
  const req = '00000000-0000-0000-0000-0000000000e1';
  const dev = '00000000-0000-0000-0000-0000000000e2';
  const photo = '00000000-0000-0000-0000-0000000000e3';
  assertEquals(parseCleanup(null), null);
  assertEquals(
    parseCleanup({ request_id: req, user_id: null, photo_paths: [`${dev}/${photo}.jpg`, `${dev}/${photo}_thumb.jpg`] }),
    { requestId: req, userId: null, photoPaths: [`${dev}/${photo}.jpg`, `${dev}/${photo}_thumb.jpg`] },
  );
  assertThrows(() => parseCleanup({ request_id: req, photo_paths: ['../other-bucket/x.jpg'] }));
  assertThrows(() => parseCleanup({ user_id: dev, photo_paths: [] }));
});
