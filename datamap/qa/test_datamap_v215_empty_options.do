*! test_datamap_v215_empty_options.do  2026/12/17
*! datamap: a string or varlist option that asks for a check stops when typed empty
*! Author: Timothy P Copeland, Karolinska Institutet
*
*   R-DM-1  dataprobe's gate, band, and review options, by(), over(),
*           checks(), compare(), and diff(); the reconcile() ids() sum()
*           by(), intervals() event(), sets() index(), smallcells() id()
*           by() margins(), and bands() entries; dataqa assert expect() and
*           baseline(); dataqa assert and compare baseledger(); dataqa
*           compare baseline(); dataprobe config() and single(); datamap
*           placeholders(), detect(), quality(), config(), and the input
*           options single(), directory(), filelist(), manifest(): empty,
*           blank, quoted-empty, and an unset macro give r(198).  Before 2.1.5 each read as omitted and the
*           check was dropped at rc 0.
*   Config  a numeric key (or datamap's detect) with no value is r(198)
*           unless the command line sets it; a key the command does not
*           read is still ignored.
*   Kept    empties whose omission is documented keep working: id(),
*           exclude(), the classification lists, topvalues() id(), and
*           coverage() unit() on a daily date.
*   Each empty form is paired with the same call carrying a value (failing
*   where a failing value exists, so a dropped check would show) and the
*   same call without the option.
version 16.0
clear all
set more off
set varabbrev off
set linesize 255
capture log close _all
log using "test_datamap_v215_empty_options.log", replace text name(main)
local qa_dir "`c(pwd)'"
tempfile base
local W "`base'_eo215"
capture mkdir "`W'"
do _datamap_qa_install.do "`2'"
global TC 0
global PASS 0
global FAIL 0
global DATAMAP_DQ ""
capture program drop _eo
program define _eo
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

* _eo_trio <good rc> "<before>" "<option>" "<value>" "<after>"
* before option(value) after gives <good rc>; before after gives 0 (omitted);
* every empty spelling gives 198.
capture program drop _eo_trio
program define _eo_trio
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
    _eo_empty `"`before'"' "`option'" `"`after'"'
end

* _eo_empty "<before>" "<option>" "<after>": every empty spelling is 198
capture program drop _eo_empty
program define _eo_empty
    version 16.0
    args before option after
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

**# Fixtures
* mem: 40 rows, two per id; g has a cell of 7; y has 4 missing; s is "a"
quietly cd "`W'"
clear
quietly set obs 40
generate int id = ceil(_n / 2)
generate double mdate = 21900 + _n
format mdate %td
generate byte g = cond(_n <= 7, 1, 2)
generate double x = _n
generate double y = cond(_n < 5, ., _n)
generate str1 s = "a"
* intervals: [0,10) then [10,20) per id, the event on the first
generate double start = cond(mod(_n, 2), 0, 10)
generate double stop = start + 10
generate byte ev = mod(_n, 2)
* sets: each id a set of one exposed and one unexposed row, the index
* date differing within the set
generate byte ex = mod(_n, 2)
generate double idx = _n
quietly save mem.dta, replace
* rec_ids: one id fewer, same rows
quietly replace id = 2 in 1/2
quietly save rec_ids.dta, replace
* rec_sum: x one higher in row 1
use mem.dta, clear
quietly replace x = x + 1 in 1
quietly save rec_sum.dta, replace
* rec_by: g of rows 1 and 8 swapped, so the pooled sum of x is kept and the
* group sums are not
use mem.dta, clear
quietly replace g = 2 in 1
quietly replace g = 1 in 8
quietly save rec_by.dta, replace

**# dataprobe: top-level gate, band, and review options
local trios `"isid|id"'
local trios `"`trios' "require|nosuchvar" "notmissing|y" "inrange|x 1 10""'
local trios `"`trios' "allowed|g 1" "forbid|g 2" "regex|s ^b" "notvalues|g 2""'
local trios `"`trios' "rule|r1: x < 5" "byrule|id: r2: _N == 1" "stat|mean x 100 200""'
local trios `"`trios' "binary|g" "events|ev: g, min(30)" "constant|id: x""'
local trios `"`trios' "review|r3: x > 5" "heaping|mdate" "groupstat|mean x, by(g)""'
local trios `"`trios' "complete|x y, min(.99)" "jumps|id mdate x" "keyset|id using rec_ids.dta""'
local trios `"`trios' "reconcile|rec_sum.dta, sum(x)" "intervals|id start stop, event(ev)""'
local trios `"`trios' "sets|id ex, k(1) index(idx)" "coverage|mdate 21900 21950, gap(100)""'
local trios `"`trios' "bands|stat(mean x 100 200)" "by|g" "over|g""'
foreach t of local trios {
    gettoken opt val : t, parse("|")
    local val = substr(`"`val'"', 2, .)
    use mem.dta, clear
    * the gates fail with these values (rc 9); review items, groupstat()
    * without band(), complete() of x alone, jumps(), coverage(), and by()
    * print and pass
    local good = cond(inlist("`opt'", "review", "heaping", "groupstat", "jumps", "coverage", "by", "over"), 0, 9)
    capture noisily _eo_trio `good' "dataprobe x, gatesonly" "`opt'" `"`val'"' ""
    _eo `=_rc' "dataprobe `opt'(): `val'"
}

* abbreviations are caught as the full name
capture noisily {
    use mem.dta, clear
    foreach o in req notmiss all for notv bin recon small comp check {
        capture quietly dataprobe x, gatesonly `o'()
        assert _rc == 198
    }
    * complete() needs 8 letters: comp() is compare()
    capture quietly dataprobe x, gatesonly compare(mem.dta)
    assert _rc == 0
}
_eo `=_rc' "dataprobe: abbreviated empty options are refused"

* checks(), compare(), diff(): a file or frame asked for and not named
capture noisily {
    use mem.dta, clear
    quietly dataprobe x, gatesonly isid(x) makespec(spec.dta, replace)
    quietly dataprobe x, snapshot(base, replace)
    foreach o in checks compare diff {
        _eo_empty "dataprobe x, gatesonly" "`o'" ""
    }
    quietly dataprobe x, gatesonly checks(spec.dta)
    quietly dataprobe x, gatesonly compare(mem.dta)
    quietly dataprobe x, diff(base)
    capture frame drop base
}
_eo `=_rc' "dataprobe checks(), compare(), diff(): refused when empty, run when named"

* the unset-macro harm: isid(`v') reported every gate passed
capture noisily {
    use mem.dta, clear
    local v
    tempfile out
    log using "`out'", replace text name(eo)
    capture noisily dataprobe x, gatesonly isid(`v')
    local erc = _rc
    log close eo
    assert `erc' == 198
    mata: st_local("said", strofreal(sum(strpos(cat(st_local("out")), "isid() is empty") :> 0)))
    assert `said' == 1
}
local crc = _rc
capture log close eo
_eo `crc' "an unset macro in isid() names the option and stops"

**# dataprobe: suboptions that ask for a check
use mem.dta, clear
capture noisily _eo_trio 9 "dataprobe, gatesonly reconcile(rec_ids.dta, n" "ids" "id" ")"
_eo `=_rc' "reconcile() ids()"
use mem.dta, clear
capture noisily _eo_trio 9 "dataprobe, gatesonly reconcile(rec_sum.dta, n" "sum" "x" ")"
_eo `=_rc' "reconcile() sum()"
use mem.dta, clear
capture noisily _eo_trio 9 "dataprobe, gatesonly reconcile(rec_by.dta, sum(x)" "by" "g" ")"
_eo `=_rc' "reconcile() by(): the group sums fail, the pooled sum passes"
use mem.dta, clear
capture noisily _eo_trio 9 "dataprobe, gatesonly intervals(id start stop, contiguous" "event" "ev" ")"
_eo `=_rc' "intervals() event()"
use mem.dta, clear
capture noisily _eo_trio 9 "dataprobe, gatesonly sets(id ex, k(1)" "index" "idx" ")"
_eo `=_rc' "sets() index()"
capture noisily {
    clear
    quietly set obs 6
    generate int id = _n
    generate byte g = 1 + (_n > 3)
    generate int n = cond(_n == 1, 0, 10 * _n)
    quietly dataprobe, gatesonly mincell(5) smallcells(n)
    foreach o in id by margins mar {
        _eo_empty "dataprobe, gatesonly mincell(5) smallcells(n," "`o'" ")"
    }
    * microdata form: n>0 holds on 2 rows of g 1 and 3 of g 2, so by(g)
    * finds small cells
    capture quietly dataprobe, gatesonly mincell(5) smallcells(n>0, by(g))
    assert _rc == 9
}
_eo `=_rc' "smallcells() id(), by(), margins(): refused when empty"

* bands(): every band family typed empty
capture noisily {
    use mem.dta, clear
    foreach o in stat inrange coverage groupstat heaping complete {
        _eo_empty "dataprobe, gatesonly bands(expectn(40)" "`o'" ")"
    }
    capture quietly dataprobe, gatesonly bands(expectn(40) stat(mean x 100 200))
    assert _rc == 9
    quietly dataprobe, gatesonly bands(expectn(40) stat(mean x 100 200)) bandwarn
    quietly dataprobe, gatesonly bands(expectn(40))
}
_eo `=_rc' "bands(): an empty band is refused; a given band still fails"

**# dataqa assert and compare
capture noisily {
    use mem.dta, clear
    capture erase led.dta
    quietly dataprobe x, gatesonly notmissing(x) ledger(led.dta, run(r0)) name(a)
    quietly dataprobe x, gatesonly notmissing(x) ledger(led.dta, run(r0)) name(b)
    quietly dataprobe x, gatesonly notmissing(x) ledger(led.dta, run(r1)) name(a)
}
_eo `=_rc' "fixture: ledger with run r0 (a, b) and r1 (a)"
capture noisily _eo_trio 9 "dataqa assert using led.dta, run(r1)" "expect" "zz" ""
_eo `=_rc' "dataqa assert expect()"
capture noisily _eo_trio 9 "dataqa assert using led.dta, run(r1)" "baseline" "r0" ""
_eo `=_rc' "dataqa assert baseline(): b is missing from r1"
capture noisily {
    _eo_trio 0 "dataqa compare using led.dta, run(r1)" "baseline" "r0" ""
    quietly dataqa compare using led.dta, run(r1) baseline(r0)
    assert r(compared) == 1
    quietly dataqa compare using led.dta, run(r1)
    assert r(compared) == 0
    capture quietly dataqa assert using led.dta, run(r1) exp()
    assert _rc == 198
    capture quietly dataqa compare using led.dta, run(r1) base()
    assert _rc == 198
    * optional() and pending() exempt; empty means no exemption
    capture quietly dataqa assert using led.dta, run(r1) baseline(r0) optional()
    assert _rc == 9
    quietly dataqa assert using led.dta, run(r1) baseline(r0) optional(b)
}
_eo `=_rc' "dataqa compare baseline(): refused when empty; optional() empty still runs"

**# dataqa assert and compare: baseledger()
* oth.dta holds run r0 of a alone, with 20 rows in place of 40; with
* baseledger() the comparison reads that ledger, without it the current one
capture noisily {
    use mem.dta, clear
    capture erase oth.dta
    quietly keep in 1/20
    quietly dataprobe x, gatesonly notmissing(x) ledger(oth.dta, run(r0)) name(a)
    use mem.dta, clear
    _eo_trio 0 "dataqa compare using led.dta, run(r1) baseline(r0)" "baseledger" "oth.dta" ""
    * the named ledger is the one compared: its 20 rows against 40 now are
    * flagged, which the current ledger's r0 (40 rows) does not do
    foreach w in oth cur {
        tempfile out_`w'
        local bl = cond("`w'" == "oth", "baseledger(oth.dta)", "")
        log using "`out_`w''", replace text name(eo)
        dataqa compare using led.dta, run(r1) baseline(r0) `bl'
        local cmp = r(compared)
        log close eo
        assert `cmp' == 1
        mata: st_local("n20_`w'", strofreal(sum(strpos(cat(st_local("out_`w'")), "20 -> 40") :> 0)))
    }
    assert `n20_oth' == 1 & `n20_cur' == 0
    _eo_empty "dataqa compare using led.dta, run(r1) baseline(r0)" "baseled" ""
    * assert: against oth.dta's r0 only a exists, so nothing is missing;
    * against the current ledger b is missing (exit 9)
    quietly dataqa assert using led.dta, run(r1) baseline(r0) baseledger(oth.dta)
    capture quietly dataqa assert using led.dta, run(r1) baseline(r0)
    assert _rc == 9
    _eo_empty "dataqa assert using led.dta, run(r1) baseline(r0)" "baseledger" ""
}
local brc = _rc
capture log close eo
_eo `brc' "dataqa assert and compare baseledger(): refused when empty"
capture erase oth.dta

**# config() and the input options
* typed empty, config() left its exclude list unapplied and an input option
* read as the data in memory
capture noisily {
    use mem.dta, clear
    tempname fh
    file open `fh' using cfx.txt, write text replace
    file write `fh' "exclude = s" _n
    file close `fh'
    quietly dataprobe, config(cfx.txt)
    assert strpos(" `r(excluded_vars)' ", " s ") > 0
    quietly dataprobe
    assert strpos(" `r(excluded_vars)' ", " s ") == 0
    _eo_empty "dataprobe," "config" ""
    _eo_empty "dataprobe," "conf" ""
    _eo_trio 0 "dataprobe," "single" "mem.dta" ""
    _eo_empty "dataprobe," "sing" ""
    quietly datamap, output(dm.md) config(cfx.txt)
    assert strpos(" `r(excluded_vars)' ", " s ") > 0
    _eo_trio 0 "datamap, output(dm.md)" "config" "cfx.txt" ""
    file open `fh' using man.txt, write text replace
    file write `fh' "mem.dta" _n
    file close `fh'
    foreach o in single:mem.dta filelist:mem directory:. manifest:man.txt {
        gettoken on ov : o, parse(":")
        local ov = substr("`ov'", 2, .)
        _eo_trio 0 "datamap, output(dm.md)" "`on'" "`ov'" ""
        quietly datamap, output(dm.md) `on'(`ov')
        assert "`r(mode)'" == "`on'"
    }
    foreach o in dir file man conf {
        _eo_empty "datamap, output(dm.md)" "`o'" ""
    }
}
_eo `=_rc' "config(), single(), directory(), filelist(), manifest(): refused when empty"
capture erase dm.md
capture erase cfx.txt
capture erase man.txt

**# datamap: placeholders(), detect(), quality()
capture noisily {
    use mem.dta, clear
    quietly datamap, single(mem.dta) output(dm.md) quality placeholders(99)
    _eo_empty "datamap, single(mem.dta) output(dm.md) quality" "placeholders" ""
    _eo_empty "datamap, single(mem.dta) output(dm.md)" "detect" ""
    _eo_empty "datamap, single(mem.dta) output(dm.md)" "quality" ""
    _eo_empty "datamap, single(mem.dta) output(dm.md)" "qu" ""
    quietly datamap, single(mem.dta) output(dm.md) detect(panel)
    quietly datamap, single(mem.dta) output(dm.md) quality(strict)
    quietly datamap, single(mem.dta) output(dm.md) quality
    * the quality section is written only when asked for
    mata: st_local("q", strofreal(sum(strpos(cat("dm.md"), "Candidates (not applied)") :> 0)))
    assert `q' >= 1
}
_eo `=_rc' "datamap placeholders(), detect(), quality(): refused when empty"
capture erase dm.md

**# config(): blank keys
capture noisily {
    use mem.dta, clear
    tempname fh
    foreach k in maxcat mincell samples uniqcap detect {
        file open `fh' using cfg.txt, write text replace
        file write `fh' "title = t" _n "`k' =" _n
        file close `fh'
        tempfile out
        log using "`out'", replace text name(eo)
        capture noisily datamap, single(mem.dta) output(dm.md) config(cfg.txt)
        local erc = _rc
        log close eo
        assert `erc' == 198
        mata: st_local("said", strofreal(sum(strpos(cat(st_local("out")), "config(): `k' has no value") :> 0)))
        assert `said' == 1
    }
    * the command line overrides the blank key, as it overrides any key
    file open `fh' using cfg.txt, write text replace
    file write `fh' "maxcat =" _n "detect =" _n
    file close `fh'
    quietly datamap, single(mem.dta) output(dm.md) config(cfg.txt) maxcat(10) autodetect
    * a later value replaces the blank, as a later key wins
    file open `fh' using cfg.txt, write text replace
    file write `fh' "maxcat =" _n "maxcat = 10" _n
    file close `fh'
    quietly datamap, single(mem.dta) output(dm.md) config(cfg.txt)
    foreach k in rare outliers mincell maxfreq {
        file open `fh' using cfg.txt, write text replace
        file write `fh' "`k' =" _n
        file close `fh'
        capture quietly dataprobe x, config(cfg.txt)
        assert _rc == 198
        quietly dataprobe x, config(cfg.txt) `k'(3)
    }
    * dataprobe does not read uniqcap or detect, and still ignores them
    file open `fh' using cfg.txt, write text replace
    file write `fh' "uniqcap =" _n "detect =" _n "rare = 3" _n
    file close `fh'
    quietly dataprobe x, config(cfg.txt)
}
local crc = _rc
capture log close eo
_eo `crc' "config(): a blank numeric key or detect is r(198) unless the command line sets it"
capture erase dm.md
capture erase cfg.txt

**# Documented empties keep working
capture noisily {
    use mem.dta, clear
    foreach o in id exclude continuous categorical date {
        quietly dataprobe x, `o'()
    }
    quietly dataprobe, topvalues(g, id())
    * coverage() unit() empty on a daily date is unit(date), the default
    capture quietly dataprobe, gatesonly coverage(mdate 21900 21950, gap(100) unit())
    local r1 = _rc
    capture quietly dataprobe, gatesonly coverage(mdate 21900 21950, gap(100) unit(date))
    assert _rc == `r1' & `r1' == 0
    * and is refused on a variable that needs a unit
    format mdate %9.0g
    capture quietly dataprobe, gatesonly coverage(mdate 21900 21950, gap(100) unit())
    assert _rc == 198
    * text that only looks like an empty option is not one
    use mem.dta, clear
    quietly dataprobe x, gatesonly rule("isid() text": x > 0)
    quietly datamap, single(mem.dta) output(dm.md) title("detect() and quality()")
}
_eo `=_rc' "documented empties keep working; quoted look-alikes are not options"
capture erase dm.md

**# Cleanup
quietly cd "`qa_dir'"
macro drop DATAMAP_DQ
foreach f in mem rec_ids rec_sum rec_by led spec {
    capture erase "`W'/`f'.dta"
}
display as result "Results: $PASS/$TC passed, $FAIL failed"
local qa_result "RESULT: test_datamap_v215_empty_options tests=$TC pass=$PASS fail=$FAIL"
include _qa_result.do
log close main
if $FAIL > 0 exit 1
