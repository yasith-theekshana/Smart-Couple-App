// Finance REST, Auth and private Realtime checks on a disposable localhost
// Supabase stack. Node 22+, no dependencies (built-in fetch and WebSocket).
//
// Environment: SUPABASE_LOCAL_URL, SUPABASE_LOCAL_PUBLIC_KEY,
// SUPABASE_LOCAL_ADMIN_KEY (the local stack's demo keys).
//
// Two partners join through the invitation RPCs, write shared finance data
// over the Data API and receive each other's private Broadcast events; an
// outsider and anonymous requests are refused; a departing partner loses
// access while the remaining partner is notified.
import { randomUUID } from 'node:crypto';

const BASE = process.env.SUPABASE_LOCAL_URL?.replace(/\/$/, '');
const PUBLIC_KEY = process.env.SUPABASE_LOCAL_PUBLIC_KEY;
const ADMIN_KEY = process.env.SUPABASE_LOCAL_ADMIN_KEY;
if (!BASE || !['127.0.0.1', 'localhost'].includes(new URL(BASE).hostname)) {
  throw new Error('Use a disposable localhost stack');
}

let passed = 0;
function check(condition, message) {
  if (!condition) throw new Error(`FAILED: ${message}`);
  passed++;
  console.log(`ok - ${message}`);
}

async function request(path, { token, method = 'GET', body, key = PUBLIC_KEY, prefer } = {}) {
  const headers = { apikey: key, 'content-type': 'application/json' };
  if (token) headers.authorization = `Bearer ${token}`;
  if (prefer) headers.prefer = prefer;
  const response = await fetch(BASE + path, {
    method,
    headers,
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await response.text();
  let data = null;
  try {
    data = text ? JSON.parse(text) : null;
  } catch {
    data = text;
  }
  return { status: response.status, data };
}

// Successful calls of `void` functions answer 204; report them as 200.
const rpc = async (name, token, params = {}) => {
  const result = await request(`/rest/v1/rpc/${name}`, { token, method: 'POST', body: params });
  return result.status === 204 ? { ...result, status: 200 } : result;
};

async function user(label) {
  const email = `${label}-${randomUUID().slice(0, 8)}@example.invalid`;
  const password = `Pw-${randomUUID()}`;
  const created = await request('/auth/v1/admin/users', {
    token: ADMIN_KEY,
    key: ADMIN_KEY,
    method: 'POST',
    body: {
      email,
      password,
      email_confirm: true,
      user_metadata: { display_name: label, preferred_language: label === 'Sam' ? 'en' : 'fr' },
    },
  });
  if (created.status !== 200) throw new Error(`Could not create ${label}: ${JSON.stringify(created.data)}`);
  const session = await request('/auth/v1/token?grant_type=password', {
    method: 'POST',
    body: { email, password },
  });
  if (session.status !== 200) throw new Error(`Could not sign in ${label}`);
  return { id: created.data.id, email, token: session.data.access_token };
}

class Channel {
  constructor() {
    this.events = [];
    this.waiters = [];
  }

  async open(workspace, token) {
    const url = `${BASE.replace('http', 'ws')}/realtime/v1/websocket?apikey=${PUBLIC_KEY}&vsn=2.0.0`;
    this.socket = new WebSocket(url);
    await new Promise((resolve, reject) => {
      this.socket.onopen = resolve;
      this.socket.onerror = () => reject(new Error('WebSocket failed'));
    });
    const topic = `realtime:household:${workspace}`;
    this.socket.binaryType = 'arraybuffer';
    const deliver = (event) => {
      this.events.push(event);
      this.waiters = this.waiters.filter(([name, done]) => (name === event ? (done(), false) : true));
    };
    const joined = new Promise((resolve) => {
      this.socket.onmessage = (message) => {
        if (typeof message.data !== 'string') {
          // Serializer 2.0.0 user broadcast: kind 4, topic, event, metadata, JSON payload.
          const bytes = new Uint8Array(message.data);
          const [kind, topicSize, eventSize] = bytes;
          if (kind !== 4) return;
          const start = 5 + topicSize;
          deliver(new TextDecoder().decode(bytes.slice(start, start + eventSize)));
          return;
        }
        const [, ref, , event, payload] = JSON.parse(message.data);
        if (ref === '1' && event === 'phx_reply') {
          resolve(payload.status);
          return;
        }
        if (event === 'broadcast') deliver(payload.event);
      };
    });
    this.socket.send(JSON.stringify(['1', '1', topic, 'phx_join', {
      config: {
        private: true,
        broadcast: { ack: false, self: false },
        presence: { enabled: false },
        postgres_changes: [],
      },
      access_token: token,
    }]));
    return Promise.race([joined, new Promise((resolve) => setTimeout(() => resolve('timeout'), 8000))]);
  }

  expect(event) {
    if (this.events.includes(event)) {
      this.events.splice(this.events.indexOf(event), 1);
      return Promise.resolve(true);
    }
    return Promise.race([
      new Promise((resolve) => this.waiters.push([event, () => resolve(true)])),
      new Promise((resolve) => setTimeout(() => resolve(false), 8000)),
    ]);
  }

  close() {
    this.socket?.close();
  }
}

async function main() {
  const alex = await user('Alex');
  const sam = await user('Sam');
  const outsider = await user('Outsider');

  for (const person of [alex, sam, outsider]) {
    check((await rpc('ensure_my_profile', person.token)).status === 200, 'profile initialized');
  }
  const created = await rpc('create_couple', alex.token, { workspace_name: 'Finance REST', workspace_currency: 'EUR' });
  check(created.status === 200, 'owner creates a EUR workspace');
  const workspace = created.data;

  // The owner listens on the private workspace channel; the outsider cannot join.
  const alexChannel = new Channel();
  check((await alexChannel.open(workspace, alex.token)) === 'ok', 'owner joins the private channel');
  const outsiderChannel = new Channel();
  check((await outsiderChannel.open(workspace, outsider.token)) === 'error', 'outsider cannot join the private channel');
  outsiderChannel.close();

  // The partner joins through the invitation RPCs and inherits the currency.
  const invitation = await rpc('create_partner_invitation', alex.token, {
    workspace_id: workspace,
    recipient_email: sam.email,
  });
  check(invitation.status === 200, 'owner invites the partner');
  check((await rpc('accept_partner_invitation', sam.token, { invitation_id: invitation.data })).status === 200,
    'partner accepts the invitation');
  check(await alexChannel.expect('membership'), 'owner receives the membership event when the partner joins');
  const samWorkspace = await request(`/rest/v1/couples?id=eq.${workspace}&select=currency`, { token: sam.token });
  check(samWorkspace.data?.[0]?.currency === 'EUR', 'partner sees the workspace currency');
  check((await rpc('update_couple_settings', alex.token, {
    workspace_id: workspace, workspace_name: 'Finance REST', workspace_currency: 'USD',
  })).status === 400, 'the workspace currency cannot be changed');

  const samChannel = new Channel();
  check((await samChannel.open(workspace, sam.token)) === 'ok', 'partner joins the private channel');

  // Budget plan by the partner reaches the owner.
  check((await rpc('set_budget_plan', sam.token, {
    workspace_id: workspace, plan_month: '2026-04-01', plan_member: null, amount: 580000, is_recurring: true,
  })).status === 200, 'partner sets the recurring household target');
  check(await alexChannel.expect('household_budgets'), 'owner receives the budget event');
  check((await rpc('set_budget_plan', alex.token, {
    workspace_id: workspace, plan_month: '2026-04-01', plan_member: sam.id, amount: 280000, is_recurring: true,
  })).status === 200, 'owner sets the partner allocation');

  // A shared expense saved by the owner reaches the partner.
  const expenseId = randomUUID();
  const expense = {
    id: expenseId, title: 'Dinner', category: 'Leisure', spent_on: '2026-04-10',
    recurrence: 'none', responsibility: 'equal',
    payments: [{ member_id: alex.id, amount_minor: 6000 }, { member_id: sam.id, amount_minor: 4000 }],
  };
  check((await rpc('save_expense', alex.token, { workspace_id: workspace, expense })).status === 200,
    'owner saves a shared expense');
  check((await rpc('save_expense', alex.token, { workspace_id: workspace, expense })).status === 200,
    'retrying the same expense succeeds');
  check(await samChannel.expect('expenses'), 'partner receives the expense event');
  const overview = await rpc('finance_overview', sam.token, { workspace_id: workspace, month: '2026-05-01' });
  check(overview.status === 200 && overview.data.target.amount_minor === 580000,
    'the recurring target carries into the next month');
  const april = await rpc('finance_overview', sam.token, { workspace_id: workspace, month: '2026-04-01' });
  const dinner = april.data.occurrences.filter((row) => row.id === expenseId);
  check(dinner.length === 1 && dinner[0].amount_minor === 10000 && dinner[0].payments.length === 2,
    'one transaction holds both payments');
  check((await rpc('save_expense', sam.token, {
    workspace_id: workspace,
    expense: { ...expense, id: randomUUID(), payments: [{ member_id: outsider.id, amount_minor: 100 }] },
  })).status === 400, 'a payment by a non-member is rejected');

  // Custom categories are shared.
  check((await request('/rest/v1/expense_categories', {
    token: alex.token, method: 'POST', body: { couple_id: workspace, name: 'Health' },
  })).status === 201, 'owner adds a custom category');
  check(await samChannel.expect('expense_categories'), 'partner receives the category event');
  const categories = await request(`/rest/v1/expense_categories?couple_id=eq.${workspace}&select=name`, { token: sam.token });
  check(categories.data?.some((row) => row.name === 'Health'), 'partner sees the custom category');
  check((await request('/rest/v1/expense_categories', {
    token: sam.token, method: 'POST', body: { couple_id: workspace, name: 'HEALTH' },
  })).status === 409, 'a duplicate category is rejected');

  // Debts: the equal split makes Sam owe Alex 10.00 in April.
  const ledger = await rpc('finance_debt_ledger', alex.token, { workspace_id: workspace });
  const aprilDebt = ledger.data.months.find((row) => row.month === '2026-04-01');
  check(aprilDebt?.auto_second === 1000 && aprilDebt.auto_first === 0, 'the automatic debt is calculated');
  const balance = await rpc('add_debt_balance', sam.token, {
    workspace_id: workspace, request_id: randomUUID(), month: '2026-04-01', first_owes: 0, second_owes: 2000,
  });
  check(balance.status === 200, 'partner adds a manual balance');
  check(await alexChannel.expect('finance_debts'), 'owner receives the debt event');
  const overpay = await rpc('record_settlement', sam.token, {
    workspace_id: workspace, settlement_id: randomUUID(), month: '2026-04-01', payer: sam.id,
    amount: 3001, settled_on: '2026-04-20',
  });
  check(overpay.status === 400 && overpay.data?.code === '23514', 'an overpayment is rejected');
  const settlement = randomUUID();
  check((await rpc('record_settlement', sam.token, {
    workspace_id: workspace, settlement_id: settlement, month: '2026-04-01', payer: sam.id,
    amount: 1000, settled_on: '2026-04-20',
  })).status === 200, 'partner records a partial settlement');
  check(await alexChannel.expect('finance_settlements'), 'owner receives the settlement event');
  check((await rpc('reverse_settlement', alex.token, {
    workspace_id: workspace, settlement_id: settlement, reversal_id: randomUUID(),
  })).status === 200, 'owner reverses the settlement');
  const reopened = await rpc('finance_debt_ledger', sam.token, { workspace_id: workspace });
  const reopenedApril = reopened.data.months.find((row) => row.month === '2026-04-01');
  check(reopenedApril.second_paid === 0 && reopened.data.settlements.length === 2,
    'the reversal keeps the history and reopens the balance');

  // Individual Debts introduction preference.
  check((await request(`/rest/v1/profiles?id=eq.${sam.id}`, {
    token: sam.token, method: 'PATCH', body: { finance_debts_intro_hidden: true }, prefer: 'return=representation',
  })).data?.[0]?.finance_debts_intro_hidden === true, 'partner hides the Debts introduction');
  const alexProfile = await request(`/rest/v1/profiles?id=eq.${alex.id}&select=finance_debts_intro_hidden`, { token: alex.token });
  check(alexProfile.data?.[0]?.finance_debts_intro_hidden === false, 'the preference is individual');

  // Outsider and anonymous access.
  check((await rpc('finance_overview', outsider.token, { workspace_id: workspace, month: '2026-04-01' })).status === 403,
    'outsider cannot read the finance overview');
  const outsiderRows = await request(`/rest/v1/finance_debts?couple_id=eq.${workspace}`, { token: outsider.token });
  check(outsiderRows.status === 200 && outsiderRows.data.length === 0, 'outsider sees no debts');
  check((await request('/rest/v1/finance_settlements')).status === 401, 'anonymous settlement reads are refused');
  check((await rpc('finance_debt_ledger', undefined, { workspace_id: workspace })).status === 401,
    'anonymous ledger calls are refused');
  check((await request(`/rest/v1/expense_payments?couple_id=eq.${workspace}`, {
    token: alex.token, method: 'POST', body: { couple_id: workspace, expense_id: expenseId, member_id: alex.id, amount_minor: 1 },
  })).status === 403, 'direct payment writes are refused');

  // The partner leaves: history stays, access ends, the owner is notified.
  check((await rpc('leave_workspace', sam.token, { workspace_id: workspace })).status === 200, 'partner leaves');
  check(await alexChannel.expect('membership'), 'owner receives the membership event when the partner leaves');
  check((await rpc('finance_overview', sam.token, { workspace_id: workspace, month: '2026-04-01' })).status === 403,
    'the departed partner loses access');
  const kept = await rpc('finance_overview', alex.token, { workspace_id: workspace, month: '2026-04-01' });
  check(kept.data.occurrences.some((row) => row.payments.some((p) => p.member_id === sam.id)),
    'shared history keeps the departed partner payment');

  alexChannel.close();
  samChannel.close();
  console.log(`finance_rest.mjs: ${passed} checks passed`);
}

main().then(() => process.exit(0)).catch((error) => {
  console.error(error.message);
  process.exit(1);
});
