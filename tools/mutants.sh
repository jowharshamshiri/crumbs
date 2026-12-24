#!/bin/bash
# Copyright 2026 The crumbs contributors
# SPDX-License-Identifier: Apache-2.0

# Shows that crumbs's tests find defects: breaks one thing in each of many copies of the can, and checks that the test
# named for it fails. The copies are packages of one build, which runs JOBS actions at a time (default 4).
#
#   tools/mutants.sh WORK [NAME...]
#
# WORK, which must not exist, gets the copies and the logs. NAMEs run only those mutants. The tests run with proofs off,
# since few contracts speak of a result and the proofs would accept most of these defects.

set -euo pipefail
root=$(dirname "$(dirname "$(realpath "$0")")")
[ $# -ge 1 ] || { echo "usage: $0 WORK [NAME...]" >&2; exit 2; }
[ ! -e "$1" ] || { echo "error: $1 exists" >&2; exit 1; }
mkdir -p "$1"
work=$(realpath "$1")
shift
only=" $* "
names=()
tests=()

# copy NAME: a package with the can's code, whose proofs are off.
copy() {
  mkdir "$work/$1"
  cp -r "$root/src" "$root/specs" "$root/proofs" "$work/$1/"
  sed -E 's/^(rattle_library|rattle_test)\($/&\n    proved = False,/' "$root/BUILD.bazel" > "$work/$1/BUILD.bazel"
}

# mutant NAME TEST FILE OLD NEW: OLD must be in FILE exactly once.
mutant() {
  local name=$1 test=$2 file=$3 old=$4 new=$5 source rest
  source=$(cat "$root/src/$file"; echo .)
  source=${source%.}
  rest=${source#*"$old"}
  [ "$rest" != "$source" ] || { echo "error: $name: $file has no such text" >&2; exit 1; }
  [ "${rest#*"$old"}" = "$rest" ] || { echo "error: $name: $file has that text more than once" >&2; exit 1; }
  grep -F "fn $test()" "$root/src/tests.rt" > /dev/null || { echo "error: $name: there is no test $test" >&2; exit 1; }
  [ "$only" = "  " ] || [[ $only == *" $name "* ]] || return 0
  names+=("$name")
  tests+=("$test")
  copy "$name"
  printf '%s' "${source/"$old"/"$new"}" > "$work/$name/src/$file"
}

cp "$root/MODULE.bazel" "$work/"
copy unbroken

# Addresses and texts.
mutant host-case hosts_of_an_address address.rt 'host.make_ascii_lowercase();
    let (path' 'let (path'
mutant host-length hosts_of_an_address text.rt 'host.len() > 255' 'host.len() >= 255'
mutant host-port hosts_of_an_address text.rt '#%/:;<>' '#%/;<>'
mutant host-colons hosts_of_an_address text.rt 'colons >= 2' 'true'
mutant path-query paths_of_an_address address.rt "split(path.as_bytes(), b'?')" "split(path.as_bytes(), b'!')"
mutant suffix-label a_public_suffix_is_the_end_of_the_host text.rt "host[cut - 1] == b'.' && &host[cut..] == domain" '&host[cut..] == domain'
mutant name-number addresses_of_machines_have_no_parents text.rt 'domain_matches(host: &[u8], domain: &[u8]) -> bool {
    host == domain || (is_name(host) &&' 'domain_matches(host: &[u8], domain: &[u8]) -> bool {
    host == domain || (true &&'
mutant suffix-of-address a_public_suffix_is_the_end_of_the_host address.rt '!is_name(name) || ' ''

# Reading a line.
mutant control-tab control_characters_refuse_a_cookie text.rt "(*byte < 0x20 && *byte != b'\t')" '*byte < 0x20'
mutant control-delete control_characters_refuse_a_cookie text.rt '|| *byte == 0x7f' ''
mutant no-name a_line_is_read set_cookie.rt '(value, None) => (&line[..0], trim(value))' '(value, None) => (trim(value), &line[..0])'
mutant longest the_longest_name_and_value set_cookie.rt 'value.len() > MAX_NAME_VALUE - name.len()' 'value.len() >= MAX_NAME_VALUE - name.len()'
mutant long-attribute an_attribute_that_is_too_long_is_not_there set_cookie.rt 'value.len() <= MAX_ATTRIBUTE {' 'value.len() < MAX_ATTRIBUTE {'
mutant attribute-spaces a_line_is_read set_cookie.rt '(key, Some(value)) => (trim(key), trim(value)),' '(key, Some(value)) => (key, trim(value)),'
mutant age-sign max_age_is_a_whole_number set_cookie.rt 'Some(if is_negative {' 'Some(if false {'
mutant age-empty max_age_is_a_whole_number set_cookie.rt 'if digits.len() == 0 {' 'if text.len() == 0 {'
mutant domain-dot host_only_and_domain_cookies set_cookie.rt "[b'.', rest @ ..] if rest.len() > 0 => rest.to_vec()," ''
mutant domain-only-dot host_only_and_domain_cookies set_cookie.rt 'if rest.len() > 0 => rest' '=> rest'
mutant path-relative the_default_path_is_the_directory set_cookie.rt "if value.first() == Some(&b'/') { value.to_vec() }" "if value.len() > 0 { value.to_vec() }"
mutant same-site-unknown the_last_same_site_counts set_cookie.rt '} else {
                SameSite::Unset
            };' '} else {
                self.same_site
            };'

# The end of a cookie.
mutant end-second a_cookie_is_gone_at_its_end cookie.rt 'at <= now' 'at < now'
mutant end-order a_cookie_is_gone_at_its_end set_cookie.rt '(Some(0), _) => Some(0),
            (Some(age), _) => Some(now.saturating_add(age)),
            (None, Some(at))' '(Some(0), None) => Some(0),
            (Some(age), None) => Some(now.saturating_add(age)),
            (_, Some(at))'
mutant end-zero a_cookie_is_gone_at_its_end set_cookie.rt '(Some(0), _) => Some(0),' '(Some(0), _) => None,'
mutant end-latest no_cookie_lasts_longer_than_400_days set_cookie.rt 'if at > latest { latest } else { at }' 'at'
mutant age-latest no_cookie_lasts_longer_than_400_days set_cookie.rt '} else if total > MAX_AGE {
        MAX_AGE
    } else {' '} else {'

# Domains.
mutant public-host no_cookie_for_a_public_suffix jar.rt 'if domain.as_slice() != host {' 'if true {'
mutant public-shorter no_cookie_for_a_public_suffix address.rt 'domain.len() <= length' 'domain.len() == length'
mutant public-one-label no_cookie_for_a_public_suffix address.rt 'None => is_one_label(domain)' 'None => false'
mutant public-dot no_cookie_for_a_public_suffix text.rt "Some((b'.', others)) => !has(others, b'.')," "Some((b'.', _)) => false,"
mutant public-host-only no_cookie_for_a_public_suffix jar.rt '(String::from(from.host()), true)
    } else {' '(String::from(from.host()), false)
    } else {'
mutant public-later a_cookie_whose_domain_became_a_public_suffix_is_not_sent cookie.rt '&& !address.is_public(domain)' ''
mutant host-only host_only_and_domain_cookies cookie.rt 'if self.is_host_only { host == domain } else' 'if false { host == domain } else'

# Paths.
mutant path-boundary a_path_covers_what_is_under_it text.rt "*next == b'/' || cookie_path.last() == Some(&b'/')" 'true'
mutant path-slash a_path_covers_what_is_under_it text.rt "|| cookie_path.last() == Some(&b'/')" ''
mutant default-first the_default_path_is_the_directory address.rt "if path[i] == b'/' {" "if path[i] == b'/' && end == 0 {"
mutant default-length the_default_path_is_the_directory address.rt 'if end > MAX_ATTRIBUTE {' 'if end >= MAX_ATTRIBUTE {'
mutant longer-first longer_paths_go_first_and_then_the_earlier_stored jar.rt 'usize::MAX - cookie.path.len()' 'cookie.path.len()'
mutant kept-place longer_paths_go_first_and_then_the_earlier_stored jar.rt 'self.cookies[i] = cookie;
            return Ok(());' 'self.cookies.remove(i);
            self.cookies.push(cookie);
            return Ok(());'

# Secure, HttpOnly, SameSite and prefixes.
mutant secure-set secure_cookies_need_a_secure_connection jar.rt 'if is_secure && !from.is_secure() {' 'if false {'
mutant secure-sent secure_cookies_need_a_secure_connection cookie.rt '&& (!self.is_secure || address.is_secure())' ''
mutant shadow no_secure_cookie_is_hidden jar.rt 'return Err(CookieError::Shadows);' ''
mutant shadow-path no_secure_cookie_is_hidden jar.rt 'path_matches(cookie.path.as_bytes(), old.path.as_bytes())' 'path_matches(old.path.as_bytes(), cookie.path.as_bytes())'
mutant shadow-domain no_secure_cookie_is_hidden jar.rt '(domain_matches(its_domain, domain) || domain_matches(domain, its_domain))' 'domain_matches(domain, its_domain)'
mutant http-only-set scripts_do_not_touch_http_only_cookies jar.rt 'if is_http_only && context.is_script() {' 'if false {'
mutant http-only-sent scripts_do_not_touch_http_only_cookies jar.rt '&& !(cookie.is_http_only && context.is_script())' ''
mutant http-only-deleted scripts_do_not_touch_http_only_cookies jar.rt '                return Err(CookieError::HttpOnly);
            }
            self.cookies.remove(i);' '            }
            self.cookies.remove(i);'
mutant http-only-replaced scripts_do_not_touch_http_only_cookies jar.rt '                return Err(CookieError::HttpOnly);
            }
            cookie.order' '            }
            cookie.order'
mutant same-site-strict same_site_decides_what_other_sites_requests_carry jar.rt 'is_safe: true } => same_site != SameSite::Strict' 'is_safe: true } => true'
mutant same-site-post same_site_decides_what_other_sites_requests_carry jar.rt 'Context::CrossSiteNavigation { is_safe: true } =>' 'Context::CrossSiteNavigation { is_safe: _ } =>'
mutant same-site-set same_site_decides_what_other_sites_requests_set jar.rt 'Context::CrossSite => false,' 'Context::CrossSite => true,'
mutant same-site-none same_site_decides_what_other_sites_requests_set jar.rt '(same_site == SameSite::None && !is_secure) ||' ''
mutant prefix-secure prefixes_promise_attributes cookie.rt 'is_secure || !has_prefix(name, b"__Secure-")' 'true'
mutant prefix-host-path prefixes_promise_attributes jar.rt 'line.path.as_slice() == b"/"' 'true'
mutant prefix-host-domain prefixes_promise_attributes jar.rt 'is_host_only && is_whole_path)' 'is_whole_path)'
mutant prefix-http prefixes_promise_attributes cookie.rt 'if has_prefix(name, b"__Http-") {
        return is_secure && is_http_only;' 'if has_prefix(name, b"__Http-") {
        return is_secure;'
mutant prefix-host-http prefixes_promise_attributes cookie.rt 'return is_secure && is_http_only && is_whole;' 'return is_secure && is_whole;'
mutant prefix-no-name prefixes_promise_attributes cookie.rt '|| has_prefix(value, b"__Host-")' ''
mutant prefix-case prefixes_promise_attributes text.rt 'start.eq_ignore_ascii_case(prefix)' 'start == prefix'

# What a jar holds.
mutant same-host-only a_cookie_replaces_one_of_its_name_domain_and_path cookie.rt '&& self.is_host_only == other.is_host_only' ''
mutant full-domain a_full_domain_loses_the_longest_unused_and_first_one_without_secure jar.rt 'count >= self.options.max_per_domain' 'false'
mutant full-secure a_full_domain_loses_the_longest_unused_and_first_one_without_secure jar.rt '(cookie.domain.as_str() == domain, cookie.is_secure)' '(cookie.domain.as_str() == domain, false)'
mutant full-used a_full_domain_loses_the_longest_unused_and_first_one_without_secure jar.rt '                cookie.used = self.uses;
                if !is_first' '                if !is_first'
mutant full-jar a_full_jar_loses_the_longest_unused jar.rt 'None => (true, false),' 'None => (true, cookie.is_secure),'
mutant refuse-domain a_jar_may_refuse_when_it_is_full jar.rt 'if self.options.refuses {' 'if self.options.refuses && !is_domain_full {'
mutant refuse a_jar_may_refuse_when_it_is_full jar.rt 'if self.options.refuses {' 'if self.options.refuses && is_domain_full {'
mutant over-stored a_cookie_that_is_over_needs_no_room jar.rt 'if cookie.is_gone(now) {' 'if false {'
mutant limits-by-itself the_limits_that_a_jar_has_by_itself jar.rt 'MAX_PER_DOMAIN: usize = 50' 'MAX_PER_DOMAIN: usize = 51'
mutant order-raised cookies_are_put_in_with_their_order jar.rt 'if cookie.order < self.next_order {' 'if false {'
mutant session-end a_session_ends jar.rt 'if cookie.expires.is_some() {' 'if cookie.expires.is_none() {'

# Cookies from parts, and saved ones.
mutant parts-text a_cookie_from_parts_is_one_that_a_jar_takes cookie.rt "has(parts.name, b'=') ||" ''
mutant parts-spaces a_cookie_from_parts_is_one_that_a_jar_takes cookie.rt '|| trim(parts.value).len() != parts.value.len()' ''
mutant parts-suffix a_cookie_from_parts_is_one_that_a_jar_takes cookie.rt 'is_one_label(domain.as_bytes())' 'false'
mutant loaded-address whatever_is_received_is_loaded cookie.rt 'if !parts.is_host_only && is_name(domain.as_bytes()) &&' 'if !parts.is_host_only && !is_name(domain.as_bytes()) {
            return Err(CookieError::Domain);
        }
        if !parts.is_host_only &&'
mutant saved-host-only what_is_saved_is_loaded saved.rt 'out.extend_from_slice(b"; HostOnly");' ''
mutant saved-end what_is_saved_is_loaded saved.rt 'out.extend_from_slice(at.to_string().as_bytes());' "out.push(b'0');"
mutant loaded-options what_is_saved_is_loaded saved.rt 'jar.options = self.options;' ''
mutant loaded-twice an_altered_text_is_refused saved.rt 'if jar.place_of(&cookie).is_some() {' 'if false {'
mutant loaded-version an_altered_text_is_refused saved.rt 'if first != FIRST_LINE {' 'if first.len() == 0 {'
mutant loaded-full a_text_with_more_cookies_than_the_jar_may_have_is_refused saved.rt 'Jar::with(self.options.refuse_when_full())' 'Jar::with(self.options)'

# What is shown.
mutant shown-cookie no_value_is_shown cookie.rt '.field("value_length", &self.value.len())' '.field("value", &String::from_utf8_lossy(&self.value))'
mutant shown-line no_value_is_shown set_cookie.rt '.field("value_length", &self.value.len())' '.field("value", &String::from_utf8_lossy(&self.value))'

[ ${#names[@]} -gt 0 ] || { echo "error: no mutant has such a name" >&2; exit 1; }
status=0
(cd "$work" && "$root/tools/bazel.sh" test --keep_going --jobs="${JOBS:-4}" --test_output=errors //...) > "$work/build.log" 2>&1 || status=$?
(cd "$work" && "$root/tools/bazel.sh" shutdown)
log_of() { echo "$work/bazel-testlogs/$1/crumbs_test/test.log"; }

# Without a defect every test has to pass, or a failure would say nothing. Bazel's status is 3 when only tests fail.
[ "$status" = 3 ] || { echo "error: the build ended with $status and not with failed tests: see $work/build.log" >&2; exit 1; }
grep -E '^//unbroken:crumbs_test .*PASSED' "$work/build.log" > /dev/null ||
  { echo "error: the tests do not pass on the code as it is: see $work/build.log" >&2; exit 1; }

missed=0
for i in "${!names[@]}"; do
  name=${names[i]}
  test=${tests[i]}
  if grep -E "$test.*(FAILED|failed)|(FAILED|failed).*$test" "$(log_of "$name")" > /dev/null; then
    echo "found   $name: the test $test fails"
  else
    echo "MISSED  $name: the test $test does not fail: see $(log_of "$name")"
    missed=1
  fi
done
[ $missed = 0 ] || exit 1
echo "every defect was found: ${#names[@]}"
