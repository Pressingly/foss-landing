#!/usr/bin/env bash
set -euo pipefail

image=${1:?usage: render.test.sh <image>}
fixtures=$(cd "$(dirname "$0")/fixtures" && pwd)
failures=0
timeout_cmd=$(command -v timeout || command -v gtimeout || { echo "timeout (coreutils) is required" >&2; exit 1; })

check() {
    local name=$1
    shift
    if "$@"; then
        echo "ok   $name"
    else
        echo "FAIL $name"
        failures=$((failures + 1))
    fi
}

page=$("$(dirname "$0")/render-page.sh" "$image" "$fixtures/sample.env")

page_contains() { grep -qF -- "$1" <<<"$page"; }
not_page_contains() { ! page_contains "$1"; }
no_placeholders_left() { ! grep -q '{{' <<<"$page"; }
app_card_count_is() { [[ $(grep -c 'class="app-card ' <<<"$page") -eq $1 ]]; }
cards_in_order() {
    local order
    order=$(grep -o 'class="app-card card-[a-z-]*"' <<<"$page" | sed 's/.*card-\([a-z-]*\)"/card-\1/' | tr '\n' ' ')
    [[ "$order" == *"$*"* ]]
}

check "no {{...}} placeholders remain" no_placeholders_left
check "exactly 5 app cards render" app_card_count_is 5
for app in docs pm design twenty support; do
    check "app card links to https://$app.example.test" page_contains "href=\"https://$app.example.test\""
done
check "heading counts 5 apps without optional hosts" page_contains '>5 apps<'
check "FOSS_LOGOUT.portal" page_contains 'portal: "https://example.test"'
check "FOSS_LOGOUT.oauthProxy" page_contains 'oauthProxy: "https://auth.example.test/oauth2/sign_out"'
check "FOSS_LOGOUT.cognitoLogout" page_contains 'cognitoLogout: "https://idp.example.test/logout"'
check "FOSS_LOGOUT.cognitoClientId" page_contains 'cognitoClientId: "ci-client"'
for app in docmost chatwoot mautic erpnext hrms crm-frappe raven zulip buzz; do
    check "no ${app} tile without its host" not_page_contains "class=\"app-card card-${app}\""
done
check "no Chatwoot pill without CHATWOOT_HOST" not_page_contains '</span>Chatwoot</span>'
check "no Mautic pill without MAUTIC_HOST" not_page_contains '</span>Mautic</span>'
check "no ERPNext pill without ERPNEXT_HOST" not_page_contains '</span>ERPNext</span>'
check "no Frappe HR pill without HRMS_HOST" not_page_contains '</span>Frappe HR</span>'
check "no Frappe CRM pill without FRAPPE_CRM_HOST" not_page_contains '</span>Frappe CRM</span>'
check "no Raven pill without RAVEN_HOST" not_page_contains '</span>Raven</span>'
check "no Zulip pill without ZULIP_HOST" not_page_contains '</span>Zulip</span>'
check "no Docmost pill without DOCMOST_HOST" not_page_contains '</span>Docmost</span>'
check "no Buzz pill without a Buzz download URL" not_page_contains '</span>Buzz</span>'

page=$("$(dirname "$0")/render-page.sh" "$image" "$fixtures/sample-chatwoot.env")
check "no {{...}} placeholders remain with CHATWOOT_HOST" no_placeholders_left
check "exactly 6 app cards render with CHATWOOT_HOST" app_card_count_is 6
check "Chatwoot card links to CHATWOOT_HOST" page_contains 'href="https://chatwoot.example.test"'
check "Chatwoot pill renders with CHATWOOT_HOST" page_contains '</span>Chatwoot</span>'
check "no Mautic tile with only CHATWOOT_HOST" not_page_contains 'class="app-card card-mautic"'
check "no ERPNext tile with only CHATWOOT_HOST" not_page_contains 'class="app-card card-erpnext"'
check "no Frappe HR tile with only CHATWOOT_HOST" not_page_contains 'class="app-card card-hrms"'
check "no Frappe CRM tile with only CHATWOOT_HOST" not_page_contains 'class="app-card card-crm-frappe"'
check "no app markers leak into the page with CHATWOOT_HOST" not_page_contains '<!-- app:'
check "no closing app markers leak into the page with CHATWOOT_HOST" not_page_contains '<!-- /app:'
check "heading counts 6 apps with CHATWOOT_HOST" page_contains '>6 apps<'
check "no Raven tile with only CHATWOOT_HOST" not_page_contains 'class="app-card card-raven"'

page=$("$(dirname "$0")/render-page.sh" "$image" "$fixtures/sample-mautic.env")
check "no {{...}} placeholders remain with MAUTIC_HOST" no_placeholders_left
check "exactly 6 app cards render with MAUTIC_HOST" app_card_count_is 6
check "Mautic card links to MAUTIC_HOST" page_contains 'href="https://mautic.example.test/s/dashboard"'
check "Mautic pill renders with MAUTIC_HOST" page_contains '</span>Mautic</span>'
check "no Chatwoot tile with only MAUTIC_HOST" not_page_contains 'class="app-card card-chatwoot"'
check "no ERPNext tile with only MAUTIC_HOST" not_page_contains 'class="app-card card-erpnext"'
check "no Frappe HR tile with only MAUTIC_HOST" not_page_contains 'class="app-card card-hrms"'
check "no Frappe CRM tile with only MAUTIC_HOST" not_page_contains 'class="app-card card-crm-frappe"'
check "no app markers leak into the page with MAUTIC_HOST" not_page_contains '<!-- app:'
check "no closing app markers leak into the page with MAUTIC_HOST" not_page_contains '<!-- /app:'
check "heading counts 6 apps with MAUTIC_HOST" page_contains '>6 apps<'
check "no Raven tile with only MAUTIC_HOST" not_page_contains 'class="app-card card-raven"'

page=$("$(dirname "$0")/render-page.sh" "$image" "$fixtures/sample-erpnext.env")
check "no {{...}} placeholders remain with ERPNEXT_HOST" no_placeholders_left
check "exactly 6 app cards render with ERPNEXT_HOST" app_card_count_is 6
check "ERPNext card links to the desk on ERPNEXT_HOST" page_contains 'href="https://erp.example.test/app"'
check "ERPNext pill renders with ERPNEXT_HOST" page_contains '</span>ERPNext</span>'
check "no Chatwoot tile with only ERPNEXT_HOST" not_page_contains 'class="app-card card-chatwoot"'
check "no Mautic tile with only ERPNEXT_HOST" not_page_contains 'class="app-card card-mautic"'
check "no Frappe HR tile with only ERPNEXT_HOST" not_page_contains 'class="app-card card-hrms"'
check "no Frappe CRM tile with only ERPNEXT_HOST" not_page_contains 'class="app-card card-crm-frappe"'
check "no Frappe HR pill with only ERPNEXT_HOST" not_page_contains '</span>Frappe HR</span>'
check "no app markers leak into the page with ERPNEXT_HOST" not_page_contains '<!-- app:'
check "no closing app markers leak into the page with ERPNEXT_HOST" not_page_contains '<!-- /app:'
check "heading counts 6 apps with ERPNEXT_HOST" page_contains '>6 apps<'
check "no Raven tile with only ERPNEXT_HOST" not_page_contains 'class="app-card card-raven"'

page=$("$(dirname "$0")/render-page.sh" "$image" "$fixtures/sample-hrms.env")
check "no {{...}} placeholders remain with HRMS_HOST" no_placeholders_left
check "exactly 6 app cards render with HRMS_HOST" app_card_count_is 6
check "Frappe HR card links to the HR app on HRMS_HOST" page_contains 'href="https://hrms.example.test/hrms"'
check "Frappe HR card is labelled HR / People" page_contains '<div class="card-category">HR / People</div>'
check "Frappe HR pill renders with HRMS_HOST" page_contains '</span>Frappe HR</span>'
check "no ERPNext tile with only HRMS_HOST" not_page_contains 'class="app-card card-erpnext"'
check "no ERPNext pill with only HRMS_HOST" not_page_contains '</span>ERPNext</span>'
check "no app markers leak into the page with HRMS_HOST" not_page_contains '<!-- app:'
check "no closing app markers leak into the page with HRMS_HOST" not_page_contains '<!-- /app:'
check "heading counts 6 apps with HRMS_HOST" page_contains '>6 apps<'
check "no Raven tile with only HRMS_HOST" not_page_contains 'class="app-card card-raven"'
check "no Frappe CRM tile with only HRMS_HOST" not_page_contains 'class="app-card card-crm-frappe"'

page=$("$(dirname "$0")/render-page.sh" "$image" "$fixtures/sample-crm-frappe.env")
check "no {{...}} placeholders remain with FRAPPE_CRM_HOST" no_placeholders_left
check "exactly 6 app cards render with FRAPPE_CRM_HOST" app_card_count_is 6
check "Frappe CRM card links to /crm on FRAPPE_CRM_HOST" page_contains 'href="https://crm-frappe.example.test/crm"'
check "Frappe CRM card is labelled Sales CRM" page_contains '<div class="card-category">Sales CRM</div>'
check "Frappe CRM pill renders with FRAPPE_CRM_HOST" page_contains '</span>Frappe CRM</span>'
check "no ERPNext tile with only FRAPPE_CRM_HOST" not_page_contains 'class="app-card card-erpnext"'
check "no Frappe HR tile with only FRAPPE_CRM_HOST" not_page_contains 'class="app-card card-hrms"'
check "no app markers leak into the page with FRAPPE_CRM_HOST" not_page_contains '<!-- app:'
check "no closing app markers leak into the page with FRAPPE_CRM_HOST" not_page_contains '<!-- /app:'
check "heading counts 6 apps with FRAPPE_CRM_HOST" page_contains '>6 apps<'
check "no Raven tile with only FRAPPE_CRM_HOST" not_page_contains 'class="app-card card-raven"'

page=$("$(dirname "$0")/render-page.sh" "$image" "$fixtures/sample-raven.env")
check "no {{...}} placeholders remain with RAVEN_HOST" no_placeholders_left
check "exactly 6 app cards render with RAVEN_HOST" app_card_count_is 6
check "Raven card links to /raven on RAVEN_HOST" page_contains 'href="https://chat-raven.example.test/raven"'
check "Raven card is labelled ERP Chat" page_contains '<div class="card-category">ERP Chat</div>'
check "Raven pill renders with RAVEN_HOST" page_contains '</span>Raven</span>'
check "no ERPNext tile with only RAVEN_HOST" not_page_contains 'class="app-card card-erpnext"'
check "no Frappe CRM tile with only RAVEN_HOST" not_page_contains 'class="app-card card-crm-frappe"'
check "no Zulip tile with only RAVEN_HOST" not_page_contains 'class="app-card card-zulip"'
check "no app markers leak into the page with RAVEN_HOST" not_page_contains '<!-- app:'
check "no closing app markers leak into the page with RAVEN_HOST" not_page_contains '<!-- /app:'
check "heading counts 6 apps with RAVEN_HOST" page_contains '>6 apps<'

page=$("$(dirname "$0")/render-page.sh" "$image" "$fixtures/sample-zulip.env")
check "no {{...}} placeholders remain with ZULIP_HOST" no_placeholders_left
check "exactly 6 app cards render with ZULIP_HOST" app_card_count_is 6
check "Zulip card links to ZULIP_HOST" page_contains 'href="https://zulip.example.test"'
check "Zulip card is labelled Team Chat" page_contains '<div class="card-category">Team Chat</div>'
check "Zulip pill renders with ZULIP_HOST" page_contains '</span>Zulip</span>'
check "no ERPNext tile with only ZULIP_HOST" not_page_contains 'class="app-card card-erpnext"'
check "no Frappe HR tile with only ZULIP_HOST" not_page_contains 'class="app-card card-hrms"'
check "no Frappe CRM tile with only ZULIP_HOST" not_page_contains 'class="app-card card-crm-frappe"'
check "no app markers leak into the page with ZULIP_HOST" not_page_contains '<!-- app:'
check "no closing app markers leak into the page with ZULIP_HOST" not_page_contains '<!-- /app:'
check "heading counts 6 apps with ZULIP_HOST" page_contains '>6 apps<'
check "no Raven tile with only ZULIP_HOST" not_page_contains 'class="app-card card-raven"'

page=$("$(dirname "$0")/render-page.sh" "$image" "$fixtures/sample-docmost.env")
check "no {{...}} placeholders remain with DOCMOST_HOST" no_placeholders_left
check "exactly 6 app cards render with DOCMOST_HOST" app_card_count_is 6
check "Docmost card links to DOCMOST_HOST" page_contains 'href="https://docs-docmost.example.test"'
check "Docmost card is named Docmost" page_contains '<div class="card-name">Docmost</div>'
check "Docmost card shows the Docmost logo" page_contains '<img alt="" src="data:image/png;base64,'
check "Docmost pill renders with DOCMOST_HOST" page_contains '</span>Docmost</span>'
check "no Zulip tile with only DOCMOST_HOST" not_page_contains 'class="app-card card-zulip"'
check "no app markers leak into the page with DOCMOST_HOST" not_page_contains '<!-- app:'
check "no closing app markers leak into the page with DOCMOST_HOST" not_page_contains '<!-- /app:'
check "heading counts 6 apps with DOCMOST_HOST" page_contains '>6 apps<'

page=$("$(dirname "$0")/render-page.sh" "$image" "$fixtures/sample-docmost-replaces-outline.env")
check "exactly 5 app cards render when Docmost replaces Outline" app_card_count_is 5
check "Docmost card links to DOCMOST_HOST when it replaces Outline" page_contains 'href="https://docs.example.test"'
check "no Outline tile with OUTLINE_HOST=none and DOCMOST_HOST set" not_page_contains 'class="app-card card-outline"'
check "no Outline pill with OUTLINE_HOST=none and DOCMOST_HOST set" not_page_contains '</span>Outline</span>'
check "Docmost pill renders when it replaces Outline" page_contains '</span>Docmost</span>'
check "heading counts 5 apps when Docmost replaces Outline" page_contains '>5 apps<'

page=$("$(dirname "$0")/render-page.sh" "$image" "$fixtures/sample-all.env")
check "no {{...}} placeholders remain with all hosts" no_placeholders_left
check "exactly 14 app cards render with all hosts" app_card_count_is 14
check "Chatwoot card links to CHATWOOT_HOST with all hosts" page_contains 'href="https://chatwoot.example.test"'
check "Mautic card links to MAUTIC_HOST with all hosts" page_contains 'href="https://mautic.example.test/s/dashboard"'
check "ERPNext card links to ERPNEXT_HOST with all hosts" page_contains 'href="https://erp.example.test/app"'
check "Frappe HR card links to HRMS_HOST with all hosts" page_contains 'href="https://hrms.example.test/hrms"'
check "Frappe CRM card links to FRAPPE_CRM_HOST with all hosts" page_contains 'href="https://crm-frappe.example.test/crm"'
check "Raven card links to RAVEN_HOST with all hosts" page_contains 'href="https://chat-raven.example.test/raven"'
check "Zulip card links to ZULIP_HOST with all hosts" page_contains 'href="https://zulip.example.test"'
check "Docmost card links to DOCMOST_HOST with all hosts" page_contains 'href="https://docs-docmost.example.test"'
check "Docmost card sits between Outline and Plane" cards_in_order card-outline card-docmost card-plane
check "optional cards follow Zammad as Chatwoot, Mautic, ERPNext, Frappe HR, Frappe CRM, Raven, Zulip" cards_in_order card-zammad card-chatwoot card-mautic card-erpnext card-hrms card-crm-frappe card-raven card-zulip
check "no app markers leak into the page with all hosts" not_page_contains '<!-- app:'
check "no closing app markers leak into the page with all hosts" not_page_contains '<!-- /app:'
check "heading counts 14 apps with all hosts" page_contains '>14 apps<'
check "Buzz card follows Zulip with all hosts" cards_in_order card-zulip card-buzz

render_buzz_page() {
    docker run --rm --env-file "$1" --entrypoint sh "$image" \
        -c '/docker-entrypoint.d/40-render-landing.sh && if [ -e /usr/share/nginx/html/buzz ]; then cat /usr/share/nginx/html/buzz/index.html; else echo NO_BUZZ_PAGE; fi'
}

page=$("$(dirname "$0")/render-page.sh" "$image" "$fixtures/sample-buzz.env")
check "exactly 6 app cards render with a Buzz download URL" app_card_count_is 6
check "Buzz card opens the download page" page_contains '<a class="app-card card-buzz" href="/buzz/">'
check "Buzz pill renders with a Buzz download URL" page_contains '</span>Buzz</span>'
check "heading counts 6 apps with a Buzz download URL" page_contains '>6 apps<'
check "no app markers leak into the page with a Buzz download URL" not_page_contains '<!-- app:'

page=$(render_buzz_page "$fixtures/sample-buzz.env")
check "no {{...}} placeholders remain on the Buzz page" no_placeholders_left
check "Buzz page links the Apple silicon package with & escaped" \
    page_contains 'href="https://downloads.example.test/buzz-arm64.pkg?sig=a&amp;exp=1"'
check "no Intel button without BUZZ_DOWNLOAD_MACOS_X64_URL" not_page_contains '<small>Intel</small>'
check "Buzz page tells users to remove any other Buzz first" page_contains 'Remove any other Buzz first'
check "no download markers leak into the Buzz page" not_page_contains '<!-- app:'
check "no closing download markers leak into the Buzz page" not_page_contains '<!-- /app:'

page=$(render_buzz_page "$fixtures/sample-all.env")
check "Buzz page links the Apple silicon package with all hosts" page_contains 'href="https://downloads.example.test/buzz-arm64.pkg"'
check "Buzz page links the Intel package with all hosts" page_contains 'href="https://downloads.example.test/buzz-x64.pkg"'
check "Buzz page shows the Intel button with all hosts" page_contains '<small>Intel</small>'

page=$("$(dirname "$0")/render-page.sh" "$image" "$fixtures/sample-buzz-x64.env")
check "Buzz card renders with only the Intel URL" page_contains 'class="app-card card-buzz"'
check "heading counts 6 apps with only the Intel URL" page_contains '>6 apps<'
page=$(render_buzz_page "$fixtures/sample-buzz-x64.env")
check "no Apple silicon button with only the Intel URL" not_page_contains 'Apple silicon'
check "Buzz page links the Intel package with only the Intel URL" page_contains 'href="https://downloads.example.test/buzz-x64.pkg"'

page=$(render_buzz_page "$fixtures/sample.env")
check "no Buzz page without a Buzz download URL" page_contains 'NO_BUZZ_PAGE'

page=$(docker run --rm --env-file "$fixtures/sample-buzz.env" --entrypoint sh "$image" -c \
    '/docker-entrypoint.d/40-render-landing.sh && unset BUZZ_DOWNLOAD_MACOS_ARM64_URL && /docker-entrypoint.d/40-render-landing.sh && if [ -e /usr/share/nginx/html/buzz ]; then echo STALE_BUZZ_PAGE; else echo NO_BUZZ_PAGE; fi')
check "a re-render without a Buzz download URL removes the old Buzz page" page_contains 'NO_BUZZ_PAGE'

page=$("$(dirname "$0")/render-page.sh" "$image" "$fixtures/sample-core-hosts.env")
check "no {{...}} placeholders remain with core hosts set" no_placeholders_left
check "exactly 3 app cards render with Penpot and Zammad hidden" app_card_count_is 3
check "Outline card links to OUTLINE_HOST" page_contains 'href="https://wiki.example.test"'
check "Plane card links to PLANE_HOST" page_contains 'href="https://projects.example.test"'
check "Twenty card links to TWENTY_HOST" page_contains 'href="https://crm.example.test"'
check "no Penpot tile with PENPOT_HOST=none" not_page_contains 'class="app-card card-penpot"'
check "no Zammad tile with ZAMMAD_HOST=none" not_page_contains 'class="app-card card-zammad"'
check "no Penpot pill with PENPOT_HOST=none" not_page_contains '</span>Penpot</span>'
check "no Zammad pill with ZAMMAD_HOST=none" not_page_contains '</span>Zammad</span>'
for host in docs pm design twenty support; do
    check "no default $host host with core hosts set" not_page_contains "https://$host.example.test"
done
check "no app markers leak into the page with core hosts set" not_page_contains '<!-- app:'
check "no closing app markers leak into the page with core hosts set" not_page_contains '<!-- /app:'
check "heading counts 3 apps with Penpot and Zammad hidden" page_contains '>3 apps<'

page=$("$(dirname "$0")/render-page.sh" "$image" "$fixtures/sample-core-hosts-empty.env")
check "exactly 5 app cards render with empty core hosts" app_card_count_is 5
for app in docs pm design twenty support; do
    check "empty core host falls back to https://$app.example.test" page_contains "href=\"https://$app.example.test\""
done
check "heading counts 5 apps with empty core hosts" page_contains '>5 apps<'

page=$("$(dirname "$0")/render-page.sh" "$image" "$fixtures/sample-chatwoot-none.env")
check "no Chatwoot tile with CHATWOOT_HOST=none" not_page_contains 'class="app-card card-chatwoot"'
check "no Chatwoot pill with CHATWOOT_HOST=none" not_page_contains '</span>Chatwoot</span>'
check "no link to a host named none" not_page_contains 'https://none'
check "heading counts 5 apps with CHATWOOT_HOST=none" page_contains '>5 apps<'

startup_fails_naming() {
    local variable=$1
    shift
    local output status=0
    output=$("$timeout_cmd" 30 docker run --rm "$@" "$image" 2>&1) || status=$?
    [[ $status -ne 0 && $status -ne 124 ]] && grep -qF "$variable is required" <<<"$output"
}

startup_fails_saying() {
    local message=$1
    shift
    local output status=0
    output=$("$timeout_cmd" 30 docker run --rm -e PLATFORM_DOMAIN=example.test -e PLATFORM_PROTOCOL=https "$@" "$image" 2>&1) || status=$?
    [[ $status -ne 0 && $status -ne 124 ]] && grep -qF "$message" <<<"$output"
}

check "startup fails when CHATWOOT_HOST carries a scheme" \
    startup_fails_saying "CHATWOOT_HOST must be a bare hostname" -e CHATWOOT_HOST=https://chatwoot.example.test
check "startup fails when MAUTIC_HOST is only whitespace" \
    startup_fails_saying "MAUTIC_HOST must be a bare hostname" -e "MAUTIC_HOST= "
check "startup fails when MAUTIC_HOST carries a quote" \
    startup_fails_saying "MAUTIC_HOST must be a bare hostname" -e 'MAUTIC_HOST=m.example.test" onmouseover="x'
check "startup fails when ERPNEXT_HOST carries a path" \
    startup_fails_saying "ERPNEXT_HOST must be a bare hostname" -e ERPNEXT_HOST=erp.example.test/app
check "startup fails when HRMS_HOST carries a path" \
    startup_fails_saying "HRMS_HOST must be a bare hostname" -e HRMS_HOST=hrms.example.test/hrms
check "startup fails when FRAPPE_CRM_HOST carries a path" \
    startup_fails_saying "FRAPPE_CRM_HOST must be a bare hostname" -e FRAPPE_CRM_HOST=crm-frappe.example.test/crm
check "startup fails when RAVEN_HOST carries a path" \
    startup_fails_saying "RAVEN_HOST must be a bare hostname" -e RAVEN_HOST=chat-raven.example.test/raven
check "startup fails when ZULIP_HOST carries a scheme" \
    startup_fails_saying "ZULIP_HOST must be a bare hostname" -e ZULIP_HOST=https://zulip.example.test
check "startup fails when DOCMOST_HOST carries a scheme" \
    startup_fails_saying "DOCMOST_HOST must be a bare hostname" -e DOCMOST_HOST=https://docs-docmost.example.test
check "startup fails when a Buzz download URL is not https" \
    startup_fails_saying "BUZZ_DOWNLOAD_MACOS_ARM64_URL must be an https:// URL" -e BUZZ_DOWNLOAD_MACOS_ARM64_URL=http://downloads.example.test/buzz.pkg
check "startup fails when a Buzz download URL carries a quote" \
    startup_fails_saying "BUZZ_DOWNLOAD_MACOS_X64_URL must contain only" -e 'BUZZ_DOWNLOAD_MACOS_X64_URL=https://d.example.test/x" onmouseover="x'
check "startup fails when a Buzz download URL carries an angle bracket" \
    startup_fails_saying "BUZZ_DOWNLOAD_MACOS_X64_URL must contain only" -e 'BUZZ_DOWNLOAD_MACOS_X64_URL=https://d.example.test/<script>'
check "startup fails when TWENTY_HOST carries a scheme" \
    startup_fails_saying "TWENTY_HOST must be a bare hostname" -e TWENTY_HOST=https://crm.example.test
check "startup fails when PENPOT_HOST carries a path" \
    startup_fails_saying "PENPOT_HOST must be a bare hostname" -e PENPOT_HOST=design.example.test/x
check "startup fails when ZAMMAD_HOST is only whitespace" \
    startup_fails_saying "ZAMMAD_HOST must be a bare hostname" -e "ZAMMAD_HOST= "
check "startup fails when OUTLINE_HOST carries a quote" \
    startup_fails_saying "OUTLINE_HOST must be a bare hostname" -e 'OUTLINE_HOST=d.example.test" onmouseover="x'
check "startup fails when PLANE_HOST carries a scheme" \
    startup_fails_saying "PLANE_HOST must be a bare hostname" -e PLANE_HOST=https://pm.example.test
check "startup fails when PLATFORM_DOMAIN is unset" \
    startup_fails_naming PLATFORM_DOMAIN -e PLATFORM_PROTOCOL=https
check "startup fails when PLATFORM_DOMAIN is empty" \
    startup_fails_naming PLATFORM_DOMAIN -e PLATFORM_DOMAIN= -e PLATFORM_PROTOCOL=https
check "startup fails when PLATFORM_PROTOCOL is unset" \
    startup_fails_naming PLATFORM_PROTOCOL -e PLATFORM_DOMAIN=example.test
check "startup fails when PLATFORM_PROTOCOL is empty" \
    startup_fails_naming PLATFORM_PROTOCOL -e PLATFORM_DOMAIN=example.test -e PLATFORM_PROTOCOL=

[[ $failures -eq 0 ]] || { echo "$failures check(s) failed"; exit 1; }
