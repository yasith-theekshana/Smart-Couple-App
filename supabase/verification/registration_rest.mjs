// Run against a disposable local Supabase stack after publishing test revisions.
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';

const origin = new URL(process.env.SC_LEGAL_TEST_URL ?? 'http://127.0.0.1:54321');
assert(['127.0.0.1', 'localhost', '[::1]'].includes(origin.hostname), 'Use a local disposable stack');
const apikey = process.env.SC_LEGAL_TEST_KEY;
assert(apikey, 'Set SC_LEGAL_TEST_KEY to the disposable project publishable or anon key');
const headers = { apikey, 'Content-Type': 'application/json' };

const documents = await fetch(new URL('/rest/v1/rpc/current_registration_legal', origin), {
  method: 'POST', headers, body: '{}',
});
assert.equal(documents.status, 200);
const { privacy, terms } = await documents.json();
assert(privacy?.id && terms?.id, 'Publish disposable privacy and terms revisions first');

async function signup(data) {
  return fetch(new URL('/auth/v1/signup', origin), {
    method: 'POST',
    headers,
    body: JSON.stringify({
      email: `legal-${randomUUID()}@example.test`,
      password: `Audit-${randomUUID()}`,
      data: { display_name: 'Disposable Legal Test', preferred_language: 'fr', ...data },
    }),
  });
}
const agreement = {
  accepted: true,
  language: 'fr',
  privacy: { id: privacy.id, version: privacy.version },
  terms: { id: terms.id, version: terms.version },
};
for (const [name, data] of [
  ['no agreement', {}],
  ['unchecked agreement', { registration_agreement: { ...agreement, accepted: false } }],
  ['stale version', { registration_agreement: { ...agreement, terms: { ...agreement.terms, version: '0' } } }],
]) {
  const response = await signup(data);
  assert(response.status >= 400 && response.status !== 429, `Direct signup must reject ${name}`);
}
const response = await signup({ registration_agreement: agreement });
assert(response.ok, `Signup with both active versions failed (HTTP ${response.status})`);
const user = await response.json();
assert(user.id ?? user.user?.id, 'Auth should return the unconfirmed account');
assert(!user.access_token && !user.session, 'Signup must await email confirmation');
console.log('Direct Auth REST requests rejected invalid agreement and accepted the current pair without issuing a session.');
