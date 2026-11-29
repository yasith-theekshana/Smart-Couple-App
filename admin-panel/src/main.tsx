import { lazy, Suspense, useEffect, useState, type FormEvent } from 'react';
import { createRoot } from 'react-dom/client';
import { createClient, type Session, type SupabaseClient } from '@supabase/supabase-js';
import './style.css';

const Markdown = lazy(() => import('react-markdown'));

type Status = 'draft' | 'published';
const fields = ['title_fr', 'summary_fr', 'content_fr', 'title_en', 'summary_en', 'content_en', 'category', 'cover_image_url'] as const;
type Field = typeof fields[number];
type Form = Record<Field, string>;
type Article = Record<Field, string | null> & { id: string; status: Status; updated_at: string };
const empty: Form = { title_fr: '', summary_fr: '', content_fr: '', title_en: '', summary_en: '', content_en: '', category: '', cover_image_url: '' };
const fieldLabels: Record<Field, string> = {
  title_fr: 'French title', summary_fr: 'French summary', content_fr: 'French content',
  title_en: 'English title', summary_en: 'English summary', content_en: 'English content',
  category: 'Category', cover_image_url: 'Cover image URL',
};
const limits: Record<Field, number> = {
  title_fr: 160, summary_fr: 500, content_fr: 50000, title_en: 160, summary_en: 500,
  content_en: 50000, category: 60, cover_image_url: 2048,
};

function https(value: string): string | undefined {
  try {
    const url = new URL(value);
    if (url.protocol === 'https:' && !url.username && !url.password) return url.href;
  } catch {
    return undefined;
  }
}

function App({ client }: { client: SupabaseClient }) {
  const [auth, setAuth] = useState<{ session: Session | null }>();
  const [access, setAccess] = useState<{ session: Session; allowed: boolean; failed: boolean }>();
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [message, setMessage] = useState('');
  const [busy, setBusy] = useState(false);
  useEffect(() => {
    const { data } = client.auth.onAuthStateChange((_, session) => setAuth({ session }));
    return () => data.subscription.unsubscribe();
  }, [client]);
  const session = auth?.session;
  const user = session?.user;
  useEffect(() => {
    if (!session) return;
    let active = true;
    void client.rpc('is_article_admin').then(({ data, error }) => {
      if (active) setAccess({ session, allowed: data === true && !!session.user.email_confirmed_at, failed: !!error });
    });
    return () => { active = false; };
  }, [client, session]);

  async function signIn(event: FormEvent) {
    event.preventDefault();
    setBusy(true);
    setMessage('');
    try {
      const { error } = await client.auth.signInWithPassword({ email: email.trim().toLowerCase(), password });
      if (error) setMessage('Sign-in failed. Check your details and confirm your email.');
    } catch {
      setMessage('Could not reach SmartCouple. Try again.');
    } finally {
      setPassword('');
      setBusy(false);
    }
  }
  async function signOut() {
    setMessage('');
    const { error } = await client.auth.signOut({ scope: 'local' });
    if (error) setMessage('Could not sign out. Try again.');
  }

  if (!auth || (session && access?.session !== session)) return <main className="gate" role="status">Checking access…</main>;
  if (!user) return <main className="gate">
    <p className="brand">SmartCouple</p><h1>Editorial sign-in</h1>
    <form onSubmit={(event) => void signIn(event)}>
      <label>Email<input type="email" autoComplete="username" required value={email} onChange={(event) => setEmail(event.target.value)} /></label>
      <label>Password<input type="password" autoComplete="current-password" required value={password} onChange={(event) => setPassword(event.target.value)} /></label>
      <button disabled={busy}>{busy ? 'Signing in…' : 'Sign in'}</button>
    </form>
    {message && <p role="alert">{message}</p>}
  </main>;
  if (!access?.allowed) return <main className="gate">
    <p className="brand">SmartCouple</p><h1>{access?.failed ? 'Could not verify access' : 'Administrator access required'}</h1>
    {access?.failed && <button onClick={() => window.location.reload()}>Retry</button>}
    <button className="secondary" onClick={() => void signOut()}>Sign out</button>
    {message && <p role="alert">{message}</p>}
  </main>;
  return <Editorial key={user.id} client={client} signOut={signOut} authMessage={message} />;
}

function Editorial({ client, signOut, authMessage }: { client: SupabaseClient; signOut: () => Promise<void>; authMessage: string }) {
  const [articles, setArticles] = useState<Article[]>();
  const [notice, setNotice] = useState('');
  const [filter, setFilter] = useState<'all' | Status>('all');
  const [search, setSearch] = useState('');
  const [editing, setEditing] = useState<Article | 'new'>();
  const [form, setForm] = useState<Form>(empty);
  const [preview, setPreview] = useState<'off' | 'fr' | 'en'>('off');
  const [busy, setBusy] = useState(false);
  async function load() {
    const result: Article[] = [];
    for (let start = 0; ; start += 200) {
      const { data, error } = await client.from('relationship_articles')
        .select('id,title_fr,title_en,category,status,updated_at')
        .order('updated_at', { ascending: false }).order('id').range(start, start + 199);
      if (error) { setNotice('Could not load articles. Check your access and try again.'); return; }
      result.push(...(data as Article[]));
      if (data.length < 200) break;
    }
    setArticles(result);
  }
  useEffect(() => { void load(); }, [client]);
  async function open(article: Article | 'new') {
    if (busy) return;
    setNotice('');
    setPreview('off');
    if (article === 'new') {
      setEditing(article);
      setForm(empty);
      return;
    }
    setBusy(true);
    try {
      const { data, error } = await client.from('relationship_articles')
        .select('id,title_fr,title_en,summary_fr,summary_en,content_fr,content_en,category,cover_image_url,status,updated_at')
        .eq('id', article.id).single();
      if (error) { setNotice('Could not open this article. Refresh and try again.'); return; }
      const details = data as Article;
      setEditing(details);
      setForm(Object.fromEntries(fields.map((field) => [field, details[field] ?? ''])) as Form);
    } finally { setBusy(false); }
  }
  async function save(status: Status) {
    if (!editing || busy) return;
    const values = Object.fromEntries(fields.map((field) => [field, form[field].trim() || null]));
    if (!values.title_fr || !values.summary_fr || !values.content_fr || !values.category ||
        (values.cover_image_url && !https(values.cover_image_url))) {
      setNotice('Enter French content and a category. Cover images require an HTTPS URL.');
      return;
    }
    setBusy(true);
    setNotice('');
    try {
      const query = client.from('relationship_articles');
      const mutation = editing === 'new'
        ? query.insert({ ...values, status })
        : query.update({ ...values, status }).eq('id', editing.id).eq('updated_at', editing.updated_at);
      const { error } = await mutation.select('id').single();
      if (error) { setNotice('Could not save. The article may have changed. Reopen it and try again.'); return; }
      setEditing(undefined);
      await load();
    } finally { setBusy(false); }
  }
  async function remove() {
    if (!editing || editing === 'new' || busy || !window.confirm('Delete this article?')) return;
    setBusy(true);
    try {
      const { error } = await client.from('relationship_articles').delete()
        .eq('id', editing.id).eq('updated_at', editing.updated_at).select('id').single();
      if (error) { setNotice('Could not delete. The article may have changed.'); return; }
      setEditing(undefined);
      await load();
    } finally { setBusy(false); }
  }
  const matches = articles?.filter((article) => (filter === 'all' || article.status === filter) &&
    [article.title_fr, article.title_en, article.category].some((value) => value?.toLowerCase().includes(search.trim().toLowerCase())));
  return <>
    <header><div className="brand">SmartCouple <span>Editorial</span></div><button className="secondary" onClick={() => void signOut()}>Sign out</button></header>
    <main>
      {authMessage && <p role="alert">{authMessage}</p>}
      {notice && <p className="notice" role="alert">{notice}</p>}
      {editing ? <section>
        <div className="toolbar"><h1>{editing === 'new' ? 'Create article' : 'Edit article'}</h1>
          <button className="secondary" disabled={busy} onClick={() => setEditing(undefined)}>Back to articles</button></div>
        <div className="toolbar"><label>Preview<select value={preview} onChange={(event) => setPreview(event.target.value as typeof preview)}>
          <option value="off">Editor</option><option value="fr">French</option><option value="en">English</option>
        </select></label></div>
        {preview === 'off' ? <div className="editor">{fields.map((field) => <label key={field}>{fieldLabels[field]}
          {field.includes('content') || field.includes('summary')
            ? <textarea maxLength={limits[field]} rows={field.includes('content') ? 9 : 3} disabled={busy} value={form[field]} onChange={(event) => setForm({ ...form, [field]: event.target.value })} />
            : <input maxLength={limits[field]} disabled={busy} value={form[field]} onChange={(event) => setForm({ ...form, [field]: event.target.value })} />}
        </label>)}</div> : <article className="preview">
          <h2>{(preview === 'en' && form.title_en.trim()) || form.title_fr}</h2>
          <p>{(preview === 'en' && form.summary_en.trim()) || form.summary_fr}</p>
          <Suspense fallback={<p role="status">Loading preview…</p>}>
            <Markdown skipHtml disallowedElements={['img']} urlTransform={(value) => https(value) ?? ''}>
              {(preview === 'en' && form.content_en.trim()) || form.content_fr}
            </Markdown>
          </Suspense>
        </article>}
        <div className="actions">
          <button disabled={busy} onClick={() => void save('published')}>{editing !== 'new' && editing.status === 'published' ? 'Save published changes' : 'Publish'}</button>
          <button className="secondary" disabled={busy} onClick={() => void save('draft')}>{editing !== 'new' && editing.status === 'published' ? 'Unpublish' : 'Save draft'}</button>
          {editing !== 'new' && <button className="danger" disabled={busy} onClick={() => void remove()}>Delete</button>}
        </div>
      </section> : <section>
        <div className="toolbar"><h1>Relationship articles</h1><button disabled={busy} onClick={() => void open('new')}>Create article</button></div>
        {articles && <div className="stats">
          {(['all', 'published', 'draft'] as const).map((status) => <div key={status}>
            <span>{status === 'all' ? 'Total articles' : status === 'published' ? 'Published' : 'Drafts'}</span>
            <strong>{status === 'all' ? articles.length : articles.filter((article) => article.status === status).length}</strong>
          </div>)}
        </div>}
        <div className="toolbar filters">
          <label>Search<input type="search" value={search} onChange={(event) => setSearch(event.target.value)} /></label>
          <label>Status<select value={filter} onChange={(event) => setFilter(event.target.value as typeof filter)}>
            <option value="all">All</option><option value="draft">Draft</option><option value="published">Published</option>
          </select></label>
        </div>
        {!articles && (notice ? <button className="secondary" onClick={() => { setNotice(''); void load(); }}>Retry</button> : <p role="status">Loading articles…</p>)}
        {matches?.length === 0 && <p>No articles match.</p>}
        <ul className="articles">{matches?.map((article) => <li key={article.id}>
          <div><h2>{article.title_fr}</h2><p>{article.category} · {article.status} · {new Date(article.updated_at).toLocaleDateString()}</p></div>
          <button className="secondary" disabled={busy} onClick={() => void open(article)}>Edit</button>
        </li>)}</ul>
      </section>}
    </main>
  </>;
}

const url = import.meta.env.VITE_SUPABASE_URL;
const key = import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY;
const loopback = import.meta.env.DEV && /^http:\/\/(?:localhost|127\.0\.0\.1):\d+$/.test(url ?? '');
const client = url && (https(url) || loopback) && key?.startsWith('sb_publishable_') ? createClient(url, key) : null;
createRoot(document.getElementById('root')!).render(client
  ? <App client={client} />
  : <main className="gate"><h1>SmartCouple Editorial</h1><p>Set the Supabase URL and publishable key to start.</p></main>);
