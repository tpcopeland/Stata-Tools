*! test_review_dictionary.do  2026/12/16
*! Dictionary disclosure and protection of source files across path aliases
*! Author: Timothy P Copeland, Karolinska Institutet
version 16.0
clear all
set linesize 255
capture log close _all
log using "test_review_dictionary.log", replace text name(main)
local qa_dir "`c(pwd)'"
local pkg_dir = regexr("`qa_dir'", "/qa$", "")
do _datamap_qa_install.do "`2'" scratch
do _qa_md.do
do _qa_parity.do
do _qa_state.do
do _qa_hostile.do
local tests 0
local fail 0
quietly cd "`qa_tmp'"

**# Small datasets still mask counts equal to the entire dataset
foreach n in 3 5 {
    capture noisily {
        clear
        quietly set obs `n'
        generate double price = _n
        generate double visit = td(01jan2020)
        format visit %td
        generate str8 amounts = "74"
        generate double skipped = .a
        generate double absent = .
        generate double limited = cond(_n == 1, .a, 1)
        tempfile md table
        qa_state_snapshot, tag(dict_ok)
        datamap, safe continuous(price) output("`md'") saving("`table'.dta", csv replace)
        assert r(nobs) == `n' & r(mincell) == 5
        qa_state_compare, tag(dict_ok)
        type "`md'"
        qa_md_contains using "`md'", needle("- Observations: `n'") exact
        assert r(n) == 1
        local c "`n'"
        local miss "`n' (100.0%)"
        local expected "`n'"
        if `n' < 5 {
            local c "suppressed (<5)"
            local miss "`c'"
            local expected "withheld"
        }
        qa_md_contains using "`md'", needle("N=`c';")
        assert r(n) == 3
        qa_md_rows using "`md'", var(skipped) miss("`miss': .a `c'") cell("All missing")
        assert r(n) == 1
        qa_md_rows using "`md'", var(absent) miss("`miss'") cell("All missing")
        assert r(n) == 1
        quietly use "`table'.dta", clear
        assert _N == 6 & N == `n'
        assert missing == 0 & missing_pct == 0 in 1/3
        assert missing_codes[4] == ".a `c'"
        assert missing[6] == .s & missing_pct[6] == .s
        if `n' < 5 {
            assert missing == .s & missing_pct == .s in 4/5
            assert numeric_n[3] == .s & numeric_pct[3] == .s
        }
        else {
            assert missing == 5 & missing_pct == 100 in 4/5
            assert numeric_n[3] == 5 & numeric_pct[3] == 100
        }
        qa_surface_parity, expect(`expected') result(missing[4]) csv("`table'.csv" 5 13)
        qa_surface_parity, expect(`expected') result(numeric_n[3]) csv("`table'.csv" 4 31)
    }
    local rc = _rc
    capture erase "`table'.dta"
    capture erase "`table'.csv"
    local ++tests
    if `rc' {
        local ++fail
        display as error "FAIL: mincell(5) with `n' rows (rc=`rc')"
    }
    else display as result "PASS: mincell(5) with `n' rows"
}

**# Output aliases through a linked directory must not overwrite data
if c(os) != "Windows" {
    capture noisily {
        qa_hostile_missing, clear
        mkdir inputs
        mkdir inputs/sub
        shell ln -s inputs linked
        save inputs/original.dta
        quietly checksum "inputs/original.dta"
        local before = r(checksum)
        confirm file "linked/original.dta"
        qa_state_snapshot, tag(dict_alias)
        capture noisily datamap, single(inputs/original.dta) output(linked/sub/../original.dta)
        local refusal = _rc
        qa_state_compare, tag(dict_alias)
        quietly checksum "inputs/original.dta"
        display "Input checksum before `before' after " r(checksum) " (rc=`refusal')"
        assert `refusal' == 198 & r(checksum) == `before'
        use "inputs/original.dta", clear
        quietly count if missing(x)
        assert r(N) == 8
        capture noisily datamap, output("linked/new.md") saving("inputs/new.md", replace)
        assert _rc == 198
        confirm new file "inputs/new.md"
        datamap, output(linked/ok.md)
        qa_md_rows using "inputs/ok.md", var(x)
        assert r(n) == 1
    }
    local rc = _rc
    local ++tests
    if `rc' {
        local ++fail
        display as error "FAIL: directory alias (rc=`rc')"
    }
    else display as result "PASS: directory alias"
    quietly cd "`qa_tmp'"
    capture erase "linked"
    capture erase "inputs/ok.md"
    capture erase "inputs/new.md"
    capture erase "inputs/original.dta"
    capture rmdir "inputs/sub"
    capture rmdir "inputs"
}

**# Explicit negative thresholds must never be treated as omitted
foreach opt in maxfreq maxcat mincell uniqcap samples {
    foreach source in command config {
        capture noisily {
            clear
            quietly set obs 8
            generate double score = _n
            tempfile md cfg
            if "`source'" == "config" {
                tempname fh
                file open `fh' using "`cfg'", write text
                file write `fh' "`opt' = -999999999" _n
                file close `fh'
                local invalid "config(`cfg')"
            }
            else local invalid "`opt'(-999999999)"
            qa_state_snapshot, tag(dict_bad)
            capture noisily datamap, `invalid' output("`md'")
            local refusal = _rc
            qa_state_compare, tag(dict_bad)
            display "`source' `opt'(-999999999) returned `refusal'"
            assert `refusal' == 198
            confirm new file "`md'"
            if "`source'" == "config" {
                datamap, `invalid' `opt'(8) output("`md'")
                qa_md_rows using "`md'", var(score)
                assert r(n) == 1
            }
            else {
                capture noisily datamap, `opt' () output("`md'")
                assert _rc == 198
                confirm new file "`md'"
                foreach bad in "" "1.5" "." "1 2" {
                    capture noisily datamap, `opt'(`bad') output("`md'")
                    assert _rc == 198
                    confirm new file "`md'"
                }
            }
        }
        local rc = _rc
        local ++tests
        if `rc' {
            local ++fail
            display as error "FAIL: `source' `opt'() threshold (rc=`rc')"
        }
        else display as result "PASS: `source' `opt'() threshold"
    }
}

**# A decimal tie must yield the same percentage in every output
capture noisily {
    clear
    quietly set obs 2000
    generate double x = cond(_n <= 3, .a, 1)
    tempfile md table
    datamap, mincell(0) output("`md'") saving("`table'.dta", csv replace)
    qa_md_rows using "`md'", var(x) miss("3 (0.2%): .a 3")
    assert r(n) == 1
    quietly use "`table'.dta", clear
    list variable missing missing_pct, noobs
    assert _N == 1 & missing == 3
    qa_surface_parity, expect(0.2) result(missing_pct[1]) csv("`table'.csv" 2 14)
}
local rc = _rc
capture erase "`table'.dta"
capture erase "`table'.csv"
local ++tests
if `rc' {
    local ++fail
    display as error "FAIL: missing percentage at the 0.15% tie (rc=`rc')"
}
else display as result "PASS: missing percentage at the 0.15% tie"

**# The distinct count's lower bound cannot decide the mean and SD mask
capture noisily {
    clear
    quietly set obs 20
    generate double low = mod(_n, 2)
    generate double high = mod(_n, 4)
    tempfile md table
    datamap, maxfreq(1) maxcat(1) uniqcap(1) output("`md'") saving("`table'.dta", replace)
    type "`md'"
    quietly use "`table'.dta", clear
    assert _N == 2 & unique_capped == 1 & unique == 2
    assert missing(mean[1]) & missing(sd[1])
    assert mean[2] == 1.5 & !missing(sd[2])
    qa_md_contains using "`md'", needle("mean and SD withheld")
    assert r(n) == 1
}
local rc = _rc
capture erase "`table'.dta"
local ++tests
if `rc' {
    local ++fail
    display as error "FAIL: capped count and mean suppression (rc=`rc')"
}
else display as result "PASS: capped count and mean suppression"

**# Integer spellings accepted by Stata still override the defaults
capture noisily {
    clear
    quietly set obs 6
    generate double score = mod(_n, 2)
    tempfile md
    datamap, maxfreq(2e0) maxcat(2.0) mincell(2e0) uniqcap(2.0) samples(2e0) output("`md'")
    assert r(mincell) == 2 & r(n_categorical) == 1
    qa_md_levels using "`md'", var(score) expect(0:3 1:3)
    assert r(ok) == 1
}
local rc = _rc
local ++tests
if `rc' {
    local ++fail
    display as error "FAIL: equivalent integer spellings (rc=`rc')"
}
else display as result "PASS: equivalent integer spellings"

**# A linked input file can itself point at the output
if c(os) != "Windows" {
    foreach cmd in datamap dataprobe datamvp dataqa {
        local ++tests
        capture noisily {
            clear
            quietly set obs 12
            generate double x = cond(_n <= 6, ., _n)
            if "`cmd'" == "dataqa" {
                quietly dataprobe, gatesonly expectn(12) name(twelve) ledger("original.dta") maskrare
            }
            else quietly save "original.dta"
            shell ln -s original.dta view.dta
            confirm file "view.dta"
            quietly checksum "original.dta"
            local before = r(checksum)
            local want = cond("`cmd'" == "dataqa", 602, 198)
            if "`cmd'" == "dataqa" {
                capture noisily dataqa report using "view.dta", markdown("original.dta") replace
                local refusal = _rc
            }
            else if "`cmd'" == "datamap" {
                clear
                capture noisily datamap, single("view.dta") output("original.dta")
                local refusal = _rc
            }
            else {
                use "view.dta", clear
                if "`cmd'" == "dataprobe" {
                    capture noisily dataprobe, saving("original.dta", replace)
                    local refusal = _rc
                }
                else {
                    capture noisily datamvp x, save("original.dta")
                    local refusal = _rc
                }
            }
            quietly checksum "original.dta"
            display "`cmd' linked input rc=`refusal' before=`before' after=" r(checksum)
            assert `refusal' == `want' & r(checksum) == `before'
            quietly use "view.dta", clear
            if "`cmd'" == "dataqa" {
                assert _N == 1 & status == "pass"
            }
            else assert _N == 12 & x[12] == 12
        }
        local rc = _rc
        capture erase "view.dta"
        capture erase "original.dta"
        if `rc' {
            local ++fail
            display as error "FAIL: `cmd' linked input (rc=`rc')"
        }
        else display as result "PASS: `cmd' linked input"
    }
}

quietly cd "`qa_dir'"
capture rmdir "`qa_tmp'"
local pass = `tests' - `fail'
local qa_result "RESULT: test_review_dictionary tests=`tests' pass=`pass' fail=`fail'"
include _qa_result.do
log close main
if `fail' exit 1
