#!/usr/bin/env bash
#
# Red/green test for the validation gate.
#
# Satisfies the implementation plan's Week 2-3 exit criterion: validate.sh runs
# green/red against two hand-written reference architectures.
#
#   tier0-violating/  must FAIL, and must fail on the specific controls listed
#   tier0-compliant/  must satisfy every zero-downtime invariant
#
# Asserting *which* controls fail matters more than asserting that something
# failed. A validator that fails for the wrong reason still exits 1, and that
# is how a broken gate survives a passing test suite.

set -uo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
VALIDATE="${SCRIPT_DIR}/../scripts/validate.sh"
RENDER="${SCRIPT_DIR}/../scripts/render_diagram.py"
WORK="${TMPDIR:-/tmp}/zt-zd-tests"
FAILURES=0

# Extra flags for the next expect_state call; reset after each one so a flag
# cannot leak into a later assertion and quietly change what is being tested.
VALIDATE_ARGS=()

mkdir -p "${WORK}"

command -v terraform >/dev/null || { echo "SKIP: terraform not installed"; exit 0; }

check() {
  local label="$1" got="$2" want="$3"
  if [[ "${got}" == "${want}" ]]; then
    printf '   ok    %-28s %s\n' "${label}" "${got}"
  else
    printf '   FAIL  %-28s got %s, want %s\n' "${label}" "${got}" "${want}"
    FAILURES=$((FAILURES + 1))
  fi
}

# expect_state <fixture> <expected-exit> <control:state> ...
expect_state() {
  local fixture="$1" expect_exit="$2"; shift 2
  local dir="${SCRIPT_DIR}/reference-architectures/${fixture}"
  local out="${WORK}/${fixture}"

  echo "── ${fixture} ${VALIDATE_ARGS[*]:-}"
  terraform -chdir="${dir}" init -backend=false -input=false >/dev/null 2>&1
  bash "${VALIDATE}" "${dir}" --out "${out}" --tier 0 "${VALIDATE_ARGS[@]:-}" >/dev/null 2>&1
  local actual_exit=$?
  VALIDATE_ARGS=()

  if [[ "${actual_exit}" != "${expect_exit}" ]]; then
    echo "   FAIL  exit ${actual_exit}, expected ${expect_exit}"
    FAILURES=$((FAILURES + 1))
  fi

  for pair in "$@"; do
    local cid="${pair%%:*}" want="${pair##*:}"
    local got
    got=$(python3 -c "
import json,sys
r=json.load(open('${out}/validation.json'))
print(r['controls'].get('${cid}',{}).get('state','ABSENT'))
")
    if [[ "${got}" == "${want}" ]]; then
      printf '   ok    %-14s %s\n' "${cid}" "${got}"
    else
      printf '   FAIL  %-14s got %s, want %s\n' "${cid}" "${got}" "${want}"
      FAILURES=$((FAILURES + 1))
    fi
  done
}

# The violating fixture breaks one invariant per control, deliberately.
expect_state tier0-violating 1 \
  ZD-TOP-001:failed \
  ZD-TOP-004:failed \
  ZD-DAT-002:failed \
  ZD-DEG-001:failed \
  ZD-DEP-002:not_applicable

# The compliant fixture satisfies all five. Note the expected exit is still 1
# when the optional toolchain (conftest, aws CLI) is absent: unverified is not
# passed. Install conftest and configure credentials for a true exit 0.
# It states a Region explicitly, so INTAKE-REGION must be satisfied.
# No --matrix is passed, so Stage 5 has nothing to check and must block.
expect_state tier0-compliant 1 \
  ZD-TOP-001:satisfied \
  ZD-TOP-004:satisfied \
  ZD-DAT-002:satisfied \
  ZD-DEG-001:satisfied \
  ZD-DEP-002:satisfied \
  INTAKE-REGION:satisfied \
  CONTRACT-COMPLETENESS:skipped

# Region placeholder. Every zero-downtime invariant still passes — the fixture is
# the compliant one with the Region removed — so INTAKE-REGION is provably the
# only thing the placeholder changed. Asserting the others stay satisfied is the
# point: it proves the check is specific rather than a blanket failure.
expect_state tier0-region-placeholder 1 \
  INTAKE-REGION:skipped \
  ZD-TOP-001:satisfied \
  ZD-TOP-004:satisfied \
  ZD-DAT-002:satisfied \
  ZD-DEG-001:satisfied \
  ZD-DEP-002:satisfied

# Deferring deliberately downgrades it to non-blocking, and must not silently
# upgrade it to satisfied — the architecture is still unvalidated for any Region.
VALIDATE_ARGS=(--allow-region-placeholder)
expect_state tier0-region-placeholder 1 \
  INTAKE-REGION:recommended

# ---------------------------------------------------------------------------
# Stage 5 — output-contract completeness
# ---------------------------------------------------------------------------
# Every variant below is derived from one complete matrix by a single edit, and
# each asserts that exactly the edited control flips. A check that fails
# everything would pass a bare "it failed" test; counting the blocking findings
# is what proves the check is specific.
CONTRACT="${SCRIPT_DIR}/../scripts/check_contract.py"
COMPLETE="${SCRIPT_DIR}/contract/tier0-complete.md"
CW="${WORK}/contract"
mkdir -p "${CW}"
: > "${CW}/no-findings.jsonl"

# variant <name> <python-expression over `t`, the fixture text>
variant() {
  python3 - "${COMPLETE}" "${CW}/$1.md" "$2" <<'PY'
import sys
src, dst, expr = sys.argv[1:4]
t = open(src).read()
new = eval(expr)
assert new != t, "variant edit matched nothing — the test would prove nothing"
open(dst, "w").write(new)
PY
}

# contract <matrix> <findings> <tier> <control:state> ... [blocking=N]
# Runs check_contract.py alone and reduces its findings worst-state-wins, the
# same way the validator's report does.
contract() {
  local matrix="$1" findings="$2" tier="$3"; shift 3
  echo "── contract $(basename "${matrix}") tier ${tier}"
  python3 "${CONTRACT}" --matrix "${matrix}" --tier "${tier}" \
    --findings "${findings}" > "${CW}/out.jsonl" 2>/dev/null
  local rc=$?
  check "exit" "${rc}" 0
  for pair in "$@"; do
    local cid="${pair%%:*}" want="${pair#*:}" got
    if [[ "${cid}" == blocking=* ]]; then
      cid="blocking"; want="${pair#blocking=}"
    fi
    got=$(python3 - "${CW}/out.jsonl" "${cid}" <<'PY'
import json, sys
RANK = {"failed": 4, "skipped": 3, "recommended": 2, "waived": 1,
        "satisfied": 0, "not_applicable": -1}
state = {}
for line in open(sys.argv[1]):
    f = json.loads(line)
    s = f["state"]
    if f["control_id"] not in state or RANK[s] > RANK[state[f["control_id"]]]:
        state[f["control_id"]] = s
if sys.argv[2] == "blocking":
    print(sum(1 for c, s in state.items()
              if s in ("failed", "skipped") and c != "CONTRACT-COMPLETENESS"))
else:
    print(state.get(sys.argv[2], "ABSENT"))
PY
)
    check "${cid}" "${got}" "${want}"
  done
}

# Green. The four blocking findings are the four rows the matrix itself
# declares `failed` — a resolved state, so the contract is complete. Stage 5
# never writes `satisfied` onto a real control: it checks completeness, not the
# truth of a claim, so a satisfied row produces no finding at all.
contract "${COMPLETE}" "${CW}/no-findings.jsonl" 0 \
  CONTRACT-COMPLETENESS:satisfied \
  ZT-DAT-002:failed \
  ZD-TOP-003:waived \
  ZT-NET-002:not_applicable \
  ZT-NET-014:ABSENT \
  ZD-TOP-007:ABSENT \
  blocking=4

# Red: one mandatory control omitted.
variant omit-net014 't.replace(next(l for l in t.splitlines(True) if l.startswith("| ZT-NET-014 ")), "")'
contract "${CW}/omit-net014.md" "${CW}/no-findings.jsonl" 0 \
  CONTRACT-COMPLETENESS:failed ZT-NET-014:failed blocking=5

# Red: `recommended` on a mandatory control is not a resolution.
variant idn001-recommended 't.replace("| ZT-IDN-001 | Human access uses federated temporary credentials | required | `satisfied`", "| ZT-IDN-001 | Human access uses federated temporary credentials | required | `recommended`")'
contract "${CW}/idn001-recommended.md" "${CW}/no-findings.jsonl" 0 \
  CONTRACT-COMPLETENESS:failed ZT-IDN-001:failed blocking=5

# `skipped` means unknown: it blocks, but as skipped, not failed.
variant idn001-skipped 't.replace("| ZT-IDN-001 | Human access uses federated temporary credentials | required | `satisfied`", "| ZT-IDN-001 | Human access uses federated temporary credentials | required | `skipped`")'
contract "${CW}/idn001-skipped.md" "${CW}/no-findings.jsonl" 0 \
  CONTRACT-COMPLETENESS:skipped ZT-IDN-001:skipped blocking=5

# Red: an ID not in the catalog (ZT-NET-011 is reserved, never authored).
variant unknown-id 't.replace("| ZT-NET-016 |", "| ZT-NET-011 | Private DNS | required | `satisfied` | x | x | — |\n| ZT-NET-016 |")'
contract "${CW}/unknown-id.md" "${CW}/no-findings.jsonl" 0 \
  CONTRACT-COMPLETENESS:failed ZT-NET-011:failed blocking=5

# Red: "below criticality threshold" cannot exclude a control the catalog
# makes mandatory at this tier.
variant net002-below-crit 't.replace("| ZT-NET-002 | `applies_when` not met |", "| ZT-NET-002 | Below criticality threshold |")'
contract "${CW}/net002-below-crit.md" "${CW}/no-findings.jsonl" 0 \
  CONTRACT-COMPLETENESS:failed ZT-NET-002:failed blocking=5

# Red: an exclusion reason outside the three legitimate ones.
variant net002-bad-reason 't.replace("| ZT-NET-002 | `applies_when` not met |", "| ZT-NET-002 | Not needed |")'
contract "${CW}/net002-bad-reason.md" "${CW}/no-findings.jsonl" 0 \
  CONTRACT-COMPLETENESS:failed ZT-NET-002:failed blocking=5

# Green: "out of scope per brief" is the other legitimate exclusion.
variant net002-out-of-scope 't.replace("| ZT-NET-002 | `applies_when` not met |", "| ZT-NET-002 | Out of scope per brief |")'
contract "${CW}/net002-out-of-scope.md" "${CW}/no-findings.jsonl" 0 \
  CONTRACT-COMPLETENESS:satisfied ZT-NET-002:not_applicable blocking=4

# Red: a control may not be both applied and not applied.
variant net014-both 't.replace("| ZT-NET-002 | `applies_when` not met |", "| ZT-NET-014 | `applies_when` not met | x |\n| ZT-NET-002 | `applies_when` not met |")'
contract "${CW}/net014-both.md" "${CW}/no-findings.jsonl" 0 \
  CONTRACT-COMPLETENESS:failed ZT-NET-014:failed blocking=5

# Red: a waiver that names no compensating control is a hole, not a trade.
variant waiver-bare 't.replace("compensating ZD-TOP-004", "accepted risk")'
contract "${CW}/waiver-bare.md" "${CW}/no-findings.jsonl" 0 \
  CONTRACT-COMPLETENESS:failed ZD-TOP-003:failed blocking=5

# Red: the matrix claims `satisfied` for a control the gate could not verify.
printf '%s\n' '{"stage": "2", "control_id": "ZT-NET-014", "state": "skipped", "detail": "x"}' \
  > "${CW}/net014-skipped.jsonl"
contract "${COMPLETE}" "${CW}/net014-skipped.jsonl" 0 \
  CONTRACT-COMPLETENESS:failed ZT-NET-014:failed blocking=5

# Red: the waiver's compensating control is contradicted by the gate, so the
# waiver falls with it — "a failed control with extra words" (tier-model.md).
printf '%s\n' '{"stage": "4", "control_id": "ZD-TOP-004", "state": "failed", "detail": "x"}' \
  > "${CW}/top004-failed.jsonl"
contract "${COMPLETE}" "${CW}/top004-failed.jsonl" 0 \
  CONTRACT-COMPLETENESS:failed ZD-TOP-004:failed ZD-TOP-003:failed blocking=6

# Tier-aware: ZD-TOP-003 is tier-0 only, so at tier 1 the complete tier-0
# matrix over-covers but is still complete.
contract "${COMPLETE}" "${CW}/no-findings.jsonl" 1 \
  CONTRACT-COMPLETENESS:satisfied blocking=4

# Fail closed: a missing matrix file, and a catalog that yields no controls.
contract "${CW}/does-not-exist.md" "${CW}/no-findings.jsonl" 0 \
  CONTRACT-COMPLETENESS:skipped
echo "── contract empty catalog"
check "empty catalog skips" "$(python3 "${CONTRACT}" --matrix "${COMPLETE}" --tier 0 \
  --findings "${CW}/no-findings.jsonl" --catalog /dev/null 2>/dev/null \
  | python3 -c 'import json,sys; print([json.loads(l)["state"] for l in sys.stdin if "CONTRACT" in l])')" "['skipped']"

# End to end through validate.sh. The overall exit stays 1 — checkov, trivy and
# credentials are absent — so the Stage 5 verdict is asserted directly.
VALIDATE_ARGS=(--matrix "${COMPLETE}")
expect_state tier0-compliant 1 \
  CONTRACT-COMPLETENESS:satisfied \
  ZD-TOP-003:waived \
  ZT-NET-002:not_applicable

VALIDATE_ARGS=(--matrix "${CW}/omit-net014.md")
expect_state tier0-compliant 1 \
  CONTRACT-COMPLETENESS:failed \
  ZT-NET-014:failed

# The same complete matrix against the violating plan: it claims ZD-TOP-001
# etc. satisfied, Stage 4 says failed, so the contract check must catch the lie.
VALIDATE_ARGS=(--matrix "${COMPLETE}")
expect_state tier0-violating 1 \
  CONTRACT-COMPLETENESS:failed \
  ZD-TOP-001:failed

# ---------------------------------------------------------------------------
# Diagram rendering
# ---------------------------------------------------------------------------
# The diagram is a deliverable artifact, so it is asserted like one. These check
# that it is *derived from the plan* — that it renders the resources the plan
# contains and reports an unspecified Region as unspecified — not merely that
# the script exits 0.
echo "── diagrams"

MMD="${WORK}/tier0-compliant/architecture.mmd"
TXT="${WORK}/tier0-compliant/architecture.txt"

check "mermaid written" "$([[ -s "${MMD}" ]] && echo yes || echo no)" yes
check "ascii written"   "$([[ -s "${TXT}" ]] && echo yes || echo no)" yes

if [[ -s "${MMD}" ]]; then
  # Unbalanced subgraph/end is the failure that makes Mermaid refuse to render
  # the whole diagram, and it is invisible in the source until something tries.
  check "subgraph/end balanced" \
    "$(python3 - "${MMD}" <<'PY'
import re, sys
body = open(sys.argv[1]).read().splitlines()
opens = sum(1 for l in body if l.strip().startswith("subgraph "))
closes = sum(1 for l in body if l.strip() == "end")
print("balanced" if opens == closes and opens > 0 else f"open={opens} close={closes}")
PY
)" balanced

  # Every edge endpoint must be a node that was actually emitted. An edge to an
  # undefined id makes Mermaid invent an empty box, which reads as a real
  # resource that does not exist.
  check "edge endpoints defined" \
    "$(python3 - "${MMD}" <<'PY'
import re, sys
body = open(sys.argv[1]).read()
defined = set(re.findall(r'^\s*(n_[0-9A-Za-z_]+)\["', body, re.M))
dangling = [
    e for line in body.splitlines()
    if "-->" in line and not line.strip().startswith("%%")
    for e in re.findall(r'(n_[0-9A-Za-z_]+)', line)
    if e not in defined
]
print("all-defined" if not dangling else f"dangling={dangling[:3]}")
PY
)" all-defined

  check "renders planned resource" \
    "$(grep -c 'aws_lb_target_group.tg' "${MMD}" | awk '{print ($1>0)?"yes":"no"}')" yes
  check "renders AZ failure domain" \
    "$(grep -c 'AZ us-east-1a' "${MMD}" | awk '{print ($1>0)?"yes":"no"}')" yes
  # Nesting reference resolved through a nested block (ASG -> launch template).
  check "nested-block edge drawn" \
    "$(grep -c 'launch_template|' "${MMD}" | awk '{print ($1>0)?"yes":"no"}')" yes
fi

if [[ -s "${TXT}" ]]; then
  check "ascii names Region" \
    "$(grep -c '^Region: us-east-1' "${TXT}" | awk '{print ($1>0)?"yes":"no"}')" yes
  check "ascii has provenance" \
    "$(grep -c 'Provenance' "${TXT}" | awk '{print ($1>0)?"yes":"no"}')" yes
fi

# Placement fidelity: count/for_each, public tier, and the distinction between a
# reference to one instance and a reference to a whole collection. See the
# fixture's own header for why these two cases must not render alike.
expect_state multi-instance 1
MI="${WORK}/multi-instance/architecture.txt"
if [[ -s "${MI}" ]]; then
  check "count index rendered" \
    "$(grep -c 'aws_subnet.public\[0\]' "${MI}" | awk '{print ($1>0)?"yes":"no"}')" yes
  check "for_each key rendered" \
    "$(grep -c 'aws_subnet.private\["a"\]' "${MI}" | awk '{print ($1>0)?"yes":"no"}')" yes
  check "public tier labelled" \
    "$(grep -c 'public  10.0.0.0/24' "${MI}" | awk '{print ($1>0)?"yes":"no"}')" yes
  # Pinned to one subnet: must sit inside that subnet, not span the collection.
  check "specific ref stays in one AZ" \
    "$(python3 - "${MI}" <<'PY'
import sys
lines = open(sys.argv[1]).read().splitlines()
for i, l in enumerate(lines):
    if "aws_instance.app" in l:
        ctx = "\n".join(lines[max(0, i - 3):i])
        print("in-subnet" if 'aws_subnet.private["a"]' in ctx else "elsewhere")
        break
else:
    print("absent")
PY
)" in-subnet
  # Collection ref: must span both AZs of the collection.
  check "collection ref spans AZs" \
    "$(grep -A1 'spans AZs eu-west-1a, eu-west-1b' "${MI}" | grep -c 'aws_autoscaling_group.asg' | awk '{print ($1>0)?"yes":"no"}')" yes
  # `each.key` / `count.index` are not missing nodes and must not be counted.
  check "no phantom unresolved refs" \
    "$(grep -c 'outside this plan' "${MI}" | awk '{print ($1==0)?"yes":"no"}')" yes
fi

# Child modules: every placement crosses a module boundary. See the fixture
# header for why each case matters.
expect_state child-modules 1
CM="${WORK}/child-modules/architecture.txt"
CMM="${WORK}/child-modules/architecture.mmd"
if [[ -s "${CM}" ]]; then
  check "module subnets inside VPC" \
    "$(grep -c 'no VPC in plan' "${CM}" | awk '{print ($1==0)?"yes":"no"}')" yes
  check "module subnet drawn" \
    "$(grep -c 'subnet module.net\["data"\].aws_subnet.this\["b"\]' "${CM}" | awk '{print ($1>0)?"yes":"no"}')" yes
  check "LB via module output spans" \
    "$(grep -A1 'spans AZs eu-west-1a, eu-west-1b' "${CM}" | grep -c 'aws_lb.app' | awk '{print ($1>0)?"yes":"no"}')" yes
  # The honesty case: one key of a module output cannot be resolved from the
  # plan, so the instance must not be drawn as spanning both AZs.
  check "narrowed output unplaced" \
    "$(python3 - "${CM}" <<'PY'
import sys
body = open(sys.argv[1]).read()
unknown = body.split("Placement unknown at plan time", 1)[-1].split("References", 1)[0]
spans = body.split("spans AZs", 1)[-1].split("VPC-scoped", 1)[0] if "spans AZs" in body else ""
print("unknown" if "aws_instance.pinned" in unknown and "aws_instance.pinned" not in spans else "misplaced")
PY
)" unknown
  check "each.key index unplaced" \
    "$(python3 - "${CM}" <<'PY2'
import sys
body = open(sys.argv[1]).read()
unknown = body.split("Placement unknown at plan time", 1)[-1].split("References", 1)[0]
assoc = 'module.net["app"].aws_route_table_association.this["a"]'
print("unknown" if assoc in unknown and body.count(assoc) == 1 else "misplaced")
PY2
)" unknown
  check "edge into for_each module" \
    "$(grep -c 'app_from_edge  --security_group_id-->  module.net\["app"\].aws_security_group.this' "${CM}" | awk '{print ($1>0)?"yes":"no"}')" yes
  check "edge into single module" \
    "$(grep -c 'aws_lb.app  --security_groups-->  module.edge.aws_security_group.this' "${CM}" | awk '{print ($1>0)?"yes":"no"}')" yes
  check "no phantom outside-plan refs" \
    "$(grep -c 'outside this plan' "${CM}" | awk '{print ($1==0)?"yes":"no"}')" yes
fi
if [[ -s "${CMM}" ]]; then
  check "module mermaid balanced" \
    "$(python3 - "${CMM}" <<'PY'
import sys
body = open(sys.argv[1]).read().splitlines()
opens = sum(1 for l in body if l.strip().startswith("subgraph "))
closes = sum(1 for l in body if l.strip() == "end")
print("balanced" if opens == closes and opens > 0 else f"open={opens} close={closes}")
PY
)" balanced
fi

# A placeholder Region must never render as a bare Region name in the diagram.
PH_TXT="${WORK}/tier0-region-placeholder/architecture.txt"
if [[ -s "${PH_TXT}" ]]; then
  check "placeholder Region labelled" \
    "$(grep -c 'REGION UNSPECIFIED' "${PH_TXT}" | awk '{print ($1>0)?"yes":"no"}')" yes
  check "placeholder not shown bare" \
    "$(grep -c '^Region: us-east-1$' "${PH_TXT}" | awk '{print ($1==0)?"yes":"no"}')" yes
fi

# Harness contract: a missing plan is an error (exit 2), not an empty diagram.
python3 "${RENDER}" "${WORK}/does-not-exist.json" >/dev/null 2>&1
check "missing plan exits 2" "$?" "2"

# ---------------------------------------------------------------------------
# Toolchain preflight
# ---------------------------------------------------------------------------
# The skill reads --json at intake to tell the user which binaries are missing
# and what each one costs them. That is a contract: if the shape changes, the
# user silently stops being told, which is worse than never having told them.
echo "── preflight"

PREFLIGHT="${SCRIPT_DIR}/../../../scripts/preflight.sh"
check "preflight present" "$([[ -f "${PREFLIGHT}" ]] && echo yes || echo no)" yes

if [[ -f "${PREFLIGHT}" ]]; then
  PF_JSON="$(bash "${PREFLIGHT}" --json 2>/dev/null)"
  check "json parses" \
    "$(printf '%s' "${PF_JSON}" | python3 -c 'import json,sys; json.load(sys.stdin); print("yes")' 2>/dev/null || echo no)" yes
  check "json has contract keys" \
    "$(printf '%s' "${PF_JSON}" | python3 -c '
import json, sys
d = json.load(sys.stdin)
want = {"status", "present", "required_missing", "optional_missing", "kb_root", "consequence"}
print("all" if want <= set(d) else f"missing={sorted(want - set(d))}")
' 2>/dev/null || echo error)" all
  check "status is a known value" \
    "$(printf '%s' "${PF_JSON}" | python3 -c '
import json, sys
print(json.load(sys.stdin)["status"] in ("ok", "degraded", "fail"))
' 2>/dev/null)" True

  # Every missing-tool entry must carry the fix. A report the user cannot act on
  # is the failure mode this whole notification exists to avoid.
  check "missing entries carry install" \
    "$(printf '%s' "${PF_JSON}" | python3 -c '
import json, sys
d = json.load(sys.stdin)
rows = d["required_missing"] + d["optional_missing"]
bad = [r for r in rows if not (r.get("bin") and r.get("why") and r.get("install"))]
print("complete" if not bad else f"incomplete={bad}")
' 2>/dev/null)" complete

  # Regression guard: two install hints contain a '|' of their own (command *or*
  # URL). An unbounded field split shifts every value one position left, which
  # previously produced entries whose "bin" was a sentence.
  # bash and python3 are invoked by absolute path: the PATH override is meant to
  # hide terraform and conftest from preflight, not to stop the test harness
  # from finding its own interpreter.
  STUB="${WORK}/stub-path"
  mkdir -p "${STUB}"
  BASH_BIN="$(command -v bash)"
  PY_BIN="$(command -v python3)"
  ln -sf "${PY_BIN}" "${STUB}/python3" 2>/dev/null
  check "required-missing exits 1" \
    "$(PATH="${STUB}" "${BASH_BIN}" "${PREFLIGHT}" --json >/dev/null 2>&1; echo $?)" 1
  check "install hint keeps its pipe" \
    "$(PATH="${STUB}" "${BASH_BIN}" "${PREFLIGHT}" --json 2>/dev/null | "${PY_BIN}" -c '
import json, sys
d = json.load(sys.stdin)
tf = [r for r in d["required_missing"] if r["bin"] == "terraform"]
print("intact" if tf and tf[0]["install"].startswith("brew install hashicorp/tap/terraform")
      and "https://" in tf[0]["install"] else f"mangled={tf}")
' 2>/dev/null)" intact
fi

echo
if [[ ${FAILURES} -eq 0 ]]; then
  echo "PASS — all assertions met"
  exit 0
fi
echo "FAIL — ${FAILURES} assertion(s) failed"
exit 1
