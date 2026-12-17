*! test_review_runs.do  2026/12/16
*! Regression tests for ledger reruns, worker calls, flow storage and release copies
*! Author: Timothy P Copeland, Karolinska Institutet
version 16.0
clear all
capture log close _all
log using "test_review_runs.log", text replace
do _datamap_qa_install.do "`2'"
do _qa_state.do

local tests 0
local pass 0
local fail 0
local aliases ""
if c(os) != "Windows" local aliases directory_link
foreach route in rerun compressed order shortened missingcols wrongworker badseq delimiters ///
    extra_assert extra_report extra_compare extra_export ///
    scope_count unknown_mask low_count `aliases' {
    local ++tests
    local shard ""
    local ff ""
    capture noisily {
        quietly dataqa set clear
        clear
        quietly set obs 10
        generate double id = _n
        tempfile ledger release source
        quietly dataqa set ledger("`ledger'") run(now) collect maskrare mincell(5)

        if "`route'" == "rerun" {
            * Fixing and reloading the file supersedes its original failure.
            * A later subset must preserve just the latest full-data call.
            quietly replace id = 1 in 2
            quietly save "`source'"
            use "`source'", clear
            quietly dataprobe, gatesonly isid(id)
            assert r(n_violations) == 1
            quietly replace id = _n
            quietly save "`source'", replace
            use "`source'", clear
            quietly dataprobe, gatesonly isid(id)
            dataqa assert
            assert r(N) == 1 & r(n_superseded) == 1
            quietly drop in 1
            quietly dataprobe, gatesonly isid(id)
            qa_state_snapshot, tag(rerun)
            dataqa assert
            assert r(N) == 2 & r(n_failed) == 0 & r(n_superseded) == 1
            qa_state_compare, tag(rerun)
            quietly dataqa report
            assert r(N) == 2 & r(n_failed) == 0 & r(n_superseded) == 1
            dataqa export, saving("`release'")
            use "`release'", clear
            assert _N == 2 & seq == _n + 1 & status == "pass"
        }
        if "`route'" == "compressed" {
            * A shorter previous run label must not capture the next run.
            quietly dataqa flow step all, run(A) label(old)
            local ff "`r(flowfile)'"
            preserve
            use "`ff'", clear
            quietly compress
            quietly save "`ff'", replace
            restore
            dataqa flow step first, run(Actual) label(long step name)
            assert r(step) == 1 & "`r(run)'" == "Actual"
            use "`ff'", clear
            list run label name step, clean
            assert _N == 2 & step == 1 & n_rows == 10
            assert run == "A" & label == "old" in 1
            assert run == "Actual" & label == "long step name" in 2
            dataqa flow report, run(Actual)
            assert r(n_steps) == 1 & "`r(steps)'" == "first"
        }
        if inlist("`route'", "order", "shortened", "missingcols", "wrongworker", "badseq", "delimiters") {
            * Another worker's calls offset seq in the merged ledger.
            quietly dataqa set ledger("`ledger'") run(now) worker(A) maskrare
            local prior "`r(shard)'"
            quietly dataprobe, gatesonly isid(id) name(users)
            quietly dataqa set ledger("`ledger'") run(now) worker(B) maskrare collect
            local shard "`r(shard)'"
            quietly replace id = 1 in 2
            quietly dataprobe, gatesonly isid(id) notmissing(id) name(users)
            assert r(n_violations) == 1
            quietly replace id = _n
            quietly dataprobe, gatesonly isid(id) notmissing(id) name(users)
            if "`route'" == "delimiters" {
                use "`shard'", clear
                quietly replace label = "v" + char(31) + "sx"
                quietly replace variable = "y"
                quietly save "`shard'", replace
                clear
            }
            quietly dataqa set ledger("`ledger'") run(now)
            dataqa merge, into("`ledger'")
            assert r(n_shards) == 2 & r(n_added) == 5
            dataqa assert
            assert r(n_unmerged) == 0 & r(n_superseded) == 2 & r(N) == 3
            use "`shard'", clear
            if "`route'" == "order" {
                * Same rows but opposite call order. The worker now fails.
                quietly replace seq = 3 - seq
                sort seq
            }
            if "`route'" == "delimiters" {
                * Identical if separated by a bare char(31) and a type tag.
                quietly replace label = "v"
                quietly replace variable = "x" + char(31) + "sy"
            }
            if "`route'" == "shortened" quietly keep if seq == 1
            if "`route'" == "missingcols" keep run worker
            if "`route'" == "badseq" quietly replace seq = .
            quietly save "`shard'", replace
            if "`route'" == "wrongworker" {
                * A copy under another id cannot count as a merged shard.
                local copy = subinstr("`shard'", ".shard-B.", ".shard-C.", .)
                copy "`shard'" "`copy'"
                erase "`shard'"
                local shard "`copy'"
            }
            erase "`prior'"
            if inlist("`route'", "order", "shortened") {
                capture dataqa assert using "`shard'"
                assert _rc == 9 & r(n_failed) == 1
            }
            qa_state_snapshot, tag(`route')
            capture dataqa assert
            local rejected = _rc
            local unmerged = r(n_unmerged)
            qa_state_compare, tag(`route')
            assert `rejected' == 9 & `unmerged' == 1
            * the unmerged-shard WARNING prints even under quietly
            capture dataqa report
            if _rc exit _rc
            assert r(n_unmerged) == 1
            capture noisily dataqa export, saving("`release'")
            assert _rc == 459
            confirm new file "`release'"
            if inlist("`route'", "order", "shortened") {
                clear
                dataqa merge, into("`ledger'") replace
                assert r(n_replaced) == 4 & r(n_added) == cond("`route'" == "order", 4, 2)
                capture dataqa assert
                assert _rc == 9 & r(n_failed) == 1 & r(n_unmerged) == 0
            }
        }
        if substr("`route'", 1, 6) == "extra_" {
            quietly dataprobe, gatesonly isid(id) name(users)
            use "`ledger'", clear
            local extra = cond("`route'" == "extra_assert", "_bad", ///
                cond("`route'" == "extra_report", "_ds", ///
                cond("`route'" == "extra_compare", "_key", "private_note")))
            generate str20 `extra' = "private text"
            quietly save "`ledger'", replace
            quietly checksum "`ledger'"
            local before = r(checksum)
            if "`route'" == "extra_assert" {
                dataqa assert
                assert r(N) == 1 & r(n_failed) == 0
            }
            if "`route'" == "extra_report" {
                quietly dataqa report
                assert r(N) == 1 & r(n_datasets) == 1
            }
            if "`route'" == "extra_compare" {
                dataqa compare, baseline(now)
                assert r(compared) == 1 & r(n_flags) == 0
            }
            if "`route'" == "extra_export" {
                dataqa export, saving("`release'")
                use "`release'", clear
                assert _N == 1 & status == "pass" & dataset == "users"
                confirm new variable private_note
            }
            quietly checksum "`ledger'"
            assert r(checksum) == `before'
        }
        if inlist("`route'", "scope_count", "unknown_mask", "low_count") {
            * Damaged masking records cannot make a release safe.
            quietly dataprobe, gatesonly isid(id) name(users)
            use "`ledger'", clear
            assert _N == 1 & masked == 1 & mincell == 5
            if "`route'" == "scope_count" quietly replace n_scope = 2
            if "`route'" == "unknown_mask" {
                quietly replace obs_masked = .
                quietly replace observed_num = 2
            }
            if "`route'" == "low_count" quietly replace minshown = 4
            quietly save "`ledger'", replace
            copy "`ledger'" "`release'"
            quietly checksum "`release'"
            local before = r(checksum)
            local opt = cond("`route'" == "low_count", "threshold(2)", "")
            capture noisily dataqa export, saving("`release'") replace `opt'
            assert _rc == 459
            quietly checksum "`release'"
            assert r(checksum) == `before'
        }
        if "`route'" == "directory_link" {
            tempfile dir
            mkdir "`dir'"
            mkdir "`dir'/real"
            shell ln -s "`dir'/real" "`dir'/alias"
            local target "`dir'/real/ledger.dta"
            local alias "`dir'/alias/ledger.dta"
            quietly dataqa set ledger("`target'") run(now) maskrare
            quietly dataprobe, gatesonly isid(id) name(users)
            confirm file "`alias'"
            quietly checksum "`target'"
            local before = r(checksum)
            local cwd "`c(pwd)'"
            capture dataqa report, markdown("`alias'") replace
            local rejected = _rc
            quietly checksum "`target'"
            local intact = (r(checksum) == `before')
            erase "`target'"
            shell unlink "`dir'/alias"
            rmdir "`dir'/real"
            rmdir "`dir'"
            assert "`c(pwd)'" == "`cwd'" & `intact' & `rejected' == 602
        }
    }
    local rc = _rc
    if "`shard'" != "" capture erase "`shard'"
    if "`ff'" != "" capture erase "`ff'"
    if `rc' {
        local ++fail
        display as error "FAIL `route' rc=" `rc'
    }
    else {
        local ++pass
        display as result "PASS `route'"
    }
}
**# A lower release threshold cannot reveal a dataset size in its signature
local ++tests
capture noisily {
    clear
    quietly dataqa set clear
    tempfile working release
    dataqa set ledger("`working'") run(mixed) mincell(10) maskrare signature
    foreach n in 7 10 {
        quietly set obs `n'
        quietly generate long id = _n
        dataprobe, gatesonly isid(id) name(sample`n')
        drop id
    }
    dataqa export, saving("`release'")
    local dropped = r(n_sig_dropped)
    use "`release'", clear
    sort seq
    list n_scope signature mincell, clean
    assert _N == 2 & mincell == 10 & status == "pass"
    assert missing(n_scope[1]) & signature[1] == ""
    assert n_scope[2] == 10 & strpos(signature[2], "10:") == 1
    assert `dropped' == 1
    use "`working'", clear
    assert strpos(signature[1], "7:") == 1
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: signature threshold (rc=`rc')"
}
else {
    local ++pass
    display as result "PASS: signature threshold"
}
quietly dataqa set clear
local qa_result "RESULT: test_review_runs tests=`tests' pass=`pass' fail=`fail'"
include _qa_result.do
log close
if `fail' exit 1
