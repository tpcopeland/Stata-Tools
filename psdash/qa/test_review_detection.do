* test_review_detection.do -- Regression tests for detection and input identity
* Author: Timothy P Copeland, Karolinska Institutet
* Usage: cd psdash/qa && stata-mp -b do test_review_detection.do

version 16.0
clear all
capture log close _all
log using test_review_detection.log, replace nomsg
do "`c(pwd)'/_psdash_bootstrap.do"
discard
quietly do "`qa_dir'/_qa_state.do"
quietly do "`qa_dir'/_qa_hostile.do"
local tests = 0
local fail = 0

**# Cleanup must not claim columns with a common prefix
foreach mode in valid invalid {
    local ++tests
    capture noisily {
        qa_hostile_names, clear
        generate byte arm = y == 2
        generate double ps = .5
        forvalues k = 0/9 {
            generate double __00000`k'_mine = _n + `k'
        }
        qa_state_snapshot, tag(prefix)
        local opts ""
        if "`mode'" == "invalid" local opts ", estimand(invalid)"
        capture noisily psdash detect arm ps `opts'
        local rc = _rc
        qa_state_compare, tag(prefix)
        assert `rc' == 110
    }
    if _rc {
        local ++fail
        display as error "FAIL: caller columns on `mode'"
    }
}

**# Stop at a collision after one teffects prediction and identify only the new column
local ++tests
capture noisily {
    clear
    set obs 300
    set seed 1432
    generate byte arm = 1 + mod(_n,3)
    generate double x = rnormal()
    generate double y = x + arm + rnormal()
    quietly teffects ipw (y) (arm x)
    generate double mine_2 = 99
    char mine_2[_psdash_auto] 1
    capture noisily _psdash_detect, psout(mine)
    local rc = _rc
    display "collision rc=`rc' owned=`_psd_owned_ps'"
    assert `rc' == 110
    assert strtrim("`_psd_owned_ps'") == "mine_1"
    assert mine_2 == 99
    confirm variable mine_1, exact
    capture confirm variable mine_3, exact
    assert _rc == 111
}
if _rc {
    local ++fail
    display as error "FAIL: prediction collision"
}

**# Binary score and weight destinations are reserved by the caller
foreach dest in psout wout shared {
    local ++tests
    capture noisily {
        sysuse auto, clear
        quietly teffects ipw (price) (foreign headroom trunk)
        generate double existing = _n
        if "`dest'" == "psout" local opts "psout(existing) wout(weighted)"
        if "`dest'" == "wout" local opts "psout(fitted) wout(existing)"
        if "`dest'" == "shared" local opts "psout(fitted) wout(fitted)"
        * Silent capture: the expected r(110) message would read as an
        * uncaptured error in a lane log, where the loop hides the capture.
        capture _psdash_detect, `opts' getwvar
        local rc = _rc
        display "`dest' collision rc=`rc'"
        assert `rc' == 110
        assert existing == _n
        capture confirm variable fitted, exact
        assert _rc == 111
    }
    if _rc {
        local ++fail
        display as error "FAIL: `dest' destination"
    }
}

**# Fitted and observed arm identities must agree, even when counts agree
* guard: teffects already refuses this recoding on the pre-fix version
foreach fit in mlogit teffects {
    local ++tests
    capture noisily {
        clear
        set seed 774
        set obs 450
        generate byte arm = 1 + mod(_n,3)
        generate double x = rnormal()
        generate double y = arm + x + rnormal()
        local options ""
        if "`fit'" == "mlogit" {
            quietly mlogit arm x, baseoutcome(2)
            quietly predict double p1 p2 p3, pr
            local options ", psvars(p1 p2 p3)"
        }
        else quietly teffects ipw (y) (arm x)
        quietly psdash detect `options'
        assert "`r(levels)'" == "1 2 3" & r(K) == 3
        quietly replace arm = 20 if arm == 2
        foreach cmd in detect weights {
            capture noisily psdash `cmd' `options'
            local rc = _rc
            display "`fit' `cmd' recoded arm rc=`rc'"
            assert `rc' == 198
        }
    }
    if _rc {
        local ++fail
        display as error "FAIL: recoded arm after `fit'"
    }
}

**# A recoded binary teffects model can retain tlevel(1) with the opposite meaning
local ++tests
capture noisily {
    sysuse auto, clear
    generate byte arm = foreign + 1
    quietly teffects ipw (price) (arm headroom trunk)
    quietly psdash detect
    assert "`r(levels)'" == "1 2"
    quietly replace arm = arm - 1
    capture noisily psdash detect
    local detect_rc = _rc
    capture noisily psdash weights, truncate(10000) generate(w)
    local weights_rc = _rc
    display "binary recode detect=`detect_rc' weights=`weights_rc'"
    assert `detect_rc' == 198 & `weights_rc' == 198
    capture confirm variable w, exact
    assert _rc == 111
}
if _rc {
    local ++fail
    display as error "FAIL: recoded arm after binary teffects"
}

**# A wildcard or range belongs to the fitted model, before new columns exist
foreach fit in logit probit mlogit ipw ipwra aipw {
    local ++tests
    capture noisily {
        clear
        set obs 450
        set seed 189
        generate double xone = rnormal()
        generate double xtwo = rnormal()
        generate byte arm = mod(_n,3)
        generate byte t = arm == 0
        generate double y = xone + t + rnormal()
        generate double z = rnormal()
        local rhs = cond(inlist("`fit'", "probit", "ipwra"), "xone-xtwo", "x*")
        local pos ""
        local opts ""
        if inlist("`fit'", "logit", "probit") {
            quietly `fit' t `rhs'
            quietly predict double p, pr
            local pos "p"
        }
        else if "`fit'" == "mlogit" {
            quietly mlogit arm `rhs'
            quietly predict double p0 p1 p2, pr
            local opts "psvars(p0 p1 p2)"
        }
        else if "`fit'" == "ipw" quietly teffects ipw (y) (arm `rhs')
        else quietly teffects `fit' (y z) (t `rhs')
        generate double xpost = t
        order xpost, after(xone)
        quietly psdash detect `pos', `opts'
        display "`fit' fitted names = `r(covariates)'"
        assert "`r(covariates)'" == "xone xtwo" & r(n_covariates) == 2
        quietly psdash balance `pos', `opts' nograph
        assert "`r(varlist)'" == "xone xtwo"
    }
    if _rc {
        local ++fail
        display as error "FAIL: fitted covariates after `fit'"
    }
}

**# A base equation cannot move the fitted factor ahead of a wildcard
local ++tests
capture noisily {
    clear
    set obs 450
    set seed 189
    generate double xone = rnormal()
    generate double xtwo = rnormal()
    generate byte arm = mod(_n,3)
    generate byte f = runiform() < .5
    generate double q = rnormal()
    quietly mlogit arm x* i.f##c.q, baseoutcome(0)
    quietly predict double p0 p1 p2, pr
    generate double xpost = 1 - arm
    quietly psdash balance, psvars(p0 p1 p2) nograph
    display "mixed fitted terms = `r(varlist)'"
    assert "`r(varlist)'" == "xone xtwo 1.f q 1.f#c.q"
}
if _rc {
    local ++fail
    display as error "FAIL: factor order after mlogit"
}

**# A one-letter treatment may be the entire treatment equation
local ++tests
capture noisily {
    sysuse auto, clear
    generate byte t = foreign
    quietly teffects ipw (price) (t)
    capture noisily psdash detect
    local rc = _rc
    display "one-letter treatment rc=`rc'"
    assert `rc' == 0
    assert "`r(treatment)'" == "t" & r(n_covariates) == 0
}
if _rc {
    local ++fail
    display as error "FAIL: one-letter treatment"
}

**# Newly created exact names cannot capture old abbreviations
local ++tests
local va = c(varabbrev)
capture noisily {
    sysuse auto, clear
    set varabbrev on
    quietly logit foreign headr trun
    quietly predict double p, pr
    generate double headr = foreign
    generate double trun = foreign
    quietly psdash detect p
    display "abbreviated fitted names = `r(covariates)'"
    assert "`r(covariates)'" == "headroom trunk"
    quietly psdash balance p, nograph
    assert "`r(varlist)'" == "headroom trunk"
}
local rc = _rc
set varabbrev `va'
if `rc' {
    local ++fail
    display as error "FAIL: fitted abbreviation"
}

**# A newly created variable cannot replace the fitted treatment either
local ++tests
local va = c(varabbrev)
capture noisily {
    sysuse auto, clear
    set varabbrev on
    quietly teffects ipw (price) (forei headr trun)
    generate double forei = 1 - foreign
    generate double headr = foreign
    generate double trun = foreign
    quietly psdash detect
    display "teffects abbreviation = `r(treatment)' `r(covariates)'"
    assert "`r(treatment)'" == "foreign" & "`r(covariates)'" == "headroom trunk"
    quietly psdash weights
    assert r(N_treated) == 22 & r(N_control) == 52
}
local rc = _rc
set varabbrev `va'
if `rc' {
    local ++fail
    display as error "FAIL: treatment abbreviation"
}

**# A predicted score is subject to the same range check as a manual score
foreach fit in logit probit {
    local ++tests
    capture noisily {
        sysuse auto, clear
        quietly `fit' foreign mpg if _n > 1
        quietly predict double ps, pr
        quietly replace ps = 1.5 in 1
        quietly psdash detect ps
        assert r(n_estimation) == 73 & r(n_excluded) == 1
        quietly replace ps = -.5 in 3
        capture noisily psdash detect ps
        local rc = _rc
        display "`fit' invalid score rc=`rc'"
        assert `rc' == 198
        capture psdash combined ps, dryrun
        assert _rc == 198
    }
    if _rc {
        local ++fail
        display as error "FAIL: score range after `fit'"
    }
}

**# Explicit diagnostic weights must be usable in both arms
foreach invalid in negative zero string {
    local ++tests
    capture noisily {
        sysuse auto, clear
        generate double ps = .5
        generate double wt = 1
        if "`invalid'" == "negative" quietly replace wt = -1 in 2
        else if "`invalid'" == "zero" quietly replace wt = 0 if foreign == 1
        local wvar = cond("`invalid'" == "string", "make", "wt")
        capture noisily psdash detect foreign ps, wvar(`wvar')
        local rc = _rc
        display "`invalid' weight rc=`rc'"
        assert `rc' == cond("`invalid'" == "string", 109, 198)
        quietly replace wt = 1 if foreign == 1 | wt < 0
        quietly replace wt = 0 in 2
        quietly psdash detect foreign ps, wvar(wt)
        assert "`r(wvar)'" == "wt"
    }
    if _rc {
        local ++fail
        display as error "FAIL: `invalid' weight"
    }
}

**# A guard's first rejection cannot turn into success on diagnostic replay
capture program drop _rd_reject_once
program define _rd_reject_once
    version 16.0
    if "`: char _dta[_guard_ran]'" == "" {
        char _dta[_guard_ran] "1"
        exit 459
    }
end
local ++tests
capture noisily {
    clear
    char _dta[_iivw_contract_version] "3"
    local va = c(varabbrev)
    tempfile rejection
    tempname rejection_log
    log using "`rejection'", name(`rejection_log') text replace nomsg
    capture noisily _psdash_verify_producer iivw : _rd_reject_once
    local rc = _rc
    log close `rejection_log'
    display "guard rejection rc=`rc'"
    assert `rc' == 459
    assert "`c(varabbrev)'" == "`va'"
    assert strpos(fileread("`rejection'"), "iivw guard returned different results") > 0
}
if _rc {
    local ++fail
    display as error "FAIL: guard rejection"
}
program drop _rd_reject_once

**# An unsigned active fit must not inherit a persisted contract version
capture program drop _rd_active
program define _rd_active, eclass
    version 16.0
    args fit
    tempname b
    matrix `b' = 0
    ereturn post `b'
    ereturn local cmd "`fit'"
end
foreach fit in tmle ltmle {
    local ++tests
    capture noisily {
        clear
        char _dta[_`fit'_contract_version] "1.0"
        _rd_active `fit'
        capture noisily _psdash_verify_producer `fit' : version
        local rc = _rc
        display "unsigned active `fit' rc=`rc'"
        assert `rc' == 459
        ereturn clear
        _psdash_verify_producer `fit' : version
    }
    if _rc {
        local ++fail
        display as error "FAIL: `fit' active contract version"
    }
}
program drop _rd_active
ereturn clear

**# Reusing a GPS column cannot provide a one-to-one arm mapping
local ++tests
capture noisily {
    clear
    set obs 60
    generate byte arm = mod(_n,3)
    generate double a = .5
    generate double b = .25
    generate double B = .25
    quietly psdash detect arm, psvars(a b B)
    assert "`r(levels)'" == "0 1 2"
    capture noisily psdash detect arm, psvars(a b b)
    local rc = _rc
    display "duplicated column rc=`rc'"
    assert `rc' == 198
}
if _rc {
    local ++fail
    display as error "FAIL: repeated GPS variable"
}

local pass = `tests' - `fail'
display "RESULT: test_review_detection tests=`tests' pass=`pass' fail=`fail' skip=0"
_psdash_qa_cleanup
log close
if `fail' exit 1
