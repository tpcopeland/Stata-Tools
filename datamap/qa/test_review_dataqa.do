*! test_review_dataqa.do  2026/12/15
*! Regression tests for ledger comparisons, merges, and protected writes
*! Author: Timothy P Copeland, Karolinska Institutet
version 16.0
clear all
capture log close _all
log using "test_review_dataqa.log", text replace
local pkg_dir = substr("`c(pwd)'", 1, strlen("`c(pwd)'") - 3)
do _datamap_qa_install.do "`2'"
do _qa_state.do

// Build a pristine pair of runs once. Each case mutates a private copy.
quietly dataqa set clear
quietly set obs 10
generate double id = _n
tempfile template
foreach run in base now {
    quietly dataqa set ledger("`template'") run(`run') maskrare mincell(5)
    quietly dataprobe, gatesonly isid(id) name(cohort)
}

local tests 0
local pass 0
local fail 0
foreach route in empty compare_globals compare_error zero_base missing_tol ///
    markdown badmask badworker badseq merge_marker merge_seq flow_schema ///
    badreset badshardstatus markdown_base export_shard merge_byte baddefault ///
    badpath markpath flowoutput flowids badflowthreshold badmasklow ///
    seq_report savepath mergepath flowpath readpath flow_missing output_flow ///
    tabkeys tabcompare caller_report caller_export caller_flow caller_merge ///
    group_rerun group_outer group_mixed {
    local ++tests
    capture noisily {
        quietly dataqa set clear
        clear
        quietly set obs 10
        generate double id = _n
        tempfile ledger release
        copy "`template'" "`ledger'"
        quietly dataqa set ledger("`ledger'") run(now) maskrare mincell(5)
        if inlist("`route'", "group_rerun", "group_outer", "group_mixed") {
            generate byte g = (id == 1)
            generate double x = g
            generate byte h = g
            if "`route'" == "group_outer" quietly replace g = (id <= 5)
            if "`route'" == "group_mixed" {
                quietly dataqa set ledger("`release'") run(first)
                quietly dataprobe, gatesonly by(g) isid(id) name(ds)
            }
            quietly dataqa set ledger("`release'") run(fixed) collect
            local inner = cond("`route'" == "group_outer", "h", "g")
            local outer = cond("`route'" == "group_outer", "by(g)", "")
            local gate "groupstat(mean x, by(`inner') band(0 .2)) maskrare name(ds)"
            dataprobe, gatesonly `gate' `outer'
            assert r(n_violations) == 1
            if "`route'" == "group_mixed" {
                // Both baseline isid() groups are absent. An unrelated
                // masked groupstat level is not a change of by() format.
                dataqa compare, baseline(first)
                assert r(compared) == 1 & r(n_flags) == 2
            }
            else {
                quietly replace x = 0
                quietly dataprobe, gatesonly `gate'
                // groupstat ignores the call's outer by(). Its own
                // grouping is already part of the gate expectation.
                dataqa assert
                assert r(n_failed) == 0 & r(n_superseded) == 2
                quietly dataqa report
                assert r(n_failed) == 0
            }
        }
        if inlist("`route'", "tabkeys", "tabcompare") {
            // Different (dataset, family, label, variable) tuples that
            // become identical when concatenated with unescaped tabs.
            local t = char(9)
            local ds = "A`t'rule`t'rule`t'B`t'B"
            local label = "rule`t'B`t'B"
            quietly dataqa set ledger("`release'") run(first) collect
            * a collect-mode failing gate prints its violation even under quietly
            capture dataprobe, gatesonly name("`ds'") rule("B": id == 1)
            if _rc exit _rc
            assert r(n_violations) == 1
            quietly replace id = 1
            if "`route'" == "tabcompare" quietly dataqa set ledger("`release'") run(second)
            quietly dataprobe, gatesonly name(A) rule("`label'": id == 1)
            assert r(n_passed) == 1
            if "`route'" == "tabkeys" {
                capture dataqa assert
                assert _rc == 9 & r(n_failed) == 1 & r(n_superseded) == 0
                quietly dataqa report
                assert r(N) == 2 & r(n_failed) == 1 & r(n_datasets) == 2
                // A genuine rerun of the original gate must still supersede it.
                quietly dataprobe, gatesonly name("`ds'") rule("B": id == 1)
                dataqa assert
                assert r(N) == 2 & r(n_superseded) == 1
            }
            else {
                dataqa compare, baseline(first)
                assert r(compared) == 1 & r(n_flags) == 1
            }
        }
        if inlist("`route'", "caller_report", "caller_export", "caller_flow", "caller_merge") {
            tempfile dir
            mkdir "`dir'"
            mkdir "`dir'/sub"
            local leaf = cond("`route'" == "caller_flow", "caller.csv", "caller.dta")
            local source "`dir'/`leaf'"
            local alias "`dir'/./sub/../`leaf'"
            if "`route'" == "caller_merge" {
                copy "`ledger'" "`source'"
                quietly dataqa set ledger("`source'") run(now) worker(A)
                local shard "`r(shard)'"
                quietly dataprobe, gatesonly isid(id) name(cohort)
                quietly dataqa set clear
                use "`source'", clear
            }
            else {
                if "`route'" == "caller_flow" {
                    quietly dataqa flow step all, id(id)
                    local flowfile "`r(flowfile)'"
                }
                quietly save "`source'"
            }
            quietly checksum "`source'"
            local before = r(checksum)
            qa_state_snapshot, tag(`route')
            if "`route'" == "caller_report" local cmd report, markdown("`alias'") replace
            if "`route'" == "caller_export" local cmd export, saving("`alias'") replace
            if "`route'" == "caller_flow" local cmd flow report, export("`alias'") replace
            if "`route'" == "caller_merge" local cmd merge, into("`alias'") replace
            capture dataqa `cmd'
            local rejected = _rc
            qa_state_compare, tag(`route')
            quietly checksum "`source'"
            local unchanged = (r(checksum) == `before')
            if "`route'" == "caller_merge" erase "`shard'"
            if "`route'" == "caller_flow" erase "`flowfile'"
            erase "`source'"
            rmdir "`dir'/sub"
            rmdir "`dir'"
            assert `unchanged' & `rejected' == 602
        }
        if "`route'" == "empty" {
            qa_state_snapshot, tag(emptycurrent)
            dataqa compare, run(absent) baseline(base)
            assert r(compared) == 1 & r(n_flags) == 1
            qa_state_compare, tag(emptycurrent)
        }
        if inlist("`route'", "compare_globals", "compare_error") {
            mata: _dq_A = 17; _dq_b = 21; _dq_l = 33; _dq_r = 45; _dq_i = 57
            if "`route'" == "compare_globals" {
                dataqa compare, baseline(base)
                assert r(n_flags) == 0
            }
            else {
                capture dataqa compare, badoption
                assert _rc == 198
            }
            mata: assert((_dq_A, _dq_b, _dq_l, _dq_r, _dq_i) == (17, 21, 33, 45, 57))
            mata: mata drop _dq_A _dq_b _dq_l _dq_r _dq_i
        }
        if "`route'" == "zero_base" {
            use "`ledger'", clear
            quietly replace family = "stat"
            quietly replace observed_num = cond(run == "base", 0, 0.01)
            quietly save "`ledger'", replace
            dataqa compare, baseline(base)
            assert r(n_flags) == 1
        }
        if "`route'" == "missing_tol" {
            capture noisily dataqa compare, baseline(base) ntol(.)
            assert _rc == 198
            capture noisily dataqa compare, baseline(base) stattol(.a)
            assert _rc == 198
        }
        if "`route'" == "markdown" {
            quietly checksum "`ledger'"
            local before = r(checksum)
            qa_state_snapshot, tag(markdown)
            capture dataqa report, markdown("`ledger'") replace
            assert _rc == 602
            qa_state_compare, tag(markdown)
            quietly checksum "`ledger'"
            assert r(checksum) == `before'
        }
        if "`route'" == "badmask" {
            use "`ledger'", clear
            quietly replace mincell = . if run == "now"
            quietly save "`ledger'", replace
            capture noisily dataqa export, saving("`release'")
            assert _rc == 459
            confirm new file "`release'"
        }
        if inlist("`route'", "badworker", "badseq", "seq_report") {
            use "`ledger'", clear
            quietly replace run = "now"
            quietly replace status = "fail" in 1
            quietly replace seq = 2 in 2
            if "`route'" == "badworker" generate double worker = _n
            else quietly replace seq = . in 2
            quietly save "`ledger'", replace
            if "`route'" == "seq_report" {
                quietly dataqa report
                assert r(N) == 2 & r(n_failed) == 1 & r(n_superseded) == 0
            }
            else {
                capture noisily dataqa assert
                assert _rc == 610
            }
        }
        if inlist("`route'", "merge_marker", "merge_seq", "merge_byte", "badshardstatus") {
            quietly dataqa set ledger("`ledger'") run(now) worker(A)
            local shard "`r(shard)'"
            quietly dataprobe, gatesonly isid(id) name(cohort)
            quietly dataqa set clear
            if "`route'" == "merge_marker" {
                use "`ledger'", clear
                generate double _dqm_new = 71
                quietly save "`ledger'", replace
                clear
                dataqa merge, into("`ledger'")
                assert r(N) == 3 & r(n_added) == 1
                use "`ledger'", clear
                assert _dqm_new == 71 & seq == 1 in 1/2
                assert missing(_dqm_new) & seq == 2 & worker == "A" in 3
            }
            else if "`route'" == "merge_byte" {
                use "`shard'", clear
                recast byte seq
                quietly save "`shard'", replace
                use "`ledger'", clear
                quietly replace seq = 100 if run == "now"
                recast byte seq
                quietly save "`ledger'", replace
                clear
                dataqa merge, into("`ledger'")
                use "`ledger'", clear
                assert seq == 101 & worker == "A" in 3
            }
            else {
                use "`shard'", clear
                if "`route'" == "merge_seq" quietly replace seq = .
                else quietly replace status = "bogus"
                quietly save "`shard'", replace
                quietly checksum "`ledger'"
                local before = r(checksum)
                capture noisily dataqa merge, into("`ledger'")
                assert _rc == 610
                quietly checksum "`ledger'"
                assert r(checksum) == `before'
            }
            erase "`shard'"
        }
        if "`route'" == "badreset" {
            use "`ledger'", clear
            quietly tostring seq, replace
            quietly save "`ledger'", replace
            quietly checksum "`ledger'"
            local before = r(checksum)
            capture noisily dataqa set ledger("`ledger'") run(now) replace
            assert _rc == 610
            quietly checksum "`ledger'"
            assert r(checksum) == `before'
        }
        if "`route'" == "baddefault" {
            local before : copy global DATAMAP_DQ
            capture noisily dataqa set mincell(-999999999)
            assert _rc == 198
            assert `"$DATAMAP_DQ"' == `"`before'"'
        }
        if "`route'" == "markdown_base" {
            copy "`ledger'" "`release'"
            quietly dataqa set ledger("`ledger'") run(now) baseline(base) baseledger("`release'")
            quietly checksum "`release'"
            local before = r(checksum)
            capture dataqa report, markdown("`release'") replace
            assert _rc == 602
            quietly checksum "`release'"
            assert r(checksum) == `before'
        }
        if "`route'" == "export_shard" {
            quietly dataqa set ledger("`ledger'") run(now) worker(B)
            local shard "`r(shard)'"
            quietly dataprobe, gatesonly isid(id) name(workerdata)
            quietly checksum "`shard'"
            local before = r(checksum)
            capture noisily dataqa export using "`ledger'", saving("`shard'") replace
            assert _rc == 602
            quietly checksum "`shard'"
            assert r(checksum) == `before'
            erase "`shard'"
        }
        if inlist("`route'", "badpath", "markpath", "savepath", "mergepath", "flowpath", "readpath") {
            local before : copy global DATAMAP_DQ
            mata: st_local("alias", st_local("ledger") + char(96) + "unused" + char(39))
            quietly checksum "`ledger'"
            local sum = r(checksum)
            if "`route'" == "badpath" {
                capture noisily dataqa set ledger(`"`macval(alias)'"') run(now) replace
                local rc = _rc
            }
            else if "`route'" == "savepath" {
                capture noisily dataqa export, saving(`"`macval(alias)'"') replace
                local rc = _rc
            }
            else if "`route'" == "mergepath" {
                capture noisily dataqa merge, into(`"`macval(alias)'"')
                local rc = _rc
            }
            else if "`route'" == "flowpath" {
                capture noisily dataqa flow step all, ledger(`"`macval(alias)'"')
                local rc = _rc
            }
            else if "`route'" == "readpath" {
                capture noisily dataqa assert using `"`macval(alias)'"', run(now)
                local rc = _rc
            }
            else {
                capture dataqa report, markdown(`"`macval(alias)'"') replace
                local rc = _rc
            }
            assert `rc' == 198
            assert `"$DATAMAP_DQ"' == `"`before'"'
            quietly checksum "`ledger'"
            assert r(checksum) == `sum'
        }
        if "`route'" == "badmasklow" {
            use "`ledger'", clear
            quietly replace mincell = 3 if run == "now"
            quietly save "`ledger'", replace
            capture noisily dataqa export, saving("`release'") threshold(2)
            assert _rc == 459
            confirm new file "`release'"
        }
        if "`route'" == "flowoutput" {
            local target "`release'.csv"
            copy "`ledger'" "`target'"
            quietly dataqa set ledger("`target'") run(now)
            quietly dataqa flow step all, id(id)
            local flowfile "`r(flowfile)'"
            quietly checksum "`target'"
            local before = r(checksum)
            capture noisily dataqa flow report, export("`target'") replace
            assert _rc == 602
            quietly checksum "`target'"
            assert r(checksum) == `before'
            erase "`target'"
            erase "`flowfile'"
        }
        if "`route'" == "output_flow" {
            quietly dataqa flow step all, id(id)
            local flowfile "`r(flowfile)'"
            quietly checksum "`flowfile'"
            local before = r(checksum)
            capture noisily dataqa export, saving("`flowfile'") replace
            assert _rc == 602
            quietly checksum "`flowfile'"
            assert r(checksum) == `before'
            erase "`flowfile'"
        }
        if inlist("`route'", "flowids", "badflowthreshold", "flow_missing") {
            quietly dataqa flow step all, id(id)
            local flowfile "`r(flowfile)'"
            quietly checksum "`ledger'"
            local before = r(checksum)
            if "`route'" != "badflowthreshold" {
                use "`flowfile'", clear
                quietly replace n_ids = cond("`route'" == "flowids", 11, .)
                quietly save "`flowfile'", replace
                capture noisily dataqa flow report
                assert _rc == 610
            }
            else {
                capture noisily dataqa flow report, mincell(-999999999)
                assert _rc == 198
            }
            quietly checksum "`ledger'"
            assert r(checksum) == `before'
            erase "`flowfile'"
        }
        if "`route'" == "flow_schema" {
            quietly dataqa flow step all, id(id)
            local flowfile "`r(flowfile)'"
            use "`flowfile'", clear
            quietly tostring n_rows, replace
            quietly save "`flowfile'", replace
            quietly checksum "`ledger'"
            local before = r(checksum)
            capture noisily dataqa set ledger("`ledger'") run(now) replace
            assert _rc == 610
            quietly checksum "`ledger'"
            assert r(checksum) == `before'
            use "`flowfile'", clear
            assert _N == 1 & run == "now" & n_rows == "10"
            erase "`flowfile'"
        }
    }
    local rc = _rc
    if `rc' {
        local ++fail
        display as error "FAIL `route' rc=" `rc'
    }
    else {
        local ++pass
        display as result "PASS `route'"
    }
}
quietly dataqa set clear
local qa_result "RESULT: test_review_dataqa tests=`tests' pass=`pass' fail=`fail'"
include _qa_result.do
log close
if `fail' exit 1
