# Conformance

`run.sh` runs crumbs on the cookie tests of web-platform-tests whose cases are tables, and fails if one gives another result. It needs
an installed Rattle toolchain 0.27.376.

| File in `cookies/` | Cases |
|---|---|
| `attributes/attributes-ctl.sub.html` | 429: 13 for each of 33 control characters |
| `attributes/expires.html` | 22: 11, each set by a response and by a script |
| `attributes/invalid.html` | 26 |
| `attributes/max-age.html` | 15 |
| `attributes/path-redirect.html` | 18 |
| `attributes/path.html` | 21 |
| `attributes/resources/domain-child.sub.html` | 54 |
| `attributes/secure.https.html` | 9 |
| `encoding/charset.html` | 6 |
| `name/name.html` | 45: 27, and a list of 18 names |
| `ordering/resources/ordering-child.sub.html` | 4 |
| `size/attributes.www.sub.html` | 14 |
| `size/name-and-value.html` | 11 |
| `value/value.html` | 28 |

The tables are JavaScript. `src/main.rt` reads them from the unchanged files. It knows only what they use, stops at anything else, and
checks how many cases each file has.

- **The page's own part is played by the program.** It sets the cookies from the address that the test uses, and looks at them as a script of
  the page does. A line that a response carries ends at a line feed.
- **`attributes-ctl.sub.html` runs as a page over https.** The test uses http, and has a case that sets a Secure cookie and expects it.

**Left out,** in the same folder of web-platform-tests:

| Tests | Why |
|---|---|
| `name/name-ctl.html`, `value/value-ctl.html`, `path/`, `prefix/`, `secure/`, `attributes/httponly-overwrite.https.window.js`, `attributes/secure-non-secure.html`, `samesite-none-secure/` | They are steps and no tables. The can's own tests have their rules, and name most of the files |
| The last case of `attributes/expires.html` | It stands outside the table. The can's tests have it |
| `domain/` | The same, but for one with a name in other letters, which the caller has to give in Punycode |
| `samesite/`, `schemeful-same-site/`, `third-party-cookies/`, `navigated-away.html`, `meta-blocked.html`, `cookie-enabled-noncookie-frame.html`, `set-and-delete-document-cookie.window.js` | They test how a browser finds out who makes a request, or its `document.cookie` |
| `partitioned-cookies/`, `origin-bound-cookies/` | They are not in the draft that crumbs follows |

The files are those of `cookies/` in [web-platform-tests](https://github.com/web-platform-tests/wpt) at commit
`f136a4bfc616cad5d32e824965208b39841a0034`, unchanged, with its licence, `LICENSE.md`. `SHA256SUMS` pins each file. None of this folder is
part of the can.
