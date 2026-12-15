*! validation_tabtools_fixture_model_edges.do -- collected fits and network contrast transport
*! Timothy P Copeland, Karolinska Institutet
version 17.0
clear all
set more off
set varabbrev off
if substr("`c(pwd)'", -3, .) != "/qa" exit 198
local pkg_dir = substr("`c(pwd)'", 1, strlen("`c(pwd)'") - 3)
adopath ++ "`pkg_dir'"
capture log close _all
log using validation_tabtools_fixture_model_edges.log, text replace
quietly do _qa_fx_a1.do
quietly do _qa_fx_a6.do
quietly do _qa_metamorphic.do
quietly do _qa_state.do

local tests 0
local fail 0
program define _tt_edge_result
    args rc n failures name
    c_local tests = `n' + 1
    c_local fail = `failures' + (`rc' != 0)
    if `rc' display as error "FAIL: `name' (rc `rc')"
    else display as result "PASS: `name'"
end

**# Collected models
* The native fit supplies the unrounded inputs. Each mapping gives the
* expected native column, label, display row and plot row (column:label:display:plot).
* Check the sample and non-estimable rows independently of the fitted table.
program define _tt_fit_rows
    args n nplot map excluded
    tempname fit disp plot
    matrix `fit' = r(table)
    assert e(N) == `n'
    qa_state_snapshot, tag(tt_fit)
    quietly regtab, frame(`disp') eplotframe(`plot') digits(4) stats(n)
    assert r(N_models) == 1 & r(ci_level) == 95
    frame `disp': assert A[_N] == "Observations" & real(subinstr(c1[_N], ",", "", .)) == `n'
    frame `plot': assert _N == `nplot'
    foreach entry of local map {
        tokenize `"`entry'"', parse(":")
        local col `1'
        local label `3'
        local row `5'
        local j `7'
        frame `plot': assert strtrim(label[`j']) == "`label'" & rowtype[`j'] == "effect" & source_row[`j'] == `row' - 3
        frame `disp': assert strtrim(A[`row']) == "`label'"
        foreach field in estimate ll ul pvalue {
            local i = cond("`field'" == "estimate", 1, rownumb(`fit', "`field'"))
            tempname target
            scalar `target' = `fit'[`i', `col']
            if e(cmd) == "logit" & "`field'" != "pvalue" scalar `target' = exp(`target')
            frame `plot': assert !missing(`field'[`j'], `target') & abs(`field'[`j'] - `target') < 1e-12 * (1 + abs(`target'))
            if "`field'" == "estimate" {
                frame `disp': assert strtrim(c1[`row']) == strtrim(string(`target', "%20.4f"))
            }
            scalar drop `target'
        }
    }
    foreach entry of local excluded {
        tokenize `"`entry'"', parse(":")
        frame `disp': assert subinstr(A[`1'], " ", "", .) == "`3'" & c1[`1'] == "`5'" & c2[`1'] == "" & c3[`1'] == ""
        frame `plot': assert source_row != `1' - 3
    }
    frame `plot': quietly count if rowtype == "reference"
    assert r(N) == `nplot' - `: word count `map''
    frame `plot': assert rowtype != "reference" | (missing(estimate) & missing(ll) & missing(ul) & missing(pvalue))
    frame drop `disp' `plot'
    qa_state_compare, tag(tt_fit)
end

capture noisily {
    * expect: EXACT
    qa_fx_a1_logit, clear seed(37) perturb(separate)
    collect clear
    quietly collect: logit y i.xcat, nolog
    assert e(sample) == (xcat != 3)
    _tt_fit_rows 240 2 "2:2:6:2" "7:3:Empty"
}
_tt_edge_result `=_rc' `tests' `fail' separate

capture noisily {
    * expect: EXACT
    qa_fx_a1_logit, clear seed(37) perturb(collinear)
    collect clear
    quietly collect: regress y x1 x3
    _tt_fit_rows 360 2 "1:x1:4:1 3:Intercept:6:2" "5:x3:Omitted"
}
_tt_edge_result `=_rc' `tests' `fail' collinear

capture noisily {
    * expect: EXACT
    qa_fx_a1_logit, clear seed(37) perturb(single_level)
    collect clear
    quietly collect: regress y x1 i.x2
    _tt_fit_rows 360 2 "1:x1:4:1 3:Intercept:7:2" "6:0:Omitted"
}
_tt_edge_result `=_rc' `tests' `fail' single_level

capture noisily {
    * expect: EXACT
    qa_fx_a1_logit, clear seed(37) perturb(base_absent)
    collect clear
    quietly collect: regress y ib1.xcat if insample
    assert e(sample) == (xcat != 1)
    _tt_fit_rows 240 2 "2:2:6:1 4:Intercept:8:2" "5:1:Empty 7:3:Omitted"
}
_tt_edge_result `=_rc' `tests' `fail' base_absent

capture noisily {
    * expect: EXACT
    qa_fx_a1_logit, clear seed(37) perturb(codes_multidigit)
    collect clear
    quietly collect: regress y i.xcat
    _tt_fit_rows 360 4 "2:11:6:2 3:111:7:3 4:Intercept:8:4"
}
_tt_edge_result `=_rc' `tests' `fail' codes_multidigit

capture noisily {
    * expect: EXACT
    qa_fx_a1_logit, clear seed(37) perturb(miss_subgroup)
    collect clear
    quietly collect: regress y x1 i.xcat
    assert e(sample) == !missing(x1)
    _tt_fit_rows 300 5 "1:x1:4:1 3:2:7:3 4:3:8:4 5:Intercept:9:5"
}
_tt_edge_result `=_rc' `tests' `fail' miss_subgroup

capture noisily {
    * expect: EXACT
    qa_fx_a1_logit, clear seed(37) perturb(zero_weight)
    collect clear
    quietly collect: regress y a [fw=w]
    assert e(sample) == (mod(id, 10) != 0)
    _tt_fit_rows 324 2 "1:treatment:4:1 2:Intercept:5:2"
}
_tt_edge_result `=_rc' `tests' `fail' zero_weight

capture noisily {
    * expect: EXACT
    qa_fx_a1_logit, clear seed(37) perturb(extreme_weight)
    collect clear
    quietly collect: regress y a [fw=w]
    _tt_fit_rows 10359 2 "1:treatment:4:1 2:Intercept:5:2"
}
_tt_edge_result `=_rc' `tests' `fail' extreme_weight

capture noisily {
    * expect: EXACT
    qa_fx_a1_logit, clear seed(37) perturb(near_positivity)
    collect clear
    quietly collect: regress y i.a##i.x2 if xcat == 3
    assert e(sample) == (xcat == 3)
    _tt_fit_rows 120 7 "2:1:6:2 4:1:9:4 9:Intercept:15:7" ///
        "12:treatment=0#x2=1:Empty 14:treatment=1#x2=1:Omitted"
}
_tt_edge_result `=_rc' `tests' `fail' near_positivity

capture noisily {
    * expect: EXACT
    qa_fx_a1_logit, clear seed(37) perturb(scale_shift)
    collect clear
    quietly collect: regress y x1
    assert _b[_cons] < -1e7
    _tt_fit_rows 360 2 "1:x1:4:1 2:Intercept:5:2"
}
_tt_edge_result `=_rc' `tests' `fail' scale_shift

**# Study contrasts through both table commands
* These commands publish supplied contrasts. A disconnected design has two
* valid within-study contrasts and no cross-study comparison. For zero cells
* the generator already applies its documented correction to the log odds.
program define _tt_study_rows
    args count
    tempname C V source disp plot combined points
    local op "`r(perturb)'"
    matrix `C' = r(truth_contrasts)
    matrix `V' = r(truth_multiarm_cov)
    assert rowsof(`C') == `count'
    matrix `source' = `C'[1...,5], J(`count',3,.)
    if "`op'" == "multi_arm_correlation" {
        * For C-B = (C-A) - (B-A), the common control cancels.
        * Each of the three differences must have variance 2*SD^2/n.
        assert `V'[1,2] == 4/900
        matrix `source'[1,1] = `C'[1...,4]
        forvalues i = 1/3 {
            tempname v
            if `i' < 3 scalar `v' = `V'[`i',`i']
            else scalar `v' = `V'[1,1] + `V'[2,2] - 2*`V'[1,2]
            assert abs(`v' - 8/900) < 1e-14
            matrix `source'[`i',2] = `C'[`i',4] - invnormal(.975)*sqrt(`v')
            matrix `source'[`i',3] = `C'[`i',4] + invnormal(.975)*sqrt(`v')
        }
    }
    local keys
    local order
    forvalues i = 1/`count' {
        local key`i' s`=`C'[`i',1]'f`=`C'[`i',2]'t`=`C'[`i',3]'
        local keys `keys' `key`i''
        if `i' > 1 local order `i' `order'
    }
    matrix rownames `source' = `keys'
    qa_state_snapshot, tag(tt_net)
    quietly effecttab, from(`source') digits(4) frame(`disp') eplotframe(`plot')
    assert r(N_rows) == `count' + 3 & r(N_cols) == 5
    * Selection preserves source order within a frame, then appends row 1.
    quietly comptab `disp' `disp', rows(`order' \ 1) frame(`combined') eplotframe(`points')
    assert r(N_rows) == `count' + 3 & r(N_models) == 1 & r(N_frames) == 2

    forvalues i = 1/`count' {
        local text = strtrim(string(`source'[`i',1], "%12.4f"))
        foreach view in source composite {
            local j = cond("`view'" == "source", `i', cond(`i' == 1, `count', `i' - 1))
            local d = cond("`view'" == "source", "`disp'", "`combined'")
            local p = cond("`view'" == "source", "`plot'", "`points'")
            frame `d': assert strtrim(A[`j'+3]) == "`key`i''" & strtrim(c1[`j'+3]) == "`text'"
            frame `p': assert _N == `count' & source_row[`j'] == `i' & label[`j'] == "`key`i''"
            frame `p': assert rowtype[`j'] == "effect" & missing(pvalue[`j'])
            frame `p': assert abs(estimate[`j'] - `source'[`i',1]) < 1e-13
            if "`op'" == "multi_arm_correlation" {
                frame `p': assert abs(ll[`j'] - `source'[`i',2]) < 1e-13 & abs(ul[`j'] - `source'[`i',3]) < 1e-13
            }
            else {
                frame `p': assert missing(ll[`j']) & missing(ul[`j'])
                frame `d': assert c2[`j'+3] == "" & c3[`j'+3] == ""
            }
        }
    }
    frame drop `disp' `plot' `combined' `points'
    qa_state_compare, tag(tt_net)
end

capture noisily {
    qa_fx_a6_network, clear tier(micro) seed(37)
    _tt_study_rows 6
}
_tt_edge_result `=_rc' `tests' `fail' friendly_network

capture noisily {
    * expect: EXACT
    qa_fx_a6_network, clear tier(micro) seed(37) perturb(disconnected_network)
    _tt_study_rows 2
}
_tt_edge_result `=_rc' `tests' `fail' disconnected_network

capture noisily {
    * expect: EXACT
    qa_fx_a6_network, clear tier(micro) seed(37) perturb(zero_cells)
    _tt_study_rows 6
}
_tt_edge_result `=_rc' `tests' `fail' zero_cells

capture noisily {
    * expect: EXACT
    qa_fx_a6_network, clear tier(micro) seed(37) perturb(single_study)
    _tt_study_rows 3
}
_tt_edge_result `=_rc' `tests' `fail' single_study

capture noisily {
    * expect: EXACT
    qa_fx_a6_network, clear tier(micro) seed(37) perturb(multi_arm_correlation)
    _tt_study_rows 3
}
_tt_edge_result `=_rc' `tests' `fail' multi_arm_correlation

capture noisily {
    * expect: EXACT
    qa_fx_a6_network, clear tier(micro) seed(37) perturb(reversed_contrasts)
    _tt_study_rows 6
}
_tt_edge_result `=_rc' `tests' `fail' reversed_contrasts

**# Option boundaries and their observable effects
program define _tt_reg_setup
    collect clear
    quietly collect: regress y x1 x2
end

program define _tt_reg_cells
    args option value
    frame tt_precision: assert _N == 6 & A[4] == "x1" & A[5] == "x2"
    if "`option'" == "starslevels" {
        * This design puts x1 between .000001 and .001, x2 between .2
        * and .999999, and the intercept below .000001.
        local x1 = cond(`value' == 1, "**", "***")
        local x2 = cond(`value' == 1, "*", "")
        frame tt_precision: assert c1[4] == "0.1083`x1'" & c1[5] == "0.0167`x2'" & c1[6] == "0.3778***"
    }
    else {
        local j = cond("`option'" == "pdp", 1, 2)
        tempname prob
        scalar `prob' = 2*ttail(e(df_r), abs(_b[x`j']/_se[x`j']))
        if `j' == 1 assert inrange(`prob', .000001, .001)
        if `j' == 2 assert inrange(`prob', .2, .9)
        local wanted = strtrim(string(`prob', "%12.`value'f"))
        if `value' == 1 & `j' == 1 local wanted "<0.1"
        frame tt_precision: assert strtrim(c3[3+`j']) == "`wanted'"
    }
    frame drop tt_precision
end

foreach dp in 1 10 {
    capture noisily {
        qa_fx_a1_logit, clear seed(37)
        * expect: REFUSED
        qa_option_domain, command(regtab, pdp(@v@) frame(tt_precision)) ///
            inside("`dp'") outside("-1;0;11;2.5;.;.a") setup(_tt_reg_setup) check(_tt_reg_cells pdp `dp')
        assert r(n_cells) == 7 & r(n_violations) == 0
    }
    _tt_edge_result `=_rc' `tests' `fail' pdp_`dp'
    capture frame drop tt_precision

    capture noisily {
        qa_fx_a1_logit, clear seed(37)
        * expect: REFUSED
        qa_option_domain, command(regtab, highpdp(@v@) frame(tt_precision)) ///
            inside("`dp'") outside("-1;0;11;2.5;.;.a") setup(_tt_reg_setup) check(_tt_reg_cells highpdp `dp')
        assert r(n_cells) == 7 & r(n_violations) == 0
    }
    _tt_edge_result `=_rc' `tests' `fail' highpdp_`dp'
    capture frame drop tt_precision

    capture noisily {
        qa_fx_a1_logit, clear seed(37)
        local levels = cond(`dp' == 1, ".999999 .2 .000001;.9 .1 .0001", ".05 .01 .001;.2 .1 .05")
        * expect: REFUSED
        qa_option_domain, command(regtab, stars starslevels(@v@) digits(4) frame(tt_precision)) ///
            inside("`levels'") outside("1 .2 .1;.2 .1 0;.2 .2 .1;.2 .1 .1;.2 .1 .3;.2 .1;.3 .2 .1 .05;. .2 .1") ///
            setup(_tt_reg_setup) check(_tt_reg_cells starslevels `dp')
        assert r(n_cells) == 10 & r(n_violations) == 0
    }
    _tt_edge_result `=_rc' `tests' `fail' starslevels_`dp'
    capture frame drop tt_precision
}

foreach fs in 1 72 {
    tempfile book receipt
    capture noisily {
        qa_fx_a6_estmat, clear seed(37)
        tempname source display fh
        quietly mkmat b ll ul p, matrix(`source')
        matrix rownames `source' = First Second Third
        quietly effecttab, from(`source') frame(`display') digits(4)
        * expect: REFUSED
        qa_option_domain, command(comptab `display', rows(1 3) fontsize(@v@) xlsx("`book'.xlsx") sheet(Selected)) ///
            inside("`fs'") outside("-1;0;73;2.5;.;.a")
        assert r(n_cells) == 7 & r(n_violations) == 0
        * A refusal must leave the preceding successful workbook intact.
        shell python3 tools/check_xlsx.py "`book'.xlsx" --sheet Selected --fontsize `fs' ///
            --cell B4 First --cell C4 0.5000 --cell B5 Third --cell C5 2.0000 --result-file "`receipt'"
        file open `fh' using "`receipt'", read text
        file read `fh' verdict
        file close `fh'
        assert "`verdict'" == "PASS"
    }
    _tt_edge_result `=_rc' `tests' `fail' fontsize_`fs'
    capture frame drop `display'
    capture erase "`book'.xlsx"
}

local pass = `tests' - `fail'
display "RESULT: validation_tabtools_fixture_model_edges tests=`tests' pass=`pass' fail=`fail' skip=0"
log close
if `fail' exit 1
