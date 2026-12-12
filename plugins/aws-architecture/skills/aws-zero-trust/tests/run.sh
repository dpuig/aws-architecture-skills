#!/usr/bin/env bash
#
# Asserts every deny rule in policies/opa/ fires against the violating fixture.
#
# A policy that compiles but never fires is worse than no policy: it reports
# clean and is counted as coverage. This suite exists to catch that.
#
# ZT-DAT-002 and ZT-WLD-005 need a database, which the ZT fixture does not have.
# They are exercised by aws-solution-architect/tests (tier0-violating) instead,
# and asserted here against that fixture's plan.

set -uo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
POLICIES="${SCRIPT_DIR}/../policies/opa"
ZT_FIXTURE="${SCRIPT_DIR}/fixtures/violating"
ZD_FIXTURE="${SCRIPT_DIR}/../../aws-solution-architect/tests/reference-architectures/tier0-violating"
WORK="${TMPDIR:-/tmp}/zt-policy-tests"
FAILURES=0

mkdir -p "${WORK}"

command -v terraform >/dev/null || { echo "SKIP: terraform not installed"; exit 0; }
command -v conftest  >/dev/null || { echo "SKIP: conftest not installed";  exit 0; }

plan_json() {
  local dir="$1" out="$2"
  terraform -chdir="${dir}" init -backend=false -input=false >/dev/null 2>&1
  terraform -chdir="${dir}" plan -input=false -out=tf.plan   >/dev/null 2>&1
  terraform -chdir="${dir}" show -json tf.plan > "${out}" 2>/dev/null
}

# assert_fires <plan.json> <control-id>...
assert_fires() {
  local plan="$1"; shift
  local output
  output=$(conftest test "${plan}" --policy "${POLICIES}" 2>&1)
  for cid in "$@"; do
    if grep -q "${cid}" <<<"${output}"; then
      printf '   ok    %-14s fired\n' "${cid}"
    else
      printf '   FAIL  %-14s did not fire\n' "${cid}"
      FAILURES=$((FAILURES + 1))
    fi
  done
}

echo "── policies compile"
if conftest verify --policy "${POLICIES}" >/dev/null 2>&1; then
  echo "   ok    all policies parse"
else
  echo "   FAIL  policy compilation error"
  FAILURES=$((FAILURES + 1))
fi

# Every input shape, from hand-written plan JSON (tests/unit). `conftest verify`
# exits 0 when it finds no tests at all, so the count is asserted too.
echo "── plan shapes (unit)"
shape_out=$(conftest verify --policy "${POLICIES}" --policy "${SCRIPT_DIR}/unit" --no-color 2>&1)
shape_sum=$(grep -E '^[0-9]+ tests, ' <<<"${shape_out}" | tail -n 1)
if [[ "${shape_sum}" =~ ^([0-9]+)\ tests,\ ([0-9]+)\ passed,.*\ 0\ failures ]] \
   && (( BASH_REMATCH[1] > 0 && BASH_REMATCH[1] == BASH_REMATCH[2] )); then
  echo "   ok    ${shape_sum}"
else
  grep -E '^FAIL' <<<"${shape_out}" | sed 's/^/   /'
  [[ -n "${shape_sum}" ]] || tail -n 20 <<<"${shape_out}" | sed 's/^/   /'
  echo "   FAIL  ${shape_sum:-no test summary}"
  FAILURES=$((FAILURES + 1))
fi

# The unknown-value helpers are copied into both policy directories, because
# each suite loads only its own. validate.sh loads both, so they must not drift.
echo "── shared helpers"
helpers() { sed -n '/^# --- Plan values that may not be known yet/,$p' "$1"; }
ZD_COMMON="${SCRIPT_DIR}/../../aws-zero-downtime/policies/opa/common.rego"
if [[ -n "$(helpers "${POLICIES}/common.rego")" ]] \
   && diff <(helpers "${POLICIES}/common.rego") <(helpers "${ZD_COMMON}") >/dev/null; then
  echo "   ok    identical in aws-zero-trust and aws-zero-downtime"
else
  echo "   FAIL  the helper blocks in the two common.rego files differ"
  FAILURES=$((FAILURES + 1))
fi

echo "── ZT violating fixture"
touch "${ZT_FIXTURE}/placeholder.zip"
plan_json "${ZT_FIXTURE}" "${WORK}/zt.json"
assert_fires "${WORK}/zt.json" \
  ZT-NET-003 ZT-NET-014 ZT-NET-015 ZT-NET-016 \
  ZT-IDN-005 ZT-IDN-006 ZT-WLD-001 ZT-DAT-005 ZT-DAT-006 ZT-TEL-001

# ZT-NET-003 is about routed egress, so its scope is asserted both ways: the
# violating fixture's message must name the route, an unrouted IGW (CloudFront
# VPC origins) must pass, and a NAT gateway or an inline route block must
# count as a route.
echo "── ZT-NET-003 scope"
check_msg() {
  local label="$1" plan="$2" pattern="$3" want="$4" got
  got=$(conftest test "${plan}" --policy "${POLICIES}" --no-color 2>&1 \
    | grep -c "${pattern}" | awk '{print ($1>0)?"fires":"silent"}')
  if [[ "${got}" == "${want}" ]]; then
    printf '   ok    %-28s %s\n' "${label}" "${got}"
  else
    printf '   FAIL  %-28s got %s, want %s\n' "${label}" "${got}" "${want}"
    FAILURES=$((FAILURES + 1))
  fi
}
check_msg "routed IGW names its route" "${WORK}/zt.json" "ZT-NET-003: .*aws_route.default routes via a gateway_id" fires
plan_json "${SCRIPT_DIR}/fixtures/igw-unrouted" "${WORK}/igw-unrouted.json"
check_msg "unrouted IGW" "${WORK}/igw-unrouted.json" "ZT-NET-003" silent
plan_json "${SCRIPT_DIR}/fixtures/igw-nat" "${WORK}/igw-nat.json"
check_msg "NAT gateway implies a route" "${WORK}/igw-nat.json" "ZT-NET-003: .*aws_nat_gateway.nat implies a route" fires
plan_json "${SCRIPT_DIR}/fixtures/igw-inline-route" "${WORK}/igw-inline-route.json"
check_msg "inline route on route table" "${WORK}/igw-inline-route.json" "ZT-NET-003: .*aws_route_table.public has an inline route via a gateway_id" fires
check_msg "inline route on default RT" "${WORK}/igw-inline-route.json" "ZT-NET-003: .*aws_default_route_table.main has an inline route via a gateway_id" fires

echo "── database-bearing fixture (ZT-DAT-002, ZT-WLD-005)"
plan_json "${ZD_FIXTURE}" "${WORK}/zd.json"
assert_fires "${WORK}/zd.json" ZT-DAT-002 ZT-WLD-005

echo
if [[ ${FAILURES} -eq 0 ]]; then
  echo "PASS — all 12 policies fire"
  exit 0
fi
echo "FAIL — ${FAILURES} assertion(s) failed"
exit 1
