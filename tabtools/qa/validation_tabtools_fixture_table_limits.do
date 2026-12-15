*! validation_tabtools_fixture_table_limits.do - layout, suppression and font boundaries
*! Timothy P Copeland, Karolinska Institutet
version 17.0
clear all
set more off
set varabbrev off
capture log close _all
log using validation_tabtools_fixture_table_limits.log, text replace
local pkg_dir = regexr("`c(pwd)'", "/qa$", "")
adopath ++ "`pkg_dir'"
quietly tabtools set clear
do _qa_fx_a7.do
do _qa_metamorphic.do
local pass 0
local fail 0

* The four groups have ten consecutive integers each. Combining the first
* two and last two gives 20 per arm and exactly 10 events in each arm.
qa_fx_a7_labelled, clear seed(37)
generate byte exposed = group > 2
assert _N == 40 & x == _n & y == mod(_n, 2) & exposed == (_n > 20)

program define _tt_limit_total
    args position
    frame _tt_limit {
        unab cols : _all
        if "`position'" == "before" assert "`cols'" == "factor exposed_T exposed_0 exposed_1 pvalue"
        else assert "`cols'" == "factor exposed_0 exposed_1 exposed_T pvalue"
        assert exposed_T[1] == "Total" & exposed_T[2] == "N=40"
        assert exposed_T[3] == "20.5±11.7"
        assert exposed_0[3] == "10.5±5.9" & exposed_1[3] == "30.5±5.9"
    }
    frame drop _tt_limit
end

program define _tt_limit_smd
    args kind
    assert "`r(smdtype)'" == "`kind'"
    tempname result target
    matrix `result' = r(table)
    * Sample variance for 1,...,n is n(n+1)/12. Means are 5.5, 15.5,
    * 25.5 and 35.5, with pooled mean 20.5. Use the documented contrasts.
    scalar `target' = cond("`kind'" == "population", 15 / sqrt(40*41/12), ///
        cond("`kind'" == "pair", 10, 30) / sqrt(10*11/12))
    assert rowsof(`result') == 1 & colsof(`result') == 2
    assert !missing(`result'[1,2], scalar(`target'))
    assert abs(`result'[1,2] - scalar(`target')) < 1e-12
end

program define _tt_limit_out
    args option threshold
    assert r(`option') == `threshold'
    tempname result
    matrix `result' = r(table)
    assert rowsof(`result') == 1 & colsof(`result') == 8
    assert `result'[1,1] == 20 & `result'[1,2] == 10 & `result'[1,3] == 20 & `result'[1,4] == 10
    if "`option'" == "minevents" & `threshold' > 10 {
        assert `result'[1,8] == -1
        assert `result'[1,5] == . & `result'[1,6] == . & `result'[1,7] == .
        frame _tt_limit: assert c3[1] == "–" & c1[1] == "10/20 (50.0)"
    }
    else {
        * Equal risks imply RR = 1 even when the display masks both counts.
        assert `result'[1,8] == 0 & abs(`result'[1,5] - 1) < 1e-10
        if "`option'" == "smallcells" & `threshold' > 10 {
            frame _tt_limit: assert c1[1] == "<11/20" & c2[1] == c1[1] & c3[1] == ""
        }
        else {
            frame _tt_limit: assert c1[1] == "10/20 (50.0)" & c2[1] == c1[1] & substr(c3[1],1,6) == "1.00 ("
        }
    }
    frame drop _tt_limit
end

**# Position of the total column
foreach position in before after {
    capture noisily {
        * expect: REFUSED
        qa_option_domain, command(desctab, by(exposed) vars(x contn %9.1f) total(@v@) frame(_tt_limit)) ///
            inside(`position') outside(middle) check(_tt_limit_total `position')
        assert r(n_cells) == 2 & strtrim("`r(cells)'") == "`position':inside:0 middle:outside:198"
    }
    local rc = _rc
    capture frame drop _tt_limit
    if `rc' {
        display as error "FAIL: total(`position') rc=`rc'"
        local ++fail
    }
    else local ++pass
}

**# All three SMD definitions must give distinct answers on this design
foreach kind in pair population maxpair {
    capture noisily {
        * expect: REFUSED
        qa_option_domain, command(desctab, by(group) vars(x contn) smd smdtype(@v@)) ///
            inside(`kind') outside(unknown) check(_tt_limit_smd `kind')
        assert r(n_cells) == 2 & strtrim("`r(cells)'") == "`kind':inside:0 unknown:outside:198"
    }
    if _rc {
        display as error "FAIL: smdtype(`kind')"
        local ++fail
    }
    else local ++pass
}

**# Equality fits the model and prints counts. One event short changes the display.
foreach threshold in 0 3 10 11 {
    capture noisily {
        * expect: REFUSED
        qa_option_domain, command(outtab y, exposure(exposed) estimator(poisson, irr) minevents(@v@) frame(_tt_limit)) ///
            inside(`threshold') outside("-1;1.5;.;.a") check(_tt_limit_out minevents `threshold')
        assert r(n_cells) == 5 & r(n_violations) == 0
        assert strtrim("`r(cells)'") == "`threshold':inside:0 -1:outside:198 1.5:outside:198 .:outside:198 .a:outside:198"
    }
    local rc = _rc
    capture frame drop _tt_limit
    if `rc' {
        display as error "FAIL: minevents(`threshold') rc=`rc'"
        local ++fail
    }
    else local ++pass

    capture noisily {
        * expect: REFUSED
        qa_option_domain, command(outtab y, exposure(exposed) estimator(poisson, irr) smallcells(@v@) frame(_tt_limit)) ///
            inside(`threshold') outside("-1;1;2;3.5;.;.a") check(_tt_limit_out smallcells `threshold')
        assert r(n_cells) == 7 & r(n_violations) == 0
        assert strtrim("`r(cells)'") == "`threshold':inside:0 -1:outside:198 1:outside:198 2:outside:198 3.5:outside:198 .:outside:198 .a:outside:198"
    }
    local rc = _rc
    capture frame drop _tt_limit
    if `rc' {
        display as error "FAIL: smallcells(`threshold') rc=`rc'"
        local ++fail
    }
    else local ++pass
}

python:
def _tt_limit_workbook():
    from openpyxl import load_workbook
    from sfi import Macro
    workbook = load_workbook(Macro.getLocal("book"))
    sheet = workbook["Result"]
    expected = "5 (25.0%)" if Macro.getLocal("cmd") == "crosstab" else "10/20 (50.0)"
    assert sheet["C3"].value == expected
    assert all(sheet[ref].font.sz == int(Macro.getLocal("size")) for ref in ("B2", "C3", "D3"))
    workbook.close()
end

**# Read the actual font size and body text back from each workbook
foreach size in 1 72 {
    foreach cmd in crosstab outtab {
        tempfile stub
        local book "`stub'.xlsx"
        capture noisily {
            if "`cmd'" == "crosstab" {
                * expect: REFUSED
                qa_option_domain, command(crosstab group y, fontsize(@v@) xlsx("`book'") sheet(Result)) ///
                    inside(`size') outside("0;73;1.5;.;.a")
            }
            else {
                * expect: REFUSED
                qa_option_domain, command(outtab y, exposure(exposed) estimator(poisson, irr) fontsize(@v@) xlsx("`book'") sheet(Result)) ///
                    inside(`size') outside("0;73;1.5;.;.a")
            }
            assert r(n_cells) == 6 & r(n_violations) == 0
            assert strtrim("`r(cells)'") == "`size':inside:0 0:outside:198 73:outside:198 1.5:outside:198 .:outside:198 .a:outside:198"
            python: _tt_limit_workbook()
        }
        local rc = _rc
        capture erase "`book'"
        if `rc' {
            display as error "FAIL: `cmd' fontsize(`size') rc=`rc'"
            local ++fail
        }
        else local ++pass
    }
}

local tests = `pass' + `fail'
display "RESULT: validation_tabtools_fixture_table_limits tests=`tests' pass=`pass' fail=`fail'"
log close _all
if `fail' exit 1
