import { createClient } from 'npm:@supabase/supabase-js@2.119.2';

function reply(status: number, code: string) {
  return Response.json({ code }, { status, headers: { 'Cache-Control': 'no-store' } });
}

Deno.serve(async (request) => {
  if (request.method !== 'POST') return reply(405, 'method_not_allowed');
  const token = request.headers.get('Authorization')?.match(/^Bearer (\S+)$/i)?.[1];
  if (!token) return reply(401, 'authentication_required');
  const url = Deno.env.get('SUPABASE_URL');
  const publicKey = Deno.env.get('SUPABASE_ANON_KEY');
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!url || !publicKey || !serviceKey) return reply(503, 'unavailable');

  try {
    const body = await request.text();
    if (body.length > 4096) return reply(400, 'password_required');
    let data: unknown;
    try {
      data = JSON.parse(body);
    } catch {
      return reply(400, 'password_required');
    }
    if (!data || typeof data !== 'object' || !('password' in data) ||
        Object.keys(data).length !== 1 ||
        typeof data.password !== 'string' || !data.password || data.password.length > 1024) {
      return reply(400, 'password_required');
    }

    const authConfig = { auth: { persistSession: false, autoRefreshToken: false,
      detectSessionInUrl: false } };
    const auth = createClient(url, publicKey, authConfig).auth;
    const { data: identity, error: authError } = await auth.getUser(token);
    const owner = identity.user;
    if (authError || !owner?.email || !owner.email_confirmed_at) {
      return reply(401, 'authentication_required');
    }

    const caller = createClient(url, publicKey, {
      ...authConfig,
      global: { headers: { Authorization: `Bearer ${token}` } },
    });
    const { data: membership, error: membershipError } = await caller
      .from('couple_members').select('couple_id').eq('user_id', owner.id).maybeSingle();
    if (membershipError) return reply(503, 'account_deletion_failed');
    if (membership) return reply(409, 'workspace_membership_exists');

    const { data: confirmed, error: passwordError } = await auth.signInWithPassword({
      email: owner.email,
      password: data.password,
    });
    if (passwordError?.status === 429) return reply(429, 'retry_later');
    if (passwordError || !confirmed.session || confirmed.user?.id !== owner.id) {
      return reply(403, 'identity_check_failed');
    }

    const service = createClient(url, serviceKey, authConfig);
    const photo = await service.storage
      .from('smartcouple-profile-photos').remove([`${owner.id}/photo`]);
    if (photo.error && !['404', 'BucketNotFound'].includes(String(photo.error.statusCode))) {
      await auth.signOut({ scope: 'local' });
      return reply(503, 'account_deletion_failed');
    }
    const { error: deletionError } = await service.auth.admin.deleteUser(owner.id, false);
    if (deletionError) {
      await auth.signOut({ scope: 'local' });
      return reply(503, 'account_deletion_failed');
    }
    return reply(200, 'account_deleted');
  } catch {
    return reply(503, 'account_deletion_failed');
  }
});
