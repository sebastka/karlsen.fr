#!/bin/sh
set -eu

# ./gen_securitytxt.sh <e-mail address>
# Write security.txt (RFC 9116) for an identity of config/_default/params.yaml
# and clearsign it with that identity's key, the one Hugo publishes over WKD.
# Everything else comes from the site configuration: the homepage (Encryption,
# Canonical), security_txt.languages and security_txt.file.
main()
{
    [ $# -eq 1 ] || { printf -- 'Usage: %s <e-mail address>\n' "${0##*/}" >&2; exit 2; }
    email="$(printf -- '%s' "$1" | tr '[:upper:]' '[:lower:]')"
    cd "$(dirname "$0")/.."

    for tool in hugo jq gpg gpg-wks-client; do
        command -v "$tool" >/dev/null \
            || { printf -- '%s not found: enter the dev shell (direnv allow, or nix develop)\n' "$tool" >&2; exit 1; }
    done

    # Not piped, so that set -e stops on a configuration error
    config="$(hugo config --format json)"
    params="$(printf -- '%s' "$config" | jq '.params')"

    homepage="$(param "$params" '.homepage')"
    output="assets/$(param "$params" '.security_txt.file')"
    languages="$(param "$params" '.security_txt.languages | join(", ")')"
    key_file="assets/$(identity_key "$params" "$email")"

    [ -f "$key_file" ] || { printf -- 'No key at %s\n' "$key_file" >&2; exit 1; }
    key_fingerprint="$(get_key_fingerprint "$key_file")"
    wkd_hash="$(get_wkd_hash "$email")"

    unsigned="$(mktemp)"
    trap 'rm -f -- "$unsigned"' EXIT

    {
        printf -- 'Contact: mailto:%s\n' "$email"
        printf -- 'Expires: %s\n' "$(date -u -d '+9 months' +'%Y-%m-%dT%H:%M:%SZ')"
        printf -- 'Encryption: %s.well-known/openpgpkey/hu/%s\n' "$homepage" "$wkd_hash"
        printf -- 'Preferred-Languages: %s\n' "$languages"
        printf -- 'Canonical: %s.well-known/security.txt\n' "$homepage"
    } >"$unsigned"

    rm -f -- "$output"
    gpg --clearsign \
        --local-user "$key_fingerprint" \
        --output "$output" \
        "$unsigned"

    printf -- 'Wrote %s\n' "$output"
}

# param <params json> <jq filter>  a non-empty string from the site parameters
param()
{
    printf -- '%s' "$1" \
        | jq -er "$2 | select(type == \"string\" and . != \"\")" \
            || { printf -- 'Missing site parameter: %s\n' "$2" >&2; exit 1; }
}

# identity_key <params json> <e-mail address>  the key file of the identity
# with that address (email, or <local>@<domain> by default)
identity_key()
{
    printf -- '%s' "$1" \
        | jq -er --arg email "$2" '
            .domain as $domain
            | [.identities[] | select(((.email // "\(.local)@\($domain)") | ascii_downcase) == ($email | ascii_downcase))][0].key
            | select(type == "string")' \
            || { printf -- 'No identity with a key for %s in config/_default/params.yaml\n' "$2" >&2; exit 1; }
}

# get_wkd_hash <e-mail address>
get_wkd_hash()
{
    gpg-wks-client --print-wkd-hash "$1" \
        | cut -d' ' -f1 \
        | grep . \
            || { printf -- 'Could not compute WKD hash for %s\n' "$1" >&2; exit 1; }
}

# get_key_fingerprint <key file>
get_key_fingerprint()
{
    gpg --show-keys --with-colons "$1" \
        | awk -F: '/^pub:/ { pub = 1 } pub && /^fpr:/ { print $10; exit }' \
        | grep . \
            || { printf -- 'Could not read fingerprint from %s\n' "$1" >&2; exit 1; }
}

main "$@"
