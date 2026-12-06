#!/bin/sh
set -eu

# ./build.sh [destination]
# Build one tree per hostname role under <destination> (default: public),
# laid out as the web server serves them: <destination>/<role>/...
# www is the site itself; every other role only publishes discovery documents
# (config/discovery/), or, for nginx, configuration the web server includes.
main()
{
    dest="${1:-public}"

    build www
    for role in other autoconfig mta-sts openpgpkey nginx; do
        HUGO_PARAMS_ROLE="$role" build "$role" --environment discovery
    done
}

# build <role> [hugo flags...]
build()
{
    role="$1"
    shift

    rm -rf -- "${dest:?}/$role"
    hugo build \
        --destination "$dest/$role" \
        --panicOnWarning \
        --printPathWarnings \
        --logLevel warn \
        "$@"
}

main "$@"
