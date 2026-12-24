import { test, before, after } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createServer } from "node:http";
import { once } from "node:events";
import { chromium } from "playwright";

const PORT = 8181;
const PORTAL = `http://example.test:${PORT}`;
const PORTAL_ROOT = `${PORTAL}/`;
const IDP_LOGOUT = `http://idp.example.test:${PORT}/logout`;
const IDP_AUTHORIZE = `http://idp.example.test:${PORT}/oauth2/authorize`;
const CLIENT_ID = "ci-client";
const SWITCH_LABEL = "Sign out / switch account";
const LOGOUT_LABEL = "Log out of all apps";
const DENIED_PATH = "/?login_error=access_denied&reason=not_corporate";

const renderedPage = (variable) => readFileSync(process.env[variable] ?? assert.fail(`${variable} is not set`), "utf8");
const pages = { withIdp: renderedPage("LANDING_PAGE"), withoutIdp: renderedPage("LANDING_PAGE_NO_IDP"), shared: renderedPage("LANDING_PAGE_SHARED") };

let platform;
let server;
let browser;

const redirect = (location) => ({ status: 302, headers: { location } });

function platformResponse(url) {
  switch (url.hostname + url.pathname) {
    case "example.test/":
      return { status: 200, headers: { "content-type": "text/html" }, body: platform.html };
    case "example.test/oauth2/auth":
      return { status: platform.proxyAuthStatus };
    case "example.test/oauth2/start":
      return { status: 200, headers: { "content-type": "text/html" }, body: "oauth2-proxy start" };
    case "example.test/api/me":
      return platform.me
        ? { status: 200, headers: { "content-type": "application/json" }, body: JSON.stringify(platform.me) }
        : redirect(IDP_AUTHORIZE);
    case "example.test/api/email":
      return { status: 202, headers: { "content-type": "application/json" }, body: "{}" };
    case "example.test/api/smb":
      return platform.smb ?? { status: 404 };
    case "signin.example.test/logout":
      return { status: 200, headers: { "content-type": "text/html" }, body: "signed out" };
    case "example.test/oauth2/sign_out":
    case "auth.example.test/oauth2/sign_out":
      return redirect(url.searchParams.get("rd"));
    case "idp.example.test/logout":
      return redirect(url.searchParams.get("logout_uri"));
    case "idp.example.test/oauth2/authorize":
      return { status: 200 };
    default:
      return { status: 404 };
  }
}

before(async () => {
  server = createServer((request, response) => {
    const url = new URL(request.url, `http://${request.headers.host}`);
    platform.hits.push({ endpoint: url.hostname + url.pathname, url });
    const { status, headers, body } = platformResponse(url);
    response.writeHead(status, headers).end(body);
  });
  server.listen(PORT, "127.0.0.1");
  await once(server, "listening");
  browser = await chromium.launch({
    executablePath: process.env.CHROMIUM_PATH || undefined,
    args: [`--host-resolver-rules=MAP example.test 127.0.0.1, MAP *.example.test 127.0.0.1`],
  });
});

after(async () => {
  await browser?.close();
  server?.close();
});

async function openPortal(t, html) {
  platform = { html, proxyAuthStatus: 401, hits: [] };
  const context = await browser.newContext();
  t.after(() => context.close());
  await context.route((url) => !url.hostname.endsWith("example.test"), (route) => route.abort());
  const page = await context.newPage();
  const errors = [];
  page.on("pageerror", (error) => errors.push(error.message));
  t.after(() => assert.deepEqual(errors, [], "page raised script errors"));
  return page;
}

const hitEndpoints = () => platform.hits.map((hit) => hit.endpoint);

async function visit(page, path = "/") {
  await page.goto(PORTAL + path);
  await page.waitForFunction(() => document.getElementById("auth-btn").textContent !== "Checking session...");
}

function portalState(page) {
  return page.evaluate(() => {
    const button = document.getElementById("auth-btn");
    return {
      url: location.href,
      button: button.textContent,
      buttonIsLogout: button.classList.contains("auth-btn-logout"),
      banner: document.querySelector(".auth-error-banner")?.textContent ?? null,
      bannerAction: document.querySelector(".auth-error-banner .banner-action")?.textContent ?? null,
      toasts: [...document.querySelectorAll(".toast")].map((toast) => toast.textContent),
      marker: localStorage.getItem("foss_cognito_alive_ts"),
      justLoggedIn: sessionStorage.getItem("foss_just_logged_in"),
    };
  });
}

test("a fresh visit offers Login, which starts the oauth2-proxy flow", async (t) => {
  const page = await openPortal(t, pages.withIdp);
  await visit(page);

  const state = await portalState(page);
  assert.equal(state.button, "Login");
  assert.equal(state.banner, null);
  assert.equal(state.marker, null);

  await page.click("#auth-btn");
  await page.waitForURL("**/oauth2/start?**");
  assert.equal(new URL(page.url()).searchParams.get("rd"), PORTAL);
});

test("a live proxy session after Login offers Log out of all apps", async (t) => {
  const page = await openPortal(t, pages.withIdp);
  await visit(page);
  await page.click("#auth-btn");
  await page.waitForURL("**/oauth2/start?**");

  platform.proxyAuthStatus = 202;
  await visit(page);

  const state = await portalState(page);
  assert.equal(state.button, LOGOUT_LABEL);
  assert.ok(state.buttonIsLogout);
  assert.ok(state.marker, "IdP-alive marker should be set");
  assert.ok(state.toasts.includes("You are now logged in."));
});

test("an access denial offers the account switch on the button and the banner", async (t) => {
  const page = await openPortal(t, pages.withIdp);
  await visit(page);
  await page.evaluate(() => sessionStorage.setItem("foss_just_logged_in", "1"));
  await visit(page, DENIED_PATH);

  const state = await portalState(page);
  assert.equal(state.url, PORTAL_ROOT, "denial params should be stripped");
  assert.equal(state.button, SWITCH_LABEL);
  assert.ok(state.buttonIsLogout);
  assert.match(state.banner, /Access Denied/);
  assert.match(state.banner, /personal account/);
  assert.equal(state.bannerAction, SWITCH_LABEL);
  assert.ok(state.marker, "IdP-alive marker should be set");
  assert.equal(state.justLoggedIn, null);
});

test("a reload after a denial keeps the logout offer without a logged-in toast or a background authorize", async (t) => {
  const page = await openPortal(t, pages.withIdp);
  await visit(page);
  await page.evaluate(() => sessionStorage.setItem("foss_just_logged_in", "1"));
  await visit(page, DENIED_PATH);
  await page.reload();
  await page.waitForLoadState("networkidle");

  const state = await portalState(page);
  assert.equal(state.button, LOGOUT_LABEL);
  assert.equal(state.banner, null);
  assert.ok(!state.toasts.some((toast) => /logged in/.test(toast)));
  assert.ok(hitEndpoints().includes("example.test/api/me"), "/api/me should be fetched");
  assert.ok(
    !hitEndpoints().includes("idp.example.test/oauth2/authorize"),
    "/api/me redirect to the IdP must not be followed",
  );
});

const apiMeHits = () => hitEndpoints().filter((endpoint) => endpoint === "example.test/api/me").length;
const visibleModalPanels = (page) =>
  page.evaluate(() => {
    const modal = document.getElementById("email-modal");
    const panels = ["form", "pending", "hold"].filter(
      (name) => getComputedStyle(document.getElementById(`email-modal-${name}`)).display !== "none",
    );
    return modal.classList.contains("visible") ? panels : [];
  });

async function visitSignedInAs(t, me) {
  const page = await openPortal(t, pages.withIdp);
  platform.proxyAuthStatus = 202;
  platform.me = me;
  await page.clock.install();
  await visit(page);
  await page.waitForLoadState("networkidle");
  return page;
}

test("a verified user lands on the portal with no extra screen", async (t) => {
  const page = await visitSignedInAs(t, { state: "verified", email: "user@example.test" });

  assert.deepEqual(await visibleModalPanels(page), []);
  assert.equal(apiMeHits(), 1);
});

for (const state of ["relinking", "relink_failed"]) {
  test(`a held user (${state}) sees the hold panel and is not polled`, async (t) => {
    const page = await visitSignedInAs(t, { state, email: "user@example.test" });

    assert.deepEqual(await visibleModalPanels(page), ["hold"]);
    assert.match(await page.textContent("#hold-text"), /administrator is finishing your account setup/);
    const hitsAfterRender = apiMeHits();
    await page.clock.runFor(60000);
    assert.equal(apiMeHits(), hitsAfterRender);
  });

  test(`a held user (${state}) can log out from inside the hold panel`, async (t) => {
    const page = await visitSignedInAs(t, { state, email: "user@example.test" });
    platform.hits.length = 0;

    await page.click("#email-modal-hold #hold-logout-btn", { timeout: 5000 });
    await page.waitForSelector('.toast:has-text("You have been logged out.")');

    assert.ok(hitEndpoints().includes("auth.example.test/oauth2/sign_out"));
    assert.ok(hitEndpoints().includes("idp.example.test/logout"));
  });
}

async function switchAccountVia(t, selector, { dismissBanner }) {
  const page = await openPortal(t, pages.withIdp);
  await visit(page, "/?login_error=access_denied&reason=wrong_organization");
  if (dismissBanner) {
    await page.click(".auth-error-banner .banner-dismiss");
    await page.waitForSelector(".auth-error-banner", { state: "detached" });
  }
  platform.hits.length = 0;

  await page.click(selector);
  await page.waitForSelector('.toast:has-text("You have been logged out.")');

  const logoutHits = platform.hits.filter((hit) => hit.endpoint !== "example.test/oauth2/auth");
  assert.deepEqual(
    logoutHits.map((hit) => hit.endpoint),
    ["auth.example.test/oauth2/sign_out", "idp.example.test/logout", "example.test/"],
  );
  const [signOut, idpLogout] = logoutHits;
  assert.equal(signOut.url.searchParams.get("rd"), `${IDP_LOGOUT}?client_id=${CLIENT_ID}&logout_uri=${PORTAL}`);
  assert.equal(idpLogout.url.searchParams.get("client_id"), CLIENT_ID);
  assert.equal(idpLogout.url.searchParams.get("logout_uri"), PORTAL);

  const state = await portalState(page);
  assert.equal(state.url, PORTAL_ROOT);
  assert.equal(state.button, "Login");
  assert.equal(state.marker, null);
}

test("switching account from the banner ends the proxy and IdP sessions", (t) =>
  switchAccountVia(t, ".auth-error-banner .banner-action", { dismissBanner: false }));

test("switching account from the header button ends the proxy and IdP sessions", (t) =>
  switchAccountVia(t, "#auth-btn", { dismissBanner: true }));

test("without IdP logout config a denial shows the banner but keeps Login", async (t) => {
  const page = await openPortal(t, pages.withoutIdp);
  await visit(page, DENIED_PATH);

  const state = await portalState(page);
  assert.equal(state.url, PORTAL_ROOT);
  assert.equal(state.button, "Login");
  assert.match(state.banner, /Access Denied/);
  assert.equal(state.bannerAction, null);
  assert.equal(state.marker, null);
});

const MPASS_ID = "1020010000027870";

function signedInUser(page) {
  return page.evaluate(() => {
    const visible = (id) => {
      const element = document.getElementById(id);
      return element.checkVisibility() ? element : null;
    };
    const pill = visible("signed-in-user");
    if (!pill) return null;
    return {
      label: visible("signed-in-name")?.textContent ?? null,
      mpassId: visible("signed-in-mpass") ? document.getElementById("signed-in-mpass-id").textContent : null,
      initials: visible("signed-in-initials")?.textContent ?? null,
      personIcon: Boolean(visible("signed-in-person-icon")),
      nameChildElements: document.getElementById("signed-in-name").childElementCount,
      pillRightOfButton:
        pill.getBoundingClientRect().left >= document.getElementById("auth-btn").getBoundingClientRect().right,
    };
  });
}

const identityCases = [
  {
    title: "a verified user with a name sees the name, initials and mPass ID",
    me: { state: "verified", mpass_id: MPASS_ID, email: "jane@example.test", display_name: "Jane van Doe" },
    expected: { label: "Jane van Doe", mpassId: MPASS_ID, initials: "JD", personIcon: false },
  },
  {
    title: "a verified user without a name sees the verified email",
    me: { state: "verified", mpass_id: MPASS_ID, email: "jane@example.test" },
    expected: { label: "jane@example.test", mpassId: MPASS_ID, initials: null, personIcon: true },
  },
  {
    title: "an unverified email is never shown",
    me: { state: "pending_verification", mpass_id: MPASS_ID, email: "typo@example.test" },
    expected: { label: null, mpassId: MPASS_ID, initials: null, personIcon: true },
  },
  {
    title: "a user who has given no email sees only the mPass ID",
    me: { state: "not_collected", mpass_id: MPASS_ID },
    expected: { label: null, mpassId: MPASS_ID, initials: null, personIcon: true },
  },
  {
    title: "an /api/me without the mPass ID still shows the name",
    me: { state: "verified", email: "jane@example.test", display_name: "Jane" },
    expected: { label: "Jane", mpassId: null, initials: "J", personIcon: false },
  },
];

for (const { title, me, expected } of identityCases) {
  test(title, async (t) => {
    const page = await visitSignedInAs(t, me);

    const user = await signedInUser(page);
    assert.deepEqual(
      { label: user.label, mpassId: user.mpassId, initials: user.initials, personIcon: user.personIcon },
      expected,
    );
    assert.ok(user.pillRightOfButton, "the identity pill sits to the right of the auth button");
  });
}

test("a display name is rendered as text, never as markup", async (t) => {
  const markup = '<img src=x onerror="window.injected=1">';
  const page = await visitSignedInAs(t, { state: "verified", mpass_id: MPASS_ID, display_name: markup });

  const user = await signedInUser(page);
  assert.equal(user.label, markup);
  assert.equal(user.nameChildElements, 0);
  assert.equal(await page.evaluate(() => window.injected), undefined);
});

test("a signed-out visitor sees no identity", async (t) => {
  const page = await openPortal(t, pages.withIdp);
  platform.me = { state: "verified", mpass_id: MPASS_ID, display_name: "Jane" };
  await visit(page);
  await page.waitForLoadState("networkidle");

  assert.equal((await portalState(page)).button, "Login");
  assert.equal(await signedInUser(page), null);
});

test("a failed /api/me keeps the logout offer but shows no identity", async (t) => {
  const page = await visitSignedInAs(t, undefined);

  assert.equal((await portalState(page)).button, LOGOUT_LABEL);
  assert.ok(hitEndpoints().includes("example.test/api/me"));
  assert.equal(await signedInUser(page), null);
});

const restoreFromBackForwardCache = (page) =>
  page.evaluate(() => window.dispatchEvent(new PageTransitionEvent("pageshow", { persisted: true })));

test("a back-forward restore shows whoever is signed in now", async (t) => {
  const page = await visitSignedInAs(t, { state: "verified", mpass_id: MPASS_ID, display_name: "Jane" });
  platform.me = { state: "verified", mpass_id: "2020", display_name: "Omar" };

  await restoreFromBackForwardCache(page);
  await page.waitForFunction(() => document.getElementById("signed-in-name").textContent === "Omar");

  assert.equal((await signedInUser(page)).mpassId, "2020");
});

test("a back-forward restore after sign-out hides the identity", async (t) => {
  const page = await visitSignedInAs(t, { state: "verified", mpass_id: MPASS_ID, display_name: "Jane" });
  assert.ok(await signedInUser(page));
  platform.proxyAuthStatus = 401;
  await page.evaluate(() => localStorage.removeItem("foss_cognito_alive_ts"));

  await restoreFromBackForwardCache(page);
  await page.waitForFunction(() => document.getElementById("auth-btn").textContent === "Login");

  assert.equal(await signedInUser(page), null);
});

test("a display name that is not text cannot block the collection modal", async (t) => {
  const page = await visitSignedInAs(t, { state: "not_collected", mpass_id: MPASS_ID, display_name: 42 });

  assert.deepEqual(await visibleModalPanels(page), ["form"]);
  const user = await signedInUser(page);
  assert.deepEqual({ label: user.label, mpassId: user.mpassId }, { label: null, mpassId: MPASS_ID });
});

test("a back-forward restore hides the previous identity until /api/me answers", async (t) => {
  const page = await visitSignedInAs(t, { state: "verified", mpass_id: MPASS_ID, display_name: "Jane" });
  let releaseMe;
  const meReleased = new Promise((resolve) => { releaseMe = resolve; });
  let markMeRequested;
  const meRequested = new Promise((resolve) => { markMeRequested = resolve; });
  await page.route("**/api/me", async (route) => {
    markMeRequested();
    await meReleased;
    await route.continue();
  });
  platform.me = { state: "verified", mpass_id: "2020", display_name: "Omar" };

  await restoreFromBackForwardCache(page);
  await meRequested;
  assert.equal(await signedInUser(page), null);

  releaseMe();
  await page.waitForFunction(() => document.getElementById("signed-in-name").textContent === "Omar");
});

test("submitting a display name shows it in the header", async (t) => {
  const page = await visitSignedInAs(t, { state: "not_collected", mpass_id: MPASS_ID });
  platform.me = { state: "pending_verification", mpass_id: MPASS_ID, email: "jane@example.test", display_name: "Jane Doe" };

  await page.fill("#email-input", "jane@example.test");
  await page.fill("#name-input", "Jane Doe");
  await page.check("#consent-check");
  await page.click("#email-submit-btn");
  await page.waitForFunction(() => document.getElementById("signed-in-name").textContent === "Jane Doe");

  assert.equal((await signedInUser(page)).initials, "JD");
});

// Shared mode: the page serves several organizations and asks /api/smb which apps to show.

const smbAnswer = (body, status = 200) => ({
  status,
  headers: { "content-type": "application/json" },
  body: JSON.stringify(body),
});
const ACME = smbAnswer({
  name: "Acme",
  apps: { plane: "http://pm.acme.example.test:8181", twenty: "http://crm.acme.example.test:8181" },
});
const GLOBEX = smbAnswer({
  name: "Globex",
  apps: { plane: "http://pm.globex.example.test:8181", erpnext: "http://erp.globex.example.test:8181" },
});
const VERIFIED = { state: "verified", mpass_id: MPASS_ID, email: "jane@example.test", display_name: "Jane Doe" };

async function visitShared(t, smb, me = VERIFIED) {
  const page = await openPortal(t, pages.shared);
  Object.assign(platform, { proxyAuthStatus: 202, me, smb });
  await visit(page);
  await page.waitForLoadState("networkidle");
  return page;
}

function sharedState(page) {
  return page.evaluate(() => {
    const shown = (selector) => [...document.querySelectorAll(selector)].filter((element) =>
      element.checkVisibility({ visibilityProperty: true }));
    const text = (selector) => shown(selector)[0]?.textContent.trim() ?? null;
    return {
      cards: shown(".cards-grid .app-card").map((card) => [card.querySelector(".card-name").textContent, card.href]),
      pills: shown(".app-pills .app-pill").map((pill) => pill.textContent),
      count: text(".section-heading-count"),
      organization: text(".org-name"),
      notice: text("#apps-notice-title"),
      noticeButton: text("#apps-notice-btn"),
      button: document.getElementById("auth-btn").textContent,
    };
  });
}

const NO_APPS = { cards: [], pills: [], count: null, organization: null };

test("shared mode shows exactly the apps of the person's organization", async (t) => {
  const page = await visitShared(t, ACME);

  assert.deepEqual(await sharedState(page), {
    cards: [["Plane", "http://pm.acme.example.test:8181/"], ["Twenty", "http://crm.acme.example.test:8181/"]],
    pills: ["Plane", "Twenty"],
    count: "2 apps",
    organization: "Acme",
    notice: null,
    noticeButton: null,
    button: LOGOUT_LABEL,
  });
  assert.equal((await signedInUser(page)).label, "Jane Doe");
  assert.deepEqual(await visibleModalPanels(page), []);
});

test("shared mode sends nothing that names an organization and keeps the path of an app", async (t) => {
  const page = await visitShared(t, GLOBEX);

  assert.deepEqual((await sharedState(page)).cards, [
    ["Plane", "http://pm.globex.example.test:8181/"],
    ["ERPNext", "http://erp.globex.example.test:8181/app"],
  ]);
  const asked = platform.hits.filter((hit) => hit.endpoint === "example.test/api/smb");
  assert.deepEqual(asked.map((hit) => hit.url.search), [""]);
});

test("shared mode shows the organization's name as text", async (t) => {
  const name = '<img src=x onerror="window.injected=1">';
  const page = await visitShared(t, smbAnswer({ name, apps: { plane: "http://pm.acme.example.test:8181" } }));

  assert.equal((await sharedState(page)).organization, name);
  assert.equal(await page.evaluate(() => window.injected), undefined);
});

test("shared mode shows no app before /api/smb answers", async (t) => {
  const page = await openPortal(t, pages.shared);
  Object.assign(platform, { proxyAuthStatus: 202, me: VERIFIED, smb: ACME });
  let release;
  const released = new Promise((resolve) => { release = resolve; });
  await page.route("**/api/smb", async (route) => { await released; await route.continue(); });
  await page.goto(PORTAL);

  assert.deepEqual(await sharedState(page), {
    ...NO_APPS, notice: "Loading your apps...", noticeButton: null, button: "Checking session...",
  });
  release();
  await page.waitForFunction(() => document.body.dataset.apps === "ready");
});

for (const { title, smb, expected } of [
  {
    title: "a person whose organization has no access",
    smb: smbAnswer({ error: "smb_access_denied" }, 403),
    expected: { notice: "No access with this account", noticeButton: SWITCH_LABEL, button: SWITCH_LABEL },
  },
  {
    title: "a failed lookup",
    smb: smbAnswer({ error: "verification_service_unavailable" }, 503),
    expected: { notice: "Your apps can't be loaded right now", noticeButton: "Try again", button: SWITCH_LABEL },
  },
  {
    title: "an answer that is not the expected JSON",
    smb: { status: 200, headers: { "content-type": "text/html" }, body: "<html>" },
    expected: { notice: "Your apps can't be loaded right now", noticeButton: "Try again", button: SWITCH_LABEL },
  },
  {
    title: "an expired session (redirect to the login)",
    smb: redirect(IDP_AUTHORIZE),
    expected: { notice: "Your session has ended", noticeButton: "Sign in", button: "Login" },
  },
  {
    title: "an expired session (401)",
    smb: { status: 401 },
    expected: { notice: "Your session has ended", noticeButton: "Sign in", button: "Login" },
  },
]) {
  test(`shared mode explains ${title} and asks for no email`, async (t) => {
    const page = await visitShared(t, smb, { state: "not_collected", mpass_id: MPASS_ID });

    assert.deepEqual(await sharedState(page), { ...NO_APPS, ...expected });
    assert.deepEqual(await visibleModalPanels(page), []);
    assert.ok(!hitEndpoints().includes("idp.example.test/oauth2/authorize"));
  });
}

test("shared mode tells an organization without apps so", async (t) => {
  const page = await visitShared(t, smbAnswer({ name: "Acme", apps: {} }));

  assert.deepEqual(await sharedState(page), { ...NO_APPS, notice: "No apps yet", noticeButton: null, button: LOGOUT_LABEL });
});

test("shared mode: Try again loads the apps once they can be read", async (t) => {
  const page = await visitShared(t, smbAnswer({}, 503));
  platform.smb = ACME;

  await page.click("#apps-notice-btn");
  await page.waitForFunction(() => document.body.dataset.apps === "ready");

  assert.equal((await sharedState(page)).cards.length, 2);
});

test("shared mode: Sign in after an expired session starts the oauth2-proxy flow", async (t) => {
  const page = await visitShared(t, { status: 401 });

  await page.click("#apps-notice-btn");
  await page.waitForURL("**/oauth2/start?**");
  assert.equal(new URL(page.url()).searchParams.get("rd"), PORTAL);
});

for (const { title, smb, selector } of [
  { title: "the header button", smb: ACME, selector: "#auth-btn" },
  { title: "the no-access notice", smb: smbAnswer({}, 403), selector: "#apps-notice-btn" },
]) {
  test(`shared mode: ${title} ends the session on the portal host and at the sign-in service`, async (t) => {
    const page = await visitShared(t, smb);
    platform.hits.length = 0;

    await page.click(selector);
    await page.waitForURL("http://signin.example.test:8181/logout?**");

    const [signOut, endSession] = platform.hits;
    assert.equal(signOut.endpoint, "example.test/oauth2/sign_out");
    assert.deepEqual(Object.fromEntries(endSession.url.searchParams), {
      client_id: CLIENT_ID, post_logout_redirect_uri: PORTAL_ROOT,
    });

    await visit(page);  // signed in again
    assert.ok(!(await portalState(page)).toasts.includes("You have been logged out."));
  });
}

test("shared mode: a back-forward restore drops the previous organization's apps", async (t) => {
  const page = await visitShared(t, ACME);
  platform.smb = GLOBEX;

  await restoreFromBackForwardCache(page);
  await page.waitForFunction(() => document.querySelector(".org-name").textContent === "Globex");
  assert.ok((await sharedState(page)).cards.every(([, href]) => href.includes(".globex.")));

  platform.smb = { status: 401 };
  await restoreFromBackForwardCache(page);
  await page.waitForFunction(() => document.body.dataset.apps === "expired");
  assert.deepEqual((await sharedState(page)).cards, []);
});

test("shared mode still collects a missing email address", async (t) => {
  const page = await visitShared(t, ACME, { state: "not_collected", mpass_id: MPASS_ID });

  assert.deepEqual(await visibleModalPanels(page), ["form"]);
});
