const assert = require('node:assert/strict');
const { chromium } = require('playwright');

// Isolated browser with synthetic sessions. No requests reach Supabase.
const baseUrl = process.env.AUTH_TEST_BASE_URL || 'http://localhost:8080';
const projectRef = process.env.AUTH_TEST_PROJECT_REF;
if (!projectRef) throw new Error('Set AUTH_TEST_PROJECT_REF to the development project ref');
const storageKey = `sb-${projectRef}-auth-token`;
const encode = value => Buffer.from(JSON.stringify(value)).toString('base64url');
const userId = '00000000-0000-0000-0000-000000000001';
function session(expirySeconds) {
  return {
    access_token: `${encode({alg:'HS256',typ:'JWT'})}.${encode({sub:userId,role:'authenticated',exp:Math.floor(Date.now()/1000)+expirySeconds})}.synthetic`,
    refresh_token: 'synthetic-refresh', token_type: 'bearer', expires_in: 3600,
    user: {id:userId,aud:'authenticated',email:'student@example.test',app_metadata:{},user_metadata:{},created_at:'2026-01-01T00:00:00Z'},
  };
}
(async () => {
  const browser = await chromium.launch({
    headless: true,
    ...(process.env.AUTH_TEST_BROWSER ? {executablePath:process.env.AUTH_TEST_BROWSER} : {}),
  });
  try {
    const context = await browser.newContext();
    const page = await context.newPage();
    page.setDefaultTimeout(30000);
    const errors = [];
    page.on('pageerror', error => errors.push(error.message));
    let rejectRefresh = false;
    let refreshes = 0;
    await context.route('https://*.supabase.co/**', route => {
      const url = new URL(route.request().url());
      if (url.searchParams.get('grant_type') === 'pkce') {
        return route.fulfill({status:400,contentType:'application/json',body:JSON.stringify({error_code:'flow_state_not_found',msg:'Synthetic consumed callback'})});
      }
      if (url.searchParams.get('grant_type') === 'refresh_token') {
        refreshes++;
        if (rejectRefresh) return route.fulfill({status:400,contentType:'application/json',body:JSON.stringify({error_code:'refresh_token_not_found',msg:'Synthetic revoked refresh token'})});
      }
      return route.fulfill({status:200,contentType:'application/json',body:JSON.stringify(url.pathname.endsWith('/logout')?{}:session(3600))});
    });
    async function open(path = '/') {
      await page.goto(new URL(path, baseUrl).toString(), {waitUntil:'domcontentloaded'});
      await page.locator('flt-semantics-placeholder').dispatchEvent('click');
    }
    async function expectPrivate() {
      await page.getByRole('button',{name:'Cerrar sesión',exact:true}).waitFor();
      assert.equal(await page.getByRole('button',{name:'Ingresar',exact:true}).count(), 0);
    }
    async function expectLogin() {
      await page.getByRole('button',{name:'Ingresar',exact:true}).waitFor();
      assert.equal(await page.getByRole('button',{name:'Cerrar sesión',exact:true}).count(), 0);
    }
    async function seed(value) {
      await page.evaluate(({key,value}) => localStorage.setItem(key, JSON.stringify(value)), {key:storageKey,value});
    }
    await open(); await expectLogin();
    await seed(session(3600));
    await open(); await expectPrivate();
    await page.reload({waitUntil:'domcontentloaded'});
    await page.locator('flt-semantics-placeholder').dispatchEvent('click');
    await expectPrivate();
    console.log('PASS: valid persisted session survives reload');
    await open('/?code=synthetic-consumed-code');
    await expectPrivate();
    console.log('PASS: invalid confirmation callback preserves a valid session');
    await page.getByRole('button',{name:'Cerrar sesión',exact:true}).click();
    await expectLogin();
    assert.equal(await page.evaluate(key => localStorage.getItem(key), storageKey), null);
    await open(); await expectLogin();
    console.log('PASS: logout removes storage and stays signed out after reload');
    await seed(session(-3600));
    await open(); await expectPrivate();
    assert.ok(refreshes > 0);
    console.log('PASS: expired access token restores through refresh');
    await page.getByRole('button',{name:'Cerrar sesión',exact:true}).click();
    await expectLogin();
    rejectRefresh = true;
    const previousRefreshes = refreshes;
    await seed(session(-3600));
    await open(); await expectLogin();
    // The initial login view can render before the SDK finishes recovery.
    await page.waitForFunction(key => localStorage.getItem(key) === null, storageKey);
    assert.ok(refreshes > previousRefreshes);
    await expectLogin();
    console.log('PASS: rejected refresh never exposes private content');
    assert.deepEqual(errors, []);
  } finally {
    await browser.close();
  }
})().catch(error => {console.error(error.message); process.exitCode = 1;});
