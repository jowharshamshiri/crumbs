# crumbs

HTTP cookies for a client: it reads `Set-Cookie`, keeps the cookies in a jar with limits, writes the `Cookie` field of the next request, and
saves and loads a session.

```rattle
use crumbs::{Address, AddressError, Jar, LoadError};

/// Keeps the cookies that the response to a login sets. `lines` are the values of its Set-Cookie fields.
fn logged_in(jar: &mut Jar, lines: &[Vec<u8>], now: u64) -> Result<(), AddressError> {
    let login = Address::https("example.com", "/login")?;
    for line in lines {
        let _ = jar.receive(&login, line, now);              // a refused cookie does not make the response wrong
    }
    Ok(())
}

/// The Cookie field of the request for the inbox. None: send no such field.
fn for_inbox(jar: &mut Jar, now: u64) -> Result<Option<Vec<u8>>, AddressError> {
    let inbox = Address::https("example.com", "/inbox")?;
    Ok(jar.header(&inbox, now))
}

/// The jar of a session before, from what `jar.save()` gave then. That text is as secret as a password.
fn opened(saved: &[u8]) -> Result<Jar, LoadError> {
    let mut jar = Jar::new();
    jar.load(saved)?;
    Ok(jar)
}
```

An error type of your own that holds one of crumbs' errors needs `#[derive(Drop)]`.

**If the program talks to hosts that it does not trust, tell crumbs their public suffixes.** crumbs has no list of them. Without one it
refuses only a domain of one label, such as `com`, so a server at `evil.co.uk` can set a cookie that `bank.co.uk` then gets. With a list, look up
the host in it and say `Address::https("evil.co.uk", "/")?.public_suffix("co.uk")?`.

## Interface

```rattle
pub struct Address;                                          // where a request goes
impl Address {
    pub fn https(host: &str, path: &str) -> Result<Address, AddressError>;
    pub fn http(host: &str, path: &str) -> Result<Address, AddressError>;
    pub fn public_suffix(self, suffix: &str) -> Result<Address, AddressError>;
    pub fn is_secure(&self) -> bool;
    pub fn host(&self) -> &str;
    pub fn path(&self) -> &str;
}

pub const MAX_COOKIES: usize = 3000;
pub const MAX_PER_DOMAIN: usize = 50;

pub struct Options;
impl Options {
    pub fn new() -> Options;
    pub fn max_cookies(self, count: usize) -> Options;
    pub fn max_per_domain(self, count: usize) -> Options;
    pub fn refuse_when_full(self) -> Options;
}

pub struct Jar;
impl Jar {
    pub fn new() -> Jar;
    pub fn with(options: Options) -> Jar;
    pub fn options(&self) -> Options;
    pub fn receive(&mut self, from: &Address, set_cookie: &[u8], now: u64) -> Result<(), CookieError>;
    pub fn header(&mut self, to: &Address, now: u64) -> Option<Vec<u8>>;
    pub fn receive_in(&mut self, from: &Address, set_cookie: &[u8], now: u64, context: Context) -> Result<(), CookieError>;
    pub fn header_in(&mut self, to: &Address, now: u64, context: Context) -> Option<Vec<u8>>;
    pub fn cookies(&self) -> &[Cookie];
    pub fn insert(&mut self, cookie: Cookie) -> Result<(), CookieError>;
    pub fn save(&self) -> Vec<u8>;
    pub fn load(&mut self, saved: &[u8]) -> Result<(), LoadError>;
    pub fn purge(&mut self, now: u64);
    pub fn end_session(&mut self);
    pub fn clear(&mut self);
}
pub enum Context { SameSite, CrossSiteNavigation { is_safe: bool }, CrossSite, Script { is_same_site: bool } }

pub const MAX_NAME_VALUE: usize = 4096;
pub const MAX_ATTRIBUTE: usize = 1024;
pub const MAX_AGE: u64 = 34_560_000;

pub struct SetCookie;                                        // a Set-Cookie line, before a jar decides
impl SetCookie {
    pub fn parse(line: &[u8]) -> Result<SetCookie, CookieError>;
    pub fn name(&self) -> &[u8];
    pub fn value(&self) -> &[u8];
    pub fn domain(&self) -> Option<&[u8]>;
    pub fn path(&self) -> Option<&[u8]>;
    pub fn expires(&self) -> Option<u64>;
    pub fn max_age(&self) -> Option<u64>;
    pub fn is_secure(&self) -> bool;
    pub fn is_http_only(&self) -> bool;
    pub fn same_site(&self) -> SameSite;
}

pub struct Parts<'a> {                                       // for a cookie from a store of the caller's own
    pub name: &'a [u8], pub value: &'a [u8], pub domain: &'a str, pub is_host_only: bool, pub path: &'a str,
    pub expires: Option<u64>, pub is_secure: bool, pub is_http_only: bool, pub same_site: SameSite, pub order: u64,
}

pub struct Cookie;
impl Cookie {
    pub fn new(parts: Parts<'_>) -> Result<Cookie, CookieError>;
    pub fn is_for(&self, address: &Address) -> bool;
    // name, value, domain, is_host_only, path, expires, is_secure, is_http_only, same_site, order: as in Parts
}
pub enum SameSite { Strict, Lax, None, Unset }

pub enum CookieError {
    Control, Empty, TooLong, Text, Domain, PublicSuffix, Path, NotSecure, HttpOnly, SameSite, Prefix, Shadows, Full,
}
pub enum AddressError { Host, Path, PublicSuffix }
pub struct LoadError;                                        // line() and kind()
pub enum LoadErrorKind { Version, Syntax, Cookie(CookieError), Repeated }
```

## What each does

- **`Address`** is what cookies need of a URL, in parts, as the program's own URL reader gives them. The host is ASCII, so a name with other
  letters is in its Punycode form; an IPv6 address is in its brackets, and there is no port. Of an IPv6 host crumbs checks only the
  characters. What follows a `?` or `#` in the path is left out. `https` also stands for `wss`, and for a localhost that the program
  trusts.
- **`receive`** takes the value of one `Set-Cookie` field, with the address of the response that carried it. A cookie that is already over
  deletes the one that it would replace.
- **`header`** gives the value of the `Cookie` field: the cookies with longer paths first, then those stored earlier.
- **Both take the request as one that the program itself makes.** So SameSite keeps nothing back, but a cookie with `SameSite=None` still needs
  `Secure`. A program that shows pages of several sites uses `receive_in` and `header_in`, and says who makes the request:

| `Context` | The request comes from | Sends | Sets |
|---|---|---|---|
| `SameSite` | The program, or a page of the same site | All | All |
| `CrossSiteNavigation` | Another site, and the user goes there. `is_safe`: by GET, HEAD, OPTIONS or TRACE | All but `Strict` if it is safe, or else only `None` | All |
| `CrossSite` | A page of another site, for a part of itself | Only `None` | Only `None` |
| `Script` | A script that reads or sets its page's cookies. `is_same_site`: the page and all that it is in are of one site | As `SameSite` or `CrossSite`, without `HttpOnly` | The same |

- **`save`** writes every cookie, also those that last only as long as the session. `end_session` first drops these, as a browser does when it
  closes. **`load`** checks each cookie as `Cookie::new` does, holds to the jar's limits, and takes all of a text or nothing. It keeps the
  order of the cookies, and not which was used last.
- **`Cookie::new`** checks that a jar could have received the cookie. `insert` puts it after the others, and raises its `order` if it has to.
- **Times** are whole seconds since 1970-01-01 00:00 UTC, which the caller gives. A cookie is gone at the second of its end.
- **Names and values are bytes.** A server may send what is not UTF-8, and it goes back as it came.

| `CookieError` | When |
|---|---|
| `Control` | A control character other than a tab |
| `Empty` | No name and no value |
| `TooLong` | Over 4096 bytes of name and value, or a path over 1024. A longer attribute is not an error, but as if it were not there |
| `Text` | From parts: a `;`, a `=` in the name, or spaces around the name or value |
| `Domain` | It is not the host or a parent of it, or is no host |
| `PublicSuffix` | It is a public suffix, or a part of one, and not the host itself |
| `Path` | It is not ASCII. From parts, it also has to start with `/` |
| `NotSecure` | `Secure`, over a connection that is not |
| `HttpOnly` | A script sets such a cookie, or would replace one |
| `SameSite` | The context may not set it, or it is `None` without `Secure` |
| `Prefix` | It has not what `__Secure-`, `__Host-`, `__Http-` or `__Host-Http-` promises |
| `Shadows` | It came over a connection that is not secure, and would hide a `Secure` cookie |
| `Full` | The jar has no room, and may not make any |

## Limits

- **A jar holds 3,000 cookies, and 50 of one domain,** the least that the standard asks for. `Options` changes both.
- **When it is full, it makes room.** A new cookie of a full domain takes the place of one of that domain, one without `Secure` before the others;
  in a full jar it takes the place of any. Each time it is the one that was not received or sent for the longest. With `refuse_when_full` the jar
  keeps what it has, and says `Full`. `load` never makes room: a text with too many cookies is an error.
- **A cookie takes at most** 4096 bytes of name and value, 255 of domain and 1024 of path. It is kept for 400 days at most.
- **Time.** `receive` and `header` go over all cookies once, and `header` sorts those that it sends. `load` compares each cookie with
  those before it.

## What is proved

`rack build` checks these claims, with Rattle toolchain 0.27.376.

- **Total:** every function ends, does not panic and stays in bounds, whatever it is given, and does nothing beside its result but allocate.
- **Within its limit:** whatever is done to a `Jar`, it never holds more cookies than `max_cookies`. A caller can use this: it is what `cookies`
  ensures.

**Only tested:** that the rules are the standard's, by a test or more for each step of its sections 5.6 to 5.8, and by 702 cases of
[web-platform-tests](https://github.com/web-platform-tests/wpt) (`conformance/`); the limit for a domain; which cookie makes room; and that
`load` gives back what `save` wrote.

Rattle is experimental research software: a proof is checked by that toolchain, under the assumptions that the toolchain's proof report
states. A program built with proofs off has only the tests.

## Standard

[draft-ietf-httpbis-rfc6265bis-22](https://datatracker.ietf.org/doc/html/draft-ietf-httpbis-rfc6265bis-22), "Cookies: HTTP State Management
Mechanism", of 1 December 2025. It is to replace RFC 6265 and is approved, but it has no RFC number yet (December 2026). crumbs differs in this:

- It refuses more, which the draft allows: a `Path` that is not ASCII; `Domain=.`; a default path over 1024 bytes; and cookies that break the
  prefixes `__Http-` and `__Host-Http-`, which are in the draft after this one, draft-ietf-httpbis-layered-cookies.
- With a public suffix given, it refuses every domain at or above it, also one that is no rule of the list itself.
- It does not send cookies with `SameSite` unset along with a POST from another site, not even in their first two minutes. The draft leaves this
  to the program ("Lax-allowing-unsafe").

## What it does not do

- **Public suffixes.** The list is under a licence of its own, and has to be kept up to date. See the note under the example.
- **Reading URLs, sending requests, reading a clock or writing files.** After a redirect, ask `header` again for the new address.
- **A server's side:** reading `Cookie`, or writing `Set-Cookie`.
- **Partitioned cookies,** and cookies bound to an origin.
- **Hiding values.** `save` and `value` give them as they are. No error has any of the input, and `Debug` shows a value's length only.

## Licence

Apache-2.0. `conformance/` in the repository has files of web-platform-tests under the 3-Clause BSD License; they are not part of the can.
