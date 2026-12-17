*! test_review_checks.do  2026/12/16
*! Distinct dataprobe checks must retain their own failures in the ledger
*! Author: Timothy P Copeland, Karolinska Institutet
version 16.0
clear all
set more off
set linesize 255
capture log close _all
log using "test_review_checks.log", replace text name(main)
do _datamap_qa_install.do "`2'"
do _qa_hostile.do
do _qa_state.do
local tests 0
local pass 0
local fail 0

**# A different passing gate cannot clear an earlier failure
foreach gate in nodups byrule aggregate sort overlap gap events table audit link keyset reconcile compare {
    local ++tests
    capture noisily {
        quietly dataqa set clear
        qa_counterfeit_twin, kind(case) twin(a) clear
        quietly keep in 1/2
        quietly replace y = 1
        generate double t = 3 - id
        generate double start = (_n - 1) * (2 + 1e-10)
        generate double stop = start + 1
        if "`gate'" == "overlap" {
            quietly replace stop = 2 in 1
            quietly replace start = 1 - 1e-10 in 2
        }
        generate double freq = _n == 1
        local first = "first_" + "a" * 24
        local next = "next_" + "b" * 24
        generate byte `first' = 0
        generate byte `next' = 0
        tempfile lg miss match
        quietly save "`match'"
        preserve
        quietly keep in 1
        quietly save "`miss'"
        restore
        if "`gate'" == "compare" {
            tempname bad good
            frame put y, into(`bad')
            frame copy `c(frame)' `good'
        }
        quietly dataqa set ledger("`lg'") run(now) collect
        * collect-mode calls print their failing gates; silent here, the
        * r() and ledger asserts below carry the test
        capture {
            foreach i in 1 2 {
                local key : word `i' of y Y
                local order : word `i' of t id
                local threshold : word `i' of 1.00000000005 1.00000000015
                local opts "gatesonly name(ds)"
                if "`gate'" == "nodups" dataprobe `key', `opts' nodups
                if "`gate'" == "byrule" dataprobe, `opts' byrule(`key': "one": _N == 1)
                if "`gate'" == "aggregate" dataprobe, `opts' byrule(`key': "one": total(y) == 1)
                if "`gate'" == "sort" dataprobe, `opts' byrule(y (`order'): "ordered": id == _n)
                if "`gate'" == "overlap" dataprobe, `opts' intervals(y start stop, tol(`threshold'))
                if "`gate'" == "gap" dataprobe, `opts' intervals(y start stop, contiguous tol(`threshold'))
                if "`gate'" == "events" {
                    local bound : word `i' of 1.00000000005 1
                    dataprobe, `opts' events(freq: y, min(`bound'))
                }
                if "`gate'" == "table" {
                    local var : word `i' of freq `first'
                    dataprobe, `opts' smallcells(`first' `next' `var') mincell(2)
                }
                if "`gate'" == "audit" {
                    local stratum : word `i' of Y y
                    dataprobe, `opts' smallcells(`first' `next' y, by(`stratum')) mincell(2)
                }
                local ref = cond(`i' == 1, "`miss'", "`match'")
                if "`gate'" == "link" dataprobe, `opts' keyset(id using "`ref'", asof(t t) maxnone(0))
                if "`gate'" == "keyset" dataprobe, `opts' keyset(id using "`ref'")
                if "`gate'" == "reconcile" dataprobe, `opts' reconcile("`ref'", n)
                if "`gate'" == "compare" {
                    local base = cond(`i' == 1, "`bad'", "`good'")
                    dataprobe, `opts' compare(`base')
                }
                assert r(n_violations) == (`i' == 1)
            }
        }
        if _rc exit _rc
        capture dataqa assert
        local rejected = _rc
        use "`lg'", clear
        confirm variable seq family variable scope expected status
        quietly count if seq == 1 & status == "fail"
        assert r(N) == 1
        quietly count if seq == 2 & status == "pass"
        assert !missing(r(N)) & r(N) >= 1
        assert `rejected' == 9
    }
    local rc = _rc
    quietly dataqa set clear
    if `rc' {
        local ++fail
        display as error "FAIL: distinct `gate' checks (rc=`rc')"
    }
    else {
        local ++pass
        display as result "PASS: distinct `gate' checks"
    }
}

**# A matched set needs a positive k and a nonmissing index
foreach issue in negative index {
    local ++tests
    capture noisily {
        clear
        quietly set obs 2
        generate byte sid = 1
        generate byte exposed = _n == 1
        generate double d = .
        if "`issue'" == "negative" {
            qa_state_snapshot, tag(invalid)
            capture noisily dataprobe, gatesonly sets(sid exposed, k(-1))
            local rejected = _rc
            qa_state_compare, tag(invalid)
            assert `rejected' == 198
        }
        else {
            tempfile lg
            dataprobe, gatesonly sets(sid exposed, index(d)) warn ledger("`lg'")
            assert r(n_violations) == 1
            use "`lg'", clear
            assert _N == 4 & status[4] == "warn" & label[4] == "index" & observed_num[4] == 1
        }
    }
    local rc = _rc
    if `rc' {
        local ++fail
        display as error "FAIL: sets `issue' (rc=`rc')"
    }
    else {
        local ++pass
        display as result "PASS: sets `issue'"
    }
}

**# The minimum must retain every supplied digit
local ++tests
capture noisily {
    clear
    quietly set obs 1
    generate byte g = 1
    generate double x = 1
    assert x < 1.0000000000000002
    tempfile lg
    dataprobe, gatesonly events(x: g, min(1.0000000000000002)) warn ledger("`lg'")
    assert r(n_violations) == 1
    use "`lg'", clear
    assert _N == 1 & status == "warn" & observed_num == 1 & expected == ">= 1.0000000000000002"
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: exact event minimum (rc=`rc')"
}
else {
    local ++pass
    display as result "PASS: exact event minimum"
}

**# Reject a malformed existing ledger without appending any rows
foreach issue in status seq {
    local ++tests
    capture noisily {
        clear
        quietly set obs 2
        generate byte id = _n
        tempfile lg
        quietly dataprobe, gatesonly expectn(2) ledger("`lg'")
        preserve
        use "`lg'", clear
        if "`issue'" == "seq" quietly replace seq = .
        else quietly replace status = "bogus"
        quietly save "`lg'", replace
        restore
        quietly checksum "`lg'"
        local before = r(checksum)
        capture dataprobe, gatesonly expectn(2) ledger("`lg'")
        local rejected = _rc
        quietly checksum "`lg'"
        assert `rejected' == 610 & r(checksum) == `before'
    }
    local rc = _rc
    if `rc' {
        local ++fail
        display as error "FAIL: invalid ledger `issue' (rc=`rc')"
    }
    else {
        local ++pass
        display as result "PASS: invalid ledger `issue'"
    }
}

**# The actual input directory can also be named by a symlink
if c(os) == "Unix" {
    local ++tests
    tempfile src link
    capture noisily {
        clear
        quietly set obs 2
        generate byte id = _n
        quietly save "`src'"
        mata: st_local("leaf", pathbasename(st_local("src")))
        local parent = substr("`src'", 1, strlen("`src'") - strlen("`leaf'"))
        shell ln -s "`parent'" "`link'"
        local alias "`link'/`leaf'"
        quietly checksum "`src'"
        local before = r(checksum)
        quietly checksum "`alias'"
        assert r(checksum) == `before'
        local here "`c(pwd)'"
        capture noisily dataprobe, gatesonly expectn(2) saving("`alias'", replace)
        local rejected = _rc
        quietly checksum "`src'"
        assert `rejected' == 198 & r(checksum) == `before'
        assert "`c(pwd)'" == "`here'"
    }
    local rc = _rc
    capture erase "`link'"
    if `rc' {
        local ++fail
        display as error "FAIL: alias of input directory (rc=`rc')"
    }
    else {
        local ++pass
        display as result "PASS: alias of input directory"
    }
}

**# Configuration cannot supply internal defaults or fractional count limits
foreach value in -999999999 1.5 {
    foreach bad in maxcat maxfreq rare mincell outliers {
        if "`bad'" == "outliers" & `value' == 1.5 continue
        local ++tests
        capture noisily {
            clear
            quietly set obs 2
            generate double x = _n
            tempfile cfg
            tempname fh
            file open `fh' using "`cfg'", write text
            file write `fh' "`bad' = `value'" _n
            file close `fh'
            capture noisily dataprobe, config("`cfg'") gatesonly expectn(2)
            local rejected = _rc
            quietly dataprobe, config("`cfg'") `bad'(2) gatesonly expectn(2)
            assert r(n_passed) == 1 & `rejected' == 198
        }
        local rc = _rc
        if `rc' {
            local ++fail
            display as error "FAIL: config `bad' = `value' (rc=`rc')"
        }
        else {
            local ++pass
            display as result "PASS: config `bad' = `value'"
        }
    }
}

**# Date linkage, reconciliation and jumps keep exact cutoffs
foreach gate in asof reconcile jumps lag tolerance {
    local ++tests
    capture noisily {
        clear
        quietly set obs 2
        generate byte g = 1
        generate byte id = _n
        generate double x = 1
        generate double start = 0
        tempfile ref lg
        if inlist("`gate'", "lag", "tolerance") quietly keep in 1
        quietly save "`ref'"
        if inlist("`gate'", "lag", "tolerance") {
            quietly replace start = 1 + 2^-52
            quietly replace x = 2 + 2^-51
            assert start == 1.0000000000000002 & x - 1 == 1.0000000000000004
        }
        else {
            quietly replace start = 1 in 2
            quietly replace x = 3 in 2
        }
        local low ".9999999999999999"
        * warn-mode calls print the gates that warn; silent here, the ledger
        * asserts below carry the test
        capture {
            if "`gate'" == "asof" dataprobe, gatesonly keyset(id using "`ref'", asof(start start) maxlag(`low') maxstale(0)) warn ledger("`lg'")
            if "`gate'" == "reconcile" dataprobe, gatesonly reconcile("`ref'", sum(x) by(g) tol(`low')) warn ledger("`lg'")
            if "`gate'" == "lag" dataprobe, gatesonly keyset(id using "`ref'", asof(start start) maxlag(1.0000000000000002) maxstale(0)) warn ledger("`lg'")
            if "`gate'" == "tolerance" dataprobe, gatesonly reconcile("`ref'", sum(x) by(g) tol(1.0000000000000004)) warn ledger("`lg'")
            if "`gate'" == "jumps" dataprobe, gatesonly jumps(g id x, ratio(2.9999999999999996)) ledger("`lg'")
        }
        if _rc exit _rc
        use "`lg'", clear
        confirm variable expected observed observed_num
        if "`gate'" == "jumps" assert _N == 1 & observed_num == 1
        else if "`gate'" == "asof" assert _N == 2 & status[2] == "warn" & observed_num[2] == .5
        else if "`gate'" == "lag" assert _N == 2 & status[2] == "pass" & observed_num[2] == 0
        else if "`gate'" == "tolerance" assert _N == 2 & status == "pass"
        else assert _N == 2 & status == "warn"
    }
    local rc = _rc
    if `rc' {
        local ++fail
        display as error "FAIL: precise `gate' cutoff (rc=`rc')"
    }
    else {
        local ++pass
        display as result "PASS: precise `gate' cutoff"
    }
}

**# The sequence must advance exactly or leave the ledger untouched
foreach prior in 2147483620 9007199254740992 {
    local ++tests
    capture noisily {
        clear
        quietly set obs 2
        generate byte id = _n
        tempfile lg
        quietly dataprobe, gatesonly expectn(2) ledger("`lg'")
        preserve
        use "`lg'", clear
        if `prior' == 2^53 recast double seq
        quietly replace seq = `prior'
        assert seq == `prior'
        quietly save "`lg'", replace
        restore
        capture noisily dataprobe, gatesonly expectn(2) ledger("`lg'")
        local rc = _rc
        if `prior' == 2^53 {
            assert `rc' == 610
            use "`lg'", clear
            assert _N == 1 & seq == 2^53
        }
        else {
            assert `rc' == 0 & r(ledger_seq) == `prior' + 1
            use "`lg'", clear
            assert _N == 2 & seq == `prior' + (_n - 1)
        }
    }
    local rc = _rc
    if `rc' {
        local ++fail
        display as error "FAIL: large call sequence `prior' (rc=`rc')"
    }
    else {
        local ++pass
        display as result "PASS: large call sequence `prior'"
    }
}

**# A true rerun through a different spelling of the same path supersedes a failure
local ++tests
capture noisily {
    clear
    quietly set obs 2
    generate byte id = _n
    tempfile ref lg
    quietly save "`ref'.dta"
    quietly replace id = 3 in 2
    quietly dataqa set ledger("`lg'") run(now) collect
    qa_state_snapshot, tag(keyrerun)
    dataprobe, gatesonly keyset(id using "`ref'") name(ds)
    assert r(n_violations) == 1 & r(keyset_only_master) == 1 & r(keyset_only_using) == 1
    qa_state_compare, tag(keyrerun)
    quietly replace id = 2 in 2
    local alias = subinstr("`ref'.dta", "/", "/./", .)
    dataprobe, gatesonly keyset(id using "`alias'") name(ds)
    assert r(keyset_matched) == 2 & r(n_violations) == 0
    dataqa assert
    assert r(n_superseded) == 1 & r(N) == 1
    use "`lg'", clear
    assert _N == 2 & scope[1] == scope[2] & scope != "" & !strpos(scope, "/")
}
local rc = _rc
capture erase "`ref'.dta"
quietly dataqa set clear
if `rc' {
    local ++fail
    display as error "FAIL: same path through alias (rc=`rc')"
}
else {
    local ++pass
    display as result "PASS: same path through alias"
}

**# Numeric syntax must distinguish omitted, supplied and empty options
foreach route in sets intervals events jumps reconcile {
    local ++tests
    capture noisily {
        clear
        quietly set obs 3
        generate byte g = 1
        generate byte d = _n == 1
        generate double start = _n
        generate double stop = _n + 1
        tempfile checkpoint
        quietly save "`checkpoint'"
        if "`route'" == "reconcile" local spec `"reconcile("`checkpoint'", sum(d) tol(@))"'
        if "`route'" == "sets" local spec "sets(g d, k(@))"
        if "`route'" == "intervals" local spec "intervals(g start stop, tol(@))"
        if "`route'" == "events" local spec "events(g: d, min(@))"
        if "`route'" == "jumps" local spec "jumps(g start stop, ratio(@))"
        foreach val in 2.0 2e0 "" {
            local opt = subinstr(`"`spec'"', "@", "`val'", 1)
            capture noisily dataprobe, `opt' gatesonly warn
            local rc = _rc
            if "`val'" == "" assert `rc' == 198
            else {
                assert `rc' == 0
                assert r(n_violations) == ("`route'" == "events")
            }
        }
    }
    local rc = _rc
    if `rc' {
        local ++fail
        display as error "FAIL: numeric `route' inputs (rc=`rc')"
    }
    else {
        local ++pass
        display as result "PASS: numeric `route' inputs"
    }
}

**# A narrower comparison cannot supersede a failure outside its selection
foreach route in narrow different reordered restored {
    local ++tests
    capture noisily {
        quietly dataqa set clear
        clear
        quietly set obs 7
        generate long id = _n
        generate double x = id
        generate byte z = 1
        tempname base
        frame copy `c(frame)' `base'
        tempfile lg
        quietly dataqa set ledger("`lg'") run(now) collect
        local first ""
        local second ""
        if inlist("`route'", "different", "reordered") local first "id x"
        if "`route'" == "narrow" local second "id"
        if "`route'" == "different" local second "id z"
        if "`route'" == "reordered" local second "x id"
        if "`route'" == "restored" drop x
        else quietly recast float x
        dataprobe `first', gatesonly compare(`base') name(ds)
        assert r(n_violations) == 1
        if "`route'" == "restored" generate double x = id
        if "`route'" == "reordered" quietly recast double x
        dataprobe `second', gatesonly compare(`base') name(ds)
        assert r(n_violations) == 0
        capture dataqa assert
        local rejected = _rc
        local same = inlist("`route'", "reordered", "restored")
        use "`lg'", clear
        confirm variable variable scope status
        assert _N == 2 & status[1] == "fail" & status[2] == "pass"
        assert `rejected' == cond(`same', 0, 9)
        assert (scope[1] == scope[2] & variable[1] == variable[2]) == `same'
    }
    local rc = _rc
    quietly dataqa set clear
    if `rc' {
        local ++fail
        display as error "FAIL: compare selection `route' (rc=`rc')"
    }
    else {
        local ++pass
        display as result "PASS: compare selection `route'"
    }
}

**# Numerically identical thresholds name one gate even at double precision
foreach route in reconcile bysum lag intervals events jumps complete {
    local ++tests
    capture noisily {
        quietly dataqa set clear
        clear
        quietly set obs 2
        generate byte g = 1
        generate byte id = _n
        generate double x = 1
        generate double start = 0
        generate double stop = 1
        tempfile lg ref
        quietly save "`ref'"
        quietly dataqa set ledger("`lg'") run(now) collect
        * collect-mode calls print their failing gates; silent here, the
        * r() and ledger asserts below carry the test
        capture {
            foreach i in 1 2 {
                quietly replace x = cond(`i' == 1, 3, 1) in 2
                quietly replace start = (`i' == 1) in 2
                local tol : word `i' of .1 0.10
                local cut : word `i' of 1.0000000000000002 1.00000000000000020
                if inlist("`route'", "reconcile", "bysum") {
                    local by = cond("`route'" == "bysum", "by(g)", "")
                    dataprobe, gatesonly reconcile("`ref'", sum(x) `by' tol(`tol')) name(ds)
                }
                if "`route'" == "lag" dataprobe, gatesonly keyset(id using "`ref'", asof(start start) maxlag(`tol') maxstale(0)) name(ds)
                if "`route'" == "intervals" {
                    quietly replace start = cond(`i' == 1, 3, 1) in 2
                    quietly replace stop = 4 in 2
                    dataprobe, gatesonly intervals(g start stop, contiguous tol(`cut')) name(ds)
                }
                if "`route'" == "events" {
                    quietly replace x = (`i' == 2)
                    dataprobe, gatesonly events(x: g, min(`cut')) name(ds)
                }
                if "`route'" == "jumps" dataprobe, gatesonly jumps(g id x, ratio(`cut')) name(ds)
                if "`route'" == "complete" {
                    local lim : word `i' of .10000000000000002 0.100000000000000020
                    quietly replace x = cond(`i' == 1, ., 1)
                    dataprobe, gatesonly complete(x, min(`lim')) name(ds)
                }
                if "`route'" == "jumps" assert r(n_reviews) == 1
                else assert r(n_violations) == (`i' == 1) * (1 + ("`route'" == "bysum"))
            }
        }
        if _rc exit _rc
        capture noisily dataqa assert
        local rejected = _rc
        local removed = r(n_superseded)
        use "`lg'", clear
        confirm variable seq expected status
        assert `rejected' == 0
        assert `removed' == _N / 2
        assert expected == expected[_n + _N / 2] if seq == 1
    }
    local rc = _rc
    quietly dataqa set clear
    if `rc' {
        local ++fail
        display as error "FAIL: equivalent `route' thresholds (rc=`rc')"
    }
    else {
        local ++pass
        display as result "PASS: equivalent `route' thresholds"
    }
}

local qa_result "RESULT: test_review_checks tests=`tests' pass=`pass' fail=`fail'"
include _qa_result.do
log close main
if `fail' exit 1
