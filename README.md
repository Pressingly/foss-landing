# foss-landing

The FOSS platform's landing portal: one static page, served by nginx, that links to
every app and drives portal-wide sign-in and sign-out through oauth2-proxy.

> This page used to live at `landing/index.html.example` inside
> [Pressingly/foss-server-bundle](https://github.com/Pressingly/foss-server-bundle).
> That copy is deprecated. This repository is the source of truth for all new
> development, and its history carries the page's commits from the bundle.

## How the image works

The image ships `index.html.example` as a template. On every container start,
`docker-entrypoint.d/40-render-landing.sh` substitutes the placeholders from the
environment and writes `/usr/share/nginx/html/index.html`, then nginx starts.

Rendering happens at runtime, never at build time. Nothing deployment-specific is
baked into the image, so one tag serves every deployment: compose, Ansible and
Kubernetes alike.

## Configuration

| Variable | Placeholder | Required | Example |
|---|---|---|---|
| `PLATFORM_DOMAIN` | `{{DOMAIN}}` | yes | `moneta.askii.ai` |
| `PLATFORM_PROTOCOL` | `{{PROTOCOL}}` | yes | `https` |
| `OIDC_LOGOUT_URI` | `{{OIDC_LOGOUT_URI}}` | for sign-out | bare Cognito `/logout` endpoint |
| `OIDC_CLIENT_ID` | `{{OIDC_CLIENT_ID}}` | for sign-out | Cognito app client id |
| `SMB_NAME` | `{{SMB_NAME}}` | no | `foss` |
| `SUBDOMAIN_PREFIX` | `{{SUBDOMAIN_PREFIX}}` | no | empty |
| `OUTLINE_HOST` | `{{OUTLINE_HOST}}` | no | `docs.<PLATFORM_DOMAIN>` (default) |
| `DOCMOST_HOST` | `{{DOCMOST_HOST}}` | no | `docs-docmost.moneta.askii.ai` |
| `PLANE_HOST` | `{{PLANE_HOST}}` | no | `pm.<PLATFORM_DOMAIN>` (default) |
| `PENPOT_HOST` | `{{PENPOT_HOST}}` | no | `design.<PLATFORM_DOMAIN>` (default) |
| `TWENTY_HOST` | `{{TWENTY_HOST}}` | no | `twenty.<PLATFORM_DOMAIN>` (default) |
| `ZAMMAD_HOST` | `{{ZAMMAD_HOST}}` | no | `support.<PLATFORM_DOMAIN>` (default) |
| `CHATWOOT_HOST` | `{{CHATWOOT_HOST}}` | no | `chatwoot.moneta.askii.ai` |
| `MAUTIC_HOST` | `{{MAUTIC_HOST}}` | no | `mautic.moneta.askii.ai` |
| `ERPNEXT_HOST` | `{{ERPNEXT_HOST}}` | no | `erp.moneta.askii.ai` |
| `HRMS_HOST` | `{{HRMS_HOST}}` | no | `hrms.moneta.askii.ai` |
| `FRAPPE_CRM_HOST` | `{{FRAPPE_CRM_HOST}}` | no | `crm-frappe.moneta.askii.ai` |
| `RAVEN_HOST` | `{{RAVEN_HOST}}` | no | `chat-raven.moneta.askii.ai` |
| `ZULIP_HOST` | `{{ZULIP_HOST}}` | no | `chat-zulip.moneta.askii.ai` |
| `BUZZ_DOWNLOAD_MACOS_ARM64_URL` | `{{BUZZ_DOWNLOAD_MACOS_ARM64_URL}}` (Buzz page) | no | `https://downloads.example.com/Buzz-arm64.pkg` |
| `BUZZ_DOWNLOAD_MACOS_X64_URL` | `{{BUZZ_DOWNLOAD_MACOS_X64_URL}}` (Buzz page) | no | `https://downloads.example.com/Buzz-x86_64.pkg` |

- The container exits at startup if a required variable is unset or empty.
- Unset optional variables render as an empty string, except the five core app
  hosts, which fall back to their defaults.
- `SMB_NAME` and `SUBDOMAIN_PREFIX` are accepted because the existing compose
  and Kubernetes setups pass them, but the current page has neither placeholder,
  so they have no effect.
- `DOCMOST_HOST`, `CHATWOOT_HOST`, `MAUTIC_HOST`, `ERPNEXT_HOST`, `HRMS_HOST`,
  `FRAPPE_CRM_HOST`, `RAVEN_HOST` and `ZULIP_HOST` are optional because
  Docmost, Chatwoot, Mautic, ERPNext, Frappe HR, Frappe CRM, Raven and Zulip
  are opt-in: empty or unset drops that app's tile and pill (everything between
  its `<!-- app:docmost -->`, `<!-- app:chatwoot -->`, `<!-- app:mautic -->`,
  `<!-- app:erpnext -->`, `<!-- app:hrms -->`, `<!-- app:crm-frappe -->`,
  `<!-- app:raven -->` or `<!-- app:zulip -->` markers). Each must be a
  bare hostname, or the container exits at startup.
- A deployment runs one wiki. One that runs Docmost sets `DOCMOST_HOST` and
  `OUTLINE_HOST=none`, so the Docmost tile takes Outline's place.
- Buzz has no web client, so its tile opens a download page on the portal itself,
  `/buzz/`, rendered from `buzz.html.example`. Setting either
  `BUZZ_DOWNLOAD_MACOS_ARM64_URL` (Apple silicon) or
  `BUZZ_DOWNLOAD_MACOS_X64_URL` (Intel) adds the Buzz tile and pill and renders
  that page with one download button per URL that is set. With neither set
  there is no tile, no pill and no `/buzz/` page. Each must be an `https://` URL
  made only of `A-Z a-z 0-9` and `-._~:/?#@!$&()*+,;=%` (percent-encode
  anything else), or the container exits at startup.
- `OUTLINE_HOST`, `PLANE_HOST`, `PENPOT_HOST`, `TWENTY_HOST` and `ZAMMAD_HOST`
  are the core apps' hosts. Empty or unset keeps the default shown above, so a
  deployment that does not set them renders exactly as before. Set one to a bare
  hostname to move the tile (for example `TWENTY_HOST=crm.<domain>` under
  category hosts), or to `none` (any case) to drop that app's tile and pill.
- `none` drops the tile and pill of an opt-in app too. Empty is never "hide" for
  the core apps because compose passes an unset `${VAR:-}` through as empty.
- In foss-server-bundle the opt-in `*_HOST` names also configure the apps
  themselves (Traefik `Host()` rules, the ERPNext site name), so leave an opt-in
  host empty there to hide it; use `none` only where the landing env is set on
  its own (GKE manifests, askii Ansible).
- The Frappe HR tile links to `/hrms` on `HRMS_HOST`, the HR app's own UI,
  which is served on its own host rather than on `ERPNEXT_HOST`. The Frappe CRM
  tile does the same with `/crm` on `FRAPPE_CRM_HOST`, and the Raven tile with
  `/raven` on `RAVEN_HOST`.
- Values must be single-line. They are inserted literally, including `&`, `|`
  and `\`, and trailing newlines are stripped.

## Running locally

```bash
docker build -t foss-landing .
docker run --rm -p 8080:80 \
  -e PLATFORM_DOMAIN=local.moneta.dev \
  -e PLATFORM_PROTOCOL=https \
  foss-landing
```

## Deploying

The image owns the page only. Routing and headers stay in each deployment:

- **Traefik (compose, Ansible):** the landing router must keep a low priority
  (the bundle uses `5`) so the more specific routers on the portal host, such as
  launchpad-api's `/api/*`, win their paths. The portal's CSP middleware
  (`landing-csp`) also lives in the deployment.
- **Kubernetes:** set the variables on the container. With
  `readOnlyRootFilesystem: true`, mount writable `emptyDir` volumes at
  `/usr/share/nginx/html`, `/var/cache/nginx` and `/run`. The emptyDir hides the
  image's `50x.html`, so 5xx errors return a plain 404 page.
- **Command overrides:** the page is only rendered when the stock
  `/docker-entrypoint.sh` runs with a command starting with `nginx`. Do not set a
  Kubernetes `command:`, and keep any compose `command:` or Kubernetes `args:`
  starting with `nginx`. If the render is skipped, `/` returns 403 rather than a
  default page, so readiness probes fail.

The container listens on port `80`.

## Tests

`.github/workflows/ci.yml` runs on pull requests and pushes to `foss-sandbox` and
`foss-main`:

- **Render template:** the image's own render script must leave no placeholders,
  link the five core app cards at their default or configured hosts (one fewer for
  each set to `none`, one more for each of `DOCMOST_HOST`, `CHATWOOT_HOST`,
  `MAUTIC_HOST`, `ERPNEXT_HOST`, `HRMS_HOST`, `FRAPPE_CRM_HOST`, `RAVEN_HOST` and
  `ZULIP_HOST`, and one for a Buzz download URL, fourteen with all of them) and
  fill `FOSS_LOGOUT`, render the Buzz page only with a download URL, and startup
  must fail when `PLATFORM_DOMAIN` or `PLATFORM_PROTOCOL` is unset or empty, an
  app host is not a bare hostname, or a Buzz download URL is not a plain
  `https://` URL.
- **Container smoke:** the image starts and serves the rendered page on `/`, and
  serves `/buzz/` only when a Buzz download URL is set.
- **Auth state:** Playwright drives the rendered page against a local server that
  stands in for oauth2-proxy, the IdP and `/api/me`, covering login, logout and
  the access-denied account switch.

To run them locally:

```bash
docker build -t foss-landing:ci .
tests/render.test.sh foss-landing:ci
tests/smoke.test.sh foss-landing:ci

cd tests
npm ci && npx playwright install --only-shell chromium
mkdir -p .rendered
./render-page.sh foss-landing:ci fixtures/browser.env > .rendered/with-idp.html
./render-page.sh foss-landing:ci fixtures/browser-no-idp.env > .rendered/without-idp.html
LANDING_PAGE=.rendered/with-idp.html LANDING_PAGE_NO_IDP=.rendered/without-idp.html npm test
```

## Releases

Tags trigger Cloud Build, as for the other FOSS services. Push the `release/<tag>`
branch at the release commit first, then the annotated tag:

- `vX.Y.Z-rc.N` on `foss-sandbox` publishes to the sandbox Artifact Registry
  (`foss-landing-sbx-trigger`). Staging pins the image by its short commit SHA.
- `vX.Y.Z` on `foss-main` publishes to the production Artifact Registry once DevOps
  approves the build.

The image path is `<registry>/foss-landing/landing`.

## License

GPL-3.0. See [LICENSE](LICENSE).
