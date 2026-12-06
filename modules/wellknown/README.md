# wellknown

A Hugo module that publishes a domain's discovery documents from site parameters (see `config/_default/params.yaml` in the site for the schema):

| Partial | Publishes |
|---|---|
| `wellknown/discovery.html` | Everything below that belongs under a domain's own `/.well-known/` |
| `wellknown/wkd.html` | WKD keys and policy, direct (`prefix` omitted) or advanced method (`prefix: .well-known/openpgpkey/<domain>`) |
| `wellknown/webfinger.html` | One JRD per identity (`webfinger.<local>.json`), and a catch-all `webfinger.default.json` whose subject is `__RESOURCE__`, for the web server to substitute |
| `wellknown/nginx-webfinger.html` | nginx `map`s from `?resource=` to those JRDs (`$webfinger_file`) and to the decoded subject (`$webfinger_subject`), for the http context |
| `wellknown/matrix.html` | Matrix client and server delegation, and MatrixRTC foci (`rtc_foci`, MSC4143) in the client document |
| `wellknown/avatars.html` | The domain's default avatar and its manifest, and each identity's uncropped original (`avatar.original`) as `<local>.original.<ext>` |
| `wellknown/libravatar.html` | `/avatar/<md5>` and `/avatar/<sha256>` for each identity with an avatar |
| `wellknown/autoconfig.html` | Thunderbird autoconfig, at `path` |
| `wellknown/mta-sts.html` | The MTA-STS policy |
| `wellknown/bimi.html` | The BIMI logo, at the fixed URL its DNS record names |
| `wellknown/security-txt.html` | A pre-signed security.txt, copied as-is |
| `wellknown/redirect.html` | An HTML page redirecting to the homepage (HSTS preload forbids redirecting before HTTPS headers are served) |

Every partial publishes as a side effect and renders nothing, so call them from a template whose output is discarded or empty: this site uses a `wellknown` output format on the home page (`layouts/home.wellknown.html`). Every partial skips silently when its parameters are absent. WebFinger routes on the `resource` query parameter, which a static tree cannot do: `nginx-webfinger.html` generates that routing for nginx, which then serves `$webfinger_file` and substitutes `__RESOURCE__` with `$webfinger_subject` (`sub_filter`).
