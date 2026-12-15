*! validation_tabtools_fixture_reg_options.do -- collected model presentation and export
*! Author: Timothy P Copeland, Karolinska Institutet
version 17.0
clear all
set more off
set varabbrev off
if substr("`c(pwd)'", -3, .) != "/qa" exit 198
local pkg_dir = substr("`c(pwd)'", 1, strlen("`c(pwd)'") - 3)
adopath ++ "`pkg_dir'"
capture log close _all
log using validation_tabtools_fixture_reg_options.log, text replace
quietly do _qa_fx_a1.do
quietly do _qa_state.do
quietly tabtools set clear
java set heapmax 256m
local tests 0
local fail 0
python: from pathlib import Path
python: from sfi import Macro

program define _tt_reg_result
    args rc n failures name
    c_local tests = `n' + 1
    c_local fail = `failures' + (`rc' != 0)
    if `rc' display as error "FAIL: `name' (rc `rc')"
    else display as result "PASS: `name'"
end

**# CDISC defaults, row placement, masking, and actual output styles
tempfile book md receipt
tempname display plot fit table fh
capture noisily {
    qa_fx_a1_sat, clear
    collect clear
    quietly collect: regress y a x2 s, level(90)
    matrix `fit' = r(table)
    file open `fh' using "`md'.md", text write
    file write `fh' "Earlier section" _n
    file close `fh'
    quietly regtab, cdisc level(90) drop(s) cellnote("x2" 1 "Masked") ///
        addrow("Setting" "Trial", after(a)) cilabel("Bounds") plabel("Tail") ///
        footnote("Study arms") frame(`display') eplotframe(`plot') ///
        borderstyle(medium) font("Courier New") headershade zebra ///
        headercolor("10 45 100") zebracolor("200 230 240") ///
        xlsx("`book'.xlsx") sheet(Known) markdown("`md'.md") mdappend
    matrix `table' = r(table)
    assert r(ci_level) == 90 & rowsof(`table') == 2 & colsof(`table') == 1
    assert "`: rownames `table''" == "a Intercept"
    assert abs(`table'[1,1] - `fit'[1,1]) < 1e-12 & abs(`table'[2,1] - `fit'[1,4]) < 1e-12
    frame `plot': assert _N == 2 & label[1] == "a" & label[2] == "Intercept"
    frame `plot': assert abs(ll[1] - `fit'[5,1]) < 1e-12 & abs(ul[1] - `fit'[6,1]) < 1e-12
    frame `display' {
        assert _N == 8 & c1[3] == "Estimate" & c2[3] == "Bounds" & c3[3] == "Tail"
        assert A[4] == "a" & c1[4] == strtrim(string(`fit'[1,1], "%9.4f"))
        assert A[5] == "Setting" & c1[5] == "Trial" & A[6] == "x2"
        assert c1[6] == "Masked" & c2[6] == "" & c3[6] == ""
        assert A[7] == "Intercept" & A[8] == "Observations" & c1[8] == "120"
    }
    shell python3 tools/check_xlsx.py "`book'.xlsx" --sheet Known --exact-rows 9 ///
        --font "Courier New" --border-row 3 bottom medium --fill-color 3 "10 45 100" ///
        --fill-color 5 "200 230 240" --fill-color 7 "200 230 240" --cell C3 Estimate ///
        --cell C5 Trial --cell C6 Masked --merged-row 6 --cell C8 120 ///
        --italic-cell B9 --cell B9 "Study arms" --result-file "`receipt'"
    file open `fh' using "`receipt'", text read
    file read `fh' verdict
    file close `fh'
    assert "`verdict'" == "PASS"
    python:
body = Path(Macro.getLocal("md") + ".md").read_text().splitlines()
assert body[0] == "Earlier section" and body[-1] == "*Study arms*"
assert body.count("|  | Model: Estimate | Model: Bounds | Model: Tail |") == 1
i = body.index("| Setting | Trial |  |  |")
assert body[i-1].startswith("| a | ") and body[i+1] == "| x2 | Masked |  |  |"
assert "| Observations | 120 |  |  |" in body
end
}
_tt_reg_result `=_rc' `tests' `fail' cdisc_exports
capture frame drop `display'
capture frame drop `plot'
capture erase "`book'.xlsx"
capture erase "`md'.md"

**# Transpose keeps model identity and the untransposed numeric return
capture noisily {
    qa_fx_a1_sat, clear
    collect clear
    quietly collect: regress y a
    matrix `fit' = r(table)
    quietly collect: regress y a x2
    tempname adjusted
    matrix `adjusted' = r(table)
    quietly regtab, transpose keep(a) collabels(a "Treatment") ///
        addcol("Adjustment" "None" "Binary") models("Crude" \ "Adjusted") ///
        cilabel("Bounds") plabel("Tail") digits(4) frame(`display')
    matrix `table' = r(table)
    assert r(N_models) == 2 & rowsof(`table') == 1 & colsof(`table') == 2
    * The saturated fixture has 35/60 events in a=1 and 23/60 in a=0.
    assert abs(`table'[1,1] - 12/60) < 1e-12 & abs(`table'[1,2] - `adjusted'[1,1]) < 1e-12
    frame `display' {
        assert _N == 5 & A[4] == "Crude" & A[5] == "Adjusted"
        assert c1[2] == "Treatment" & c2[2] == "Treatment" & c3[2] == "Adjustment"
        assert c1[3] == "Coef. (Bounds)" & c2[3] == "Tail"
        assert c3[4] == "None" & c3[5] == "Binary"
        foreach m in 1 2 {
            local src = cond(`m' == 1, "`fit'", "`adjusted'")
            local wanted = strtrim(string(`src'[1,1], "%9.4f")) + " (" + ///
                strtrim(string(`src'[5,1], "%9.4f")) + ", " + strtrim(string(`src'[6,1], "%9.4f")) + ")"
            assert strtrim(c1[`m'+3]) == "`wanted'"
        }
    }
}
_tt_reg_result `=_rc' `tests' `fail' transpose
capture frame drop `display'

**# A constraint fixes the estimate, with no interval or test
constraint free
local num = r(free)
capture noisily {
    qa_fx_a1_sat, clear
    collect clear
    constraint define `num' a = 0.125
    quietly collect: cnsreg y a x2, constraints(`num')
    quietly regtab, cnslabel("Fixed") frame(`display') eplotframe(`plot') digits(4)
    matrix `table' = r(table)
    assert rowsof(`table') == 3 & abs(`table'[1,1] - 1/8) < 1e-12
    frame `display': assert A[4] == "a" & c1[4] == "0.1250" & c2[4] == "Fixed" & c3[4] == ""
    frame `plot': assert label[1] == "a" & rowtype[1] == "constrained" & abs(estimate[1] - 1/8) < 1e-12
    frame `plot': assert missing(ll[1]) & missing(ul[1]) & missing(pvalue[1])
}
_tt_reg_result `=_rc' `tests' `fail' constrained
capture constraint drop `num'
capture frame drop `display'
capture frame drop `plot'

**# Ordered thresholds stay on the original scale alongside odds ratios
capture noisily {
    qa_fx_a1_logit, clear seed(37)
    collect clear
    quietly collect: ologit xcat y x1, nolog
    matrix `fit' = r(table)
    quietly regtab, keepintercept cutlabels("First cut \ Second cut") ///
        digits(4) frame(`display') eplotframe(`plot')
    matrix `table' = r(table)
    assert rowsof(`table') == 4 & abs(`table'[1,1] - exp(`fit'[1,1])) < 1e-12
    forvalues j = 3/4 {
        local text = cond(`j' == 3, "First cut", "Second cut")
        frame `display': assert A[`j'+3] == "`text'" & c3[`j'+3] == ""
        frame `plot': assert label[`j'] == "`text'" & missing(pvalue[`j'])
        frame `plot': assert abs(estimate[`j'] - `fit'[1,`j']) < 1e-12
        frame `plot': assert abs(ll[`j'] - `fit'[5,`j']) < 1e-12 & abs(ul[`j'] - `fit'[6,`j']) < 1e-12
    }
}
_tt_reg_result `=_rc' `tests' `fail' cutpoints
capture frame drop `display'
capture frame drop `plot'

**# A second level must not relabel an already-collected interval
tempfile cause
capture noisily {
    qa_fx_a1_sat, clear
    collect clear
    quietly collect: regress y a, level(90)
    qa_state_snapshot, tag(wrong_level)
    log using "`cause'", text replace name(regcause) nomsg
    * expect: REFUSED
    capture noisily regtab, level(95) frame(`display')
    local rc = _rc
    log close regcause
    assert `rc' == 198
    python: assert "level(95) conflicts with the active collection's 90% intervals" in Path(Macro.getLocal("cause")).read_text()
    qa_state_compare, tag(wrong_level)
}
_tt_reg_result `=_rc' `tests' `fail' level_conflict
capture log close regcause
capture frame drop `display'

**# No workbook exists to open, so the shell must never be reached
tempfile cause
capture noisily {
    qa_fx_a1_sat, clear
    collect clear
    quietly collect: regress y a
    qa_state_snapshot, tag(no_book)
    log using "`cause'", text replace name(regcause) nomsg
    * expect: REFUSED
    capture noisily regtab, open
    local rc = _rc
    log close regcause
    assert `rc' == 198
    python: assert "open requires xlsx() or excel()" in Path(Macro.getLocal("cause")).read_text()
    qa_state_compare, tag(no_book)
}
_tt_reg_result `=_rc' `tests' `fail' open_requires_workbook
capture log close regcause

local pass = `tests' - `fail'
display "RESULT: validation_tabtools_fixture_reg_options tests=`tests' pass=`pass' fail=`fail' skip=0"
log close
if `fail' exit 1
