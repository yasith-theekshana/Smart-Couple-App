import { createClient } from 'npm:@supabase/supabase-js@2.119.2';

const maxBytes = 512 * 1024;

function reply(status: number, code: string) {
  return Response.json({ code }, { status, headers: { 'Cache-Control': 'no-store' } });
}

async function readImage(request: Request) {
  const reader = request.body?.getReader();
  if (!reader) return null;
  const chunks: Uint8Array[] = [];
  let size = 0;
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    size += value.length;
    if (size > maxBytes) {
      await reader.cancel();
      return null;
    }
    chunks.push(value);
  }
  const bytes = new Uint8Array(size);
  let offset = 0;
  for (const chunk of chunks) {
    bytes.set(chunk, offset);
    offset += chunk.length;
  }
  if (size < 12) return null;
  const matches = (start: number, signature: number[]) =>
    signature.every((byte, index) => bytes[start + index] === byte);
  if (matches(0, [255, 216, 255])) return { bytes, type: 'image/jpeg' };
  if (matches(0, [137, 80, 78, 71, 13, 10, 26, 10])) return { bytes, type: 'image/png' };
  if (matches(0, [82, 73, 70, 70]) && matches(8, [87, 69, 66, 80])) {
    return { bytes, type: 'image/webp' };
  }
  return null;
}

Deno.serve(async (request) => {
  if (!['GET', 'PUT', 'DELETE'].includes(request.method)) {
    return reply(405, 'method_not_allowed');
  }
  const token = request.headers.get('Authorization')?.match(/^Bearer (\S+)$/i)?.[1];
  if (!token) return reply(401, 'authentication_required');
  const params = new URL(request.url).searchParams;
  const workspace = params.get('workspace');
  const profile = params.get('scope') === 'profile';
  if (!profile && (!workspace || !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/.test(workspace))) {
    return reply(400, 'invalid_workspace');
  }
  const url = Deno.env.get('SUPABASE_URL');
  const publicKey = Deno.env.get('SUPABASE_ANON_KEY');
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!url || !publicKey || !serviceKey) return reply(503, 'unavailable');

  try {
    const auth = { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false };
    const caller = createClient(url, publicKey, {
      auth, global: { headers: { Authorization: `Bearer ${token}` } },
    });
    const { data, error } = await caller.auth.getUser(token);
    if (error || !data.user?.email_confirmed_at) return reply(401, 'authentication_required');
    const image = request.method === 'PUT' ? await readImage(request) : null;
    if (request.method === 'PUT' && !image) return reply(400, 'invalid_image');
    if (profile) {
      const verified = await caller.from('profiles').select('id').eq('id', data.user.id).maybeSingle();
      if (verified.error || !verified.data) return reply(403, 'verified_profile_required');
    } else {
      const membership = await caller.rpc('workspace_member_names', { workspace_id: workspace });
      if (membership.error || !membership.data?.some((member: { user_id: string }) =>
        member.user_id === data.user?.id)) return reply(403, 'workspace_membership_required');
    }

    const service = createClient(url, serviceKey, { auth });
    const bucket = profile ? 'smartcouple-profile-photos' : 'smartcouple-workspace-photos';
    const storage = service.storage.from(bucket);
    const path = `${profile ? data.user.id : workspace}/photo`;
    if (request.method === 'GET') {
      const object = new URL(`/storage/v1/object/authenticated/${bucket}/${path}`, url);
      object.searchParams.set('cacheNonce', crypto.randomUUID());
      const result = await fetch(object, {
        headers: { apikey: serviceKey, Authorization: `Bearer ${serviceKey}`, 'Cache-Control': 'no-cache' },
      });
      if (!result.ok) {
        const error = await result.json();
        const status = String(error.statusCode ?? result.status);
        return status === '404'
          ? reply(404, 'photo_missing')
          : reply(503, 'storage_unavailable');
      }
      return new Response(result.body, {
        headers: { 'Content-Type': 'application/octet-stream', 'Cache-Control': 'private, no-store' },
      });
    }
    const result = image
      ? await storage.upload(path, image.bytes, { contentType: image.type, upsert: true, cacheControl: '0' })
      : await storage.remove([path]);
    if (result.error) return reply(503, 'storage_unavailable');
    if (!profile) {
      const publication = await service.rpc('complete_workspace_photo_change', { workspace_id: workspace });
      if (publication.error) return reply(503, 'photo_refresh_failed');
    }
    return reply(200, 'photo_updated');
  } catch {
    return reply(503, 'unavailable');
  }
});
