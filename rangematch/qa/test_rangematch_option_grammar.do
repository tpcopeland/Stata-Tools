* test_rangematch_option_grammar.do
* Phase 2 public-contract regressions:
*   RM-I03  keepusing() is a real Stata varlist (wildcards, ranges, _all)
*   RM-I04  an explicitly empty required argument fails rc=198
*   RM-I05  missing(drop) emptying the using side honours unmatched()
*   RM-I07  r(saving) names the file that actually exists
*
* All of these FAIL on the shipped 1.3.3 code.

quietly do "`c(pwd)'/_rangematch_qa_common.do"
_rm_qa_bootstrap
clear all
version 16.1
set varabbrev off

local cwd "`c(pwd)'"
local cwd_len = strlen("`cwd'")
if substr("`cwd'", `cwd_len' - 2, 3) == "/qa" {
    local qa_dir "`cwd'"
    local pkg_dir = substr("`cwd'", 1, `cwd_len' - 3)
}
else {
    local pkg_dir "`cwd'"
    local qa_dir "`pkg_dir'/qa"
}


local test_count = 0
local pass_count = 0
local fail_count = 0
local failed_tests ""

capture program drop _rm_mk_master
program define _rm_mk_master
    clear
    quietly set obs 1
    quietly gen double mlow = 0
    quietly gen double mhigh = 10
end

capture program drop _rm_mk_using
program define _rm_mk_using
    clear
    quietly set obs 2
    quietly gen double key = _n
    quietly gen double x1 = 10
    quietly gen double x2 = 20
    quietly gen double y1 = 30
end

**# T1: RM-I04 -- every required-argument option rejects an empty argument
local ++test_count
capture noisily {
    _rm_mk_using
    tempfile u
    quietly save "`u'"
    foreach opt in "missing()" "assert()" "closed()" "nearest()" "ties()" ///
            "unmatched()" "keepusing()" "by()" "generate()" "distance()" ///
            "masterid()" "usingid()" "frame()" "seed()" "overlap()" "saving()" {
        _rm_mk_master
        capture rangematch key mlow mhigh using "`u'", `opt'
        if _rc != 198 {
            display as error "  `opt' gave rc=`_rc', expected 198"
        }
        assert _rc == 198
    }
}
if _rc == 0 {
    local ++pass_count
    display as result "PASS: empty required arguments fail rc=198"
}
else {
    local ++fail_count
    local failed_tests "`failed_tests' T1_empty_args"
    display as error "FAIL: empty required arguments"
}

**# T2: RM-I04 -- abbreviated option names are screened too
local ++test_count
capture noisily {
    _rm_mk_using
    tempfile u
    quietly save "`u'"
    foreach opt in "miss()" "missi()" "as()" "sav()" "keepu()" ///
            "unmatch()" "near()" "gen()" "dist()" {
        _rm_mk_master
        capture rangematch key mlow mhigh using "`u'", `opt'
        if _rc != 198 {
            display as error "  `opt' gave rc=`_rc', expected 198"
        }
        assert _rc == 198
    }
}
if _rc == 0 {
    local ++pass_count
    display as result "PASS: abbreviated empty options fail rc=198"
}
else {
    local ++fail_count
    local failed_tests "`failed_tests' T2_empty_abbrev"
    display as error "FAIL: abbreviated empty options"
}

**# T3: RM-I04 -- the real-world trap: a macro that expanded to nothing
local ++test_count
capture noisily {
    _rm_mk_using
    tempfile u
    quietly save "`u'"
    local policy ""
    _rm_mk_master
    capture rangematch key mlow mhigh using "`u'", missing(`policy')
    assert _rc == 198
    * whitespace-only is equally empty
    _rm_mk_master
    capture rangematch key mlow mhigh using "`u'", missing(  )
    assert _rc == 198
}
if _rc == 0 {
    local ++pass_count
    display as result "PASS: macro-expanded empty argument fails rc=198"
}
else {
    local ++fail_count
    local failed_tests "`failed_tests' T3_macro_empty"
    display as error "FAIL: macro-expanded empty argument"
}

**# T4: RM-I04 -- NO false positives. The screen must not reject valid calls.
*       prefix()/suffix() are legitimately empty; a quoted path may contain
*       text that looks like an empty option; saving() with a quoted path and
*       no suboption must survive (masking quotes with spaces broke this).
local ++test_count
capture noisily {
    _rm_mk_using
    tempfile u
    quietly save "`u'"

    * Each variant below is accepted syntax over the SAME fixture (a single
    * master row [0,10], two using keys 1 and 2, both in range), so every
    * call must actually match both using rows -- not merely return rc=0.
    _rm_mk_master
    rangematch key mlow mhigh using "`u'"
    assert r(N_pairs) == 2

    _rm_mk_master
    rangematch key mlow mhigh using "`u'", missing(drop) closed(both) ///
        unmatched(master)
    assert r(N_pairs) == 2

    _rm_mk_master
    rangematch key mlow mhigh using "`u'", prefix() suffix() missing(drop)
    assert r(N_pairs) == 2

    _rm_mk_master
    rangematch key mlow mhigh using "`u'", generate(by_flag)
    assert r(N_pairs) == 2

    _rm_mk_master
    rangematch key mlow mhigh using "`u'", missing( drop )
    assert r(N_pairs) == 2

    * quoted path containing literal option text with empty parens
    tempfile odd
    _rm_mk_master
    rangematch key mlow mhigh using "`u'", saving("`odd'", replace)
    assert r(N_pairs) == 2
    confirm file "`r(saving)'"

    _rm_mk_master
    rangematch key mlow mhigh using "`u'", usingid(src)
    assert r(N_pairs) == 2
}
if _rc == 0 {
    local ++pass_count
    display as result "PASS: valid calls are not rejected by the empty screen"
}
else {
    local ++fail_count
    local failed_tests "`failed_tests' T4_no_false_positives"
    display as error "FAIL: empty screen rejected a valid call"
}

**# T5: RM-I03 -- keepusing() expands wildcards, ranges, and _all
local ++test_count
capture noisily {
    _rm_mk_using
    tempfile u
    quietly save "`u'"

    _rm_mk_master
    rangematch key mlow mhigh using "`u'", keepusing(x*)
    local ku "`r(keepusing)'"
    assert "`ku'" == "x1 x2"
    confirm variable x1
    confirm variable x2
    capture confirm variable y1
    assert _rc != 0

    _rm_mk_master
    rangematch key mlow mhigh using "`u'", keepusing(x1-y1)
    local ku "`r(keepusing)'"
    assert "`ku'" == "x1 x2 y1"

    _rm_mk_master
    rangematch key mlow mhigh using "`u'", keepusing(_all)
    local ku "`r(keepusing)'"
    assert "`ku'" == "key x1 x2 y1"
}
if _rc == 0 {
    local ++pass_count
    display as result "PASS: keepusing() expands wildcard/range/_all"
}
else {
    local ++fail_count
    local failed_tests "`failed_tests' T5_keepusing_expand"
    display as error "FAIL: keepusing() varlist expansion"
}

**# T6: RM-I03 -- expanded names drive output naming (the r(198) x*_U bug)
local ++test_count
capture noisily {
    _rm_mk_using
    tempfile u
    quietly save "`u'"
    _rm_mk_master
    rangematch key mlow mhigh using "`u'", keepusing(x*) suffix(_U) all
    confirm variable x1_U
    confirm variable x2_U
    assert x1_U == 10
    assert x2_U == 20
}
if _rc == 0 {
    local ++pass_count
    display as result "PASS: expanded keepusing() builds valid output names"
}
else {
    local ++fail_count
    local failed_tests "`failed_tests' T6_keepusing_names"
    display as error "FAIL: expanded keepusing() output names"
}

**# T7: RM-I03 -- frame source, dry run, and a bad pattern
local ++test_count
capture noisily {
    capture frame drop rm_kg_src
    frame create rm_kg_src
    frame rm_kg_src {
        _rm_mk_using
    }
    _rm_mk_master
    rangematch key mlow mhigh using rm_kg_src, keepusing(x*)
    local ku "`r(keepusing)'"
    assert "`ku'" == "x1 x2"

    _rm_mk_using
    tempfile u
    quietly save "`u'"
    _rm_mk_master
    rangematch key mlow mhigh using "`u'", keepusing(x*) dryrun
    local ku "`r(keepusing)'"
    assert "`ku'" == "x1 x2"

    _rm_mk_master
    capture rangematch key mlow mhigh using "`u'", keepusing(qqq*)
    assert _rc != 0
    capture frame drop rm_kg_src
}
if _rc == 0 {
    local ++pass_count
    display as result "PASS: keepusing() frame/dryrun/bad-pattern behaviour"
}
else {
    local ++fail_count
    local failed_tests "`failed_tests' T7_keepusing_sources"
    display as error "FAIL: keepusing() sources"
}

**# T8: RM-I05 -- missing(drop) emptying the using side honours unmatched()
*       and matches the equivalent upstream drop (rc=0, not rc=2000)
local ++test_count
capture noisily {
    clear
    quietly set obs 2
    quietly gen double key = .
    tempfile umiss
    quietly save "`umiss'"

    foreach um in master none using both {
        _rm_mk_master
        rangematch key mlow mhigh using "`umiss'", missing(drop) unmatched(`um')
        if inlist("`um'", "master", "both") assert _N == 1
        if inlist("`um'", "none", "using")  assert _N == 0
    }
    * stats and count must survive the empty side
    _rm_mk_master
    rangematch key mlow mhigh using "`umiss'", missing(drop) stats
    _rm_mk_master
    rangematch key mlow mhigh using "`umiss'", missing(drop) count
}
if _rc == 0 {
    local ++pass_count
    display as result "PASS: missing(drop) empty using side honours unmatched()"
}
else {
    local ++fail_count
    local failed_tests "`failed_tests' T8_empty_using"
    display as error "FAIL: missing(drop) empty using side"
}

**# T9: RM-I05 -- equivalence with the upstream drop, and assert() still fires
local ++test_count
capture noisily {
    * inside-the-command drop
    clear
    quietly set obs 2
    quietly gen double key = .
    tempfile umiss
    quietly save "`umiss'"
    _rm_mk_master
    rangematch key mlow mhigh using "`umiss'", missing(drop) unmatched(master)
    local n_inside = _N

    * identical filtering performed upstream
    clear
    quietly set obs 2
    quietly gen double key = .
    quietly drop if missing(key)
    tempfile uzero
    quietly save "`uzero'"
    _rm_mk_master
    rangematch key mlow mhigh using "`uzero'", missing(drop) unmatched(master)
    local n_upstream = _N

    assert `n_inside' == `n_upstream'

    * an emptied side must NOT silently satisfy assert(match)
    _rm_mk_master
    capture rangematch key mlow mhigh using "`umiss'", missing(drop) assert(match)
    assert _rc != 0
}
if _rc == 0 {
    local ++pass_count
    display as result "PASS: inside drop == upstream drop; assert() still fires"
}
else {
    local ++fail_count
    local failed_tests "`failed_tests' T9_drop_equivalence"
    display as error "FAIL: missing(drop) upstream equivalence"
}

**# T10: RM-I05 -- missing(drop) may empty the MASTER side too
*        The phase contract says post-policy empty sides (plural) reach the
*        backends and honour unmatched()/assert()/stats/count. Pin exact output
*        instead of treating r(2000) as success.
local ++test_count
capture noisily {
    _rm_mk_using
    tempfile uok
    quietly save "`uok'"

    foreach um in master none using both {
        clear
        quietly set obs 1
        quietly gen double mlow = .
        quietly gen double mhigh = .
        rangematch key mlow mhigh using "`uok'", missing(drop) unmatched(`um')
        if inlist("`um'", "using", "both") assert _N == 2
        if inlist("`um'", "master", "none") assert _N == 0
        assert r(N_master) == 0
        assert r(N_using) == 2
        assert r(N_matched_pairs) == 0
    }

    * The equivalent upstream zero-row master follows the same join contract.
    clear
    quietly set obs 1
    quietly gen double mlow = .
    quietly gen double mhigh = .
    quietly drop in 1
    rangematch key mlow mhigh using "`uok'", unmatched(using)
    assert _N == 2
    assert r(N_master) == 0

    * A missing matching key can independently empty the master side.
    clear
    quietly set obs 1
    quietly gen double key = .
    rangematch key -1 1 using "`uok'", missing(drop) unmatched(using)
    assert _N == 2
    assert r(N_master_key_missing) == 1

    * Diagnostics/count routing survive; assert(using) still detects that no
    * using row matched, while assert(match) is vacuously true for zero masters.
    clear
    quietly set obs 1
    quietly gen double mlow = .
    quietly gen double mhigh = .
    rangematch key mlow mhigh using "`uok'", missing(drop) unmatched(using) stats
    clear
    quietly set obs 1
    quietly gen double mlow = .
    quietly gen double mhigh = .
    rangematch key mlow mhigh using "`uok'", missing(drop) count
    clear
    quietly set obs 1
    quietly gen double mlow = .
    quietly gen double mhigh = .
    capture rangematch key mlow mhigh using "`uok'", missing(drop) assert(using)
    assert _rc == 9
    clear
    quietly set obs 1
    quietly gen double mlow = .
    quietly gen double mhigh = .
    rangematch key mlow mhigh using "`uok'", missing(drop) assert(match) unmatched(none)
    assert _N == 0
}
if _rc == 0 {
    local ++pass_count
    display as result "PASS: empty master side honours output/assert routing"
}
else {
    local ++fail_count
    local failed_tests "`failed_tests' T10_empty_master"
    display as error "FAIL: missing(drop) empty master side"
}

**# T11: RM-I07 -- r(saving) names a file that exists, for every path shape
local ++test_count
capture noisily {
    _rm_mk_using
    tempfile u
    quietly save "`u'"

    * no extension: save appends .dta, so r(saving) must report the .dta file
    local f1 "`c(tmpdir)'/rm_qa_i07_noext"
    capture erase "`f1'.dta"
    _rm_mk_master
    rangematch key mlow mhigh using "`u'", saving("`f1'", replace)
    local rs "`r(saving)'"
    confirm file "`rs'"
    assert "`rs'" == "`f1'.dta"
    capture erase "`f1'.dta"

    * explicit .dta
    local f2 "`c(tmpdir)'/rm_qa_i07_ext.dta"
    capture erase "`f2'"
    _rm_mk_master
    rangematch key mlow mhigh using "`u'", saving("`f2'", replace)
    local rs "`r(saving)'"
    confirm file "`rs'"
    assert "`rs'" == "`f2'"
    capture erase "`f2'"
}
if _rc == 0 {
    local ++pass_count
    display as result "PASS: r(saving) exists for extension/no-extension paths"
}
else {
    local ++fail_count
    local failed_tests "`failed_tests' T11_saving_exists"
    display as error "FAIL: r(saving) path normalization"
}

**# T12: RM-I07 -- a DOTTED name is written literally: .dta must NOT be added.
*        Stata's rule is "no extension -> append .dta", not "does not end in
*        .dta -> append .dta". A tempfile (St<pid>.<seq>) is the case that bites:
*        forcing .dta would write a different file and leak past cleanup.
local ++test_count
capture noisily {
    _rm_mk_using
    tempfile u
    quietly save "`u'"

    local f3 "`c(tmpdir)'/rm_qa_i07.v1.2"
    capture erase "`f3'"
    _rm_mk_master
    rangematch key mlow mhigh using "`u'", saving("`f3'", replace)
    local rs "`r(saving)'"
    assert "`rs'" == "`f3'"
    confirm file "`rs'"
    capture erase "`f3'"

    * tempfile round trip: r(saving) must be the registered tempfile itself
    tempfile tf
    _rm_mk_master
    rangematch key mlow mhigh using "`u'", saving("`tf'", replace)
    local rs "`r(saving)'"
    assert "`rs'" == "`tf'"
    confirm file "`rs'"
    use "`rs'", clear
    quietly count
    assert !missing(r(N))
    assert r(N) > 0
}
if _rc == 0 {
    local ++pass_count
    display as result "PASS: dotted/tempfile names are reported literally"
}
else {
    local ++fail_count
    local failed_tests "`failed_tests' T12_saving_dotted"
    display as error "FAIL: dotted/tempfile saving() name"
}

**# T13: explicit empty suffix("")/prefix("") is treated as omitted, so a
*        colliding carried using variable still gets the default _U suffix
*        (documented contract; syntax cannot distinguish empty from omitted).
local ++test_count
capture noisily {
    _rm_mk_using
    tempfile u
    quietly save "`u'"
    * master carries a variable named x1 that collides with the using x1
    clear
    quietly set obs 1
    quietly gen double mlow = 0
    quietly gen double mhigh = 10
    quietly gen double x1 = -1
    rangematch key mlow mhigh using "`u'", keepusing(x1) suffix("")
    confirm variable x1_U
    assert x1 == -1
    assert x1_U == 10
}
if _rc == 0 {
    local ++pass_count
    display as result "PASS: explicit empty suffix() falls back to _U on collision"
}
else {
    local ++fail_count
    local failed_tests "`failed_tests' T13_empty_suffix_default"
    display as error "FAIL: explicit empty suffix() collision handling"
}

**# T14: an entirely empty master and using side with by() is a valid empty join
*        (the group catalog must not assume that `by': gen creates a variable
*        when there are no observations at all).
local ++test_count
capture noisily {
    tempfile empty_master empty_using

    clear
    quietly set obs 0
    quietly gen int group = .
    quietly gen double mlow = .
    quietly gen double mhigh = .
    quietly save "`empty_master'"

    clear
    quietly set obs 0
    quietly gen int group = .
    quietly gen double key = .
    quietly save "`empty_using'"

    use "`empty_master'", clear
    rangematch key mlow mhigh using "`empty_using'", by(group) ///
        unmatched(both) stats frame(empty_both) replace
    assert r(N_master) == 0
    assert r(N_using) == 0
    assert r(N_pairs) == 0
    assert r(N_matched_pairs) == 0
    frame empty_both: assert _N == 0
    capture frame drop empty_both
}
if _rc == 0 {
    local ++pass_count
    display as result "PASS: empty master/using by-group join returns an empty frame"
}
else {
    local ++fail_count
    local failed_tests "`failed_tests' T14_empty_both_by"
    display as error "FAIL: empty master/using by-group join"
}

**# T15: compound double quotes with inner quotes do not fool empty-option scan
local ++test_count
capture noisily {
    _rm_mk_using
    tempfile u
    quietly save "`u'"

    * Inner quotes containing option-like text must NOT be falsely rejected.
    clear
    quietly set obs 1
    quietly gen double mlow = 0
    quietly gen double mhigh = 10
    quietly gen str30 lbl = `"say " by()" here"'
    rangematch key mlow mhigh using "`u'" if lbl == `"say " by()" here"'
    assert r(N_pairs) == 2

    * Odd inner quote inside compound quotes must NOT mask a trailing empty option.
    clear
    quietly set obs 1
    quietly gen double mlow = .
    quietly gen double mhigh = 10
    quietly gen str30 lbl = `"5" pipe"'
    capture rangematch key mlow mhigh using "`u'" if lbl == `"5" pipe"', missing()
    assert _rc == 198
}
if _rc == 0 {
    local ++pass_count
    display as result "PASS: compound double quotes handled accurately by empty-option scan"
}
else {
    local ++fail_count
    local failed_tests "`failed_tests' T15_compound_quotes"
    display as error "FAIL: compound double quotes in empty-option scan"
}

**# T16: adjacent empty options, empty-quoted options, and comma-only assert() fail rc=198
local ++test_count
capture noisily {
    clear
    quietly set obs 2
    quietly gen int id = 1
    quietly gen double key = _n
    quietly gen double x1 = 10
    tempfile u
    quietly save "`u'"

    * Adjacent empty option immediately after ')' with no space
    clear
    quietly set obs 1
    quietly gen int id = 1
    quietly gen double mlow = .
    quietly gen double mhigh = 10
    capture rangematch key mlow mhigh using "`u'", by(id)missing()
    assert _rc == 198

    * Empty or whitespace-only quoted required arguments
    foreach opt in `"missing("")"' `"missing("   ")"' `"missing(`""')"' ///
            `"assert("")"' `"assert("   ")"' `"assert(,)"' `"assert(,,,)"' ///
            `"closed("")"' `"unmatched("")"' `"keepusing("")"' ///
            `"nearest("")"' `"ties("")"' `"seed("")"' `"overlap("")"' ///
            `"saving("")"' `"saving("   ")"' {
        clear
        quietly set obs 1
        quietly gen int id = 1
        quietly gen double mlow = 0
        quietly gen double mhigh = 10
        capture rangematch key mlow mhigh using "`u'", `opt'
        if _rc != 198 {
            display as error `"  opt [`opt'] gave rc=`_rc', expected 198"'
        }
        assert _rc == 198
    }

    * prefix("") and suffix("") remain accepted per documented contract
    clear
    quietly set obs 1
    quietly gen int id = 1
    quietly gen double mlow = 0
    quietly gen double mhigh = 10
    rangematch key mlow mhigh using "`u'", prefix("") suffix("")
    assert r(N_pairs) == 2
}
if _rc == 0 {
    local ++pass_count
    display as result "PASS: adjacent, empty-quoted, and comma-only options fail rc=198"
}
else {
    local ++fail_count
    local failed_tests "`failed_tests' T16_empty_quoted_bypasses"
    display as error "FAIL: adjacent/empty-quoted/comma-only option validation"
}

**# T17: tab or double quote in prefix()/suffix() fails rc=198 with full cleanup
local ++test_count
capture noisily {
    clear
    quietly set obs 1
    quietly gen double key = 5
    quietly gen double dup1 = 111
    quietly gen double zz = 222
    tempfile u
    quietly save "`u'"

    local tb = char(9)

    * Tab in prefix() and suffix() must be rejected (no corrupt variable name)
    foreach opt in `"prefix("a`tb'b")"' `"suffix("a`tb'b")"' {
        clear
        quietly set obs 1
        quietly gen double mlow = 0
        quietly gen double mhigh = 10
        quietly gen double dup1 = 999
        set varabbrev on
        capture rangematch key mlow mhigh using "`u'", `opt'
        local rc_tab = _rc
        assert `rc_tab' == 198
        assert "`c(varabbrev)'" == "on"
        assert c(k) == 3
        foreach f in __rm_master __rm_using __rm_uwork __rm_out __rm_grp __rm_grp_u {
            capture frame `f': describe
            assert _rc != 0
        }
        set varabbrev off
    }

    * Embedded double quote in prefix()/suffix() must fail rc=198 cleanly
    foreach opt in `"prefix(`"a"b"')"' `"suffix(`"a"b"')"' {
        clear
        quietly set obs 1
        quietly gen double mlow = 0
        quietly gen double mhigh = 10
        set varabbrev on
        capture rangematch key mlow mhigh using "`u'", `opt'
        local rc_dq = _rc
        assert `rc_dq' == 198
        assert "`c(varabbrev)'" == "on"
        assert c(k) == 2
        foreach f in __rm_master __rm_using __rm_uwork __rm_out __rm_grp __rm_grp_u {
            capture frame `f': describe
            assert _rc != 0
        }
        set varabbrev off
    }

    * Subsequent valid call must succeed (no stranded __rm_using frame)
    clear
    quietly set obs 1
    quietly gen double mlow = 0
    quietly gen double mhigh = 10
    rangematch key mlow mhigh using "`u'"
    assert r(N_matched_pairs) == 1
}
if _rc == 0 {
    local ++pass_count
    display as result "PASS: tab/quote in prefix()/suffix() fails cleanly without state leak"
}
else {
    capture set varabbrev off
    local ++fail_count
    local failed_tests "`failed_tests' T17_affix_tab_quote"
    display as error "FAIL: tab/quote in prefix()/suffix() leaked state or succeeded"
}

**# T18: unbalanced double quote in closed()/assert()/keepusing() fails rc=198 cleanly
local ++test_count
capture noisily {
    clear
    quietly set obs 1
    quietly gen double key = 5
    quietly gen double ulo = 1
    quietly gen double uhi = 9
    tempfile u
    quietly save "`u'"

    foreach opt in `"closed(`"a"b"')"' `"assert(`"a"b"')"' `"keepusing(`"a"b"')"' {
        clear
        quietly set obs 1
        quietly gen double mlow = 0
        quietly gen double mhigh = 10
        set varabbrev on
        capture rangematch key mlow mhigh using "`u'", `opt'
        local rc_q = _rc
        assert `rc_q' == 198
        assert "`c(varabbrev)'" == "on"
        assert c(k) == 2
        foreach f in __rm_master __rm_using __rm_uwork __rm_out __rm_grp __rm_grp_u {
            capture frame `f': describe
            assert _rc != 0
        }
        set varabbrev off
    }

    * overlap() + closed() with unbalanced quote
    clear
    quietly set obs 1
    quietly gen double mlow = 0
    quietly gen double mhigh = 10
    set varabbrev on
    capture rangematch mlow mhigh using "`u'", overlap(ulo uhi) closed(`"a"b"')
    local rc_ovq = _rc
    assert `rc_ovq' == 198
    assert "`c(varabbrev)'" == "on"
    assert c(k) == 2
    foreach f in __rm_master __rm_using __rm_uwork __rm_out __rm_grp __rm_grp_u {
        capture frame `f': describe
        assert _rc != 0
    }
    set varabbrev off
}
if _rc == 0 {
    local ++pass_count
    display as result "PASS: unbalanced quote in closed()/assert()/keepusing() fails cleanly"
}
else {
    capture set varabbrev off
    local ++fail_count
    local failed_tests "`failed_tests' T18_option_unbalanced_quote"
    display as error "FAIL: unbalanced quote in string options"
}

capture program drop _rm_mk_master
capture program drop _rm_mk_using

display as result _newline "OPTION GRAMMAR TEST SUMMARY"
display as result "Tests:  `test_count'"
display as result "Passed: `pass_count'"
display as result "Failed: `fail_count'"
if `fail_count' > 0 {
    display as error "Failed tests:`failed_tests'"
    display "RESULT: test_rangematch_option_grammar tests=`test_count' pass=`pass_count' fail=`fail_count'"
    exit 9
}
display "RESULT: test_rangematch_option_grammar tests=`test_count' pass=`pass_count' fail=`fail_count'"
