*! test_v196_regressions.do  2026/12/16
*! Detected covariates, refusal messages, reserved names and score markers
*! Author: Timothy P Copeland, Karolinska Institutet
*
* Fail-on-old (psdash 1.9.5): a covariate the model omitted for collinearity
* left the automatic list; a recovered factor lost its first level; teffects
* psmatch with a wildcard asked for covariates(); __MYFLAG1 stopped every
* command; a continuous treatment in a large sample ended in r(920); and the
* longitudinal engine had no score marker. The tte and tmle cases that need a
* real producer are in test_real_producer_integrations.do.
version 16.0
capture log close _all
log using test_v196_regressions.log, replace nomsg
do "`c(pwd)'/_psdash_bootstrap.do"
set varabbrev on
local tests 0
local fail 0

capture program drop _v196_data
program define _v196_data
    clear
    set seed 20261216
    set obs 900
    generate byte t = mod(_n, 2)
    generate byte grp = 1 + mod(_n, 3)
    generate double a = rnormal()
    generate double b = rnormal()
    generate double score = a + b
    generate byte f = 1 + floor(3 * runiform())
    generate byte fcopy = f
    generate double y = rnormal()
end

capture program drop _v196_logged
program define _v196_logged
    * Run a command, keep its output in a file and its return code in s().
    gettoken path 0 : 0
    quietly log using "`path'", text replace name(v196)
    capture noisily `0'
    local rc = _rc
    quietly log close v196
    c_local cmdrc `rc'
end

**# A covariate omitted for collinearity stays in the automatic list
* score = a + b, so every model fits a and b and omits score. The second
* right-hand side needs the fitted names (a wildcard).
foreach fit in logit probit mlogit ipw {
    foreach rhs in "a b score" "a b* score" {
        local ++tests
        capture noisily {
            _v196_data
            local pos ""
            local opts ""
            if inlist("`fit'", "logit", "probit") {
                quietly `fit' t `rhs'
                quietly predict double p, pr
                local pos p
            }
            else if "`fit'" == "mlogit" {
                quietly mlogit grp `rhs'
                quietly predict double p1 p2 p3, pr
                local opts "psvars(p1 p2 p3)"
            }
            else quietly teffects ipw (y) (t `rhs')
            local cols : colnames e(b)
            assert `: list posof "o.score" in cols' > 0
            quietly psdash detect `pos', `opts'
            assert "`r(covariates)'" == "a b score"
            quietly psdash balance `pos', `opts' nograph
            assert "`r(varlist)'" == "a b score"
        }
        local rc = _rc
        if `rc' local ++fail
        display cond(`rc', "FAIL: ", "PASS: ") "omitted covariate kept after `fit' `rhs'"
    }
}

**# The omitted covariate counts in the verdict
* Built so that a and b each balance (SMD below 0.1) but their sum does not.
local ++tests
capture noisily {
    clear
    set obs 4000
    generate byte t = _n > 2000
    * the same normal scores in both arms, shifted by 0.08 in the treated arm
    generate double a = invnormal((mod(_n - 1, 2000) + 0.5) / 2000) + 0.08 * t
    set seed 5
    generate double u = runiform()
    sort t u
    by t: generate double b = invnormal((_n - 0.5) / 2000) + 0.08 * t
    generate double score = a + b
    quietly logit t a b score
    quietly predict double p, pr
    quietly psdash balance p, nograph
    matrix S = r(smd)
    quietly summarize score if t
    local m1 = r(mean)
    local v1 = r(Var)
    quietly summarize score if !t
    local hand = (`m1' - r(mean)) / sqrt((`v1' + r(Var)) / 2)
    assert !missing(`hand', S[3,1])
    assert `hand' > 0.1
    assert reldif(S[3,1], `hand') < 1e-8
    assert abs(S[1,1]) < 0.1 & abs(S[2,1]) < 0.1
}
local rc = _rc
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "omitted covariate is assessed"

**# A recovered factor keeps every non-base level and the fitted base
foreach case in plain base2 interaction omitted {
    local ++tests
    capture noisily {
        _v196_data
        if "`case'" == "plain" {
            local rhs "a* i.f"
            local want "a 2.f 3.f"
        }
        else if "`case'" == "base2" {
            local rhs "a* ib2.f"
            local want "a 1.f 3.f"
        }
        else if "`case'" == "interaction" {
            local rhs "b* c.a##i.f"
            local want "b a 2.f 3.f 2.f#c.a 3.f#c.a"
        }
        else {
            local rhs "a* i.f i.fcopy"
            local want "a 2.f 3.f 2.fcopy 3.fcopy"
        }
        quietly logit t `rhs'
        quietly predict double p, pr
        quietly psdash balance p, nograph
        display "`case': `r(varlist)'"
        assert "`r(varlist)'" == "`want'"
        * the same design typed by hand gives the same SMDs
        matrix A = r(smd)
        quietly psdash balance t p, covariates(`rhs') nograph
        matrix B = r(smd)
        assert mreldif(A, B) < 1e-12
    }
    local rc = _rc
    if `rc' local ++fail
    display cond(`rc', "FAIL: ", "PASS: ") "recovered factor, `case'"
}

local ++tests
capture noisily {
    _v196_data
    quietly logit t a* i.f
    quietly predict double p, pr
    quietly psdash detect p
    assert r(n_covariates) == 3
}
local rc = _rc
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "a listed base level is not counted as a covariate"

**# Recovering an omitted term prints nothing
* Reading a regexs() group that took no part in the match prints "invalid
* number, outside of allowed range" even under quietly. The terms are o.score
* (no prefix) and 2o.fcopy (a level but no base marker).
foreach fit in logit mlogit ipw {
    local ++tests
    capture noisily {
        _v196_data
        local rhs "a b* score i.f i.fcopy"
        local pos ""
        local opts ""
        if "`fit'" == "logit" {
            quietly logit t `rhs'
            quietly predict double p, pr
            local pos p
        }
        else if "`fit'" == "mlogit" {
            quietly mlogit grp `rhs'
            quietly predict double p1 p2 p3, pr
            local opts "psvars(p1 p2 p3)"
        }
        else quietly teffects ipw (y) (t `rhs')
        local cols : colnames e(b)
        assert `: list posof "o.score" in cols' > 0
        assert `: list posof "2o.fcopy" in cols' > 0
        foreach sub in detect balance {
            local graph = cond("`sub'" == "balance", "nograph", "")
            tempfile out
            _v196_logged "`out'" quietly psdash `sub' `pos', `opts' `graph'
            assert `cmdrc' == 0
            local text = fileread("`out'")
            * nothing at all: an unreadable file would return text and fail
            display `"`sub' printed: [`macval(text)']"'
            assert strtrim(subinstr(`"`macval(text)'"', char(10), "", .)) == ""
        }
    }
    local rc = _rc
    if `rc' local ++fail
    display cond(`rc', "FAIL: ", "PASS: ") "no stray message after `fit'"
}

**# teffects psmatch is refused before its covariates are read
local ++tests
capture noisily {
    _v196_data
    quietly teffects psmatch (y) (t a b*)
    foreach sub in overlap balance weights support combined detect {
        tempfile out
        _v196_logged "`out'" psdash `sub'
        assert `cmdrc' == 198
        local text = fileread("`out'")
        assert strpos(`"`macval(text)'"', "teffects psmatch is not supported") > 0
        assert !strpos(`"`macval(text)'"', "specify covariates()")
    }
}
local rc = _rc
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "psmatch refusal comes first"

**# Only names one call could reach are reserved
* Names are numbered in base 36; 36^4 names ahead is the limit. A prefix far
* above it is an ordinary column, and its values must survive.
foreach name in __MYFLAG1 __ZZZZZZ __12345A __ABCDEFGH {
    local ++tests
    capture noisily {
        _v196_data
        generate double p = 0.3 + 0.4 * runiform()
        generate double `name' = _n
        quietly psdash overlap t p, nograph
        quietly psdash balance t p, covariates(a) nograph
        quietly psdash weights t p
        quietly psdash support t p, nograph
        quietly psdash detect t p
        quietly psdash combined t p, covariates(a)
        assert `name' == _n
    }
    local rc = _rc
    if `rc' local ++fail
    display cond(`rc', "FAIL: ", "PASS: ") "`name' is accepted"
}
foreach name in __000040 __00004Zx __000ZZZ {
    local ++tests
    capture noisily {
        _v196_data
        generate double p = 0.3 + 0.4 * runiform()
        generate double `name' = _n
        capture noisily psdash overlap t p, nograph
        assert _rc == 110
        assert `name' == _n
    }
    local rc = _rc
    if `rc' local ++fail
    display cond(`rc', "FAIL: ", "PASS: ") "`name' is refused"
}

**# A continuous variable in the treatment position is named in the error
* 100,000 distinct values: the list of levels alone exceeds Stata's line limit.
* 1.9.7 (R-PSD-2): after logit a lone non-integer variable is the propensity
* score, so the one-variable cases run with no fit in memory, where it can
* only be the treatment. test_v197_regressions.do covers them after logit.
foreach case in nowvar wvar swapped {
    local ++tests
    capture noisily {
        clear
        set seed 5
        set obs 100000
        generate byte t = mod(_n, 2)
        generate double x = rnormal()
        generate double p = (_n - 0.5) / 100000
        generate double w = 1
        quietly logit t x
        if "`case'" != "swapped" ereturn clear
        if "`case'" == "nowvar" local cmd "psdash balance p, nowvar"
        else if "`case'" == "wvar" local cmd "psdash weights p, wvar(w)"
        else local cmd "psdash overlap p t, nograph"
        tempfile out
        _v196_logged "`out'" `cmd'
        assert `cmdrc' == 198
        local text = fileread("`out'")
        assert strpos(`"`macval(text)'"', "unsupported level of p") > 0
        assert strpos(`"`macval(text)'"', "name the treatment before it") > 0
    }
    local rc = _rc
    if `rc' local ++fail
    display cond(`rc', "FAIL: ", "PASS: ") "continuous treatment refused, `case'"
}

**# Score marker in the longitudinal engine: hand-counted panel
* Period 1: 4 estimated scores (treated .4 .6, control .4 .6) and 2 constant.
* Period 2: 2 constant rows only. Period 3: 2 estimated, one of them exactly 1.
* Two rows have no marker and no score.
local ++tests
capture noisily {
    clear
    input byte period byte t double ps byte psx double w
    1 1 .4 0 1
    1 1 .6 0 1
    1 0 .4 0 1
    1 0 .6 0 1
    1 1 1  1 2
    1 1 1  1 2
    2 1 1  1 1
    2 0 0  1 1
    3 1 1  0 1
    3 0 .5 0 1
    1 0 .  . 1
    2 1 .  . 1
    end
    generate byte use = 1
    _psdash_ltmle_diagnostics, treatment(t) period(period) psvar(ps) ///
        wvar(w) samplevar(use) source(tte) psexact(psx)
    matrix O = r(overlap_by_period)
    matrix W = r(weights_by_period)
    assert r(N_input) == 12 & r(N) == 10
    assert r(n_outside_risk) == 2 & r(n_excluded) == 0 & r(n_missing_ps) == 0
    assert r(n_constant_action) == 4 & r(n_constant_periods) == 1
    assert r(n_ps_boundary) == 1
    assert r(n_estimable_periods) == 2 & r(n_single_arm_periods) == 0
    assert O[1,1] == 4 & O[1,2] == 2 & O[1,3] == 2
    assert O[1,10] == .4 & O[1,11] == .6 & O[1,12] == 0
    assert O[2,1] == 0 & missing(O[2,12])
    assert O[3,1] == 2 & O[3,12] == 100
    assert W[1,1] == 6 & W[2,1] == 2 & W[3,1] == 2
    assert !missing(W[1,2])
    assert reldif(W[1,2], 8/6) < 1e-12
    assert "`r(psexact)'" == "psx"
    assert strpos("`r(warnings)'", "1 exact-PS-boundary positivity violation(s)") > 0
    assert !strpos("`r(warnings)'", "incomplete")
}
local rc = _rc
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "score marker known answer"

local ++tests
capture noisily {
    * every row constant: nothing was assessed, so it cannot pass
    clear
    input byte period byte t double ps byte psx double w
    1 1 1 1 1
    1 0 0 1 1
    end
    generate byte use = 1
    _psdash_ltmle_diagnostics, treatment(t) period(period) psvar(ps) ///
        wvar(w) samplevar(use) source(tte) psexact(psx)
    assert "`r(verdict)'" == "FAIL" & r(n_ps_boundary) == 0
    assert strpos("`r(warnings)'", "no model-estimated propensity score") > 0
    replace psx = 2 in 1
    replace use = 1
    capture noisily _psdash_ltmle_diagnostics, treatment(t) period(period) ///
        psvar(ps) wvar(w) samplevar(use) source(tte) psexact(psx)
    assert _rc == 459
}
local rc = _rc
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "constant-only and invalid markers"

_psdash_qa_cleanup
capture program drop _v196_data
capture program drop _v196_logged
local pass = `tests' - `fail'
display "RESULT: test_v196_regressions tests=`tests' pass=`pass' fail=`fail'"
log close
if `fail' exit 1
