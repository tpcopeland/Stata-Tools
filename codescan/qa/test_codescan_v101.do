* test_codescan_v101.do - Regression tests for v1.0.1 fixes
*
* Covers:
*   T1: Path validation rejects $ and backtick before macro expansion across
*       all 5 file-path options (codescan codefile/export/saving/save and
*       codescan_describe save), while normal quoted paths with spaces/commas
*       continue to work
*   T2: format() rejects non-formats (1, _col(5), "foo", %9s, %td, %tc,
*       multi-token, %z9.2f) up front and accepts valid numeric formats
*   T3: Multi-window lookback() + replace with `if' referencing a replaced
*       variable evaluates secondary windows on the original sample (collapse
*       and merge)
*   T4: codescan_describe, save() -> codescan, codefile() round-trip on
*       mixed-case chapters (E and e) and special chapters (backtick, tab, $,
*       period, space, bracket)
*   T5: _codescan_codefile trims tabs in name, label, match, and blank rows
*   T6: nodots regex literal-period analyzer accepts optional/alternation
*       literal periods and rejects genuinely required literal periods
*   T7: _codescan_validate_regex() bracket tracking handles POSIX classes
*       with ) or | and literal leading ] inside [...] while still rejecting
*       unclosed [ and empty alternations
*   T8: _codescan_engine.ado reloads safely when Mata functions already exist
*   T9: Session settings hygiene

clear all
version 16.0
set varabbrev off
capture log close _all

local test_count = 0
local pass_count = 0
local fail_count = 0

local qa_dir "`c(pwd)'"
quietly do "`qa_dir'/_codescan_qa_common.do"
_codescan_qa_bootstrap
local _qa_owner "`r(owner)'"

local _qa_level0 = c(level)
local _qa_va0 "`c(varabbrev)'"
local _qa_pwd0 "`c(pwd)'"

local _tmp "`c(tmpdir)'"
if !inlist(substr("`_tmp'", -1, 1), "/", "\") local _tmp "`_tmp'/"
local _tag "cs101"

**# T1: Path validation rejects $ and backtick across all 5 file-path options
local ++test_count
capture noisily {
    global CS101_EVIL "injected"

    * Create a decoy .dta codefile at the expanded target path so a bypass
    * on codefile() would actually succeed instead of failing r(601).
    clear
    set obs 1
    gen str10 name = "dm"
    gen str10 pattern = "E11"
    quietly save "`_tmp'`_tag'_cf_injected.dta", replace

    clear
    set obs 2
    gen long pid = _n
    gen str10 dx1 = "E110" in 1
    replace dx1 = "Z00" in 2

    * codescan: codefile() with $
    capture codescan dx1, codefile("`_tmp'`_tag'_cf_\$CS101_EVIL.dta")
    assert _rc == 198
    capture confirm variable dm
    assert _rc == 111

    * codescan: export() with $
    capture erase "`_tmp'`_tag'_exp_injected.csv"
    capture codescan dx1, define(dm "E11") export("`_tmp'`_tag'_exp_\$CS101_EVIL.csv", replace)
    assert _rc == 198
    capture confirm file "`_tmp'`_tag'_exp_injected.csv"
    assert _rc != 0
    capture confirm variable dm
    assert _rc == 111

    * codescan: saving() with $
    capture erase "`_tmp'`_tag'_sav_injected.dta"
    capture codescan dx1, define(dm "E11") id(pid) collapse saving("`_tmp'`_tag'_sav_\$CS101_EVIL.dta", replace) preserve
    assert _rc == 198
    capture confirm file "`_tmp'`_tag'_sav_injected.dta"
    assert _rc != 0

    * codescan: save() with $
    capture erase "`_tmp'`_tag'_def_injected.csv"
    capture codescan dx1, define(dm "E11") save("`_tmp'`_tag'_def_\$CS101_EVIL.csv", replace)
    assert _rc == 198
    capture confirm file "`_tmp'`_tag'_def_injected.csv"
    assert _rc != 0
    capture confirm variable dm
    assert _rc == 111

    * codescan_describe: save() with $
    capture erase "`_tmp'`_tag'_dsc_injected.csv"
    capture codescan_describe dx1, save("`_tmp'`_tag'_dsc_\$CS101_EVIL.csv", replace)
    assert _rc == 198
    capture confirm file "`_tmp'`_tag'_dsc_injected.csv"
    assert _rc != 0

    * Backtick in path rejected (leading backtick must not be stripped as quote)
    local _btpath = "`_tmp'" + char(96) + "`_tag'_bt.csv"
    capture codescan dx1, define(dm "E11") export(`"`macval(_btpath)'"', replace)
    assert _rc == 198
    capture codescan_describe dx1, save(`"`macval(_btpath)'"', replace)
    assert _rc == 198

    * Positive control: quoted path with space and comma still succeeds
    local _okpath "`_tmp'`_tag' ok, path.csv"
    codescan dx1, define(dm "E11") export("`_okpath'", replace)
    assert r(summary)[1, 4] == 1
    confirm file "`_okpath'"
    capture erase "`_okpath'"
    capture erase "`_tmp'`_tag'_cf_injected.dta"
    capture macro drop CS101_EVIL
}
if _rc == 0 {
    local ++pass_count
    display as result "  PASS: T1 path validation blocks $ and backtick across all 5 options"
}
else {
    local ++fail_count
    display as error "  FAIL: T1 path validation (error `=_rc')"
    capture macro drop CS101_EVIL
    capture erase "`_tmp'`_tag'_cf_injected.dta"
    capture erase "`_tmp'`_tag' ok, path.csv"
}

**# T2: format() rejects non-formats and accepts valid numeric formats
local ++test_count
capture noisily {
    clear
    set obs 2
    gen str10 dx1 = "E110" in 1
    replace dx1 = "Z00" in 2

    foreach badfmt in `"1"' `"_col(5)"' `""foo""' `"%9s"' `"%td"' `"%tc"' `"%9.2f %9.2f"' `"%z9.2f"' {
        capture codescan dx1, define(dm "E11") format(`badfmt')
        assert _rc == 198
        capture confirm variable dm
        assert _rc == 111
    }

    foreach okfmt in `"%9.2f"' `"%9.2fc"' `"%-9.2f"' `"%06.2f"' `"%9.0g"' `"%9.2e"' `"%9,2f"' {
        codescan dx1, define(dm "E11") format(`okfmt') replace
        assert r(summary)[1, 4] == 1
        assert !missing(r(summary)[1, 2])
        assert reldif(r(summary)[1, 2], 50) < 1e-12
    }

    * Verify formatted CSV export writes exact formatted prevalence
    local _fcsv "`_tmp'`_tag'_fmt.csv"
    codescan dx1, define(dm "E11") format(%9.2f) export("`_fcsv'", replace) replace
    preserve
    import delimited using "`_fcsv'", clear stringcols(_all) varnames(1)
    assert prevalence[1] == "50.00"
    restore
    capture erase "`_fcsv'"
}
if _rc == 0 {
    local ++pass_count
    display as result "  PASS: T2 format() strict numeric validation"
}
else {
    local ++fail_count
    display as error "  FAIL: T2 format() validation (error `=_rc')"
    capture erase "`_tmp'`_tag'_fmt.csv"
}

**# T3: Multi-window lookback() + replace with if referencing replaced variable
local ++test_count
capture noisily {
    clear
    set obs 4
    gen long pid = ceil(_n / 2)
    gen str10 dx1 = ""
    replace dx1 = "Z00"  in 1
    replace dx1 = "E110" in 2
    replace dx1 = "Z00"  in 3
    replace dx1 = "E110" in 4
    gen double ref = mdy(1, 1, 2020)
    gen double dt = ref - 10  in 1
    replace dt    = ref - 200 in 2
    replace dt    = ref - 10  in 3
    replace dt    = ref - 200 in 4
    format dt ref %td
    gen byte dm = 1

    * Collapse: compare against ground truth (non-colliding output name)
    codescan dx1 if dm == 1, define(dm_ref "E11") id(pid) date(dt) refdate(ref) ///
        lookback(90 365) collapse preserve
    tempname S_truth N_truth S_col N_col S_mrg N_mrg
    matrix `S_truth' = r(sensitivity)
    matrix `N_truth' = r(sensitivity_n)
    assert !missing(`S_truth'[1, 1]) & !missing(`S_truth'[1, 2])
    assert `S_truth'[1, 1] == 0 & `S_truth'[1, 2] == 100
    assert `N_truth'[1, 1] == 2 & `N_truth'[1, 2] == 2

    codescan dx1 if dm == 1, define(dm "E11") id(pid) date(dt) refdate(ref) ///
        lookback(90 365) collapse preserve replace
    matrix `S_col' = r(sensitivity)
    matrix `N_col' = r(sensitivity_n)
    assert !missing(`S_col'[1, 1]) & !missing(`S_col'[1, 2])
    assert !missing(`N_col'[1, 1]) & !missing(`N_col'[1, 2])
    assert mreldif(`S_col', `S_truth') < 1e-12
    assert mreldif(`N_col', `N_truth') == 0

    * Merge path: same check
    codescan dx1 if dm == 1, define(dm "E11") id(pid) date(dt) refdate(ref) ///
        lookback(90 365) merge preserve replace
    matrix `S_mrg' = r(sensitivity)
    matrix `N_mrg' = r(sensitivity_n)
    assert !missing(`S_mrg'[1, 1]) & !missing(`S_mrg'[1, 2])
    assert !missing(`N_mrg'[1, 1]) & !missing(`N_mrg'[1, 2])
    assert mreldif(`S_mrg', `S_truth') < 1e-12
    assert mreldif(`N_mrg', `N_truth') == 0
}
if _rc == 0 {
    local ++pass_count
    display as result "  PASS: T3 multi-window lookback + replace preserves pre-replace if mask"
}
else {
    local ++fail_count
    display as error "  FAIL: T3 multi-window lookback + replace if mask (error `=_rc')"
}

**# T4: codescan_describe, save() round-trip on mixed-case and special chapters
local ++test_count
capture noisily {
    * Part A: mixed-case chapters E and e
    local _fcase "`_tmp'`_tag'_draft_case.csv"
    clear
    set obs 2
    gen str10 dx1 = "E110" in 1
    replace dx1 = "e110" in 2
    codescan_describe dx1, save("`_fcase'", replace)
    codescan dx1, codefile("`_fcase'")
    assert r(n_conditions) == 2
    local c1 : word 1 of `r(conditions)'
    local c2 : word 2 of `r(conditions)'
    assert strlower("`c1'") != strlower("`c2'")
    assert `c1'[1] == 1 & `c1'[2] == 0
    assert `c2'[1] == 0 & `c2'[2] == 1
    capture erase "`_fcase'"

    * Part B: backtick, tab, $, ., space, [ chapters
    local _fspec "`_tmp'`_tag'_draft_spec.csv"
    clear
    set obs 6
    gen str10 dx1 = ""
    replace dx1 = "$100" in 1
    replace dx1 = char(96) + "100" in 2
    replace dx1 = char(9)  + "100" in 3
    replace dx1 = ".100" in 4
    replace dx1 = " 100" in 5
    replace dx1 = "[100" in 6
    codescan_describe dx1, save("`_fspec'", replace)

    * Verify match column is mode(regex) on every row
    preserve
    import delimited using "`_fspec'", clear stringcols(_all) varnames(1)
    assert _N == 6
    quietly count if match == "mode(regex)"
    assert r(N) == 6
    restore

    codescan dx1, codefile("`_fspec'")
    assert r(n_conditions) == 6
    * Every condition matches exactly 1 distinct row, and every row matches 1 condition
    gen byte _rowsum = 0
    foreach cname in `r(conditions)' {
        quietly count if `cname' == 1
        assert r(N) == 1
        quietly replace _rowsum = _rowsum + `cname'
    }
    quietly count if _rowsum == 1
    assert r(N) == 6
    capture erase "`_fspec'"
}
if _rc == 0 {
    local ++pass_count
    display as result "  PASS: T4 codescan_describe save() round-trip (mixed-case + special chapters)"
}
else {
    local ++fail_count
    display as error "  FAIL: T4 codescan_describe save() round-trip (error `=_rc')"
    capture erase "`_tmp'`_tag'_draft_case.csv"
    capture erase "`_tmp'`_tag'_draft_spec.csv"
}

**# T5: _codescan_codefile trims tabs in name, label, match, and blank rows
local ++test_count
capture noisily {
    local _ftab_dta "`_tmp'`_tag'_tab.dta"
    local _ftab_csv "`_tmp'`_tag'_tab.csv"
    clear
    set obs 3
    gen str20 name = ""
    gen str20 pattern = ""
    gen str40 label = ""
    gen str40 match = ""
    replace name    = "dm2" + char(9) in 1
    replace pattern = "E11" in 1
    replace label   = char(9) + "Type 2 DM" + char(9) in 1
    replace match   = "mode(regex)" + char(9) in 1
    replace name    = char(9) + "htn" in 2
    replace pattern = "I10" in 2
    replace label   = "Hypertension" in 2
    replace match   = char(9) + "mode(regex)" in 2
    * Row 3: tab-only blank row
    replace name    = char(9) in 3
    replace pattern = char(9) in 3
    replace label   = char(9) in 3
    replace match   = char(9) in 3
    quietly save "`_ftab_dta'", replace
    quietly export delimited using "`_ftab_csv'", replace

    foreach cf in "`_ftab_dta'" "`_ftab_csv'" {
        clear
        set obs 2
        gen str10 dx1 = "E110" in 1
        replace dx1 = "I10" in 2
        codescan dx1, codefile("`cf'")
        assert r(n_conditions) == 2
        assert "`r(conditions)'" == "dm2 htn"
        assert strlen(word("`r(conditions)'", 1)) == 3
        assert strlen(word("`r(conditions)'", 2)) == 3
        local _vlab : variable label dm2
        assert "`_vlab'" == "Type 2 DM"
        assert dm2[1] == 1 & dm2[2] == 0
        assert htn[1] == 0 & htn[2] == 1
    }
    capture erase "`_ftab_dta'"
    capture erase "`_ftab_csv'"
}
if _rc == 0 {
    local ++pass_count
    display as result "  PASS: T5 _codescan_codefile trims tabs in name, label, match, and blank rows"
}
else {
    local ++fail_count
    display as error "  FAIL: T5 _codescan_codefile tab trimming (error `=_rc')"
    capture erase "`_tmp'`_tag'_tab.dta"
    capture erase "`_tmp'`_tag'_tab.csv"
}

**# T6: nodots regex literal-period analyzer (optional/alt accepted, required rejected)
local ++test_count
capture noisily {
    clear
    set obs 3
    gen str10 dx1 = "E11.0" in 1
    replace dx1   = "E110"  in 2
    replace dx1   = "Z00"   in 3

    * Optional and alternation literal periods must be accepted and match both rows
    foreach pat in `"E11\.?0"' `"E11\.*0"' `"E11\.{0,1}0"' `"E11[.]?0"' `"E11\.0|E110"' `"(?:E11\.)?E110"' `"E11(?!\.)"' {
        codescan dx1, define(dm "`pat'") nodots replace
        assert r(summary)[1, 4] == 2
        assert dm[1] == 1 & dm[2] == 1 & dm[3] == 0
    }

    * Genuinely required literal periods must still be rejected
    foreach badpat in `"E11\.0"' `"E11[.]0"' `"E11\.+0"' `"E11\.{1,2}0"' `"E11\.0|E12\.0"' {
        capture codescan dx1, define(dm_bad "`badpat'") nodots
        assert _rc == 198
        capture confirm variable dm_bad
        assert _rc == 111
    }
    capture codescan dx1, define(dm_bad "E11" ~ "E11\.9") nodots
    assert _rc == 198
    capture confirm variable dm_bad
    assert _rc == 111
}
if _rc == 0 {
    local ++pass_count
    display as result "  PASS: T6 nodots regex literal-period analyzer"
}
else {
    local ++fail_count
    display as error "  FAIL: T6 nodots regex literal-period analyzer (error `=_rc')"
}

**# T7: _codescan_validate_regex() POSIX classes and literal leading ] in [...]
local ++test_count
capture noisily {
    clear
    set obs 4
    gen str10 dx1 = "E11" in 1
    replace dx1   = "]11" in 2
    replace dx1   = ")11" in 3
    replace dx1   = "|11" in 4

    codescan dx1, define(p1 "[[:alpha:])]") replace
    assert p1[1] == 1 & p1[2] == 0 & p1[3] == 1 & p1[4] == 0

    codescan dx1, define(p2 "([[:alpha:]])") replace
    assert p2[1] == 1 & p2[2] == 0 & p2[3] == 0 & p2[4] == 0

    codescan dx1, define(p3 "[[:alpha:]|]") replace
    assert p3[1] == 1 & p3[2] == 0 & p3[3] == 0 & p3[4] == 1

    codescan dx1, define(p4 "[]E]11") replace
    assert p4[1] == 1 & p4[2] == 1 & p4[3] == 0 & p4[4] == 0

    codescan dx1, define(p5 "[^]a]11") replace
    assert p5[1] == 1 & p5[2] == 0 & p5[3] == 1 & p5[4] == 1

    codescan dx1, define(p6 "[^](]") replace
    assert p6[1] == 1 & p6[2] == 0 & p6[3] == 1 & p6[4] == 1

    * Still reject unclosed [ and empty alternations
    foreach badpat in `"E11["' `"E11[[:alpha:]"' `"E11|"' `"(E11|)"' {
        capture codescan dx1, define(bad "`badpat'")
        assert _rc == 198
        capture confirm variable bad
        assert _rc == 111
    }
}
if _rc == 0 {
    local ++pass_count
    display as result "  PASS: T7 regex validator POSIX classes and literal leading ]"
}
else {
    local ++fail_count
    display as error "  FAIL: T7 regex validator bracket tracking (error `=_rc')"
}

**# T8: _codescan_engine.ado reloads safely when Mata functions already exist
local ++test_count
capture noisily {
    clear
    set obs 2
    gen str10 dx1 = "E110" in 1
    replace dx1 = "Z00" in 2
    codescan dx1, define(dm "E11")
    assert dm[1] == 1 & dm[2] == 0

    * Reload engine while Mata functions are already compiled
    findfile _codescan_engine.ado
    run "`r(fn)'"

    codescan dx1, define(dm "E11") replace
    assert dm[1] == 1 & dm[2] == 0
    assert r(summary)[1, 4] == 1
}
if _rc == 0 {
    local ++pass_count
    display as result "  PASS: T8 _codescan_engine.ado reloads cleanly"
}
else {
    local ++fail_count
    display as error "  FAIL: T8 _codescan_engine.ado reload (error `=_rc')"
}

**# T9: Session settings hygiene
local ++test_count
capture noisily {
    assert c(level) == `_qa_level0'
    assert "`c(varabbrev)'" == "`_qa_va0'"
    assert "`c(pwd)'" == "`_qa_pwd0'"
}
if _rc == 0 {
    local ++pass_count
    display as result "  PASS: T9 no session setting leaked"
}
else {
    local ++fail_count
    display as error "  FAIL: T9 session setting leaked (error `=_rc')"
}

**# Summary
_codescan_qa_restore "`_qa_owner'"
_codescan_qa_publish "test_codescan_v101" `test_count' `pass_count' `fail_count'
display as result "RESULT: test_codescan_v101 tests=`test_count' pass=`pass_count' fail=`fail_count'"

if `fail_count' > 0 {
    display as error "SOME TESTS FAILED"
    exit 1
}

display as result "ALL TESTS PASSED"
