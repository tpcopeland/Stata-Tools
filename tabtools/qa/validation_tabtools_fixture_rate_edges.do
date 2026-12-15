*! validation_tabtools_fixture_rate_edges.do -- rates, composition and survival at A7 edges
*! Author: Timothy P Copeland, Karolinska Institutet
version 17.0
clear all
set more off
capture log close _all
if substr("`c(pwd)'", -3, .) != "/qa" exit 198
log using validation_tabtools_fixture_rate_edges.log, text replace
local pkg_dir = substr("`c(pwd)'", 1, strlen("`c(pwd)'") - 3)
adopath ++ "`pkg_dir'"
quietly do _qa_fx_a7.do
quietly do _qa_hostile.do
quietly do _qa_state.do
quietly do _qa_metamorphic.do
java set heapmax 256m
local tests 0
local pass 0
local fail 0

* Five failures at 1 and five censored at 2 in each arm. The arithmetic
* rates are 5/15 and the survival probabilities at time 1 are 5/10.
* The native rate limits are (5/15) * exp(+/-invnormal(.975)/sqrt(5)).
program define _tt_edge_source
    args source
    qa_fx_a7_labelled, clear seed(37)
    generate double follow = 2-y
    quietly stset follow, failure(y)
    quietly strate group, output(`source'.dta, replace)
end

python:
from pathlib import Path
from sfi import Macro
from openpyxl import load_workbook
import subprocess

def _tt_edge_tree():
    root = Path(Macro.getLocal("root"))
    return {f.relative_to(root): f.read_bytes() for f in root.rglob("*") if f.is_file()}

def _tt_edge_book():
    output = Path(Macro.getLocal("output"))
    old = _tt_edge_before.copy()
    new = _tt_edge_tree()
    assert new.pop(Path(output.name)) != old.pop(Path(output.name))
    assert new == old
    book = load_workbook(output)
    assert book["user_notes"]["A1"].value == "USER_KEEP"
    assert book["package_detail"]["A1"].value == "STALE_DETAIL"
    book.close()
    checks = ["--sheet", "package_summary", "--sheet-count", "3", "--cell", "A1", "Known cells"]
    if Macro.getLocal("writer") == "survtab":
        checks += ["--exact-rows", "6", "--cell", "C2", "One Å (N=10)", "--cell", "F3", "5 / 10",
                   "--cell", "C5", "50.0%", "--cell", "G3", "1.00"]
    else:
        checks += ["--exact-rows", "8", "--cell", "C5", "5", "--cell", "D5", "15",
                   "--cell", "E8", "0.3333 (0.1387, 0.8008)"]
    subprocess.run(["python3", "tools/check_xlsx.py", str(output)] + checks, check=True)
end

**# Explicit destinations must survive alias and session resolution literally
foreach writer in stratetab survtab {
    foreach route in xlsx excel session_xlsx session_excel csv markdown latex ///
        session_csv session_markdown session_latex {
        local opt = subinstr("`route'", "session_", "", 1)
        local diagnostic = cond("`opt'" == "excel", "xlsx", "`opt'")
        local ext = cond("`opt'" == "markdown", "md", cond("`opt'" == "latex", "tex", "`diagnostic'"))
        local kinds = cond("`ext'" == "xlsx", "quoted dollar backtick", "dollar")
        foreach kind of local kinds {
            local ++tests
            local root ""
            tempfile source cause
            capture noisily {
                qa_fx_a7_files, clear seed(37) perturb(path_hostile)
                local root `"`r(root)'"'
                local output `"`r(path_active)'"'
                local fallback `"`r(path_xlsx)'"'
                _tt_edge_source `source'
                local sheet ""
                if strpos("`route'", "session_") == 1 {
                    quietly tabtools set workbook "`fallback'"
                    local sheet sheet(package_summary)
                }
                * Macro syntax must not become a valid alternate destination.
                if "`kind'" == "dollar" {
                    mata: st_local("macrofile", st_local("root")+"/"+char(36)+"QA_EDGE_BAIT.`ext'")
                }
                if "`kind'" == "backtick" {
                    mata: st_local("macrofile", st_local("root")+"/"+char(96)+"_orig_varabbrev"+char(39)+".xlsx")
                }
                global QA_EDGE_BAIT allowed
                python: _tt_edge_before = _tt_edge_tree()
                qa_state_snapshot, tag(edgepath)
                log using "`cause'", text replace name(edgecause) nomsg
                if "`kind'" != "quoted" {
                    if "`writer'" == "stratetab" {
                        * expect: REFUSED
                        capture noisily stratetab, using(`source') outcomes(1) `opt'(`"`macval(macrofile)'"') `sheet'
                    }
                    else {
                        * expect: REFUSED
                        capture noisily survtab, by(group) times(1) events `opt'(`"`macval(macrofile)'"') `sheet'
                    }
                }
                else if inlist("`route'", "excel", "session_excel") {
                    if "`writer'" == "stratetab" {
                        * expect: REFUSED
                        capture noisily stratetab, using(`source') outcomes(1) excel(`"`macval(output)'"') `sheet'
                    }
                    else {
                        * expect: REFUSED
                        capture noisily survtab, by(group) times(1) events excel(`"`macval(output)'"') `sheet'
                    }
                }
                else {
                    if "`writer'" == "stratetab" {
                        * expect: REFUSED
                        capture noisily stratetab, using(`source') outcomes(1) xlsx(`"`macval(output)'"') `sheet'
                    }
                    else {
                        * expect: REFUSED
                        capture noisily survtab, by(group) times(1) events xlsx(`"`macval(output)'"') `sheet'
                    }
                }
                local call_rc = _rc
                log close edgecause
                python: assert _tt_edge_tree() == _tt_edge_before
                qa_state_compare, tag(edgepath)
                assert `call_rc' == 198
                python: assert "`diagnostic'() contains invalid characters" in Path(Macro.getLocal("cause")).read_text()
            }
            local outcome = _rc
            capture log close edgecause
            capture macro drop QA_EDGE_BAIT
            capture tabtools set workbook clear
            capture erase "`source'.dta"
            if `"`macval(root)'"' != "" {
                capture noisily qa_fx_a7_cleanup, root(`"`macval(root)'"')
                if _rc & !`outcome' local outcome = _rc
            }
            if `outcome' {
                local ++fail
                display as error "FAIL: `writer' `route' `kind' hostile path rc=" `outcome'
            }
            else {
                local ++pass
                display as result "PASS: `writer' `route' `kind' hostile path"
            }
        }
    }

    **# Extensionless name beside an existing .xlsx and .dta
    local ++tests
    local root ""
    tempfile source cause
    capture noisily {
        qa_fx_a7_files, clear seed(37) perturb(path_noext)
        local root `"`r(root)'"'
        local output `"`r(path_active)'"'
        _tt_edge_source `source'
        python: _tt_edge_before = _tt_edge_tree()
        qa_state_snapshot, tag(edgepath)
        log using "`cause'", text replace name(edgecause) nomsg
        if "`writer'" == "stratetab" {
            * expect: REFUSED
            capture noisily stratetab, using(`source') outcomes(1) xlsx("`output'") sheet(package_summary)
        }
        else {
            * expect: REFUSED
            capture noisily survtab, by(group) times(1) events xlsx("`output'") sheet(package_summary)
        }
        local call_rc = _rc
        log close edgecause
        assert `call_rc' == 198
        python: assert "must have .xlsx extension" in Path(Macro.getLocal("cause")).read_text()
        python: assert _tt_edge_tree() == _tt_edge_before
        qa_state_compare, tag(edgepath)
    }
    local outcome = _rc
    capture log close edgecause
    capture erase "`source'.dta"
    if `"`macval(root)'"' != "" {
        capture noisily qa_fx_a7_cleanup, root(`"`macval(root)'"')
        if _rc & !`outcome' local outcome = _rc
    }
    if `outcome' {
        local ++fail
        display as error "FAIL: `writer' extensionless path rc=" `outcome'
    }
    else {
        local ++pass
        display as result "PASS: `writer' extensionless path"
    }

    **# Replace the requested stale sheet only
    local ++tests
    local root ""
    tempfile source
    capture noisily {
        qa_fx_a7_files, clear seed(37) perturb(stale_sheet)
        local root `"`r(root)'"'
        local output `"`r(path_xlsx)'"'
        _tt_edge_source `source'
        python: _tt_edge_before = _tt_edge_tree()
        qa_state_snapshot, tag(edgepath)
        if "`writer'" == "stratetab" {
            * expect: EXACT
            quietly stratetab, using(`source') outcomes(1) ratescale(1) digits(4) ///
                xlsx("`output'") sheet(package_summary) title("Known cells")
        }
        else {
            * expect: EXACT
            quietly survtab, by(group) times(1) events timeunit(years) ///
                xlsx("`output'") sheet(package_summary) title("Known cells")
        }
        assert `"`r(xlsx)'"' == `"`output'"' & "`r(sheet)'" == "package_summary"
        python: _tt_edge_book()
        qa_state_compare, tag(edgepath)
    }
    local outcome = _rc
    capture erase "`source'.dta"
    if `"`macval(root)'"' != "" {
        capture noisily qa_fx_a7_cleanup, root(`"`macval(root)'"')
        if _rc & !`outcome' local outcome = _rc
    }
    if `outcome' {
        local ++fail
        display as error "FAIL: `writer' stale workbook rc=" `outcome'
    }
    else {
        local ++pass
        display as result "PASS: `writer' stale workbook"
    }
}

**# Numeric identities across native survival, rate and composite tables
program define _tt_edge_model
    args by model
    collect clear
    quietly collect: stcox i.`by', nolog
    * expect: EXACT
    quietly regtab, noint frame(`model') coef(HR) models("Outcome") digits(4)
end

program define _tt_edge_pair
    args source by n d levels times rate model
    tempname km rates combined
    local k : word count `levels'
    local last = `k'+1
    quietly stset follow, failure(event)
    quietly strate `by', output(`source'.dta, replace)
    qa_state_snapshot, tag(edgekm)
    * expect: EXACT
    quietly survtab, by(`by') times(1) events timeunit(years)
    matrix `km' = r(table)
    assert r(n_groups) == `k' & "`r(by_var)'" == "`by'"
    assert rowsof(`km') == 1 & colsof(`km') == `k'
    forvalues j = 1/`k' {
        local code : word `j' of `levels'
        assert "`r(group_`j'_value)'" == "`code'" & "`r(group_`j'_label)'" == "`code'"
        assert r(events_`j') == `d' & r(atrisk_`j') == `n'
        assert abs(`km'[1,`j'] - (1-`d'/`n')) < 1e-12
    }
    matrix drop `km'
    qa_state_compare, tag(edgekm)
    * expect: EXACT
    quietly stratetab, using(`source') outcomes(1) outlabels("Outcome") ratescale(1) ///
        explabels("Exposure") digits(4) frame(`rate')
    matrix `rates' = r(rates)
    assert rowsof(`rates') == `k' & colsof(`rates') == 1
    * Stata factors require nonnegative integer codes in range. The model
    * arm has the same displayed labels as the unrecoded rate source.
    _tt_edge_model arm `model'
    qa_state_snapshot, tag(edgehr)
    * expect: EXACT
    quietly hrcomptab `rate', modelframes(`model') rows(3/`last') ///
        outcomemap("Outcome") frame(`combined') effect(HR)
    assert r(N_rows) == `k'+4 & r(N_modelrows) == `k'-1 & r(N_outcomes) == 1
    forvalues j = 1/`k' {
        local code : word `j' of `levels'
        local py : word `j' of `times'
        local row = `j'+4
        assert abs(`rates'[`j',1] - `d'/`py') < 1e-12
        foreach f in `rate' `combined' {
            frame `f': assert strtrim(c1[`row']) == "`code'" & c2[`row'] == "`d'" & c3[`row'] == "`py'"
            frame `f': assert abs(real(word(c4[`row'],1)) - `d'/`py') < .000051
        }
    }
    * Tied failures and equal risk sets give a hazard ratio of one,
    * even though the groups have different censoring times.
    frame `combined': assert c5[5] == "Reference"
    frame `combined': assert word(c5,1) == "1.0000" & c6 == "1.00" in 6/L
    frame drop `combined'
    qa_state_compare, tag(edgehr)
end

**# Adjacent codes above maxlong must retain different person-time cells
local ++tests
tempfile source
tempname rate model
capture noisily {
    qa_hostile_codes, clear
    generate byte event = mod(y,3) == 1
    generate byte follow = cond(event,1,1+ceil(y/3))
    egen byte arm = group(code)
    label define edges 1 "-7" 2 "2" 3 "20" 4 "3000000000" 5 "3000000001"
    label values arm edges
    _tt_edge_pair `source' code 3 1 "-7 2 20 3000000000 3000000001" "9 11 13 5 7" `rate' `model'
}
local outcome = _rc
capture erase "`source'.dta"
capture frame drop `rate'
capture frame drop `model'
if `outcome' {
    local ++fail
    display as error "FAIL: signed and adjacent large groups rc=" `outcome'
}
else {
    local ++pass
    display as result "PASS: signed and adjacent large groups"
}

**# The two legal 32-character names differ in the last byte
local ++tests
tempfile source
capture noisily {
    qa_hostile_names, clear
    local names `r(long)'
    gettoken rate model : names
    replace `rate' = 1 + (`rate' > 10)
    generate byte arm = 1 + (`model' < -10)
    generate byte event = y == 2
    generate byte follow = cond(event,1,arm+1)
    _tt_edge_pair `source' `rate' 10 5 "1 2" "15 20" `rate' `model'
}
local outcome = _rc
capture erase "`source'.dta"
capture frame drop `rate'
capture frame drop `model'
if `outcome' {
    local ++fail
    display as error "FAIL: long group and source frame names rc=" `outcome'
}
else {
    local ++pass
    display as result "PASS: long group and source frame names"
}

**# A label gap on the model side must match the literal fallback in the rate frame
local ++tests
tempfile source
tempname rate model combined
capture noisily {
    qa_fx_a7_labelled, clear seed(37) perturb(label_gaps)
    * Make this level's row distinguishable in BOTH sources. At the one
    * tied failure time every arm has ten at risk. The Breslow score
    * equates fitted and observed arm shares, so HR(5 vs 1) = 6/5.
    * [ST] stcox, Methods and formulas.
    quietly replace y = 1 if id == 22
    generate byte follow = 2-y
    quietly stset follow, failure(y)
    * The rate file requires a defined label. Supply the numeric fallback
    * in that file only, leaving the model's label for code 5 undefined.
    preserve
    label define _qa_fx_a7_group 5 "5", modify
    quietly strate group, output(`source'.dta, replace)
    restore
    local gap : label (group) 5, strict
    assert "`gap'" == ""
    * expect: EXACT
    quietly stratetab, using(`source') outcomes(1) outlabels("Outcome") frame(`rate')
    _tt_edge_model group `model'
    frame `model': assert strtrim(A[7]) == "5"
    * expect: EXACT
    quietly hrcomptab `rate', modelframes(`model') rows(3/5) outcomemap("Outcome") frame(`combined')
    assert r(N_modelrows) == 3 & r(N_rows) == 8
    frame `combined': assert strtrim(c1[7]) == "5" & c2[7] == "6" & c3[7] == "14"
    frame `combined': assert word(c5[7],1) == "1.2000"
    frame `combined': assert word(c5[6],1) == "1.0000" & word(c5[8],1) == "1.0000"
}
local outcome = _rc
capture restore
capture erase "`source'.dta"
foreach f in `rate' `model' `combined' {
    capture frame drop `f'
}
if `outcome' {
    local ++fail
    display as error "FAIL: model label fallback rc=" `outcome'
}
else {
    local ++pass
    display as result "PASS: model label fallback"
}

**# Entirely absent grouping and confidence-limit columns
local ++tests
tempfile source cause
tempname rate model combined rates
capture noisily {
    qa_fx_a7_labelled, clear seed(37) perturb(miss_all_column)
    assert missing(x)
    generate byte follow = 2-y
    quietly stset follow, failure(y)
    qa_state_snapshot, tag(edgemissing)
    log using "`cause'", text replace name(edgecause) nomsg
    * expect: REFUSED
    capture noisily survtab, times(1) by(x) events timeunit(years)
    local rc = _rc
    log close edgecause
    assert `rc' == 198
    python: assert "by() variable must have at least 2 levels" in Path(Macro.getLocal("cause")).read_text()
    qa_state_compare, tag(edgemissing)
    * Populate the native strate schema with the fixture's missing column
    * as both bounds. Missing uncertainty must not turn a rate into zero.
    preserve
    collapse (sum) _D=y _Y=follow (first) _Lower=x _Upper=x, by(group)
    generate double _Rate = _D/_Y
    assert _D == 5 & _Y == 15 & missing(_Lower) & missing(_Upper)
    quietly save "`source'.dta", replace
    restore
    * expect: EXACT
    quietly stratetab, using(`source') outcomes(1) outlabels("Outcome") frame(`rate') ratescale(1) digits(4) level(95)
    matrix `rates' = r(rates)
    assert rowsof(`rates') == 4 & colsof(`rates') == 1
    forvalues j = 1/4 {
        assert abs(`rates'[`j',1] - 1/3) < 1e-12
    }
    _tt_edge_model group `model'
    * expect: EXACT
    quietly hrcomptab `rate', modelframes(`model') rows(3/5) outcomemap("Outcome") frame(`combined')
    assert r(N_rows) == 8 & r(N_modelrows) == 3
    foreach f in `rate' `combined' {
        frame `f': assert c2 == "5" & c3 == "15" & c4 == "0.3333 (–)" in 5/8
    }
    * Equal failure counts imply log-HR 0 with variance 1/5 + 1/5.
    frame `combined': assert c5 == "1.0000 (0.2895, 3.4542)" in 6/8
}
local outcome = _rc
capture log close edgecause
capture restore
capture erase "`source'.dta"
foreach f in `rate' `model' `combined' {
    capture frame drop `f'
}
if `outcome' {
    local ++fail
    display as error "FAIL: missing grouping and limits rc=" `outcome'
}
else {
    local ++pass
    display as result "PASS: missing grouping and limits"
}

**# One event leaves no non-reference row for a model
local ++tests
tempfile source cause
tempname rate model combined km rates
capture noisily {
    _tt_edge_source `source'
    _tt_edge_model group `model'
    qa_fx_a7_labelled, clear seed(37) perturb(single_row)
    assert _N == 1 & id == 1 & y == 1
    generate byte follow = 2-y
    quietly stset follow, failure(y)
    quietly strate group, output(`source'.dta, replace)
    * expect: EXACT
    quietly survtab, times(1) events timeunit(years)
    matrix `km' = r(table)
    assert r(events_1) == 1 & r(atrisk_1) == 1
    assert rowsof(`km') == 1 & colsof(`km') == 1 & `km'[1,1] == 0
    * expect: EXACT
    quietly stratetab, using(`source') outcomes(1) frame(`rate') outlabels("Outcome") ratescale(1)
    matrix `rates' = r(rates)
    assert r(N_rows) == 5 & rowsof(`rates') == 1 & colsof(`rates') == 1 & `rates'[1,1] == 1
    frame `rate': assert strtrim(c1[5]) == "One Å" & c2[5] == "1" & c3[5] == "1"
    qa_state_snapshot, tag(onlyrow)
    log using "`cause'", text replace name(edgecause) nomsg
    * expect: REFUSED
    capture noisily hrcomptab `rate', modelframes(`model') rows(3/5) outcomemap("Outcome") frame(`combined')
    local rc = _rc
    log close edgecause
    assert `rc' == 198
    python: assert "has no non-reference rows to fill" in Path(Macro.getLocal("cause")).read_text()
    qa_state_compare, tag(onlyrow)
}
local outcome = _rc
capture log close edgecause
capture erase "`source'.dta"
foreach f in `rate' `model' `combined' {
    capture frame drop `f'
}
if `outcome' {
    local ++fail
    display as error "FAIL: single row rc=" `outcome'
}
else {
    local ++pass
    display as result "PASS: single row"
}

**# Hostile user text reaches both output frames byte for byte
local ++tests
tempfile source
tempname rate model combined km
capture noisily {
    _tt_edge_source `source'
    quietly stratetab, using(`source') outcomes(1) frame(`rate') outlabels("Outcome")
    _tt_edge_model group `model'
    qa_hostile_strings
    local corpus `r(names)'
    assert r(n) == 9
    foreach g of local corpus {
        mata: st_local("literal", st_global(st_local("g")))
        * expect: EXACT
        quietly survtab, times(1) events by(group) frame(`km') title(`"`macval(literal)'"')
        frame `km': assert c2[3] == "5 / 10" & c2[5] == "50.0%"
        * expect: EXACT
        quietly hrcomptab `rate', modelframes(`model') rows(3/5) outcomemap("Outcome") ///
            frame(`combined') title(`"`macval(literal)'"')
        frame `combined': assert c2[5] == "5" & c3[5] == "15" & c5[5] == "Reference"
        foreach f in `km' `combined' {
            frame `f': mata: assert(st_sdata(1,"title") == st_global(st_local("g")))
            frame drop `f'
        }
    }
}
local outcome = _rc
capture erase "`source'.dta"
foreach f in `rate' `model' `combined' `km' {
    capture frame drop `f'
}
capture macro drop QA_HS_*
if `outcome' {
    local ++fail
    display as error "FAIL: literal survival and composite titles rc=" `outcome'
}
else {
    local ++pass
    display as result "PASS: literal survival and composite titles"
}

**# Counts below the threshold are masked only on the display surface
program define _tt_edge_mask
    tempname rates
    matrix `rates' = r(rates)
    local k = r(smallcells)
    global QA_EDGE_MASKS "$QA_EDGE_MASKS `k'"
    assert rowsof(`rates') == 4 & colsof(`rates') == 1
    forvalues j = 1/4 {
        assert abs(`rates'[`j',1] - 1/3) < 1e-12
    }
    if `k' == 6 {
        frame _tt_masks: assert c2 == "<6" & c3 == "–" & c4 == "–" in 5/8
    }
    else {
        frame _tt_masks: assert c2 == "5" & c3 == "15" & c4 == "0.3333 (0.1387, 0.8008)" in 5/8
    }
    frame drop _tt_masks
end

local ++tests
tempfile source
capture noisily {
    _tt_edge_source `source'
    global QA_EDGE_MASKS ""
    * expect: REFUSED
    qa_option_domain, command(stratetab, using(`source') outcomes(1) ratescale(1) ///
        digits(4) frame(_tt_masks) smallcells(@v@)) inside("0;3;5;6") ///
        outside("-1;1;2;3.5;.;.a") check(_tt_edge_mask)
    assert r(n_cells) == 10 & r(n_violations) == 0
    assert strtrim("$QA_EDGE_MASKS") == "0 3 5 6"
}
local outcome = _rc
capture erase "`source'.dta"
capture frame drop _tt_masks
capture macro drop QA_EDGE_MASKS
if `outcome' {
    local ++fail
    display as error "FAIL: stratetab smallcells() rc=" `outcome'
}
else {
    local ++pass
    display as result "PASS: stratetab smallcells()"
}

**# The two interior p-value thresholds straddle a nontrivial log-rank p
* Flip one censored observation. Arm 1 now has six failures and four
* survivors. Each other arm has five of each.
python:
import re, sys, types
def _tt_edge_style():
    cmd = Macro.getLocal("cmd")
    kind, raw = re.search(r"(fontsize|boldp|highlight)\(([^)]+)\)", cmd).groups()
    value = float(raw)
    path = Path(re.search(r'xlsx\("([^"]+)"\)', cmd).group(1))
    book = load_workbook(path)
    sheet = book["Tests"]
    assert sheet["C3"].value == "6 / 10" and sheet["F3"].value == "5 / 10"
    assert sheet["C5"].value == "40.0%" and sheet["F5"].value == "50.0%"
    assert .000001 < float(sheet["G3"].value) < .999999
    assert sheet["B6"].value.startswith("Log-rank test:")
    if kind == "fontsize":
        assert sheet["C5"].font.sz == value and sheet["B6"].font.sz == value
    elif kind == "boldp":
        assert all(sheet[c].font.bold == (float(sheet["G3"].value) < value) for c in ("B6","G3"))
        assert not sheet["C5"].font.bold
    else:
        assert (sheet["B6"].fill.patternType == "solid") == (float(sheet["G3"].value) < value)
        assert not sheet["C5"].fill.patternType
    book.close()
    _tt_edge_styles.last = path.read_bytes()
    _tt_edge_styles.seen.append((kind,value))
_tt_edge_styles = types.ModuleType("_tt_edge_styles")
_tt_edge_styles.check = _tt_edge_style
sys.modules["_tt_edge_styles"] = _tt_edge_styles
end

foreach option in fontsize boldp highlight {
    local ++tests
    tempfile base
    local book "`base'.xlsx"
    capture noisily {
        qa_fx_a7_labelled, clear seed(37)
        quietly replace y = 1 in 2
        generate double follow = 2-y
        quietly stset follow, failure(y)
        python: _tt_edge_styles.seen = []
        if "`option'" == "fontsize" {
            * expect: REFUSED
            qa_option_domain, command(survtab, by(group) times(1) events timeunit(years) ///
                xlsx("`book'") sheet(Tests) fontsize(@v@)) inside("1;72") ///
                outside("-1;0;1.5;73;.;.a") check(python: __import__("_tt_edge_styles").check())
        }
        else if "`option'" == "boldp" {
            * expect: REFUSED
            qa_option_domain, command(survtab, by(group) times(1) events timeunit(years) ///
                xlsx("`book'") sheet(Tests) boldp(@v@)) inside(".000001;.999999") ///
                outside("-.01;0;1;1.01;.;.a") check(python: __import__("_tt_edge_styles").check())
        }
        else {
            * expect: REFUSED
            qa_option_domain, command(survtab, by(group) times(1) events timeunit(years) ///
                xlsx("`book'") sheet(Tests) highlight(@v@)) inside(".000001;.999999") ///
                outside("-.01;0;1;1.01;.;.a") check(python: __import__("_tt_edge_styles").check())
        }
        assert r(n_cells) == 8 & r(n_violations) == 0
        python: assert _tt_edge_styles.seen == [("`option'", v) for v in ((1,72) if "`option'" == "fontsize" else (.000001,.999999))]
        python: assert Path(Macro.getLocal("book")).read_bytes() == _tt_edge_styles.last
    }
    local outcome = _rc
    capture erase "`book'"
    if `outcome' {
        local ++fail
        display as error "FAIL: survtab `option'() rc=" `outcome'
    }
    else {
        local ++pass
        display as result "PASS: survtab `option'()"
    }
}

display "RESULT: validation_tabtools_fixture_rate_edges tests=`tests' pass=`pass' fail=`fail'"
log close _all
if `fail' exit 1
