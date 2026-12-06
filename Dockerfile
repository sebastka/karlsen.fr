# syntax=docker/dockerfile:1.29.0@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

# Hugo renders one tree per hostname role, plus the generated nginx maps
FROM ghcr.io/gohugoio/hugo:v0.170.1@sha256:4cc9f383086c0fba180efcf7132cf2f025969c462fedf5fcd2bf921915416797 AS build
COPY --chown=hugo:hugo . /project
RUN ["/bin/sh", "bin/build.sh", "/tmp/site"]

# nginx creates its temp directories at startup, which a read-only root
# filesystem forbids: ship them, empty. Nothing is ever written to them, since
# request bodies never outgrow client_body_buffer_size (nginx/nginx.conf).
RUN mkdir -p /tmp/nginx/client_body /tmp/nginx/proxy /tmp/nginx/fastcgi /tmp/nginx/uwsgi /tmp/nginx/scgi

# nginx serves the trees as static files; Hugo does not run here
FROM dhi.io/nginx:1.31.10-alpine3.24@sha256:a0b04955846d247ab2edfd3a7b31419454fbe260de06541a9a4b3036bf10512c
COPY --from=build --chown=65532:65532 /tmp/nginx /var/lib/nginx/tmp
COPY nginx/nginx.conf nginx/sites.conf /etc/nginx/
COPY nginx/headers /etc/nginx/headers
COPY nginx/snippets /etc/nginx/snippets
COPY --from=build /tmp/site/nginx/webfinger.conf /tmp/site/nginx/csp.conf /etc/nginx/
COPY --from=build /tmp/site/www /srv/www
COPY --from=build /tmp/site/other /srv/other
COPY --from=build /tmp/site/autoconfig /srv/autoconfig
COPY --from=build /tmp/site/mta-sts /srv/mta-sts
COPY --from=build /tmp/site/openpgpkey /srv/openpgpkey
