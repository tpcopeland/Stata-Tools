* test_model_output_contracts.do - Model table labels, numbers and caller state
* Timothy P Copeland, Karolinska Institutet
version 17.0
clear all
set varabbrev off
if "$TABTOOLS_QA_OUTPUT_DIR" == "" capture log close _all
capture log close _modelqa
log using "test_model_output_contracts.log", replace text name(_modelqa)
local qa_dir "`c(pwd)'"
assert substr("`qa_dir'", -3, .) == "/qa"
local pkg_dir = substr("`qa_dir'", 1, strlen("`qa_dir'") - 3)
adopath ++ "`pkg_dir'"
discard
quietly tabtools set clear
local pass 0
local fail 0

**# Count-equation ratios and untransformed ancillary coefficients on replay
clear
set seed 191
set obs 1500
generate double x = rnormal()
generate double z = rnormal()
generate long y = rpoisson(exp(1 + .5*x) * rgamma(2, .5))
foreach cmd in gnbreg zip zinb {
    if "`cmd'" == "zip" replace y = 0 if runiform() < invlogit(-.5 + .7*z)
    local ancillary = cond("`cmd'" == "gnbreg", "lnalpha(z)", "inflate(z)")
    capture noisily {
        quietly `cmd' y x, `ancillary'
        assert e(converged) == 1
        matrix fitted = e(b)
        collect clear
        quietly collect: `cmd', irr
        quietly regtab, keepintercept
        matrix ratios = r(table)
        assert !missing(ratios[1,1], exp(fitted[1,1]))
        assert reldif(ratios[1,1], exp(fitted[1,1])) < 1e-12
        assert !missing(ratios[3,1], fitted[1,3])
        assert reldif(ratios[3,1], fitted[1,3]) < 1e-12
        assert "`r(coef_label)'" == "IRR"
        collect clear
        quietly collect: `cmd'
        quietly regtab, keepintercept
        matrix coefs = r(table)
        assert !missing(coefs[1,1], fitted[1,1])
        assert reldif(coefs[1,1], fitted[1,1]) < 1e-12
        assert !missing(coefs[3,1], fitted[1,3])
        assert reldif(coefs[3,1], fitted[1,3]) < 1e-12
        assert "`r(coef_label)'" == "Coef."
    }
    if _rc {
        display as error "FAIL `cmd' replay scale"
        local ++fail
    }
    else local ++pass
}
collect clear

**# A successful bare call must not leak the status of optional Mata cleanup
capture noisily {
    sysuse auto, clear
    matrix R = (0.5, 0.2, 0.8, 0.03)
    effecttab, from(R)
    local effect_rc = _rc
    collect clear
    quietly collect: regress price mpg
    regtab
    local reg_rc = _rc
    assert "`r(coef_label)'" == "Coef."
    assert `effect_rc' == 0 & `reg_rc' == 0
}
if _rc {
    display as error "FAIL bare call returned effecttab=`effect_rc' regtab=`reg_rc'"
    local ++fail
}
else local ++pass

**# Matrix names are data, including literal quotes and macro characters
sysuse auto, clear
matrix M = (.12345678901234567, .12345678901234561, .12345678901234568, .04961234567891234 \ 1, .4, 1.25, .0009)
global QAFOO Unexpected
mata: st_matrixrowstripe("M", (("", "Cost_"+char(36)+"QAFOO") \ ("", "May_"+char(34)+"B"+char(34))))
mata: _effecttab_mdl = 22; _effecttab_tok = 23
quietly effecttab, from(M) models("One") frame(ef) eplotframe(ep)
macro drop QAFOO
foreach i in 1 2 {
    capture noisily {
        frame ef: assert A[`i' + 3] == cond(`i' == 1, "Cost " + char(36) + "QAFOO", "May " + char(34) + "B" + char(34))
        frame ep: assert label[`i'] == cond(`i' == 1, "Cost " + char(36) + "QAFOO", "May " + char(34) + "B" + char(34))
    }
    if _rc {
        display as error "FAIL literal matrix row `i'"
        local ++fail
    }
    else local ++pass
}
capture noisily mata: assert(_effecttab_mdl == 22 & _effecttab_tok == 23)
if _rc {
    display as error "FAIL effecttab model label scratch variables"
    local ++fail
}
else local ++pass

**# A composite must keep each double from the matrix
capture noisily {
    quietly comptab ef, rows(1 2) frame(cf) eplotframe(cp)
    assert "`r(frame)'" == "cf" & "`r(eplotframe)'" == "cp"
    foreach plot in ep cp {
        frame `plot' {
            assert _N == 2
            assert estimate == M[_n,1] & ll == M[_n,2] & ul == M[_n,3] & pvalue == M[_n,4]
        }
    }
}
if _rc {
    display as error "FAIL exact composite estimates, limits and p-values"
    local ++fail
}
else local ++pass

**# Values just below a display or p-value threshold must stay below it
matrix edge = (1.5-2^-52, .5-2^-53, 2.5-2^-51, .001-2^-62 \ 1, .2, 1.5-2^-52, .1-2^-56)
foreach fmt in digits(0) cformat(%9.0f) {
    capture noisily {
        quietly effecttab, from(edge) `fmt' frame(edgeout, replace flat)
        frame edgeout {
            assert c1[1] == "1" & c2[1] == "(0, 2)" & c2[2] == "(0, 1)"
            assert c3[1] == "<0.001" & c3[2] == "0.100"
        }
    }
    if _rc {
        display as error "FAIL matrix values near thresholds with `fmt'"
        local ++fail
    }
    else local ++pass
}

**# Compare to regress directly, before any formatting
collect clear
quietly collect: regress price mpg i.foreign
matrix answer = r(table)
mata: _regtab_K = 18; _regtab_nsN = 19; _regtab_mdl = 20; _regtab_nsI = 21
quietly regtab, models("Price") frame(rf) eplotframe(rp)
matrix R = r(table)
capture noisily {
    assert R[1, 1] == answer[1, 1]
    frame rp: assert estimate[1] == answer[1, 1]
}
if _rc {
    display as error "FAIL regtab numeric returns"
    local ++fail
}
else local ++pass
local value 0
foreach name in _regtab_K _regtab_nsN _regtab_mdl _regtab_nsI {
    local ++value
    capture noisily mata: assert(`name' == 17 + `value')
    if _rc {
        display as error "FAIL regtab caller's `name'"
        local ++fail
    }
    else local ++pass
}

**# Frame names become public only when both frames are committed
local REG "regtab,"
local EFFECT "effecttab, from(M)"
local COMP "comptab rf, rows(1)"
tempfile absent
foreach route in stage xlsx {
    foreach cmd in REG EFFECT COMP {
        if "`route'" == "xlsx" & "`cmd'" == "COMP" continue
        local opts ""
        if "`route'" == "stage" global TABTOOLS_QA_`cmd'_STAGE_FAIL 1
        else local opts "xlsx(`absent'/missing.xlsx)"
        capture noisily ``cmd'' frame(failed_d) eplotframe(failed_e) `opts'
        local rc = _rc
        global TABTOOLS_QA_`cmd'_STAGE_FAIL
        capture noisily {
            assert cond("`route'" == "stage", `rc' == 459, inlist(`rc', 603, 16106))
            assert r(N_rows) > 0 & r(N_rows) < . & r(N_cols) == 5 & r(ci_level) == 95
            if "`cmd'" == "REG" {
                assert r(N_models) == 1 & "`r(coef_label)'" == "Coef."
                assert "`r(methods)'" != "" & r(table)[1,1] == R[1,1]
            }
            if "`cmd'" == "EFFECT" {
                assert "`r(effect_label)'" == "Estimate" & "`r(type)'" == "margins"
                assert "`r(methods)'" != "" & r(table)[1,1] == M[1,1]
            }
            if "`cmd'" == "COMP" assert r(N_models) == 1 & r(N_frames) == 1
            assert "`r(frame)'" == "" & "`r(eplotframe)'" == ""
            foreach f in failed_d failed_e {
                capture confirm frame `f'
                assert _rc != 0
            }
        }
        if _rc {
            display as error "FAIL `cmd' frame returns after `route' failure (error `rc')"
            local ++fail
        }
        else local ++pass
    }
}

**# Both coefficient matching helpers used to drop unrelated caller objects
capture noisily {
    mata: _rt_ax_user = 15; _rt_ab_user = 16
    discard
    findfile regtab.ado
    run "`r(fn)'"
    collect clear
    quietly collect: regress price mpg i.foreign
    _regtab_activeb 1 `"`e(cmdline)'"'
    assert `_ab_ok' == 1
    _regtab_ambscale
    assert "`_ax_state'" == "b"
    mata: assert(_rt_ax_user == 15 & _rt_ab_user == 16)
}
if _rc {
    display as error "FAIL matching helper scratch variables"
    local ++fail
}
else local ++pass

capture noisily {
    mata: _tp_S = 31; _tp_A = 32
    quietly regtab, transpose
    mata: assert(_tp_S == 31 & _tp_A == 32)
}
if _rc {
    display as error "FAIL transpose scratch variables"
    local ++fail
}
else local ++pass

capture noisily {
    mata: _regtab_arM = 33; _regtab_arS = 34; _regtab_arI = 35
    quietly regtab, addrow("Extra" 1, after(mpg)) eplotframe(afterplot)
    mata: assert(_regtab_arM == 33 & _regtab_arS == 34 & _regtab_arI == 35)
}
if _rc {
    display as error "FAIL addrow scratch variables"
    local ++fail
}
else local ++pass

capture noisily {
    mata: _rt_cl_p = 36; _rt_cl_i = 37
    quietly regtab, transpose collabels(mpg "Mileage")
    mata: assert(_rt_cl_p == 36 & _rt_cl_i == 37)
}
if _rc {
    display as error "FAIL collabels scratch variables"
    local ++fail
}
else local ++pass

capture noisily {
    sysuse auto, clear
    collect clear
    quietly collect: mlogit rep78 mpg, nolog
    mata: _rg_s = 38
    quietly regtab
    mata: assert(_rg_s == 38)
}
if _rc {
    display as error "FAIL numeric equation order scratch variable"
    local ++fail
}
else local ++pass

**# Re-running the source after dropping the command can encounter an old helper
capture noisily {
    discard
    findfile effecttab.ado
    local source "`r(fn)'"
    run "`source'"
    program drop effecttab
    run "`source'"
    quietly effecttab, from(M)
    assert r(table)[1,1] == M[1,1]
}
if _rc {
    display as error "FAIL reloading effecttab with the row-name helper in memory"
    local ++fail
}
else local ++pass

**# The rate layout copies the same source doubles as the vertical layout
capture noisily {
    sysuse cancer, clear
    quietly stset studytime, failure(died)
    tempfile rates
    quietly strate drug, output("`rates'.dta", replace)
    quietly stratetab, using("`rates'") outcomes(1) outlabels("Death") explabels("Drug") frame(rates)
    collect clear
    quietly collect: stcox i.drug, nolog
    quietly regtab, models("Death") frame(cox) eplotframe(coxplot) noint
    frame coxplot: replace estimate = M[1,1] if source_row == 3
    quietly comptab rates, modelframes(cox) rows(3/4) outcomemap("Death") eplotframe(rateplot)
    frame rateplot {
        count if source_row == 3
        assert r(N) == 1
        assert estimate == M[1,1] if source_row == 3
    }
}
local rate_rc = _rc
capture erase "`rates'.dta"
if `rate_rc' {
    display as error "FAIL rate layout exact source value (`rate_rc')"
    local ++fail
}
else local ++pass

**# An eplot refusal happens after both frames have been staged
local repo_dir = regexr("`pkg_dir'", "/tabtools$", "")
adopath ++ "`repo_dir'/eplot"
foreach layout in vertical rates {
    local cmd "rf, rows(1)"
    if "`layout'" == "rates" local cmd `"rates, modelframes(cox) rows(3/4) outcomemap("Death")"'
    capture noisily comptab `cmd' frame(failed_d) eplotframe(failed_e) forest eplotoptions(invalid_option)
    local rc = _rc
    capture noisily {
        assert `rc' == 198
        assert r(N_rows) > 0 & r(N_rows) < .
        assert "`r(frame)'" == "" & "`r(eplotframe)'" == ""
    }
    if _rc {
        display as error "FAIL `layout' frame returns after plot failure (error `rc')"
        local ++fail
    }
    else local ++pass
}

adopath - "`repo_dir'/eplot"
adopath - "`pkg_dir'"
local total = `pass' + `fail'
display "RESULT: test_model_output_contracts tests=`total' pass=`pass' fail=`fail'"
log close _modelqa
if `fail' exit 1
