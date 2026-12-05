import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { unlinkSync, writeFileSync } from 'node:fs';

const { SMARTCOUPLE_TEST_URL, SMARTCOUPLE_TEST_PUBLIC_KEY, SMARTCOUPLE_TEST_ADMIN_KEY } =
  process.env;
const base = new URL(SMARTCOUPLE_TEST_URL);
assert.equal(base.origin, 'https://rcloiccaojcbohrfcjxx.supabase.co');
assert.ok(SMARTCOUPLE_TEST_PUBLIC_KEY && SMARTCOUPLE_TEST_ADMIN_KEY);
const run = randomUUID();
const users = [];
const workspaces = [];
const photos = process.argv.includes('--photos');

async function request(path, options = {}) {
  const { method = 'POST', body, token, admin = false, expected = [200], binary = false, upsert = false, fresh = true } = options;
  const key = admin ? SMARTCOUPLE_TEST_ADMIN_KEY : SMARTCOUPLE_TEST_PUBLIC_KEY;
  const headers = { apikey: key, 'Content-Type': binary ? 'image/png' : 'application/json' };
  if (upsert) headers['x-upsert'] = 'true';
  if (token || (admin && !key.startsWith('sb_secret_'))) {
    headers.Authorization = `Bearer ${token ?? key}`;
  }
  const url = new URL(path, base);
  if (fresh && method === 'GET' && path.startsWith('/storage/')) {
    url.searchParams.set('cacheNonce', randomUUID());
    headers['Cache-Control'] = 'no-cache';
  }
  const result = await fetch(url, {
    method,
    headers,
    body: body === undefined || binary ? body : JSON.stringify(body),
    signal: AbortSignal.timeout(20_000),
  });
  assert.ok(expected.includes(result.status), `${method} ${path.split('?')[0]}: HTTP ${result.status}`);
  const contentType = result.headers.get('content-type');
  if (binary && result.ok && (contentType?.startsWith('image/') || contentType === 'application/octet-stream')) {
    return Buffer.from(await result.arrayBuffer());
  }
  const data = await result.text();
  return data ? JSON.parse(data) : null;
}

const rpc = (name, body, token) => request(`/rest/v1/rpc/${name}`, { body, token });

async function photoBroadcast(workspace, token, changePhoto) {
  const url = new URL('/realtime/v1/websocket', base);
  url.protocol = 'wss:';
  url.searchParams.set('apikey', SMARTCOUPLE_TEST_PUBLIC_KEY);
  url.searchParams.set('vsn', '1.0.0');
  const topic = `realtime:household:${workspace}`;
  const socket = new WebSocket(url);
  let timer;
  try {
    await new Promise((resolve, reject) => {
      timer = setTimeout(() => reject(new Error('Private photo Broadcast timed out')), 15_000);
      socket.addEventListener('error', () => reject(new Error('Realtime connection failed')));
      socket.addEventListener('open', () => socket.send(JSON.stringify({
        topic, event: 'phx_join', ref: '1', join_ref: '1',
        payload: { config: { private: true, broadcast: { self: false } }, access_token: token },
      })));
      socket.addEventListener('message', ({ data }) => {
        const event = JSON.parse(data);
        if (event.topic !== topic) return;
        if (event.event === 'phx_reply' && event.ref === '1') {
          if (event.payload.status !== 'ok') {
            reject(new Error('Member could not subscribe to the private workspace'));
          } else {
            changePhoto().catch(reject);
          }
        }
        if (event.event === 'broadcast' && event.payload.event === 'workspace_photos') resolve();
      });
    });
  } finally {
    clearTimeout(timer);
    socket.close();
  }
}

function workspaceQuery(id, statement, readOnly) {
  assert.match(id, /^[a-f0-9-]{36}$/);
  const file = `build/hosted-departure-${run}.sql`;
  writeFileSync(file, statement.replace('WORKSPACE_ID', id), { flag: 'wx' });
  try {
    const args = ['--no-install', 'supabase', 'db', 'query', '--file', file,
      '--remote=rcloiccaojcbohrfcjxx', readOnly ? '--read-only' : '--yes'];
    const output = execFileSync('npx.cmd', args, {
      shell: true, encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], timeout: 30_000,
    });
    return JSON.parse(output.slice(output.indexOf('{'))).rows;
  } finally {
    unlinkSync(file);
  }
}

async function fixture(role) {
  const email = `smartcouple-audit-${run}-${role}@example.com`;
  const password = `${randomUUID()}!aA9`;
  const user = await request('/auth/v1/admin/users', {
    admin: true, expected: [200, 201], body: { email, password, email_confirm: true },
  });
  users.push(user.id);
  const session = await request('/auth/v1/token?grant_type=password', {
    body: { email, password },
  });
  await rpc('ensure_my_profile', {}, session.access_token);
  return { id: user.id, email, password, token: session.access_token };
}

async function roster(user, workspace) {
  return request(`/rest/v1/couple_members?select=user_id,role&couple_id=eq.${workspace}`, {
    method: 'GET', token: user.token,
  });
}

try {
  const owner = await fixture('owner');
  const partner = await fixture('partner');
  const workspace = await rpc('create_couple', {
    workspace_name: `Audit ${run.slice(0, 8)}`, workspace_currency: 'LKR',
  }, owner.token);
  workspaces.push(workspace);
  const workspacePhoto = `/functions/v1/workspace-photo?workspace=${workspace}`;
  const workspaceObject = `/storage/v1/object/authenticated/smartcouple-workspace-photos/${workspace}/photo`;
  const profileObject = `/storage/v1/object/authenticated/smartcouple-profile-photos/${owner.id}/photo`;
  const profilePhoto = '/functions/v1/workspace-photo?scope=profile';
  const png = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAACklEQVR4nGNgAAAAAgABSK+kcQAAAABJRU5ErkJggg==', 'base64');
  if (photos) {
    await request(workspacePhoto, { method: 'PUT', token: partner.token, body: png, binary: true, expected: [403] });
    await request(workspacePhoto, { method: 'PUT', token: owner.token, body: Buffer.from('invalid'), binary: true, expected: [400] });
    await request(workspacePhoto, { method: 'PUT', token: owner.token, body: png, binary: true });
    await request(profilePhoto, {
      method: 'PUT', token: owner.token, body: png, binary: true,
    });
    assert.deepEqual(await request(profilePhoto, { method: 'GET', token: owner.token, binary: true }), png);
    await request(profileObject, { method: 'GET', token: owner.token, expected: [400, 403, 404] });
    await request(profileObject, { method: 'GET', token: partner.token, expected: [400, 403, 404] });
    await request(profilePhoto, { method: 'GET', token: partner.token, expected: [404] });
    await request(workspaceObject, { method: 'GET', token: partner.token, expected: [400, 403, 404] });
    await request(workspacePhoto, { method: 'GET', token: partner.token, expected: [403] });
    await request(profilePhoto, { method: 'PUT', token: owner.token, body: png, binary: true });
    await request(profilePhoto, { method: 'DELETE', token: owner.token });
    await request(profilePhoto, { method: 'GET', token: owner.token, expected: [404] });
    await request(profilePhoto, { method: 'PUT', token: owner.token, body: png, binary: true });
  }
  async function invite() {
    const invitation = await rpc('create_partner_invitation', {
      workspace_id: workspace, recipient_email: partner.email,
    }, owner.token);
    await rpc('accept_partner_invitation', { invitation_id: invitation }, partner.token);
  }
  await invite();
  if (photos) {
    await request(workspaceObject, { method: 'GET', token: partner.token, expected: [400, 403, 404] });
    assert.deepEqual(await request(workspacePhoto, { method: 'GET', token: partner.token, binary: true }), png);
    await photoBroadcast(workspace, owner.token, () =>
      request(workspacePhoto, { method: 'PUT', token: partner.token, body: png, binary: true }));
    console.log('Hosted private Realtime delivered the partner photo update.');
  }
  await rpc('leave_workspace', { workspace_id: workspace }, partner.token);
  assert.deepEqual(await roster(partner, workspace), []);
  assert.deepEqual(await roster(owner, workspace), [{ user_id: owner.id, role: 'owner' }]);
  await invite();
  if (photos) {
    assert.deepEqual(await request(workspacePhoto, {
      method: 'GET', token: owner.token, binary: true, fresh: false,
    }), png);
  }
  await rpc('leave_workspace', { workspace_id: workspace }, owner.token);
  assert.deepEqual(await roster(owner, workspace), []);
  assert.deepEqual(await roster(partner, workspace), [{ user_id: partner.id, role: 'owner' }]);
  if (photos) {
    assert.deepEqual(await request(workspacePhoto, { method: 'GET', token: partner.token, binary: true }), png);
    await request(workspacePhoto, {
      method: 'GET', token: owner.token, fresh: false, expected: [403],
    });
    await request(workspacePhoto, { method: 'DELETE', token: partner.token });
    await request(workspacePhoto, { method: 'GET', token: partner.token, expected: [404] });
    console.log('Hosted private Storage passed owner and partner access, replacement, removal, and outsider rejection.');
  }
  await rpc('leave_workspace', { workspace_id: workspace }, partner.token);
  const archive = workspaceQuery(workspace,
    "select archived_at, created_by from public.couples where id = 'WORKSPACE_ID';", true);
  assert.ok(archive[0]?.archived_at);
  assert.equal(archive[0].created_by, null);
  console.log('Hosted departure passed for partner, owner, and last member.');
  if (process.argv.includes('--deletion')) {
    const endpoint = '/functions/v1/delete-account';
    await request(endpoint, { body: { password: owner.password }, expected: [401] });
    await request(endpoint, { token: owner.token, body: { password: owner.password, user_id: partner.id }, expected: [400] });
    await request(endpoint, { token: owner.token, body: { password: `${owner.password}wrong` }, expected: [403] });
    await request(endpoint, { token: owner.token, body: { password: owner.password } });
    await request('/auth/v1/token?grant_type=password', { body: { email: owner.email, password: owner.password }, expected: [400] });
    await request('/auth/v1/user', { method: 'GET', token: owner.token, expected: [401, 403] });
    if (photos) {
      await request(profileObject, { method: 'GET', admin: true, expected: [400, 404] });
      await request(profilePhoto, { method: 'GET', token: owner.token, expected: [401] });
    }
    console.log('Hosted account deletion passed password, target, and session checks.');
  }
} finally {
  if (photos) {
    for (const [bucket, ids] of [
      ['smartcouple-profile-photos', users], ['smartcouple-workspace-photos', workspaces],
    ]) {
      if (ids.length === 0) continue;
      await request(`/storage/v1/object/${bucket}`, {
        method: 'DELETE', admin: true, body: { prefixes: ids.map(id => `${id}/photo`) },
      }).catch((error) => {
        process.exitCode = 1;
        console.error(`Fixture Storage cleanup for ${bucket}: ${error.message}`);
      });
    }
  }
  for (const id of users) {
    await request(`/auth/v1/admin/users/${id}`, { method: 'DELETE', admin: true, expected: [200, 204, 404] })
      .catch((error) => { process.exitCode = 1; console.error(`Fixture account ${id}: ${error.message}`); });
  }
  for (const id of workspaces) {
    try {
      workspaceQuery(id,
        "delete from public.couples where id = 'WORKSPACE_ID' and name like 'Audit %' returning id;", false);
    } catch {
      process.exitCode = 1;
      console.error(`Fixture workspace ${id} needs cleanup.`);
    }
  }
}
