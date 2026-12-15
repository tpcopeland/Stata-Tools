*! test_review_probe.do  2026/12/15
*! Regression checks for dataprobe group boundaries, gate precision and stored identifiers
*! Author: Timothy P Copeland, Karolinska Institutet
version 16.0
clear all
set more off
set linesize 255
capture log close _all
log using "test_review_probe.log", replace text name(main)
local pkg_dir = regexr("`c(pwd)'", "/qa$", "")
do _datamap_qa_install.do "`2'"
do _qa_hostile.do
do _qa_state.do
do _qa_parity.do
local tests 0
local pass 0
local fail 0

**# Singleton by() blocks without nonmissing values
local ++tests
capture noisily {
    qa_hostile_missing, clear
    keep if missing(x)
    bysort group (x): keep if _n == 1
    generate str1 s = ""
    tempfile lg
    qa_state_snapshot, tag(singleton)
    dataprobe, gatesonly by(group) stat(distinct x 0 0 \ distinct s 0 0) ledger("`lg'")
    assert r(n_checks) == 1 & r(n_passed) == 1 & r(n_groups) == 2
    qa_state_compare, tag(singleton)
    use "`lg'", clear
    assert _N == 4 & observed_num == 0 & status == "pass" & n_scope == 1
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: Singleton by() blocks without nonmissing values (rc=`rc')"
}
else {
    local ++pass
    display as result "PASS: Singleton by() blocks without nonmissing values"
}

**# Aggregate byrule() counts zero failing groups in a singleton
local ++tests
capture noisily {
    clear
    quietly set obs 1
    generate byte id = 1
    generate double w = 1
    tempfile lg
    dataprobe, gatesonly byrule(id: "unit": total(w) == 1) ledger("`lg'")
    assert r(n_passed) == 1
    dataprobe, gatesonly by(id) byrule(id: "unit": total(w) == 2) warn ledger("`lg'")
    assert r(n_violations) == 1
    use "`lg'", clear
    assert _N == 2 & observed_num == _n - 1
    assert status == cond(_n == 1, "pass", "warn")
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: Aggregate byrule() counts zero failing groups in a singleton (rc=`rc')"
}
else {
    local ++pass
    display as result "PASS: Aggregate byrule() counts zero failing groups in a singleton"
}

**# Checkpoint totals preserve adjacent double values
local ++tests
capture noisily {
    clear
    quietly set obs 1
    generate byte g = 1
    generate double x = 1
    tempfile checkpoint lg
    quietly save "`checkpoint'"
    quietly replace x = 1 + 2^-52
    assert x > 1
    dataprobe, gatesonly reconcile("`checkpoint'", sum(x) by(g) tol(0)) warn ledger("`lg'")
    assert r(n_violations) == 2
    dataprobe, gatesonly reconcile("`checkpoint'", sum(x) by(g) tol(1e-15))
    assert r(n_passed) == 1 & r(n_violations) == 0
    use "`lg'", clear
    assert _N == 2 & status == "warn"
    assert observed_num[1] == 2^-52 & observed_num[2] == 1
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: Checkpoint totals preserve adjacent double values (rc=`rc')"
}
else {
    local ++pass
    display as result "PASS: Checkpoint totals preserve adjacent double values"
}

**# Reconcile refuses missing tolerances
local ++tests
capture noisily {
    clear
    quietly set obs 2
    generate double x = _n
    tempfile checkpoint
    quietly save "`checkpoint'"
    quietly replace x = x + 1
    foreach bad in . .a {
        qa_state_snapshot, tag(tolcheck)
        capture noisily dataprobe, gatesonly reconcile("`checkpoint'", sum(x) tol(`bad'))
        local rejected = _rc
        qa_state_compare, tag(tolcheck)
        assert `rejected' == 198
    }
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: Reconcile refuses missing tolerances (rc=`rc')"
}
else {
    local ++pass
    display as result "PASS: Reconcile refuses missing tolerances"
}

**# Keyset refuses missing lags and out-of-range shares
local ++tests
capture noisily {
    clear
    quietly set obs 2
    generate byte id = _n
    generate double d = 1
    tempfile checkpoint
    quietly save "`checkpoint'"
    quietly replace d = 100
    foreach bad in maxlag(.) maxlag(.z) maxlag(-999999999) maxnone(-999999999) {
        capture noisily dataprobe, gatesonly keyset(id using "`checkpoint'", asof(d d) `bad')
        assert _rc == 198
    }
    dataprobe, gatesonly keyset(id using "`checkpoint'", asof(d d) maxlag(10) maxstale(0)) warn
    assert r(n_violations) == 1
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: Keyset refuses missing lags and out-of-range shares (rc=`rc')"
}
else {
    local ++pass
    display as result "PASS: Keyset refuses missing lags and out-of-range shares"
}

**# Complete refuses an explicit negative minimum
local ++tests
capture noisily {
    clear
    quietly set obs 1
    generate byte x = 1
    capture noisily dataprobe, gatesonly complete(x, min(-1))
    assert _rc == 198
    dataprobe, gatesonly complete(x)
    assert r(n_checks) == 0 & r(n_reviews) == 1
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: Complete refuses an explicit negative minimum (rc=`rc')"
}
else {
    local ++pass
    display as result "PASS: Complete refuses an explicit negative minimum"
}

**# Complete compares and records the exact share
local ++tests
capture noisily {
    clear
    quietly set obs 6
    generate byte x = 1 if _n == 1
    tempfile lg
    assert 1/6 < .1666666666666667
    dataprobe, gatesonly complete(x, min(.1666666666666667)) warn ledger("`lg'")
    assert r(n_violations) == 1
    use "`lg'", clear
    assert _N == 2 & observed_num == 1/6
    assert status[2] == "warn"
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: Complete compares and records the exact share (rc=`rc')"
}
else {
    local ++pass
    display as result "PASS: Complete compares and records the exact share"
}

**# Keyset compares and records the exact unmatched share
local ++tests
capture noisily {
    clear
    quietly set obs 7
    generate byte id = _n
    generate double d = _n
    tempfile checkpoint lg
    quietly save "`checkpoint'"
    quietly replace id = 8 in 1
    assert 1/7 > .1428571428571428
    dataprobe, gatesonly keyset(id using "`checkpoint'", asof(d d) maxnone(.1428571428571428)) warn ledger("`lg'")
    assert r(n_violations) == 1
    use "`lg'", clear
    assert _N == 2 & observed_num == 1/7
    assert status[2] == "warn"
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: Keyset compares and records the exact unmatched share (rc=`rc')"
}
else {
    local ++pass
    display as result "PASS: Keyset compares and records the exact unmatched share"
}

**# Date heaping records the exact January 1 share
local ++tests
capture noisily {
    clear
    quietly set obs 7
    generate double d = td(02jan2026) - (_n == 1)
    format d %td
    tempfile lg
    dataprobe, gatesonly heaping(d, max(.15)) ledger("`lg'")
    assert r(n_passed) == 1
    use "`lg'", clear
    assert _N == 2 & observed_num == 1/7
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: Date heaping records the exact January 1 share (rc=`rc')"
}
else {
    local ++pass
    display as result "PASS: Date heaping records the exact January 1 share"
}

**# Coverage records the exact share outside the date window
local ++tests
capture noisily {
    clear
    quietly set obs 7
    generate double d = td(02jan2026) - (_n == 1)
    format d %td
    tempfile lg
    dataprobe, gatesonly coverage(d 02jan2026 31dec2026, gap(none) tail(.15)) ledger("`lg'")
    assert r(n_passed) == 1
    use "`lg'", clear
    assert _N == 1 & observed_num == 1/7
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: Coverage records the exact share outside the date window (rc=`rc')"
}
else {
    local ++pass
    display as result "PASS: Coverage records the exact share outside the date window"
}

**# Ledger preserves large mask thresholds
local ++tests
capture noisily {
    clear
    quietly set obs 6
    generate double x = _n
    tempfile lg
    dataprobe, gatesonly expectn(6) maskrare mincell(40000) ledger("`lg'")
    assert r(n_passed) == 1
    use "`lg'", clear
    list mincell masked n_scope
    assert _N == 1 & mincell == 40000 & masked == 1 & missing(n_scope)
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: Ledger preserves large mask thresholds (rc=`rc')"
}
else {
    local ++pass
    display as result "PASS: Ledger preserves large mask thresholds"
}

**# Ledger keeps the full Unicode phase
local ++tests
capture noisily {
    clear
    quietly set obs 6
    generate double x = _n
    local phase = "ä" * 16 + "b"
    tempfile lg
    dataprobe, gatesonly expectn(6) phase(`phase') ledger("`lg'")
    assert r(n_passed) == 1
    use "`lg'", clear
    assert _N == 1 & phase == "`phase'"
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: Ledger keeps the full Unicode phase (rc=`rc')"
}
else {
    local ++pass
    display as result "PASS: Ledger keeps the full Unicode phase"
}

**# Saved and snapshot profiles preserve Unicode aliases
local ++tests
capture noisily {
    clear
    quietly set obs 6
    local stem = "ä" * 16
    generate double `stem'a = _n
    generate double `stem'b = 2 * _n
    tempname snap saved
    tempfile file
    quietly dataprobe, gatesonly saving(`saved') snapshot(`snap')
    quietly dataprobe, gatesonly saving("`file'")
    foreach f in `saved' `snap' {
        frame `f': assert _N == 2 & variable == "`stem'" + cond(_n == 1, "a", "b")
        frame `f': assert varname == variable
    }
    use "`file'", clear
    assert _N == 2 & varname == "`stem'" + cond(_n == 1, "a", "b") & varname == variable
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: Saved and snapshot profiles preserve Unicode aliases (rc=`rc')"
}
else {
    local ++pass
    display as result "PASS: Saved and snapshot profiles preserve Unicode aliases"
}

**# Date heaping honors a threshold just below one sixth
local ++tests
capture noisily {
    clear
    quietly set obs 6
    generate double d = td(02jan2026) - (_n == 1)
    format d %td
    assert 1/6 > .16666666666666
    dataprobe, gatesonly heaping(d, max(.16666666666666)) warn
    assert r(n_violations) == 1
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: Date heaping honors a threshold just below one sixth (rc=`rc')"
}
else {
    local ++pass
    display as result "PASS: Date heaping honors a threshold just below one sixth"
}

**# Coverage compares fractional dates and cutoffs as doubles
local ++tests
capture noisily {
    clear
    quietly set obs 10
    generate double d = 1 + 2^-52
    format d %td
    assert d > 1
    foreach option in "" "endq(.1)" {
        dataprobe, gatesonly coverage(d 1 1, gap(0) tail(1) `option') warn
        assert r(n_violations) == 1
    }
    quietly replace d = 1
    dataprobe, gatesonly coverage(d 1 1.0000000000000002, gap(0)) warn
    assert r(n_violations) == 1
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: Coverage compares fractional dates and cutoffs as doubles (rc=`rc')"
}
else {
    local ++pass
    display as result "PASS: Coverage compares fractional dates and cutoffs as doubles"
}

**# Diff preserves the requested relative tolerance
local ++tests
capture noisily {
    clear
    quietly set obs 30
    generate double x = 6
    tempname base
    quietly dataprobe, continuous(x) snapshot(`base')
    quietly replace x = 5
    quietly dataprobe, continuous(x) diff(`base') tol(.16666666666666)
    assert "`r(diff_stat_changed_vars)'" == "x"
    quietly dataprobe, continuous(x) diff(`base') tol(.16666666666667)
    assert "`r(diff_stat_changed_vars)'" == ""
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: Diff preserves the requested relative tolerance (rc=`rc')"
}
else {
    local ++pass
    display as result "PASS: Diff preserves the requested relative tolerance"
}

**# Checkpoint delta survives ledger storage
local ++tests
capture noisily {
    clear
    quietly set obs 1
    generate double x = 0
    tempfile checkpoint lg
    quietly save "`checkpoint'"
    quietly replace x = 1 + 2^-52
    dataprobe, gatesonly reconcile("`checkpoint'", sum(x) tol(0)) warn ledger("`lg'")
    assert r(n_violations) == 1
    use "`lg'", clear
    assert _N == 1 & status == "warn"
    qa_surface_parity, expect(1+2^-52) frame(default observed_num 1) tol(0)
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: Checkpoint delta survives ledger storage (rc=`rc')"
}
else {
    local ++pass
    display as result "PASS: Checkpoint delta survives ledger storage"
}

**# Groupstat keeps full precision in band limits
local ++tests
capture noisily {
    clear
    quietly set obs 6
    generate byte g = 1
    generate double x = _n == 1
    assert 1/6 > .16666666666666
    dataprobe, gatesonly groupstat(mean x, by(g) band(0 .16666666666666)) warn
    assert r(n_violations) == 1
    dataprobe, gatesonly groupstat(mean x, by(g) band(0 .16666666666667))
    assert r(n_violations) == 0
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: Groupstat keeps full precision in band limits (rc=`rc')"
}
else {
    local ++pass
    display as result "PASS: Groupstat keeps full precision in band limits"
}

**# Full Unicode names round-trip through makespec and checks
local ++tests
capture noisily {
    clear
    quietly set obs 31
    local name = "甲" * 28 + "k"
    generate double `name' = _n
    tempfile spec
    quietly dataprobe, gatesonly continuous(`name') makespec("`spec'")
    quietly dataprobe, gatesonly checks("`spec'")
    assert r(n_violations) == 0
    use "`spec'", clear
    quietly count if inlist(gate, "isid", "inrange")
    assert r(N) == 2
    assert var == "`name'" & variable == "`name'" if inlist(gate, "isid", "inrange")
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: Full Unicode names round-trip through makespec and checks (rc=`rc')"
}
else {
    local ++pass
    display as result "PASS: Full Unicode names round-trip through makespec and checks"
}

**# A profile or report cannot replace its own ledger
local ++tests
capture noisily {
    clear
    quietly set obs 6
    generate byte x = _n
    foreach dest in saving makespec violations {
        tempfile lg
        quietly dataprobe, gatesonly expectn(6) ledger("`lg'", run(before))
        capture noisily dataprobe, gatesonly expectn(7) warn `dest'("`lg'", replace) ledger("`lg'", run(after))
        local rejected = _rc
        preserve
        use "`lg'", clear
        assert _N == 2 & run[1] == "before" & status[1] == "pass"
        assert run[2] == "after" & family[2] == "call" & observed_num[2] == 198
        restore
        assert `rejected' == 198
    }
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: A profile or report cannot replace its own ledger (rc=`rc')"
}
else {
    local ++pass
    display as result "PASS: A profile or report cannot replace its own ledger"
}

**# A session ledger protects its worker shard
local ++tests
capture noisily {
    clear
    quietly set obs 6
    generate byte x = _n
    tempfile lg
    local shard "`lg'.shard-p1.dta"
    quietly dataqa set ledger("`lg'") run(first) worker(p1)
    quietly dataprobe, gatesonly expectn(6)
    capture noisily dataprobe, gatesonly expectn(6) saving("`shard'", replace)
    local rejected = _rc
    macro drop DATAMAP_DQ
    use "`shard'", clear
    erase "`shard'"
    assert _N == 2 & worker == "p1" & run == "first"
    assert status[1] == "pass" & family[2] == "call" & observed_num[2] == 198
    assert `rejected' == 198
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: A session ledger protects its worker shard (rc=`rc')"
}
else {
    local ++pass
    display as result "PASS: A session ledger protects its worker shard"
}

**# A negative call threshold cannot select its default
local ++tests
capture noisily {
    clear
    quietly set obs 6
    generate byte x = _n
    foreach option in mincell maxcat maxfreq rare outliers {
        capture noisily dataprobe, gatesonly expectn(6) `option'(-999999999)
        assert _rc == 198
    }
    dataprobe, gatesonly expectn(6) mincell(0) maxcat(25) maxfreq(20) rare(0) outliers(0.125)
    assert r(n_passed) == 1 & r(mincell) == 0
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: A negative call threshold cannot select its default (rc=`rc')"
}
else {
    local ++pass
    display as result "PASS: A negative call threshold cannot select its default"
}


**# A writer may never replace the active file or single() input
foreach source in memory single {
    foreach dest in saving makespec violations {
        local ++tests
        capture noisily {
            clear
            quietly set obs 6
            generate double untouched = _n + 10
            tempfile input
            quietly save "`input'"
            quietly checksum "`input'"
            local before = r(checksum)
            local read ""
            if "`source'" == "single" {
                clear
                quietly set obs 2
                generate byte caller = 1
                local read `"single("`input'")"'
            }
            local alias = subinstr("`input'", "/", "/./", .)
            capture noisily dataprobe, gatesonly expectn(5) warn `read' `dest'("`alias'", replace)
            local rejected = _rc
            quietly checksum "`input'"
            assert r(checksum) == `before'
            if "`source'" == "single" assert _N == 2 & caller == 1
            else assert _N == 6 & untouched == _n + 10
            use "`input'", clear
            assert _N == 6 & untouched == _n + 10
            assert `rejected' == 198
        }
        local rc = _rc
        if `rc' {
            local ++fail
            display as error "FAIL: `dest'() protects `source' input (rc=`rc')"
        }
        else {
            local ++pass
            display as result "PASS: `dest'() protects `source' input"
        }
    }
}

**# A looser gate cannot erase an earlier failure in dataqa assert
foreach gate in complete heaping coverage fraction gap keyset lag groupstat groupmin reconcile bysum {
    local ++tests
    capture noisily {
        quietly dataqa set clear
        clear
        quietly set obs 6
        generate double x = _n == 1
        generate double y = 1 if _n == 1
        generate byte g = _n == 1
        generate byte h = 1
        generate byte id = _n
        generate double d = td(02jan2026) - (_n == 1)
        format d %td
        tempfile lg checkpoint
        quietly save "`checkpoint'"
        if inlist("`gate'", "fraction", "gap") quietly replace d = 1
        if "`gate'" == "keyset" quietly replace id = 7 in 1
        if "`gate'" == "lag" quietly replace d = d + 2 in 1
        if inlist("`gate'", "reconcile", "bysum") quietly replace x = 1.125 in 1
        quietly dataqa set ledger("`lg'") run(now) collect
        foreach k in 6 7 {
            local bound ".166666666666666`k'"
            if "`gate'" == "complete" {
                local bound ".166666666666666`=13-`k''"
                quietly dataprobe, gatesonly complete(y, min(`bound')) name(ds)
            }
            if "`gate'" == "heaping" quietly dataprobe, gatesonly heaping(d, max(`bound')) name(ds)
            if "`gate'" == "coverage" quietly dataprobe, gatesonly coverage(d 02jan2026 03jan2026, gap(none) tail(`bound')) name(ds)
            if "`gate'" == "fraction" {
                local hi = cond(`k' == 6, "1.0000000000000002", "1")
                quietly dataprobe, gatesonly coverage(d 1 `hi', gap(0)) name(ds)
            }
            if "`gate'" == "gap" {
                local gap = cond(`k' == 6, ".9999999999999998", "1")
                quietly dataprobe, gatesonly coverage(d 1 2, gap(`gap')) name(ds)
            }
            if "`gate'" == "keyset" quietly dataprobe, gatesonly keyset(id using "`checkpoint'", asof(d d) maxnone(`bound')) name(ds)
            if "`gate'" == "lag" quietly dataprobe, gatesonly keyset(id using "`checkpoint'", asof(d d) maxlag(`=`k'-5') maxstale(0)) name(ds)
            if "`gate'" == "groupstat" {
                local by = cond(`k' == 6, "g", "h")
                quietly dataprobe, gatesonly groupstat(mean x, by(`by') band(0 .2)) name(ds)
            }
            if "`gate'" == "groupmin" quietly dataprobe, gatesonly groupstat(mean x, by(g) min(`=`k'-5') band(0 .2)) name(ds)
            if inlist("`gate'", "reconcile", "bysum") {
                local by = cond("`gate'" == "bysum", "by(h)", "")
                local tol = cond(`k' == 6, .12499, .12501)
                * The first violation is intentional. Check both collection and its result.
                capture dataprobe, gatesonly reconcile("`checkpoint'", sum(x) `by' tol(`tol')) name(ds)
                assert _rc == 0
            }
            assert r(n_violations) == (`k' == 6) * (1 + ("`gate'" == "bysum"))
        }
        capture dataqa assert
        local rejected = _rc
        use "`lg'", clear
        quietly keep if kind != "review"
        if inlist("`gate'", "fraction", "gap") quietly keep if label == "late_end"
        assert _N == 2 + 2 * ("`gate'" == "bysum")
        assert status == cond(seq == 1, "fail", "pass")
        if `rejected' != 9 list seq expected status
        assert `rejected' == 9
        assert expected[1] != expected[_N / 2 + 1]
        if "`gate'" == "bysum" assert expected[2] != expected[4]
    }
    local rc = _rc
    quietly dataqa set clear
    if `rc' {
        local ++fail
        display as error "FAIL: distinct `gate' expectations (rc=`rc')"
    }
    else {
        local ++pass
        display as result "PASS: distinct `gate' expectations"
    }
}

**# Explicit negative group minima are invalid in both syntaxes
foreach entry in "mean x" "n mean: x" {
    local ++tests
    capture noisily {
        clear
        quietly set obs 6
        generate byte g = _n > 3
        generate double x = _n
        foreach bad in -1 -2 . {
            capture noisily dataprobe, gatesonly groupstat(`entry', by(g) min(`bad'))
            assert _rc == 198
        }
        dataprobe, gatesonly groupstat(`entry', by(g))
        assert r(n_reviews) == cond("`entry'" == "mean x", 1, 2)
    }
    local rc = _rc
    if `rc' {
        local ++fail
        display as error "FAIL: groupstat(`entry') negative minimum (rc=`rc')"
    }
    else {
        local ++pass
        display as result "PASS: groupstat(`entry') negative minimum"
    }
}

**# An output must leave session files intact, including a parent path alias
foreach route in baseledger flowfile session shardflow {
    local ++tests
    capture noisily {
        clear
        quietly set obs 6
        generate byte x = _n
        tempfile lg base other
        quietly dataprobe, gatesonly expectn(6) ledger("`lg'", run(before))
        copy "`lg'" "`base'"
        quietly dataqa set ledger("`lg'") run(now) baseline(before) baseledger("`base'")
        local target "`base'"
        local explicit ""
        if "`route'" == "flowfile" {
            quietly dataqa flow step all
            local target "`r(flowfile)'"
        }
        if "`route'" == "session" {
            local target "`lg'"
            local explicit `"ledger("`other'")"'
        }
        if "`route'" == "shardflow" {
            quietly dataqa set ledger("`lg'") run(now) worker(A)
            quietly dataqa flow step all, ledger("`other'")
            local target "`r(flowfile)'"
            local explicit `"ledger("`other'")"'
        }
        quietly checksum "`target'"
        local before = r(checksum)
        mkdir "`lg'_dir"
        mata: st_local("alias", st_local("lg") + "_dir/../" + pathbasename(st_local("target")))
        capture noisily dataprobe, gatesonly expectn(6) saving("`alias'", replace) `explicit'
        local rejected = _rc
        rmdir "`lg'_dir"
        quietly checksum "`target'"
        local same = r(checksum) == `before'
        if inlist("`route'", "flowfile", "shardflow") erase "`target'"
        if "`route'" == "shardflow" erase "`other'.shard-A.dta"
        assert `same' & `rejected' == 198
    }
    local rc = _rc
    quietly dataqa set clear
    if `rc' {
        local ++fail
        display as error "FAIL: saving() protects `route' (rc=`rc')"
    }
    else {
        local ++pass
        display as result "PASS: saving() protects `route'"
    }
}

**# Path options must reject literal macro references before any expansion
foreach route in saving makespec violations ledger single {
    local ++tests
    capture noisily {
        clear
        quietly set obs 6
        generate byte x = _n
        tempfile target
        quietly dataprobe, gatesonly expectn(6) ledger("`target'")
        quietly checksum "`target'"
        local before = r(checksum)
        mata: st_local("alias", st_local("target") + char(96) + "unused" + char(39))
        if inlist("`route'", "ledger", "single") {
            capture noisily dataprobe, gatesonly expectn(1) warn `route'(`"`macval(alias)'"')
            local rejected = _rc
        }
        else {
            capture noisily dataprobe, gatesonly expectn(7) warn `route'(`"`macval(alias)'"', replace)
            local rejected = _rc
        }
        quietly checksum "`target'"
        assert r(checksum) == `before' & `rejected' == 198
    }
    local rc = _rc
    if `rc' {
        local ++fail
        display as error "FAIL: `route'() literal path (rc=`rc')"
    }
    else {
        local ++pass
        display as result "PASS: `route'() literal path"
    }
}

local qa_result "RESULT: test_review_probe tests=`tests' pass=`pass' fail=`fail'"
include _qa_result.do
log close main
if `fail' exit 1
