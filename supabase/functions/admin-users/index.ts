// admin-users: actions that need the Supabase Auth admin API.
//
//   invite      create a sign-in account for an email and give it roles
//   set_active  disable or re-enable a user (also blocks their sign-in)
//   reset_mfa   remove a user's authenticator so they can set it up again
//   mark_deceased  mark a devotee deceased; any linked login is switched off
//                  in the database and blocked in Supabase Auth
//   review_deletion  decide an account deletion request (erase, account_only
//                    or reject), then remove the photo files and the
//                    Supabase Auth user it leaves behind
//   erase_devotee    erase a devotee record directly (a request by email or
//                    post), with the same clean up
//   finish_deletion  retry the clean up of a completed request
//
// Every action first runs a database function AS THE CALLER (their JWT), so
// the permission check (user.manage, second factor) and the audit log entry
// happen in the database. Only after that succeeds does this function use the
// service key, which never leaves the server.
import { preflight, withCors } from './cors.ts';
import { createClient, type SupabaseClient } from 'npm:@supabase/supabase-js@2';
import { BadRequest, banDuration, type Cleanup, parseCleanup, parseRequest } from './validate.ts';

const photoBucket = 'devotee-photos';

// Supabase provides these to every function; nothing is hardcoded.
function env(...names: string[]): string {
  for (const name of names) {
    const value = Deno.env.get(name);
    if (value) return value;
  }
  throw new Error(`missing environment value: ${names.join(' or ')}`);
}
const url = env('SUPABASE_URL');
const publicKey = env('SUPABASE_ANON_KEY', 'SUPABASE_PUBLISHABLE_KEY');
const serviceKey = env('SUPABASE_SERVICE_ROLE_KEY', 'SUPABASE_SECRET_KEY');

function json(status: number, body: unknown): Response {
  return withCors(
    new Response(JSON.stringify(body), {
      status,
      headers: { 'content-type': 'application/json' },
    }),
  );
}

async function rpc(client: SupabaseClient, fn: string, args: Record<string, unknown>) {
  const { data, error } = await client.rpc(fn, args);
  if (error) {
    const status = error.code === '42501' ? 403 : error.code === 'P0002' ? 404 : 400;
    throw Object.assign(new Error(error.message), { status });
  }
  return data;
}

// Remove what a deletion left behind, then tell the database it is done.
// The database already made the photos unreadable and removed the login's
// data, so a failure here is retried later from the Deletion requests screen.
async function cleanUp(asCaller: SupabaseClient, asService: SupabaseClient, cleanup: Cleanup | null) {
  if (!cleanup) return json(200, { ok: true });
  if (cleanup.photoPaths.length > 0) {
    const { error } = await asService.storage.from(photoBucket).remove(cleanup.photoPaths);
    if (error) return json(502, { error: 'saved, but the photo files could not be removed yet: ' + error.message });
  }
  if (cleanup.userId) {
    const { error } = await asService.auth.admin.deleteUser(cleanup.userId);
    const gone = error && (error.status === 404 || error.message.toLowerCase().includes('not found'));
    if (error && !gone) {
      return json(502, { error: 'saved, but the sign-in account could not be removed yet: ' + error.message });
    }
  }
  await rpc(asCaller, 'account_deletion_cleaned', { p_id: cleanup.requestId });
  return json(200, { ok: true });
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return preflight();
  if (req.method !== 'POST') return json(405, { error: 'POST only' });

  const authHeader = req.headers.get('Authorization');
  if (!authHeader?.startsWith('Bearer ')) return json(401, { error: 'sign in first' });

  const asCaller = createClient(url, publicKey, {
    global: { headers: { Authorization: authHeader } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const asService = createClient(url, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  try {
    const request = parseRequest(await req.json().catch(() => null));

    switch (request.action) {
      case 'invite': {
        const allowed = await rpc(asCaller, 'i_have_permission', { p_code: 'user.manage' });
        if (allowed !== true) return json(403, { error: 'permission denied: user.manage' });

        const { data, error } = await asService.auth.admin.createUser({
          email: request.email,
          email_confirm: true,
          user_metadata: request.displayName ? { full_name: request.displayName } : {},
        });
        if (error || !data.user) {
          const exists = error?.message.toLowerCase().includes('already');
          return json(exists ? 409 : 400, {
            error: exists ? 'a user with this email already exists' : (error?.message ?? 'could not create user'),
          });
        }
        const userId = data.user.id;
        await rpc(asCaller, 'admin_record_invite', { p_user_id: userId });
        if (request.roles.length > 0) {
          await rpc(asCaller, 'admin_set_user_roles', { p_user_id: userId, p_role_codes: request.roles });
        }
        return json(200, { user_id: userId });
      }

      case 'set_active': {
        await rpc(asCaller, 'admin_set_user_active', {
          p_user_id: request.userId,
          p_active: request.active,
          p_reason: request.reason,
        });
        const { error } = await asService.auth.admin.updateUserById(request.userId, {
          ban_duration: banDuration(request.active),
        });
        if (error) return json(502, { error: 'saved, but sign-in could not be updated: ' + error.message });
        return json(200, { ok: true });
      }

      case 'mark_deceased': {
        // The database function checks devotee.life_status.update and the
        // devotee's area, writes the history and switches the login off.
        const userId = await rpc(asCaller, 'devotee_mark_deceased', {
          p_devotee_id: request.devoteeId,
          p_date_of_death: request.dateOfDeath,
          p_is_approximate: request.isApproximate,
          p_location: request.location,
          p_notes: request.notes,
        });
        if (typeof userId === 'string') {
          const { error } = await asService.auth.admin.updateUserById(userId, {
            ban_duration: banDuration(false),
          });
          if (error) return json(502, { error: 'saved, but sign-in could not be blocked: ' + error.message });
        }
        return json(200, { ok: true, login_blocked: typeof userId === 'string' });
      }

      case 'review_deletion': {
        // The database checks devotee.erase and the second factor, and does
        // the erasure and the audit entry in one transaction.
        const cleanup = await rpc(asCaller, 'account_deletion_review', {
          p_id: request.requestId,
          p_action: request.decision,
          p_note: request.note,
        });
        return await cleanUp(asCaller, asService, parseCleanup(cleanup));
      }

      case 'erase_devotee': {
        const cleanup = await rpc(asCaller, 'devotee_erase', {
          p_devotee_id: request.devoteeId,
          p_reason: request.reason,
        });
        return await cleanUp(asCaller, asService, parseCleanup(cleanup));
      }

      case 'finish_deletion': {
        const cleanup = await rpc(asCaller, 'account_deletion_cleanup', { p_id: request.requestId });
        return await cleanUp(asCaller, asService, parseCleanup(cleanup));
      }

      case 'reset_mfa': {
        await rpc(asCaller, 'admin_record_mfa_reset', { p_user_id: request.userId });
        const { data, error } = await asService.auth.admin.mfa.listFactors({ userId: request.userId });
        if (error) return json(502, { error: error.message });
        for (const factor of data.factors) {
          const { error: delError } = await asService.auth.admin.mfa.deleteFactor({
            userId: request.userId,
            id: factor.id,
          });
          if (delError) return json(502, { error: delError.message });
        }
        return json(200, { removed: data.factors.length });
      }
    }
  } catch (e) {
    if (e instanceof BadRequest) return json(400, { error: e.message });
    const status = (e as { status?: number }).status ?? 500;
    return json(status, { error: status === 500 ? 'unexpected error' : (e as Error).message });
  }
});
