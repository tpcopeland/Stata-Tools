*! test_profile_lifecycle.do  2026/12/15
*! Replace three profile outputs on a second sample, then restore the first
*! Author: Timothy P Copeland, Karolinska Institutet
version 16.0
clear all
do _datamap_qa_install.do "`2'"
do _qa_lifecycle.do
do _qa_parity.do
do _qa_md.do

* Fits are only sample selectors. Both samples have 12 rows, with different
* means and missing counts. A stale snapshot would pass a size check alone.
capture program drop _dm_other
program define _dm_other
    version 16.0
    quietly regress y id if id > 12
    _dm_sample `0'
end

tempfile md base
local meta "`base'.dta"
quietly set obs 24
generate double id = _n
generate double y = mod(id, 7)
generate double z = cond(id <= 2 | id >= 20, .a, id)

capture program drop _dm_sample
program define _dm_sample, rclass
    version 16.0
    args md meta
    preserve
    quietly keep if e(sample)
    local first = id[1] == 1
    local mean = cond(`first', 6.5, 18.5)
    local miss = cond(`first', 2, 5)
    assert _N == 12
    datamap id z, output("`md'") saving("`meta'", replace) mincell(0) continuous(id)
    assert r(nobs) == 12 & r(nvars) == c(k)
    qa_md_contains using "`md'", needle("Observations: 12")
    assert r(n) == 1
    local cell = cond(`first', "2 (16.7%): .a 2", "5 (41.7%): .a 5")
    qa_md_rows using "`md'", var(z) miss("`cell'")
    assert r(n) == 1
    dataprobe id z, gatesonly snapshot(dm_snap, replace) continuous(id)
    qa_surface_parity, expect(12) result(r(N)) frame(dm_snap N 1)
    frame dm_snap: assert _N == 2 & variable[1] == "id" & variable[2] == "z"
    frame dm_snap: assert mean[1] == `mean' & missing[2] == `miss'
    datamvp id z, save(dm_patterns) notable
    assert r(N_incomplete) == `miss'
    frame dm_patterns: assert _N == 2 & freq == cond(nmiss, `miss', 12 - `miss')
    quietly use "`meta'", clear
    assert _N == 2 & variable[1] == "id" & variable[2] == "z"
    assert mean[1] == `mean' & missing[2] == `miss'
    return scalar mean = mean[1]
    return scalar nmiss = missing[2]
end

capture noisily {
    qa_lifecycle, fita(regress y id if id <= 12) ///
        fitb(_dm_other "`md'" "`meta'") post(_dm_sample "`md'" "`meta'")
    assert e(sample) == (id <= 12)
    frame dm_snap: assert mean[1] == 6.5 & missing[2] == 2
}
local rc = _rc
capture frame drop dm_snap
capture frame drop dm_patterns
capture erase "`meta'"
if `rc' display as error "FAIL: restored sample and overwritten profiles (rc=`rc')"
local fail = `rc' != 0

* Verify the installed subcommands and the dispatcher agree. Appending a
* flow gate must leave the original cohort gate in the same run.
tempfile ledger release
capture noisily {
    * Load the installed copies explicitly so their private programs
    * can be exercised beside the public dispatchers.
    discard
    foreach ado in dataqa _dataqa_flow {
        quietly findfile `ado'.ado
        quietly run "`r(fn)'"
    }
    quietly dataqa set clear
    quietly _dataqa_set ledger("`ledger'") run(now) maskrare mincell(5)
    quietly dataprobe, gatesonly isid(id) name(cohort)
    quietly _dataqa_report
    assert r(N) == 1 & r(n_failed) == 0
    quietly dataqa report
    assert r(N) == 1 & r(n_failed) == 0
    quietly _dataqa_compare, baseline(now)
    assert r(compared) == 1 & r(n_flags) == 0
    quietly dataqa flow step first, id(id)
    local flowfile "`r(flowfile)'"
    assert r(step) == 1
    quietly keep if id <= 12
    quietly _dataqa_flow_step second, id(id)
    assert r(step) == 2
    quietly _dataqa_flow_report
    assert r(n_steps) == 2 & "`r(status)'" == "pass"
    quietly _dataqa_assert
    assert r(N) == 2 & r(n_failed) == 0
    quietly dataqa assert
    assert r(N) == 2 & r(n_failed) == 0
    quietly _dataqa_export, saving("`release'")
    assert r(N) == 2
    quietly _dataqa_flow_clear
    assert r(n_cleared) == 2
    quietly use "`release'", clear
    assert _N == 2 & run == "now" & status == "pass"
    assert inlist(family, "isid", "flow")
    isid family
}
local rc = _rc
if `rc' {
    display as error "FAIL: dataqa ledger and flow lifecycle (rc=`rc')"
    local ++fail
}
capture erase "`flowfile'"
quietly dataqa set clear
* Check all config keys returned through dynamic macro names, then load
* another file with every switch off. No value should carry over.
tempfile cfg
tempname handle
capture noisily {
    local keys output outdir suffix title subtitle version author date notes changelog ///
        columns exclude continuous categorical dateformat format detect panelid ///
        survivalvars missing show maxcat maxfreq mincell rare uniqcap outliers samples
    local switches datesafe nostats nofreq nolabels compact autodetect maskrare ///
        nomissing patterns gatesonly onlyflagged
    file open `handle' using "`cfg'", write text
    foreach k of local keys {
        file write `handle' "`k' = value_`k'" _n
    }
    foreach k of local switches {
        file write `handle' "`k' = yes" _n
    }
    file close `handle'
    _datamap_load_config, config("`cfg'")
    foreach k of local keys {
        assert "`r(`k')'" == "value_`k'"
    }
    foreach k of local switches {
        assert "`r(`k')'" == "`k'"
    }
    file open `handle' using "`cfg'", write text replace
    foreach k of local switches {
        file write `handle' "`k' = no" _n
    }
    file close `handle'
    _datamap_load_config, config("`cfg'")
    foreach k in `keys' `switches' {
        assert "`r(`k')'" == ""
    }
}
local rc = _rc
capture file close `handle'
if `rc' {
    display as error "FAIL: dynamic config keys or stale options (rc=`rc')"
    local ++fail
}
local qa_result "RESULT: test_profile_lifecycle tests=3 pass=`=3-`fail'' fail=`fail'"
include _qa_result.do
if `fail' exit 1
