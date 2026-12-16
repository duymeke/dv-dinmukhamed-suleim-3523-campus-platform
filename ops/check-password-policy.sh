#!/usr/bin/env bash
# CI gate: the password policy must reject weak passwords and accept strong ones.
# Calls POST /api/admin/check-password on a running app.
# Usage: ops/check-password-policy.sh <base-url>     e.g. http://localhost:8000
# Exit 1 if any weak password is accepted or any strong one is rejected.
set -euo pipefail

usage() { sed -n '2,5p' "$0" | sed 's/^# \{0,1\}//' >&2; }
[[ $# -eq 1 ]] || { usage; exit 2; }
url="${1%/}/api/admin/check-password"

weak=(
  "password"              # common
  "Short1pass"            # 10 chars: under the minimum of 15
  "Abcdefgh123456"        # 14 chars: one under the minimum
  "alllowercase123456"    # no upper case
  "ALLUPPERCASE123456"    # no lower case
  "NoDigitsInThisOne"     # no digit
)
strong=(
  "Internship2026Offers"  # 20 chars, no symbol: allowed by the variant
  "DevOpsFinal15Chars"    # 18 chars
  "Str0ng!Passw0rd#2026"  # with symbols is fine too
)

ok_of() {
  curl -fsS -X POST "$url" -H 'content-type: application/json' \
    -d "{\"password\":\"$1\"}" | python3 -c 'import json,sys; print(json.load(sys.stdin)["ok"])'
}

fail=0
for pw in "${weak[@]}"; do
  if [[ "$(ok_of "$pw")" == "False" ]]; then echo "PASS  weak rejected:   ${pw:0:3}*** (${#pw} chars)"
  else echo "FAIL  weak ACCEPTED:   ${pw:0:3}*** (${#pw} chars)"; fail=1; fi
done
for pw in "${strong[@]}"; do
  if [[ "$(ok_of "$pw")" == "True" ]]; then echo "PASS  strong accepted: ${pw:0:3}*** (${#pw} chars)"
  else echo "FAIL  strong REJECTED: ${pw:0:3}*** (${#pw} chars)"; fail=1; fi
done
exit "$fail"
