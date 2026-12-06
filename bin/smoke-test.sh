#!/bin/sh
set -eu

# ./smoke-test.sh [base URL]
# Check a running image (default: http://127.0.0.1:8080), hostname by hostname
# through the Host header: the content each role serves, the routing nginx owns
# (WebFinger, redirects, 404s), and that every response carries exactly one of
# the two header sets of nginx/headers/, with the CSP pinning the script that is
# actually served. Prints each check, and exits 1 if any failed.
#
#   docker run -d --read-only -p 127.0.0.1:8080:8080 <image> && bin/smoke-test.sh
main()
{
    base="${1:-http://127.0.0.1:8080}"
    email=sebastian@karlsen.fr
    domain="${email#*@}"
    failures=0

    tmp="$(mktemp -d)"
    trap 'rm -rf -- "$tmp"' EXIT

    check_www
    check_webfinger www.karlsen.fr
    check_webfinger karlsen.org
    check_other
    check_mail_hosts

    if [ "$failures" -gt 0 ]; then
        printf -- '\n%d check(s) failed\n' "$failures" >&2
        exit 1
    fi
    printf -- '\nAll checks passed\n'
}

# The site itself, its assets, and the documents only www serves
check_www()
{
    fetch www.karlsen.fr /
    expect_status 200 && expect_type text/html && page_headers
    expect_body 'class="hero"' "home page"

    # SRI and the CSP pin, read from the page as a browser would
    js="$(attribute '<script src="[^"]*"' src)"
    js_sri="$(attribute '<script src="[^"]*" integrity="[^"]*"' integrity)"
    css="$(attribute '<link href="[^"]*" rel="stylesheet"' href)"
    css_sri="$(attribute 'rel="stylesheet" integrity="[^"]*"' integrity)"
    icon="$(attribute 'rel="icon" href="[^"]*"' href)"
    key="$(attribute 'href="[^"]*" class="pgp-link"' href)"
    for name in js js_sri css css_sri icon key; do
        eval "value=\$$name"
        [ -n "$value" ] || fail "home page: could not read $name"
    done

    case "$(header content-security-policy)" in
        *"'$js_sri'"*) pass "the CSP pins the page's script ($js_sri)" ;;
        *)             fail "the CSP does not pin the page's script ($js_sri)" ;;
    esac

    for asset in "$js:$js_sri" "$css:$css_sri"; do
        fetch www.karlsen.fr "${asset%%:*}"
        expect_status 200 && page_headers
        expect_header cache-control 'public, max-age=31536000, immutable'
        actual="sha384-$(openssl dgst -sha384 -binary "$tmp/body" | openssl base64 -A)"
        if [ "$actual" = "${asset#*:}" ]; then
            pass "${asset%%:*} matches its SRI hash"
        else
            fail "${asset%%:*} does not match its SRI hash: $actual"
        fi
    done

    fetch www.karlsen.fr "$icon"
    expect_status 200 && expect_type image/svg+xml
    expect_header cache-control 'public, max-age=31536000, immutable'

    fetch www.karlsen.fr /does/not/exist
    expect_status 404 && expect_type text/html && page_headers
    expect_body 'id="missing-path"' "the themed 404 page"

    for path in /index.xml /sitemap.xml; do
        fetch www.karlsen.fr "$path"
        expect_status 200 && expect_type text/xml && page_headers
    done

    # Documents: read or embedded by other origins
    fetch www.karlsen.fr /.well-known/security.txt
    expect_status 200 && expect_type text/plain && document_headers
    expect_body 'BEGIN PGP SIGNED MESSAGE' "a clearsigned security.txt"

    fetch www.karlsen.fr "$key"
    expect_status 200 && expect_type application/octet-stream && document_headers
    [ -s "$tmp/body" ] || fail "$label: the WKD key is empty"
    wkd_hash="${key##*/}"

    fetch www.karlsen.fr /.well-known/openpgpkey/policy
    expect_status 200 && document_headers

    fetch www.karlsen.fr /.well-known/matrix/client
    expect_status 200 && expect_type application/json && document_headers
    expect_json '."m.homeserver".base_url'

    fetch www.karlsen.fr /.well-known/matrix/server
    expect_status 200 && expect_type application/json && document_headers
    expect_json '."m.server"'

    fetch www.karlsen.fr /.well-known/avatars/manifest.json
    expect_status 200 && expect_type application/json && document_headers
    expect_json '.avatars[0].url'

    fetch www.karlsen.fr /.well-known/autoconfig/mail/config-v1.1.xml
    expect_status 200 && document_headers
    expect_body '<clientConfig' "a Thunderbird autoconfig"

    for path in \
        /.well-known/avatars/default.jpg \
        "/avatar/$(printf -- '%s' "$email" | sha256sum | cut -d' ' -f1)" \
        "/avatar/$(printf -- '%s' "$email" | md5sum | cut -d' ' -f1)"
    do
        fetch www.karlsen.fr "$path"
        expect_status 200 && expect_type image/jpeg && document_headers
    done

    fetch www.karlsen.fr /bimi.svg
    expect_status 200 && expect_type image/svg+xml && document_headers

    fetch www.karlsen.fr /.well-known/caldav
    expect_status 301 && expect_header location https://caldav.domeneshop.no/
}

# check_webfinger <host>
check_webfinger()
{
    for resource in \
        "acct:$email" \
        "acct%3A${email%@*}%40$domain" \
        "mailto:$email" \
        "https://www.$domain/" \
        "https%3A%2F%2F$domain"
    do
        fetch "$1" "/.well-known/webfinger?resource=$resource"
        expect_status 200 && expect_type application/jrd+json && document_headers
        expect_json ".subject == \"acct:$email\""
    done

    # Any other account of the domain: the catch-all JRD, its subject substituted
    fetch "$1" "/.well-known/webfinger?resource=acct%3Asomeone%40$domain"
    expect_status 200 && document_headers
    expect_json ".subject == \"acct:someone@$domain\""

    # A subject the domain has no authority over: a plain 404, not the 404 page
    fetch "$1" '/.well-known/webfinger?resource=acct:someone@example.org'
    expect_status 404 && document_headers
    expect_no_body 'id="missing-path"' "the themed 404 page"

    fetch "$1" /.well-known/webfinger
    expect_status 400
}

# The apex, the other domains and unknown hosts: a redirect page, and discovery
check_other()
{
    for host in "$domain" karlsen.org www.karlsen.app unknown.invalid; do
        fetch "$host" /
        expect_status 200 && expect_type text/html && page_headers
        expect_body "http-equiv=\"refresh\" content=\"0; URL=https://www.$domain/\"" "a redirect to www"
    done

    fetch "$domain" /.well-known/matrix/server
    expect_status 200 && expect_type application/json && document_headers

    fetch "$domain" "/avatar/$(printf -- '%s' "$email" | sha256sum | cut -d' ' -f1)"
    expect_status 200 && expect_type image/jpeg && document_headers
}

# autoconfig, MTA-STS and the WKD advanced method
check_mail_hosts()
{
    fetch "autoconfig.$domain" /
    expect_status 200 && page_headers
    expect_body 'http-equiv="refresh"' "a redirect to www"

    fetch "autoconfig.$domain" /mail/config-v1.1.xml
    expect_status 200 && document_headers
    expect_body '<clientConfig' "a Thunderbird autoconfig"

    for host in "mta-sts.$domain" mta-sts.karlsen.org; do
        fetch "$host" /.well-known/mta-sts.txt
        expect_status 200 && expect_type text/plain && document_headers
        expect_body 'version: STSv1' "an MTA-STS policy"
    done

    fetch "openpgpkey.$domain" "/.well-known/openpgpkey/$domain/hu/$wkd_hash"
    expect_status 200 && expect_type application/octet-stream && document_headers

    fetch "openpgpkey.$domain" "/.well-known/openpgpkey/$domain/policy"
    expect_status 200 && document_headers
}

# Every HTML response (nginx/headers/page.conf)
page_headers()
{
    expect_once content-security-policy
    case "$(header content-security-policy)" in
        *"'strict-dynamic'"*"frame-ancestors 'none'"*) ;;
        *) fail "$label: not the page CSP: $(header content-security-policy)" ;;
    esac
    expect_header integrity-policy 'blocked-destinations=(script style),sources=(inline)'
    expect_header cross-origin-opener-policy same-origin
    expect_header cross-origin-embedder-policy require-corp
    expect_header cross-origin-resource-policy same-origin
    expect_present permissions-policy
    expect_absent access-control-allow-origin
    common_headers
}

# Everything other origins read or embed (nginx/headers/document.conf)
document_headers()
{
    expect_once content-security-policy
    expect_header content-security-policy "default-src 'none'; frame-ancestors 'none'; sandbox"
    expect_header access-control-allow-origin '*'
    expect_header cross-origin-resource-policy cross-origin
    expect_absent integrity-policy
    expect_absent cross-origin-embedder-policy
    common_headers
}

common_headers()
{
    expect_header x-content-type-options nosniff
    expect_header referrer-policy no-referrer
    expect_present cache-control

    duplicates="$(cut -d: -f1 "$tmp/headers" | sort | uniq -d | tr '\n' ' ')"
    [ -z "$duplicates" ] || fail "$label: headers sent twice: $duplicates"
}

# fetch <host> <path>: the response, for the expect_* functions below
fetch()
{
    label="$1$2"
    status="$(curl -sS -o "$tmp/body" -D "$tmp/raw" -w '%{http_code}' -H "Host: $1" "$base$2")" \
        || { fail "$label: no response"; status=000; : >"$tmp/raw"; : >"$tmp/body"; }

    # name:value, names lowercased and values trimmed
    tr -d '\r' <"$tmp/raw" | awk '
        NR > 1 && index($0, ":") {
            i = index($0, ":"); value = substr($0, i + 1); sub(/^[ \t]+/, "", value)
            print tolower(substr($0, 1, i - 1)) ":" value
        }' >"$tmp/headers"
}

# header <name>: its first value
header()
{
    sed -n "s/^$1://p" "$tmp/headers" | head -n 1
}

# attribute <pattern> <attribute>: <attribute> in the body's first match of
# <pattern>, with the HTML entity for + decoded ("" when there is none)
attribute()
{
    grep -o -- "$1" "$tmp/body" | head -n 1 | grep -o "$2=\"[^\"]*\"" | cut -d'"' -f2 | sed 's/&#43;/+/g'
}

expect_status()
{
    if [ "$status" = "$1" ]; then
        pass "$label: $status"
    else
        fail "$label: status $status, expected $1"
        return 1
    fi
}

expect_type()
{
    case "$(header content-type)" in
        "$1"|"$1;"*) ;;
        *) fail "$label: content type $(header content-type), expected $1" ;;
    esac
}

expect_header()
{
    [ "$(header "$1")" = "$2" ] || fail "$label: $1 is '$(header "$1")', expected '$2'"
}

expect_present()
{
    grep -q "^$1:" "$tmp/headers" || fail "$label: no $1"
}

expect_absent()
{
    ! grep -q "^$1:" "$tmp/headers" || fail "$label: unexpected $1: $(header "$1")"
}

expect_once()
{
    count="$(grep -c "^$1:" "$tmp/headers" || true)"
    [ "$count" = 1 ] || fail "$label: $count $1 header(s), expected exactly one"
}

expect_body()
{
    grep -qF -- "$1" "$tmp/body" || fail "$label: not $2"
}

expect_no_body()
{
    ! grep -qF -- "$1" "$tmp/body" || fail "$label: unexpectedly $2"
}

expect_json()
{
    jq -e "$1" "$tmp/body" >/dev/null 2>&1 || fail "$label: JSON check failed: $1"
}

pass()
{
    printf -- 'ok   %s\n' "$*"
}

fail()
{
    printf -- 'FAIL %s\n' "$*" >&2
    failures=$((failures + 1))
}

main "$@"
