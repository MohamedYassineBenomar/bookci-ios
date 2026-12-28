// The app's first screen (www/index.html), run without a phone: `node --test tests/`
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const vm = require('vm');

const html = fs.readFileSync(__dirname + '/../www/index.html', 'utf8');
const script = html.slice(html.indexOf('<script>') + 8, html.lastIndexOf('</script>'));
const DEVICE = 'device-token-1';
const tick = () => new Promise((r) => setTimeout(r, 30));

/** Starts the page. `storage` and `phoneStore` are Maps that outlive a start, like on a phone. */
async function start({ storage = new Map(), phoneStore = new Map(), search = '', offline = false, alerts = 'granted', scan } = {}) {
  const els = {};
  const element = (id) => els[id] || (els[id] = {
    id, style: {}, textContent: '', value: '', className: '', children: [], onclick: null,
    addEventListener() {}, appendChild(c) { this.children.push(c); },
    set innerHTML(v) { this.html = v; if (v === '') this.children = []; },
    get innerHTML() { return this.html !== undefined ? this.html : this.textContent; },
  });
  const opened = [], sent = [], listeners = {}, asked = [];
  const marks = new Set(['boot']);               // <body class="boot">: the choice of the first screen is hidden
  const body = { classList: { remove: (c) => marks.delete(c), contains: (c) => marks.has(c) } };
  const localStorage = {
    getItem: (k) => (storage.has(k) ? storage.get(k) : null),
    setItem: (k, v) => storage.set(k, String(v)),
    removeItem: (k) => storage.delete(k),
  };
  const location = { search, get href() { return opened[opened.length - 1] || 'capacitor://localhost/index.html' + search; }, set href(v) { opened.push(v); } };
  const fetch = (url, options = {}) => {
    if (offline) return Promise.reject(new Error('offline'));
    sent.push({ url, method: options.method || 'GET', body: options.body ? JSON.parse(options.body) : null });
    return Promise.resolve({ ok: true, json: async () => ({ ok: true, name: 'Example Barbershop' }) });
  };
  const Plugins = {
    PushNotifications: {
      addListener(name, fn) { listeners[name] = fn; },
      checkPermissions: async () => ({ receive: alerts }),
      requestPermissions: async () => { asked.push(1); return { receive: alerts }; },
      register() { setTimeout(() => listeners.registration && listeners.registration({ value: DEVICE }), 0); },
    },
    Preferences: {
      get: async ({ key }) => ({ value: phoneStore.has(key) ? phoneStore.get(key) : null }),
      set: async ({ key, value }) => { phoneStore.set(key, value); },
    },
    App: { addListener() {} },
    BookCi: { scanCode: async () => scan || { status: 'closed' }, openSettings: async () => {} },
  };
  const window = { location, addEventListener() {}, Capacitor: { isNativePlatform: () => true, getPlatform: () => 'ios', Plugins } };
  const context = vm.createContext({
    window, document: { body, getElementById: element, querySelector: () => element('.subtitle'), createElement: () => element('new' + Math.random()) },
    localStorage, location, fetch, navigator: { onLine: !offline }, console: { log() {}, error() {} },
    // (a wait of seconds is a safety net of the page, not a step of it: it never comes in a test)
    URL, URLSearchParams, JSON, Promise, setTimeout: (fn, ms) => (ms >= 5000 ? 0 : setTimeout(fn, 0)), event: { stopPropagation() {} },
  });
  vm.runInContext(script, context);
  await tick();
  return { page: context, opened, sent, asked, els, storage, phoneStore, hidden: () => marks.has('boot'), calls: (part) => sent.filter((c) => c.url.includes(part)) };
}

const saved = (...items) => new Map([['bookci_dashboards', JSON.stringify(items)]]);
const staff = { role: 'staff', token: 'tok-staff', label: 'Staff Dashboard' };
const owner = { role: 'owner', token: 'tok-owner', label: 'Owner Dashboard' };

test('a worker is taken straight to the last dashboard', async () => {
  const app = await start({ storage: saved(staff, owner) });
  assert.strictEqual(app.opened[0], 'https://bookci.app/staff/tok-staff?cap=1');
});

test('after "Log out" nothing is opened and the dashboards are listed', async () => {
  const app = await start({ storage: saved(staff), search: '?logout=1' });
  assert.deepStrictEqual(app.opened, []);
  assert.strictEqual(app.els.workerPanel.style.display, 'block');
  assert.strictEqual(app.els.savedList.children.length, 1);
});

test('nobody is asked for alerts before they have a dashboard', async () => {
  const app = await start({ alerts: 'prompt' });
  await tick();
  assert.deepStrictEqual(app.asked, []);
  assert.deepStrictEqual(app.sent, []);
});

test('the list of dashboards survives a web view whose storage was emptied', async () => {
  const phoneStore = new Map();
  await start({ storage: saved(staff), phoneStore, search: '?logout=1' });
  assert.ok(phoneStore.get('bookci_dashboards').includes('tok-staff'), 'a copy is kept outside the web view');
  const again = await start({ storage: new Map(), phoneStore });
  assert.strictEqual(again.opened[0], 'https://bookci.app/staff/tok-staff?cap=1');
});

test('the phone is registered as an iPhone for every saved dashboard', async () => {
  const app = await start({ storage: saved(staff, owner), search: '?logout=1' });
  await tick();
  const bodies = app.calls('/api/device-token/register').map((c) => c.body).filter((b) => b.token === DEVICE);
  assert.deepStrictEqual(bodies.map((b) => b.role_token).sort(), ['tok-owner', 'tok-staff']);
  assert.ok(bodies.every((b) => b.platform === 'ios'));
});

test('"Remove" stops the alerts of that dashboard on this phone', async () => {
  const app = await start({ storage: saved(staff, owner), search: '?logout=1' });
  await tick();
  app.page.removeSaved(0);
  await tick();
  assert.deepStrictEqual(app.calls('/api/device-token/unregister').map((c) => c.body), [{ token: DEVICE, role_token: 'tok-staff' }]);
  assert.strictEqual(app.storage.get('bookci_forget'), '[]');
  assert.ok(!app.storage.get('bookci_dashboards').includes('tok-staff'));
});

test('a "Remove" made without internet is sent at the next start', async () => {
  const storage = saved(staff);
  storage.set('bookci_push_token', DEVICE);
  const first = await start({ storage, search: '?logout=1', offline: true });
  first.page.removeSaved(0);
  await tick();
  assert.strictEqual(storage.get('bookci_forget'), '["tok-staff"]');
  const next = await start({ storage });
  await tick();
  assert.deepStrictEqual(next.calls('/api/device-token/unregister').map((c) => c.body), [{ token: DEVICE, role_token: 'tok-staff' }]);
  assert.strictEqual(storage.get('bookci_forget'), '[]');
});

test('a dashboard that was removed and added again keeps its alerts', async () => {
  const storage = saved(staff);
  storage.set('bookci_push_token', DEVICE);
  const first = await start({ storage, search: '?logout=1', offline: true });
  first.page.removeSaved(0);
  first.page.saveDashboard('staff', 'tok-staff');
  const next = await start({ storage, search: '?logout=1' });
  await tick();
  assert.deepStrictEqual(next.calls('/api/device-token/unregister'), []);
});

test('a scanned staff or owner code opens that dashboard and saves it', async () => {
  const app = await start();
  app.page.openScanned('https://bookci.app/owner/tok-owner?lang=es');
  await tick();
  assert.strictEqual(app.opened[0], 'https://bookci.app/owner/tok-owner?cap=1');
  assert.ok(app.storage.get('bookci_dashboards').includes('tok-owner'));
});

test('a scanned code of a business opens its booking page in the app', async () => {
  const app = await start();
  app.page.openScanned('https://www.bookci.app/b/example-barbershop?lang=fr');
  await tick();
  assert.strictEqual(app.opened[0], 'https://bookci.app/b/example-barbershop?lang=fr&cap=1');
});

test('a code that is not BookCi\'s opens nothing', async () => {
  for (const code of ['https://evil.example/staff/tok', 'https://bookci.app.evil.example/b/x', 'https://bookci.app@evil.example/b/x',
    'http://bookci.app/b/x', 'javascript:alert(1)', 'bookci.app/b/x', 'WIFI:S:cafe;;', 'https://bookci.app/admin/secret',
    'https://bookci.app/start', '']) {
    const app = await start();
    app.page.openScanned(code);
    await tick();
    assert.deepStrictEqual(app.opened, [], code);
    assert.strictEqual(app.els.scanTxt.textContent, 'This is not a BookCi code.', code);
    assert.ok(!app.storage.has('bookci_dashboards') || app.storage.get('bookci_dashboards') === '[]', code);
  }
});

test('a camera that may not be used is explained, with the way to Settings', async () => {
  const app = await start({ scan: { status: 'denied' } });
  app.page.scanCode();
  await tick();
  assert.match(app.els.scanTxt.textContent, /may not use the camera/);
  assert.strictEqual(app.els.scanSet.style.display, '');
});

test('the choice of the first screen is not shown while a remembered dashboard opens', async () => {
  const nobody = await start();
  assert.strictEqual(nobody.hidden(), false, 'nobody is remembered: the choice is shown');

  const worker = await start({ storage: saved(staff) });
  assert.ok(worker.opened[0].includes('/staff/tok-staff'), 'the dashboard opens');
  assert.strictEqual(worker.hidden(), true, 'the choice does not flash before the dashboard');

  const out = await start({ storage: saved(staff), search: '?logout=1' });
  assert.deepStrictEqual(out.opened, [], 'after "Log out" nothing opens by itself');
  assert.strictEqual(out.hidden(), false);

  assert.ok(html.includes('<body class="boot">') && html.includes('.boot .role-picker{display:none}'));
});
