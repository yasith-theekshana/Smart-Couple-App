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
        Object.keys(data).some((key) => key !== 'password' && key !== 'workspace_id') ||
        typeof data.password !== 'string' || !data.password || data.password.length > 1024) {
      return reply(400, 'password_required');
    }
    const workspaceId = 'workspace_id' in data ? data.workspace_id : undefined;
    if (workspaceId !== undefined && (typeof workspaceId !== 'string' ||
        !/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i.test(workspaceId))) {
      return reply(400, 'invalid_workspace');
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
      .from('couple_members').select('couple_id,role').eq('user_id', owner.id).maybeSingle();
    if (membershipError) return reply(503, 'account_deletion_failed');
    if (!workspaceId && membership) return reply(409, 'workspace_membership_exists');
    if (workspaceId && (membership?.couple_id !== workspaceId || membership.role !== 'owner')) {
      return reply(409, 'workspace_owner_required');
    }

    const { data: confirmed, error: passwordError } = await auth.signInWithPassword({
      email: owner.email,
      password: data.password,
    });
    if (passwordError?.status === 429) return reply(429, 'retry_later');
    if (passwordError || !confirmed.session || confirmed.user?.id !== owner.id) {
      return reply(403, 'identity_check_failed');
    }

    const service = createClient(url, serviceKey, authConfig);
    let attempt: string | null = null;
    let deleted = false;
    try {
      if (workspaceId) {
        const { data: requestId, error } = await service.rpc('prepare_combined_account_deletion', {
          deleting_user: owner.id,
          target_workspace: workspaceId,
        });
        if (error?.code === '42501') return reply(409, 'workspace_owner_required');
        if (error || typeof requestId !== 'string') return reply(503, 'account_deletion_failed');
        attempt = requestId;
      }
      const photo = await service.storage
        .from('smartcouple-profile-photos').remove([`${owner.id}/photo`]);
      if (photo.error && !['404', 'BucketNotFound'].includes(String(photo.error.statusCode))) {
        return reply(503, 'account_deletion_failed');
      }
      const { error } = await service.auth.admin.deleteUser(owner.id, false);
      if (error) return reply(503, 'account_deletion_failed');
      deleted = true;
      return reply(200, 'account_deleted');
    } finally {
      if (!deleted) {
        if (attempt) {
          await service.rpc('cancel_combined_account_deletion', { request_id: attempt });
        }
        await auth.signOut({ scope: 'local' });
      }
    }
  } catch {
    return reply(503, 'account_deletion_failed');
  }
});
