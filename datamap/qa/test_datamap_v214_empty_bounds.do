*! test_datamap_v214_empty_bounds.do  2026/12/16
*! datamap: a bound typed with empty parentheses stops; an omitted one does not
*! Author: Timothy P Copeland, Karolinska Institutet
*
*   DM-1  dataprobe maxcat() maxfreq() rare() mincell() outliers() expectn()
*         tol(), bands(expectn()), dataqa set mincell(), dataqa flow report
*         mincell(): empty, blank, quoted-empty, and an unset macro give
*         r(198); the omitted option keeps its default
*   DM-2  keyset() maxlag() maxnone() maxmulti() maxties() maxstale();
*         complete() min(); groupstat() min() and band(), with one statistic
*         and with several; heaping() max(); coverage() dropoff() endq()
*   Each empty form is paired with the same call carrying a value and the
*   same call without the option, so a refusal for another reason cannot pass.
version 16.0
clear all
set more off
set varabbrev off
set linesize 255
capture log close _all
log using "test_datamap_v214_empty_bounds.log", replace text name(main)
local qa_dir "`c(pwd)'"
tempfile base
local W "`base'_eb214"
capture mkdir "`W'"
do _datamap_qa_install.do "`2'"
global TC 0
global PASS 0
global FAIL 0
capture program drop _eb
program define _eb
    args rc desc
    global TC = $TC + 1
    if `rc' == 0 {
        global PASS = $PASS + 1
        display as result `"PASS: `desc'"'
    }
    else {
        global FAIL = $FAIL + 1
        display as error `"FAIL (rc `rc'): `desc'"'
    }
end

* _eb_trio <good rc> "<before>" "<option>" "<value>" "<after>"
* before option(value) after gives <good rc>; before after gives 0 (omitted);
* every empty spelling gives 198.
capture program drop _eb_trio
program define _eb_trio
    version 16.0
    args good before option value after
    capture quietly `before' `option'(`value') `after'
    if _rc != `good' {
        display as error "with a value: rc `=_rc', expected `good'"
        exit 9
    }
    capture quietly `before' `after'
    if _rc {
        display as error "omitted: rc `=_rc', expected 0"
        exit 9
    }
    local unset
    local bad 0
    forvalues k = 1/4 {
        if `k' == 1 local line `"`before' `option'() `after'"'
        if `k' == 2 local line `"`before' `option'(  ) `after'"'
        if `k' == 3 local line `"`before' `option'("") `after'"'
        if `k' == 4 local line `"`before' `option'(`unset') `after'"'
        capture quietly `line'
        local erc = _rc
        display as text `"    rc `erc'  `line'"'
        if `erc' != 198 local bad 1
    }
    if `bad' exit 9
end

**# Fixture: 40 rows, two per id, a cell of 7 in g
quietly cd "`W'"
quietly set obs 40
generate int id = ceil(_n / 2)
generate double mdate = 21900 + _n
format mdate %td
generate byte g = cond(_n <= 7, 1, 2)
generate double x = _n
generate double y = cond(_n < 5, ., _n)
quietly save mem.dta, replace
preserve
keep id
quietly duplicates drop
quietly drop if id > 18
generate double udate = 21890 + id
quietly save ref.dta, replace
restore

**# DM-1: dataprobe
foreach o in "maxcat 10" "maxfreq 5" "rare 3" "mincell 3" "outliers 3" "maxc 10" "minc 3" "out 3" {
    local opt : word 1 of `o'
    local val : word 2 of `o'
    use mem.dta, clear
    capture noisily _eb_trio 0 "dataprobe g x," "`opt'" "`val'" ""
    _eb `=_rc' "dataprobe `opt'()"
}
use mem.dta, clear
capture noisily _eb_trio 9 "dataprobe, gatesonly isid(mdate)" "expectn" "41" ""
_eb `=_rc' "dataprobe expectn(): a gate that fails at 41 is not dropped when empty"
use mem.dta, clear
capture noisily _eb_trio 0 "dataprobe x, compare(mem.dta)" "tol" "0 .1" ""
_eb `=_rc' "dataprobe tol()"

capture noisily {
    use mem.dta, clear
    foreach f in "expectn()" "expectn( )" {
        capture quietly dataprobe, gatesonly bands(`f')
        assert _rc == 198
    }
    capture quietly dataprobe, gatesonly bands(expectn(30 35))
    assert _rc == 9
    quietly dataprobe, gatesonly bands(expectn(30 45))
    quietly dataprobe, gatesonly bands(complete(x, min(1)))
}
_eb `=_rc' "dataprobe bands(expectn())"

* The reported harm: an unset macro in mincell() printed the cell of 7.
capture noisily {
    use mem.dta, clear
    local m
    tempfile out
    log using "`out'", replace text name(eb)
    capture noisily dataprobe g, maskrare mincell(`m')
    local erc = _rc
    log close eb
    assert `erc' == 198
    mata: st_local("shown", strofreal(sum(strpos(cat(st_local("out")), "17.5%") :> 0)))
    assert `shown' == 0
    mata: st_local("said", strofreal(sum(strpos(cat(st_local("out")), "mincell() is empty") :> 0)))
    assert `said' == 1
    quietly dataprobe g, maskrare mincell(10)
    assert r(mincell) == 10
    quietly dataprobe g, maskrare
    assert r(N) == 40
}
local crc = _rc
capture log close eb
_eb `crc' "an unset macro in mincell() prints no cell and names the option"

* Text that only looks like an empty option is not one, and Stata allows a
* blank between an option and its parentheses.
capture noisily {
    use mem.dta, clear
    quietly dataprobe g, rule("mincell() text": x > 0)
    quietly dataprobe g if inlist(g, 1, 2), maxcat(10) mincell (3)
    assert r(mincell) == 3
    capture quietly dataprobe g, mincell ()
    assert _rc == 198
}
_eb `=_rc' "empty parentheses inside quotes are not an option; a spaced option is"

**# DM-1: dataqa
global DATAMAP_DQ ""
capture noisily {
    foreach f in "mincell()" "mincell( )" `"mincell("")"' "minc()" {
        capture quietly dataqa set, maskrare `f'
        assert _rc == 198
        assert `"$DATAMAP_DQ"' == ""
    }
    quietly dataqa set, maskrare mincell(10)
    assert `"$DATAMAP_DQ"' == "maskrare mincell(10)"
    quietly dataqa set, maskrare
    assert `"$DATAMAP_DQ"' == "maskrare"
}
_eb `=_rc' "dataqa set mincell(): refused, session defaults untouched"
global DATAMAP_DQ ""

capture noisily {
    use mem.dta, clear
    quietly dataqa set ledger(fl.dta) run(r1) mincell(8)
    quietly dataqa flow step all
    quietly drop in 1/3
    quietly dataqa flow step kept
    foreach f in "mincell()" "mincell( )" `"mincell("")"' {
        capture quietly dataqa flow report, `f'
        assert _rc == 198
    }
    quietly dataqa flow report, mincell(4)
    assert r(mincell) == 4
    quietly dataqa flow report
    assert r(mincell) == 8 & "`r(flow)'" == "main" & "`r(run)'" == "r1"
    quietly dataqa set clear
    quietly dataqa flow report, ledger(fl.dta) run(r1)
    assert r(mincell) == 5
}
_eb `=_rc' "dataqa flow report mincell(): refused; omitted takes the session value, then 5"
global DATAMAP_DQ ""

**# DM-2: keyset() gates
foreach o in "maxlag 400" "maxnone 1" "maxmulti 1" "maxties 1" "maxstale 1" {
    local opt : word 1 of `o'
    local val : word 2 of `o'
    local lag = cond("`opt'" == "maxlag", "", "maxlag(3)")
    use mem.dta, clear
    capture noisily _eb_trio 0 "dataprobe, gatesonly keyset(id using ref, superset asof(mdate udate) `lag'" "`opt'" "`val'" ")"
    _eb `=_rc' "keyset() `opt'()"
}
* ids 19 and 20 are not in the file: 4 of 40 rows have no match.
use mem.dta, clear
capture noisily _eb_trio 9 "dataprobe, gatesonly keyset(id using ref, superset asof(mdate udate)" "maxnone" ".05" ")"
_eb `=_rc' "keyset() maxnone(): a gate that fails at .05 is not dropped when empty"

**# DM-2: complete(), groupstat(), heaping(), coverage()
use mem.dta, clear
capture noisily _eb_trio 9 "dataprobe, gatesonly complete(x y," "min" ".99" ")"
_eb `=_rc' "complete() min()"
use mem.dta, clear
capture noisily _eb_trio 0 "dataprobe, gatesonly groupstat(mean y, by(g)" "min" "3" ")"
_eb `=_rc' "groupstat() min()"
use mem.dta, clear
capture noisily _eb_trio 9 "dataprobe, gatesonly groupstat(mean y, by(g)" "band" "50 100" ")"
_eb `=_rc' "groupstat() band()"
use mem.dta, clear
capture noisily _eb_trio 0 "dataprobe, gatesonly groupstat(mean sd: y, by(g)" "min" "3" ")"
_eb `=_rc' "groupstat() min(), several statistics"
use mem.dta, clear
capture noisily _eb_trio 9 "dataprobe, gatesonly heaping(mdate," "max" "0 0 0" ")"
_eb `=_rc' "heaping() max()"
* dropoff() compares calendar years: 20 dates in each of 2015 to 2020
clear
quietly set obs 120
generate double ydate = mdy(1 + mod(_n, 12), 15, 2015 + floor((_n - 1) / 20))
format ydate %td
capture noisily _eb_trio 0 "dataprobe, gatesonly coverage(ydate `=mdy(1,1,2015)' `=mdy(12,31,2020)', gap(400)" "dropoff" "50" ")"
_eb `=_rc' "coverage() dropoff()"
use mem.dta, clear
capture noisily _eb_trio 0 "dataprobe, gatesonly coverage(mdate 21900 21950, gap(100)" "endq" ".1" ")"
_eb `=_rc' "coverage() endq()"

capture noisily {
    use mem.dta, clear
    quietly dataprobe, gatesonly groupstat(mean y, by(g) min(3) band(0 100))
    quietly dataprobe, gatesonly groupstat(mean y, by(g) band(0 100))
    foreach f in "min(3) band()" "min() band(0 100)" {
        capture quietly dataprobe, gatesonly groupstat(mean y, by(g) `f')
        assert _rc == 198
    }
    quietly dataprobe, gatesonly keyset(id using ref, window(mdate mdate udate) maxmulti(1))
    quietly dataprobe, gatesonly keyset(id using ref, superset)
}
_eb `=_rc' "an empty bound beside a given one is refused; given pairs still run"

**# Cleanup
quietly cd "`qa_dir'"
macro drop DATAMAP_DQ
foreach f in mem ref fl {
    capture erase "`W'/`f'.dta"
}
display as result "Results: $PASS/$TC passed, $FAIL failed"
local qa_result "RESULT: test_datamap_v214_empty_bounds tests=$TC pass=$PASS fail=$FAIL"
include _qa_result.do
log close main
if $FAIL > 0 exit 1
