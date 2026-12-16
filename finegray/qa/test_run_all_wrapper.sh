#!/usr/bin/env bash
# Regression checks for run_all.sh receipt ordering and fail-closed behavior.
#
# The wrapper is exercised against a FAKE stata binary, so these are checks of
# the wrapper's own logic -- which gates run, in what order, and what ends up in
# the committed receipt -- not of the QA suites.  That matters because the
# wrapper is where a green verdict is decided: a gate that runs AFTER the
# receipt is written, or one that cannot fail, is invisible from inside Stata.
set -euo pipefail

# run_all.sh runs THIS script as one of its gates.  Every run_all.sh invocation
# below is therefore a re-entry, and without this the copied wrapper would try to
# run its own wrapper test (which the scratch copy does not carry) and fail
# closed on every check here.  Set it in the one place that is definitionally
# inside the wrapper test; tests 12-13 clear it deliberately to exercise the gate.
export FINEGRAY_WRAPPER_TEST_ACTIVE=1

qa_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
wrapper="$qa_dir/run_all.sh"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/finegray-wrapper-test.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT

# Lay the scratch out as repo/finegray/qa so pkg_dir and pkg_name resolve the
# way they do in the real tree, and make repo/ a git repo so the transfer gate's
# `git archive' has something to extract.  Without this the gate would report
# NOT-RUN and tests 6-9 below would pass without exercising anything.
run_qa="$scratch/repo/finegray/qa"
mkdir -p "$run_qa"
cp "$wrapper" "$run_qa/run_all.sh"
cp "$qa_dir/_finegray_receipt.sh" "$run_qa/_finegray_receipt.sh"
cp "$qa_dir/_finegray_accept_gate_bundle.sh" "$run_qa/_finegray_accept_gate_bundle.sh"
chmod +x "$run_qa/run_all.sh"
printf 'stub\n' > "$scratch/repo/finegray/finegray.ado"
printf 'engine stub\n' > "$scratch/repo/finegray/_finegray_mata.ado"
cp "$qa_dir/gates_transfer_pin.txt" "$run_qa/gates_transfer_pin.txt"
printf '* stub\n' > "$run_qa/gates_transfer_proof.do"
# Stand-in for the audit runner-integrity suite, which run_all.sh runs as its
# own gate whenever the recursion guard is clear (tests 12-14, 23-24).
cat > "$run_qa/test_finegray_audit_2026_10_05_qa.sh" <<'EOF2'
#!/usr/bin/env bash
echo "RESULT: test_finegray_audit_2026_10_05_qa tests=1 pass=1 fail=${AUDIT_STUB_FAIL:-0}"
exit "${AUDIT_STUB_RC:-0}"
EOF2
chmod +x "$run_qa/test_finegray_audit_2026_10_05_qa.sh"

# The real repo TRACKS the receipts and the input manifest, and run_all.sh
# deletes the two receipts before Stata starts and rewrites all three itself.
# They are outputs of the run, so the provenance comparison must skip them --
# and until 2026-09-03 it did not, which made every isolated run's receipt read
# "DIFFERS-from-source-repo (2 files, first: qa/run_all_status.txt)" no matter
# what the inputs looked like.  The synthetic repo committed nothing under
# those names, so tests 11b and 11c could not see it.  Commit them here, in the
# first commit, so the copy carries them and the exclusion is exercised.
printf 'verdict:     PASS\n' > "$run_qa/run_all_status.txt"
printf 'verdict:     PASS\n' > "$run_qa/run_status_full.txt"
printf 'stale  qa/run_all.sh\n' > "$run_qa/run_all_inputs.sha256"
mkdir -p "$run_qa/gates_transfer"
printf 'gated_commit: stale\n' > "$run_qa/gates_transfer/PROVENANCE.txt"

git -C "$scratch/repo" init -q
git -C "$scratch/repo" config user.email qa@example.com
git -C "$scratch/repo" config user.name "QA"
git -C "$scratch/repo" add -A
git -C "$scratch/repo" commit -qm "stub tree"
gated_sha="$(git -C "$scratch/repo" rev-parse HEAD)"

cat > "$scratch/fake-stata" <<'EOF'
#!/usr/bin/env bash
# Stand-in for stata-mp.  Distinguishes the two things run_all.sh invokes:
# the QA lane (run_all.do) and the delayed-entry transfer proof.
script=""
for a in "$@"; do
    case "$a" in *.do) script="$a"; break ;; esac
done
tag="${*: -1}"

if [[ "$script" == *gates_transfer_proof.do ]]; then
    # GT_NO_LOG names a tag whose run dies before publishing anything, which is
    # how a truncated proof looks from the outside.
    if [[ "${GT_NO_LOG:-}" == "$tag" ]]; then
        exit 0
    fi
    vals="0.1000000000000000|0.2000000000000000|0.3000000000000000|0.4000000000000000"
    if [[ "${GT_DRIFT:-no}" == "yes" && "$tag" == "CURRENT" ]]; then
        vals="0.9999999999999999|0.2000000000000000|0.3000000000000000|0.4000000000000000"
    fi
    n_arms="${GT_ARMS:-4}"
    {
        for arm in lt06_1500 lt06_4000 zzf_4000 zzf_fact; do
            (( n_arms-- > 0 )) || break
            echo "R|$tag|$arm|$vals"
        done
        echo "R_STATUS|$tag|rc=0"
    } > "gt4_$tag.log"
    exit 0
fi

if [[ "${FAKE_STATA_MODE:-pass}" == "fail" ]]; then
    exit 7
fi
if [[ "$tag" == "gates" ]]; then
cat > run_all.log <<'LOG'
RESULT: fake_suite tests=3 pass=3 fail=0
RESULT: run_all tests=3 pass=3 fail=0 skip=0
LOG
exit 0
fi
cat > run_all.log <<'LOG'
RESULT: fake_suite tests=1 pass=1 fail=0
RESULT: run_all tests=1 pass=1 fail=0 skip=0
LOG
exit 0
EOF
chmod +x "$scratch/fake-stata"

write_gate() {
cat > "$run_qa/test_finegray_fg02_failclosed.sh" <<'EOF'
#!/usr/bin/env bash
if [[ "${FG02_SENTINEL:-yes}" == "yes" ]]; then
    echo "RESULT: test_finegray_fg02_failclosed tests=1 pass=1 fail=0"
fi
exit "${FG02_RC:-0}"
EOF
    chmod +x "$run_qa/test_finegray_fg02_failclosed.sh"
}

tests=0
pass=0
fail=0

# Promote a pin the only supported way: a fresh gates bundle, verified and
# accepted by the helper.  The fake gates lane stands in for the 7-hour studies;
# what is under test is the binding, not the calibration.
STATA_BIN="$scratch/fake-stata" "$run_qa/run_all.sh" gates >"$scratch/gates.out" 2>"$scratch/gates.err" || {
    echo "FAIL: setup: fake gates lane did not pass" >&2; cat "$scratch/gates.err" >&2; exit 1; }
(cd "$run_qa" && bash ./_finegray_accept_gate_bundle.sh run_status_gates.pointer) || {
    echo "FAIL: setup: pin promotion from the fresh gates bundle failed" >&2; exit 1; }
git -C "$scratch/repo" add finegray/qa/gates_transfer_pin.txt
git -C "$scratch/repo" commit -qm "accepted calibration pin"
head_sha="$(git -C "$scratch/repo" rev-parse HEAD)"
rm -f "$run_qa/run_all_status.txt" "$run_qa/run_status_gates.txt"

check() {
    local label="$1"
    shift
    ((tests += 1))
    if "$@"; then
        ((pass += 1))
    else
        echo "FAIL: $label" >&2
        ((fail += 1))
    fi
}

# 1. A passing Stata lane plus passing gates publishes a PASS receipt that
# explicitly records both shell gates.
((tests += 1))
write_gate
if FG02_RC=0 STATA_BIN="$scratch/fake-stata" \
        "$run_qa/run_all.sh" full >"$scratch/success.out" 2>"$scratch/success.err" &&
        grep -Eq '^verdict:[[:space:]]+PASS$' "$run_qa/run_all_status.txt" &&
        grep -Eq '^fg02_gate:[[:space:]]+PASS$' "$run_qa/run_all_status.txt" &&
        grep -Eq '^transfer_gate: PASS ' "$run_qa/run_all_status.txt" &&
        cmp -s "$run_qa/run_all_status.txt" "$run_qa/run_status_full.txt"; then
    ((pass += 1))
else
    echo "FAIL: passing lane did not publish a gate-qualified PASS receipt" >&2
    ((fail += 1))
fi

# 2. A failing FG-02 gate must make both receipts FAIL; it may never leave the
# Stata-only PASS verdict written before the shell gate.
((tests += 1))
set +e
FG02_RC=1 STATA_BIN="$scratch/fake-stata" \
    "$run_qa/run_all.sh" full >"$scratch/gate-fail.out" 2>"$scratch/gate-fail.err"
rc=$?
set -e
if (( rc == 1 )) &&
        grep -Eq '^verdict:[[:space:]]+FAIL$' "$run_qa/run_all_status.txt" &&
        grep -Eq '^fg02_gate:[[:space:]]+FAIL ' "$run_qa/run_all_status.txt" &&
        cmp -s "$run_qa/run_all_status.txt" "$run_qa/run_status_full.txt"; then
    ((pass += 1))
else
    echo "FAIL: FG-02 failure left a missing or green receipt" >&2
    ((fail += 1))
fi

# 3. A missing mandatory gate script is itself a fail-closed condition.
((tests += 1))
rm -f "$run_qa/test_finegray_fg02_failclosed.sh"
set +e
STATA_BIN="$scratch/fake-stata" \
    "$run_qa/run_all.sh" full >"$scratch/gate-missing.out" 2>"$scratch/gate-missing.err"
rc=$?
set -e
if (( rc == 1 )) &&
        grep -Eq '^verdict:[[:space:]]+FAIL$' "$run_qa/run_all_status.txt" &&
        grep -Eq '^fg02_gate:[[:space:]]+FAIL \(gate script missing\)$' \
            "$run_qa/run_all_status.txt"; then
    ((pass += 1))
else
    echo "FAIL: missing FG-02 gate did not fail closed" >&2
    ((fail += 1))
fi

# 4. Exit zero without the exact evaluated gate sentinel is not a pass.
((tests += 1))
write_gate
set +e
FG02_SENTINEL=no FG02_RC=0 STATA_BIN="$scratch/fake-stata" \
    "$run_qa/run_all.sh" full >"$scratch/no-sentinel.out" \
    2>"$scratch/no-sentinel.err"
rc=$?
set -e
if (( rc == 1 )) &&
        grep -Eq '^verdict:[[:space:]]+FAIL$' "$run_qa/run_all_status.txt" &&
        grep -Eq '^fg02_gate:[[:space:]]+FAIL \(rc=0, passing sentinels=0\)$' \
            "$run_qa/run_all_status.txt"; then
    ((pass += 1))
else
    echo "FAIL: zero-exit FG-02 gate passed without an evaluated sentinel" >&2
    ((fail += 1))
fi

# 5. If Stata dies before publishing a result, stale PASS receipts from an
# earlier run must be removed rather than surviving as apparent evidence.
((tests += 1))
printf '%s\n' 'verdict:     PASS' > "$run_qa/run_all_status.txt"
printf '%s\n' 'verdict:     PASS' > "$run_qa/run_status_full.txt"
set +e
FAKE_STATA_MODE=fail STATA_BIN="$scratch/fake-stata" \
    "$run_qa/run_all.sh" full >"$scratch/stata-fail.out" 2>"$scratch/stata-fail.err"
rc=$?
set -e
if (( rc == 7 )) &&
        [[ ! -e "$run_qa/run_all_status.txt" ]] &&
        [[ ! -e "$run_qa/run_status_full.txt" ]]; then
    ((pass += 1))
else
    echo "FAIL: early Stata failure left a stale receipt" >&2
    ((fail += 1))
fi

# -----------------------------------------------------------------------------
# 6-9. The delayed-entry TRANSFER gate.  Its whole purpose is to go red when the
# gated tree and the tree under test disagree, so each way it could fail to do
# that is checked here rather than assumed.
# -----------------------------------------------------------------------------

# 6. Drifted numbers must fail the lane and name the pinned commit.
((tests += 1))
write_gate
set +e
GT_DRIFT=yes FG02_RC=0 STATA_BIN="$scratch/fake-stata" \
    "$run_qa/run_all.sh" full >"$scratch/gt-drift.out" 2>"$scratch/gt-drift.err"
rc=$?
set -e
if (( rc == 1 )) &&
        grep -Eq '^verdict:[[:space:]]+FAIL$' "$run_qa/run_all_status.txt" &&
        grep -Eq '^transfer_gate: FAIL \(delayed-entry numbers differ' \
            "$run_qa/run_all_status.txt"; then
    ((pass += 1))
else
    echo "FAIL: transfer gate accepted drifted delayed-entry numbers" >&2
    ((fail += 1))
fi

# 7. A proof run that never published must fail, not compare two empty outputs.
# Two missing logs produce two identical (empty) row sets, which is precisely how
# a gate ends up unable to fail.
((tests += 1))
set +e
GT_NO_LOG=CURRENT FG02_RC=0 STATA_BIN="$scratch/fake-stata" \
    "$run_qa/run_all.sh" full >"$scratch/gt-nolog.out" 2>"$scratch/gt-nolog.err"
rc=$?
set -e
if (( rc == 1 )) &&
        grep -Eq '^transfer_gate: FAIL \(a proof run did not complete' \
            "$run_qa/run_all_status.txt"; then
    ((pass += 1))
else
    echo "FAIL: transfer gate passed a proof run that never completed" >&2
    ((fail += 1))
fi

# 8. A truncated proof -- right sentinel, fewer arms -- must fail too.
((tests += 1))
set +e
GT_ARMS=2 FG02_RC=0 STATA_BIN="$scratch/fake-stata" \
    "$run_qa/run_all.sh" full >"$scratch/gt-arms.out" 2>"$scratch/gt-arms.err"
rc=$?
set -e
if (( rc == 1 )) &&
        grep -Eq '^transfer_gate: FAIL \(expected 4 arms, got 2\)$' \
            "$run_qa/run_all_status.txt"; then
    ((pass += 1))
else
    echo "FAIL: transfer gate accepted a truncated proof" >&2
    ((fail += 1))
fi

# 9. A missing proof script fails closed, exactly like the FG-02 gate script.
((tests += 1))
mv "$run_qa/gates_transfer_proof.do" "$scratch/proof.hidden"
set +e
FG02_RC=0 STATA_BIN="$scratch/fake-stata" \
    "$run_qa/run_all.sh" full >"$scratch/gt-missing.out" 2>"$scratch/gt-missing.err"
rc=$?
set -e
mv "$scratch/proof.hidden" "$run_qa/gates_transfer_proof.do"
if (( rc == 1 )) &&
        grep -Eq '^transfer_gate: FAIL \(gates_transfer_proof.do missing\)$' \
            "$run_qa/run_all_status.txt"; then
    ((pass += 1))
else
    echo "FAIL: missing transfer proof script did not fail closed" >&2
    ((fail += 1))
fi

# -----------------------------------------------------------------------------
# 10-11. --source-repo provenance (a scratch-copy run must still stamp a hash).
# -----------------------------------------------------------------------------

# 10. Run from a COPY outside any git repo: without --source-repo the receipt
# records no hash, which is the 2026-07-22 receipt's defect.
#
# UPDATED 2026-09-02.  This check used to require rc == 0 -- and run_all.sh gave
# it, because a NOT-RUN transfer gate did not set verdict=FAIL.  The release
# receipt is produced exactly this way (a separate copy, per the isolation practice in qa/README.md),
# so `./run_all.sh full' from a copy printed PASS with the transfer gate never
# executed.  On the two lanes that CLAIM the gate (full, gates) NOT-RUN is now a
# FAIL: rc must be non-zero and the receipt verdict must say FAIL, while the
# message still names --source-repo.  Watched fail: against the pre-fix
# run_all.sh this check reports rc=0 / verdict PASS.
((tests += 1))
copy_qa="$scratch/copy/finegray/qa"
mkdir -p "$copy_qa"
cp -r "$scratch/repo/finegray/." "$scratch/copy/finegray/"
set +e
FG02_RC=0 STATA_BIN="$scratch/fake-stata" \
    "$copy_qa/run_all.sh" full >"$scratch/copy-bare.out" 2>"$scratch/copy-bare.err"
rc=$?
set -e
if (( rc != 0 )) &&
        grep -Eq '^pkg_tree:[[:space:]]+not-a-git-repo' "$copy_qa/run_all_status.txt" &&
        grep -Eq '^transfer_gate: NOT-RUN ' "$copy_qa/run_all_status.txt" &&
        grep -Eq '^verdict:[[:space:]]+FAIL$' "$copy_qa/run_all_status.txt" &&
        grep -q -- '--source-repo' "$scratch/copy-bare.err"; then
    ((pass += 1))
else
    echo "FAIL: an unrun transfer gate on the full lane did not fail the lane" >&2
    ((fail += 1))
fi

# 10b. The QUICK lane does not claim the transfer gate, so a copy with no git
# tree is not-applicable there and must still pass.  Without this the change
# above could have been made by failing every lane.
((tests += 1))
set +e
FG02_RC=0 STATA_BIN="$scratch/fake-stata" \
    "$copy_qa/run_all.sh" quick >"$scratch/copy-quick.out" 2>"$scratch/copy-quick.err"
rc=$?
set -e
if (( rc == 0 )) &&
        grep -Eq '^transfer_gate: not-applicable$' "$copy_qa/run_all_status.txt" &&
        grep -Eq '^verdict:[[:space:]]+PASS$' "$copy_qa/run_all_status.txt"; then
    ((pass += 1))
else
    echo "FAIL: the quick lane was failed by a transfer gate it does not claim" >&2
    ((fail += 1))
fi

# 11. The same copy WITH --source-repo stamps the originating tree hash and runs
# the transfer gate.
((tests += 1))
set +e
FG02_RC=0 STATA_BIN="$scratch/fake-stata" \
    "$copy_qa/run_all.sh" full --source-repo "$scratch/repo" \
    >"$scratch/copy-src.out" 2>"$scratch/copy-src.err"
rc=$?
set -e
if (( rc == 0 )) &&
        grep -Eq "^head_commit: $head_sha\$" "$copy_qa/run_all_status.txt" &&
        grep -Eq '^provenance:  --source-repo ' "$copy_qa/run_all_status.txt" &&
        grep -Eq '^transfer_gate: PASS ' "$copy_qa/run_all_status.txt"; then
    ((pass += 1))
else
    echo "FAIL: --source-repo did not restore provenance on a scratch copy" >&2
    ((fail += 1))
fi

# 11a. The receipts are tracked in a public repository, so they name trees
# relative to the repository, never by absolute path.  Watched fail: the
# pre-fix run_all.sh wrote $scratch/repo and $scratch/copy/finegray here.
((tests += 1))
if grep -Eq '^provenance:  --source-repo -> repo$' "$copy_qa/run_all_status.txt" &&
        grep -Eq '^run_tree:    copy/finegray \[' "$copy_qa/run_all_status.txt" &&
        grep -Eq '^source_repo: repo$' "$copy_qa/gates_transfer/PROVENANCE.txt" &&
        grep -Eq '^current_tree: copy/finegray$' "$copy_qa/gates_transfer/PROVENANCE.txt" &&
        ! grep -Fq "$scratch" "$copy_qa/run_all_status.txt" "$copy_qa/run_status_full.txt" \
            "$copy_qa/gates_transfer/PROVENANCE.txt"; then
    ((pass += 1))
else
    echo "FAIL: a committed receipt names a tree by absolute path" >&2
    ((fail += 1))
fi

# 11b. The copy-vs-source comparison must cover the QA inputs that RAN, and
# must leave a re-checkable manifest.  Until 2026-09-02 the diff excluded qa/
# wholesale, so the receipt read "matches-source-repo (qa/ excluded)" -- a
# provenance claim that said nothing about the suites the verdict rests on.
((tests += 1))
if grep -Eq '^run_tree:.*\[matches-source-repo \(tracked files incl\. qa/; [0-9]+ files\) manifest-sha256 [0-9a-f]{64}\]$' \
            "$copy_qa/run_all_status.txt" &&
        [[ -s "$copy_qa/run_all_inputs.sha256" ]] &&
        grep -q 'qa/run_all.sh$' "$copy_qa/run_all_inputs.sha256" &&
        ! grep -q 'qa/run_all_status.txt$' "$copy_qa/run_all_inputs.sha256" &&
        ! grep -q 'qa/run_status_full.txt$' "$copy_qa/run_all_inputs.sha256" &&
        ! grep -q 'qa/run_all_inputs.sha256$' "$copy_qa/run_all_inputs.sha256" &&
        [[ "$(sha256sum "$copy_qa/run_all_inputs.sha256" | cut -d' ' -f1)" == \
           "$(sed -n 's/^run_tree:.*manifest-sha256 \([0-9a-f]*\)\]$/\1/p' "$copy_qa/run_all_status.txt")" ]]; then
    ((pass += 1))
else
    echo "FAIL: provenance did not cover tracked qa/ inputs, counted its own outputs, or the manifest did not verify" >&2
    ((fail += 1))
fi

# 11c. A modified QA input in the copy must be REPORTED, not excluded.  Against
# the pre-fix wrapper this check fails: editing a qa/ file left the receipt
# saying "matches-source-repo".
((tests += 1))
printf '* tampered\n' >> "$copy_qa/gates_transfer_proof.do"
set +e
FG02_RC=0 STATA_BIN="$scratch/fake-stata" \
    "$copy_qa/run_all.sh" full --source-repo "$scratch/repo" \
    >"$scratch/copy-tamper.out" 2>"$scratch/copy-tamper.err"
set -e
if grep -Eq '^run_tree:.*\[DIFFERS-from-source-repo \([0-9]+ tracked, 0 missing, 1 modified, first: qa/gates_transfer_proof\.do\) manifest-sha256 [0-9a-f]{64}\]$' \
        "$copy_qa/run_all_status.txt"; then
    ((pass += 1))
else
    echo "FAIL: a modified qa/ input was not reported by the provenance line" >&2
    ((fail += 1))
fi

# 11d. A tracked input that is ABSENT from the copy is a different finding from
# one that was edited, and the receipt has to say which.  The old counter merged
# them into one "N files" number.
((tests += 1))
cp "$scratch/repo/finegray/qa/gates_transfer_proof.do" "$copy_qa/gates_transfer_proof.do"
mv "$scratch/copy/finegray/finegray.ado" "$scratch/ado-parked.txt"
set +e
FG02_RC=0 STATA_BIN="$scratch/fake-stata" \
    "$copy_qa/run_all.sh" full --source-repo "$scratch/repo" \
    >"$scratch/copy-missing.out" 2>"$scratch/copy-missing.err"
set -e
if grep -Eq '^run_tree:.*\[DIFFERS-from-source-repo \([0-9]+ tracked, 1 missing, 0 modified, first: finegray\.ado\) manifest-sha256 [0-9a-f]{64}\]$' \
        "$copy_qa/run_all_status.txt"; then
    ((pass += 1))
else
    echo "FAIL: a tracked input missing from the copy was not reported as missing" >&2
    ((fail += 1))
fi
mv "$scratch/ado-parked.txt" "$scratch/copy/finegray/finegray.ado"

# -----------------------------------------------------------------------------
# 12-13. The wrapper-test gate itself, with the recursion guard cleared.  A stub
# stands in for this script so nothing re-enters; what is under test is whether
# run_all.sh honours the gate's verdict.
# -----------------------------------------------------------------------------

# 12. A passing wrapper test is recorded and does not block a green verdict.
((tests += 1))
cat > "$run_qa/test_run_all_wrapper.sh" <<'EOF'
#!/usr/bin/env bash
echo "RESULT: test_run_all_wrapper tests=1 pass=1 fail=${STUB_FAIL:-0}"
exit "${STUB_RC:-0}"
EOF
chmod +x "$run_qa/test_run_all_wrapper.sh"
set +e
env -u FINEGRAY_WRAPPER_TEST_ACTIVE FG02_RC=0 STATA_BIN="$scratch/fake-stata" \
    "$run_qa/run_all.sh" full >"$scratch/wrap-pass.out" 2>"$scratch/wrap-pass.err"
rc=$?
set -e
if (( rc == 0 )) && grep -Eq '^wrapper_test: PASS$' "$run_qa/run_all_status.txt"; then
    ((pass += 1))
else
    echo "FAIL: a passing wrapper test was not recorded as a gate" >&2
    ((fail += 1))
fi

# 13. A failing wrapper test must take the whole lane red.
((tests += 1))
set +e
env -u FINEGRAY_WRAPPER_TEST_ACTIVE STUB_RC=1 STUB_FAIL=1 FG02_RC=0 \
    STATA_BIN="$scratch/fake-stata" \
    "$run_qa/run_all.sh" full >"$scratch/wrap-fail.out" 2>"$scratch/wrap-fail.err"
rc=$?
set -e
rm -f "$run_qa/test_run_all_wrapper.sh"
if (( rc == 1 )) &&
        grep -Eq '^verdict:[[:space:]]+FAIL$' "$run_qa/run_all_status.txt" &&
        grep -Eq '^wrapper_test: FAIL ' "$run_qa/run_all_status.txt"; then
    ((pass += 1))
else
    echo "FAIL: a failing wrapper test did not take the lane red" >&2
    ((fail += 1))
fi

# 14. A missing wrapper test is a fail-closed condition, like the FG-02 script.
((tests += 1))
set +e
env -u FINEGRAY_WRAPPER_TEST_ACTIVE FG02_RC=0 STATA_BIN="$scratch/fake-stata" \
    "$run_qa/run_all.sh" full >"$scratch/wrap-missing.out" 2>"$scratch/wrap-missing.err"
rc=$?
set -e
if (( rc == 1 )) &&
        grep -Eq '^wrapper_test: FAIL \(test_run_all_wrapper.sh missing\)$' \
            "$run_qa/run_all_status.txt"; then
    ((pass += 1))
else
    echo "FAIL: missing wrapper test did not fail closed" >&2
    ((fail += 1))
fi

# -----------------------------------------------------------------------------
# 15-18. Q01: the transfer is bound to the calibrated numerical engine and an
# immutable gates bundle.  The fake proof emits identical rows regardless of the
# engine, which is exactly the original defect: the four fixtures cannot see a
# nuisance-variance mutation.  The binding, not the fixtures, must refuse it.
# -----------------------------------------------------------------------------
write_gate
pin_backup="$scratch/pin.backup"
cp "$run_qa/gates_transfer_pin.txt" "$pin_backup"
engine="$scratch/repo/finegray/_finegray_mata.ado"

# 15. Baseline: the accepted pin lets an unchanged engine through.
((tests += 1))
set +e
FG02_RC=0 STATA_BIN="$scratch/fake-stata" "$run_qa/run_all.sh" full >"$scratch/q01-ok.out" 2>"$scratch/q01-ok.err"
rc=$?
set -e
if (( rc == 0 )) && grep -Eq '^transfer_gate: PASS ' "$run_qa/run_all_status.txt"; then
    ((pass += 1))
else
    echo "FAIL: an unchanged calibrated engine was refused" >&2
    ((fail += 1))
fi

# 16. Engine mutation with all four proof rows identical must be refused.
((tests += 1))
printf '* nuisance variance x1000\n' >> "$engine"
set +e
FG02_RC=0 STATA_BIN="$scratch/fake-stata" "$run_qa/run_all.sh" full >"$scratch/q01-mut.out" 2>"$scratch/q01-mut.err"
rc=$?
set -e
if (( rc == 1 )) && grep -Eq '^transfer_gate: FAIL \(missing, invalid or changed calibrated engine' "$run_qa/run_all_status.txt" &&
        grep -Eq '^verdict:[[:space:]]+FAIL$' "$run_qa/run_all_status.txt"; then
    ((pass += 1))
else
    echo "FAIL: transfer accepted an engine mutation the fixtures cannot see" >&2
    ((fail += 1))
fi

# 17. A change outside the engine (reporting/help) does not void the transfer.
((tests += 1))
git -C "$scratch/repo" checkout -q -- finegray/_finegray_mata.ado
printf '* reporting-only change\n' >> "$scratch/repo/finegray/finegray.ado"
set +e
FG02_RC=0 STATA_BIN="$scratch/fake-stata" "$run_qa/run_all.sh" full >"$scratch/q01-rep.out" 2>"$scratch/q01-rep.err"
rc=$?
set -e
git -C "$scratch/repo" checkout -q -- finegray/finegray.ado
if (( rc == 0 )) && grep -Eq '^transfer_gate: PASS ' "$run_qa/run_all_status.txt"; then
    ((pass += 1))
else
    echo "FAIL: a non-engine change voided the transfer" >&2
    ((fail += 1))
fi

# 18. Unrecorded, malformed and corrupted pins all refuse.
((tests += 1))
q01_bad=0
for variant in unrecorded badindex corrupt-bundle; do
    cp "$pin_backup" "$run_qa/gates_transfer_pin.txt"
    bundle_dir="$run_qa/receipts/$(awk '/^calibration_bundle:/ {print $2}' "$pin_backup")"
    case "$variant" in
        unrecorded)
            sed -i 's/^\(engine_sha256\|calibration_bundle\|calibration_index_sha256\):.*/\1: UNRECORDED/' "$run_qa/gates_transfer_pin.txt" ;;
        badindex)
            sed -i 's/^calibration_index_sha256:.*/calibration_index_sha256: 0000000000000000000000000000000000000000000000000000000000000000/' "$run_qa/gates_transfer_pin.txt" ;;
        corrupt-bundle)
            cp "$bundle_dir/inputs/_finegray_mata.ado" "$scratch/engine.saved"
            printf 'x' >> "$bundle_dir/inputs/_finegray_mata.ado" ;;
    esac
    set +e
    FG02_RC=0 STATA_BIN="$scratch/fake-stata" "$run_qa/run_all.sh" full >"$scratch/q01-$variant.out" 2>&1
    rc=$?
    set -e
    [[ "$variant" == corrupt-bundle ]] && cp "$scratch/engine.saved" "$bundle_dir/inputs/_finegray_mata.ado"
    if (( rc != 1 )) || ! grep -Eq '^transfer_gate: FAIL \(missing, invalid or changed' "$run_qa/run_all_status.txt"; then
        echo "FAIL: pin variant $variant was not refused" >&2
        q01_bad=1
    fi
done
cp "$pin_backup" "$run_qa/gates_transfer_pin.txt"
if (( q01_bad == 0 )); then ((pass += 1)); else ((fail += 1)); fi

# -----------------------------------------------------------------------------
# 19-22. Q03: per-run immutable evidence.
# -----------------------------------------------------------------------------
# 19. A passing full run publishes a verified bundle, pointer included, that
# archives the input manifest, the proof logs and the frozen nested fixtures.
((tests += 1))
mkdir -p "$run_qa/oracles/sub"
printf 'frozen\n' > "$run_qa/oracles/sub/blob.dta"
set +e
FG02_RC=0 STATA_BIN="$scratch/fake-stata" "$run_qa/run_all.sh" full >"$scratch/q03-full.out" 2>"$scratch/q03-full.err"
rc=$?
set -e
read -r full_id full_idx < "$run_qa/run_status_full.pointer"
full_bundle="$run_qa/receipts/$full_id"
if (( rc == 0 )) && ( source "$run_qa/_finegray_receipt.sh" && fg_receipt_verify "$run_qa" "$run_qa/run_status_full.pointer" ) &&
        [[ -s "$full_bundle/inputs.before.sha256" ]] && cmp -s "$full_bundle/inputs.before.sha256" "$full_bundle/inputs.after.sha256" &&
        [[ -s "$full_bundle/gates_transfer/gt4_GATED.log" ]] &&
        [[ -f "$full_bundle/inputs/qa/oracles/sub/blob.dta" ]] &&
        grep -q 'qa/oracles/sub/blob.dta$' "$full_bundle/inputs.before.sha256"; then
    ((pass += 1))
else
    echo "FAIL: full run did not publish a verified bundle with manifest, proof and nested fixtures" >&2
    ((fail += 1))
fi

# 20. A later lane must not overwrite the earlier bundle or its pointer target.
((tests += 1))
before_sum="$(sha256sum "$full_bundle/SHA256SUMS" | cut -d' ' -f1)"
set +e
FG02_RC=0 STATA_BIN="$scratch/fake-stata" "$run_qa/run_all.sh" quick >"$scratch/q03-quick.out" 2>&1
rc=$?
set -e
if (( rc == 0 )) && [[ -d "$full_bundle" ]] && [[ "$(sha256sum "$full_bundle/SHA256SUMS" | cut -d' ' -f1)" == "$before_sum" ]] &&
        [[ "$before_sum" == "$full_idx" ]] &&
        ( source "$run_qa/_finegray_receipt.sh" && fg_receipt_verify "$run_qa" "$run_qa/run_status_full.pointer" ) &&
        [[ -s "$run_qa/run_status_quick.pointer" ]]; then
    ((pass += 1))
else
    echo "FAIL: a later lane clobbered the earlier immutable bundle" >&2
    ((fail += 1))
fi

# 21. Tampering one archived byte is detected by the verifier.
((tests += 1))
cp "$full_bundle/run_all.log" "$scratch/runlog.saved"
printf 'tamper\n' >> "$full_bundle/run_all.log"
if ! ( source "$run_qa/_finegray_receipt.sh" && fg_receipt_verify "$run_qa" "$run_qa/run_status_full.pointer" ) 2>/dev/null; then
    ((pass += 1))
else
    echo "FAIL: verifier accepted a tampered bundle" >&2
    ((fail += 1))
fi
cp "$scratch/runlog.saved" "$full_bundle/run_all.log"

# 22. An input edited while the lane runs cannot leave a PASS receipt.
((tests += 1))
cat > "$scratch/fake-stata-edit" <<EOF
#!/usr/bin/env bash
if [[ "\${*: -1}" == "quick" ]]; then printf '* edited mid-run\n' >> "$run_qa/oracles/sub/blob.dta"; fi
exec "$scratch/fake-stata" "\$@"
EOF
chmod +x "$scratch/fake-stata-edit"
set +e
FG02_RC=0 STATA_BIN="$scratch/fake-stata-edit" "$run_qa/run_all.sh" quick >"$scratch/q03-edit.out" 2>&1
rc=$?
set -e
if (( rc == 1 )) && grep -Eq '^verdict:[[:space:]]+FAIL$' "$run_qa/run_all_status.txt" &&
        grep -q '^bundle: NOT-PUBLISHED' "$run_qa/run_all_status.txt"; then
    ((pass += 1))
else
    echo "FAIL: an input edited during the run still produced a PASS/verified receipt" >&2
    ((fail += 1))
fi

# -----------------------------------------------------------------------------
# 23-24. The audit runner-integrity gate (test_finegray_audit_2026_10_05_qa.sh)
# has its own status line; a failing or missing suite takes the lane red without
# being mistaken for the wrapper test's verdict.
# -----------------------------------------------------------------------------
cat > "$run_qa/test_run_all_wrapper.sh" <<'EOF2'
#!/usr/bin/env bash
echo "RESULT: test_run_all_wrapper tests=1 pass=1 fail=0"
EOF2
chmod +x "$run_qa/test_run_all_wrapper.sh"

# 23. A failing audit suite takes the lane red.
((tests += 1))
set +e
env -u FINEGRAY_WRAPPER_TEST_ACTIVE AUDIT_STUB_RC=1 AUDIT_STUB_FAIL=1 FG02_RC=0 \
    STATA_BIN="$scratch/fake-stata" \
    "$run_qa/run_all.sh" full >"$scratch/audit-fail.out" 2>"$scratch/audit-fail.err"
rc=$?
set -e
if (( rc == 1 )) &&
        grep -Eq '^verdict:[[:space:]]+FAIL$' "$run_qa/run_all_status.txt" &&
        grep -Eq '^audit_qa_test: FAIL ' "$run_qa/run_all_status.txt" &&
        grep -Eq '^wrapper_test: PASS$' "$run_qa/run_all_status.txt"; then
    ((pass += 1))
else
    echo "FAIL: a failing audit QA suite did not take the lane red" >&2
    ((fail += 1))
fi

# 24. A missing audit suite fails closed.
((tests += 1))
mv "$run_qa/test_finegray_audit_2026_10_05_qa.sh" "$scratch/audit-parked.sh"
set +e
env -u FINEGRAY_WRAPPER_TEST_ACTIVE FG02_RC=0 STATA_BIN="$scratch/fake-stata" \
    "$run_qa/run_all.sh" full >"$scratch/audit-missing.out" 2>"$scratch/audit-missing.err"
rc=$?
set -e
mv "$scratch/audit-parked.sh" "$run_qa/test_finegray_audit_2026_10_05_qa.sh"
rm -f "$run_qa/test_run_all_wrapper.sh"
if (( rc == 1 )) &&
        grep -Eq '^audit_qa_test: FAIL \(test_finegray_audit_2026_10_05_qa.sh missing\)$' \
            "$run_qa/run_all_status.txt"; then
    ((pass += 1))
else
    echo "FAIL: missing audit QA suite did not fail closed" >&2
    ((fail += 1))
fi

echo "RESULT: test_run_all_wrapper tests=$tests pass=$pass fail=$fail"
(( fail == 0 ))
