# prompt

A small Hugo theme drawn as a shell prompt (`user@host:~/path$`), on the Gruvbox palette, with light and dark modes.

- The home page is the prompt, with the host drawn as an ASCII banner, the site's links, and the owner's PGP key in a dialog (fingerprint, key ID, dates, armoured key, read from the binary key in the browser). Recent pages are listed under it once there are any.
- Pages, sections and the 404 page share a header (the prompt, with the page's path) and a footer (the links, the RSS feed).
- The colour scheme follows the system, until the toggle (top right) picks light or dark; the choice is kept in `localStorage`. The script that applies it is loaded synchronously in `<head>`, so pages never flash the wrong scheme.
- Everything works under a strict CSP: no inline script or style, one script and one stylesheet, both with SRI and a content-hashed name (`<name>.<8 hex>.<ext>`). `_partials/prompt/csp.html` returns the policy the pages need, the script pinned by its hash, for the web server to send.

## Parameters

```yaml
params:
  description: Shown in search results    # Or a page's own description
  keywords: comma, separated
  author: Your Name                       # meta author, footer
  prompt:
    user: you
    host: example.org                     # The prompt's host
    banner: banner.ascii                  # Optional, under assets/: the host, drawn on the home page
    favicon: favicon.svg                  # Optional, under assets/: an SVG, published with a content-hashed name
    pgp_key: /key.pgp                     # Optional URL of a binary OpenPGP key, or override _partials/prompt/pgp-key.html
    links:
      - {title: GitHub, href: https://github.com/you, icon: icons/github.svg}   # icon: an SVG under assets/
      - {title: Matrix, label: 'Matrix: @you:example.org', href: 'https://matrix.to/#/@you:example.org', icon: icons/matrix.svg}

menus:
  main:
    - {name: posts, pageRef: /posts, weight: 10}
```

Icons are inlined and take the text colour: their `fill`, `color` and `style` attributes are dropped.

## Site configuration

Themes cannot set these, so the site does:

```yaml
markup:
  highlight:
    noClasses: false    # Chroma classes, coloured by the theme; inline styles would break the CSP
```

## Overriding

- Any asset (`css/main.css`, `js/main.js`, `icons/key.svg`) or partial, by shipping a file at the same path in the site.
- `_partials/prompt/pgp-key.html` to compute the key's URL, for instance from WKD.
- The `header` and `footer` blocks of `baseof.html`, in a layout. The home page has neither: it draws its own prompt and links.
