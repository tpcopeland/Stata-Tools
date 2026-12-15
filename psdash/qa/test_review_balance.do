*! test_review_balance.do  2026/12/14
*! Balance statistics, assessed design terms and caller-owned variables
*! Author: Timothy P Copeland, Karolinska Institutet

version 16.0
clear all
capture log close _all
log using test_review_balance.log, replace nomsg
do "`c(pwd)'/_psdash_bootstrap.do"
discard
quietly do "`qa_dir'/_qa_state.do"
local tests 0
local fail 0

**# A shared prefix is insufficient evidence of ownership
foreach mode in dispatcher direct {
    capture noisily {
        clear
        set obs 16
        generate byte arm = mod(_n,2)
        generate double x = _n
        forvalues k = 0/9 {
            generate double __00000`k'_mine = 100 * `k' + _n
        }
        qa_state_snapshot, tag(bal`mode')
        if "`mode'" == "dispatcher" {
            capture psdash balance arm, covariates(x) nowvar nograph
            local guard_rc = _rc
        }
        else {
            capture psdash_balance arm, covariates(x) nowvar threshold(0)
            local guard_rc = _rc
        }
        qa_state_compare, tag(bal`mode')
        assert `guard_rc' == 110
        forvalues k = 0/9 {
            assert __00000`k'_mine == 100 * `k' + _n
        }
    }
    local rc = _rc
    local ++tests
    if `rc' local ++fail
    display cond(`rc', "FAIL: ", "PASS: ") "caller variables on `mode'"
}

**# A change of origin cannot affect SMD or VR
* The first comparison uses the same eight observations on both routes.
* The shift and every shifted observation are exactly representable doubles.
foreach arms in 2 3 {
    foreach kind in indicator continuous {
        capture noisily {
            clear
            set obs `=4 * `arms''
            generate byte arm = floor((_n-1)/4)
            generate byte j = mod(_n-1,4)
            generate double w = 1 + (j == 3)
            if "`kind'" == "indicator" {
                * 1/4 vs 3/4 raw and 2/5 vs 3/5 weighted, on the raw SD.
                generate double x = 1e15 + cond(arm == 1, j != 3, j == 3)
                local sd = sqrt(3/16)
                local raw = .5 / `sd'
                local adj = .2 / `sd'
                local vr = 1
            }
            else {
                * Controls 0,1,2,3 vs treated 1,1,2,3. Weighted sums of
                * squared deviations are 34/5 and 4, with identical weights.
                generate double x = 1e15 + j + (arm == 1 & j == 0)
                local sd = sqrt((5/3 + 11/12) / 2)
                local raw = .25 / `sd'
                local adj = .2 / `sd'
                local vr = 20/34
            }
            psdash balance arm, covariates(x) wvar(w) nograph
            tempname B
            matrix `B' = r(balance)
            local offset = 5 * (`arms' - 1)
            assert abs(`B'[1,3] - `raw') < 1e-12
            assert abs(`B'[1,`offset'+3] - `adj') < 1e-12
            assert abs(`B'[1,`offset'+4] - `vr') < 1e-12
            assert r(n_imbalanced) == 1
            assert abs(r(max_smd_adj) - `adj') < 1e-12
        }
        local rc = _rc
        local ++tests
        if `rc' local ++fail
        display cond(`rc', "FAIL: ", "PASS: ") "`arms' arms, shifted `kind'"
    }
}

**# Two positive weights give variance (x1-x2)^2 / 2 at any weight ratio
foreach arms in 2 3 {
    capture noisily {
        clear
        set obs `=2 * `arms''
        generate byte arm = floor((_n-1)/2)
        generate double x = cond(arm == 1, 2 * _n, _n)
        generate double w = cond(mod(_n,2) == 0, 1e18, 1)
        foreach order in first last {
            psdash balance arm, covariates(x) wvar(w) nograph
            tempname B
            matrix `B' = r(balance)
            local offset = 5 * (`arms' - 1)
            assert abs(`B'[1,`offset'+4] - 4) < 1e-12
            assert abs(r(max_vr_adj) - 4) < 1e-12
            assert r(n_vr_imbalanced) == 1
            replace w = 1e18 / w
        }
        replace w = 0 if mod(_n,2)
        quietly psdash balance arm, covariates(x) wvar(w) nograph
        assert missing(r(max_vr_adj)) & r(n_vr_imbalanced) == 0
    }
    local rc = _rc
    local ++tests
    if `rc' local ++fail
    display cond(`rc', "FAIL: ", "PASS: ") "`arms' arms, dominant weight"
}

**# A variable seen only in an omitted term is unavailable to distribution()
capture noisily {
    sysuse auto, clear
    capture noisily psdash balance foreign, covariates(mpg o.weight) ///
        nowvar distribution(weight)
    local rc = _rc
    assert `rc' == 198
    _psdash_expand_fv mpg o.weight
    assert "`r(basevars)'" == "mpg"
    _psdash_expand_fv c.mpg#c.weight o.length
    assert "`r(basevars)'" == "mpg weight"
}
local rc = _rc
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "distribution uses assessed terms only"

**# Equal SMDs need not imply equal binary variance ratios
foreach arms in 2 3 {
    capture noisily {
        clear
        set obs `=5 * `arms''
        generate byte arm = floor((_n-1)/5)
        generate byte low = mod(_n-1,5) < 1 + (arm == 1)
        generate byte high = mod(_n-1,5) < 3 + (arm == 1)
        tempfile out
        log using "`out'", text replace name(balout) nomsg
        psdash balance arm, covariates(low high) nowvar nograph
        tempname B
        matrix `B' = r(balance)
        local excluded = r(n_binary_vr)
        log close balout
        assert `excluded' == 2
        assert abs(`B'[1,3] - `B'[2,3]) < 1e-12
        assert abs(`B'[1,4] - 1.5) < 1e-12
        assert abs(`B'[2,4] - 2/3) < 1e-12
        mata: st_local("note", strofreal(any(strpos(cat(st_local("out")), ///
            "Two-level covariates excluded from the VR count"))))
        assert `note' == 1
    }
    local rc = _rc
    capture log close balout
    local ++tests
    if `rc' local ++fail
    display cond(`rc', "FAIL: ", "PASS: ") "`arms' arms, binary VR explanation"
}

**# Undefined SMD findings belong in the warning even with a very high cutoff
foreach arms in 2 3 {
    capture noisily {
        clear
        set obs `=4 * `arms''
        generate byte arm = floor((_n-1)/4)
        generate byte x = arm == 1
        quietly psdash balance arm, covariates(x) nowvar threshold(100)
        assert r(n_imbalanced) == 1 & r(n_warnings) == 1
        assert strpos("`r(warnings)'", "undefined SMD") > 0
    }
    local rc = _rc
    local ++tests
    if `rc' local ++fail
    display cond(`rc', "FAIL: ", "PASS: ") "`arms' arms, undefined SMD warning"
}

**# imbalmax() supersedes the whole SMD finding, leaving the VR finding intact
capture noisily {
    clear
    set obs 40
    generate byte arm = _n > 20
    generate double ps = .5
    generate byte x = arm
    generate double z = (1 + arm) * (-1)^_n
    quietly psdash combined arm ps, covariates(x z) imbalmax(1) ///
        nooverlap noweights nosupport
    assert r(n_warnings) == 1 & "`r(verdict)'" == "FAIL"
    assert strpos("`r(warnings)'", "variance-ratio imbalance") > 0
    assert strpos("`r(warnings)'", "SMD threshold") == 0
    assert strpos("`r(warnings)'", "undefined SMD") == 0
    graph drop psdash_c_summary psdash_c_balance psdash_combined
}
local rc = _rc
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "dashboard suppresses only SMD finding"

**# A contrast with a two-digit reference and arm needs a wider header
local saved_linesize = c(linesize)
capture noisily {
    clear
    set obs 18
    generate byte arm = cond(_n <= 6, 2, cond(_n <= 12, 20, 21))
    generate double x = _n
    generate double w = 1
    set linesize 170
    tempfile out
    log using "`out'", text replace name(balhdr) nomsg
    psdash balance arm, reference(20) covariates(x) wvar(w) nograph
    psdash balance arm, reference(20) covariates(x) nowvar ks nograph
    log close balhdr
    foreach phrase in "VR SMD 21v20" "VR Adj 21v20" "KS SMD 21v20" {
        mata: st_local("readable", strofreal(any(strpos(cat(st_local("out")), ///
            st_local("phrase")))))
        assert `readable' == 1
    }
}
local rc = _rc
capture log close balhdr
set linesize `saved_linesize'
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "distinct multi-digit contrast headers"

**# Variable and factor value labels apply to Unicode names too
capture noisily {
    clear
    set obs 20
    generate byte arm = mod(_n,2)
    generate double ålder = 40 + _n
    generate byte kön = mod(floor((_n-1)/2),2)
    label variable ålder "Age"
    label variable kön "Sex"
    label define sex 0 "Male" 1 "Female"
    label values kön sex
    quietly psdash balance arm, covariates(c.ålder i.kön) nowvar nograph
    local terms "`r(varlist)'"
    _psdash_term_label `terms'
    assert "`r(label_1)'" == "Age"
    assert "`r(label_2)'" == "Sex: Female"
    _psdash_term_label `terms', varnames
    assert "`r(label_1)' `r(label_2)'" == "`terms'"
}
local rc = _rc
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "Unicode variable and factor labels"

**# A reciprocal outside double precision cannot silently shrink the sample
foreach arms in 2 3 {
    capture noisily {
        clear
        set obs 12
        generate byte arm = mod(_n,`arms')
        generate double x = _n
        generate double p1 = cond(_n == 1, 1e-308, 1/`arms')
        assert p1[1] > 0 & missing(1/p1[1])
        local pos "arm p1"
        local scores ""
        if `arms' == 3 {
            generate double p0 = (1-p1)/2
            generate double p2 = p0
            local pos "arm"
            local scores "psvars(p0 p1 p2)"
        }
        qa_state_snapshot, tag(over`arms')
        capture noisily psdash balance `pos', `scores' covariates(x) nograph
        local rc = _rc
        qa_state_compare, tag(over`arms')
        assert `rc' == 459
        quietly psdash balance `pos' if _n > 1, `scores' covariates(x) nograph
        assert r(N) == 11 & !missing(r(max_smd_adj))
    }
    local rc = _rc
    local ++tests
    if `rc' local ++fail
    display cond(`rc', "FAIL: ", "PASS: ") "`arms' arms, reciprocal overflow"
}

**# No decimal round trip at a verdict boundary
foreach arms in 2 3 {
    capture noisily {
        clear
        set obs `=3 * `arms''
        generate byte arm = floor((_n-1)/3)
        generate double x = mod(_n-1,3)*3 + (arm == 1)
        generate double w = 1
        foreach weights in nowvar wvar(w) {
            * Means 3 and 4, both SD 3. The first cutoff is one ULP below 1/3.
            quietly psdash balance arm, covariates(x) `weights' ///
                threshold(.33333333333333325) nograph
            assert r(n_imbalanced) == 1 & r(max_smd_raw) == 1/3
            assert r(threshold) == .33333333333333325
            quietly psdash balance arm, covariates(x) `weights' ///
                threshold(.33333333333333331) nograph
            assert r(n_imbalanced) == 0 & r(threshold) == 1/3
        }
        * The decimal rendering of 1/6 rounds high. Preserve the matrix and
        * the maximum exactly, including the adjusted value for unit weights.
        replace x = mod(_n-1,3)*6 + (arm == 1)
        quietly psdash balance arm, covariates(x) wvar(w) ///
            threshold(.16666666666666666) nograph
        tempname B
        matrix `B' = r(balance)
        assert `B'[1,3] == 1/6 & `B'[1,5*(`arms'-1)+3] == 1/6
        assert r(max_smd_raw) == 1/6 & r(max_smd_adj) == 1/6
        assert r(n_imbalanced) == 0 & r(threshold) == 1/6
    }
    local rc = _rc
    local ++tests
    if `rc' local ++fail
    display cond(`rc', "FAIL: ", "PASS: ") "`arms' arms, SMD cutoff precision"
}

**# Both binary levels still have positive mass when the larger share rounds to 1
foreach arms in 2 3 {
    capture noisily {
        clear
        set obs `=3 * `arms''
        generate byte arm = floor((_n-1)/3)
        generate byte x = mod(_n,3) > 0
        generate double w = cond(x, 1, 1e-18)
        quietly psdash balance arm, covariates(x) wvar(w) nograph
        tempname B
        matrix `B' = r(balance)
        assert abs(`B'[1,5*(`arms'-1)+4] - 1) < 1e-12
        assert r(n_binary_vr) == 1 & r(n_vr_imbalanced) == 0
    }
    local rc = _rc
    local ++tests
    if `rc' local ++fail
    display cond(`rc', "FAIL: ", "PASS: ") "`arms' arms, binary tail probability"
}

**# Do not round a variance ratio, or a bound, onto the other side of a cutoff
foreach arms in 2 3 {
    foreach test in bound ratio {
        capture noisily {
            clear
            set obs `=4 * `arms''
            generate byte arm = floor((_n-1)/4)
            generate byte j = mod(_n-1,4)
            generate double w = 1
            if "`test'" == "bound" {
                * [0,1,1,2] and [0,0,1,1] have sample variances 2/3 and 1/3.
                generate double x = cond(arm==1, (j>0)+(j==3), j>=2)
                quietly psdash balance arm, covariates(x) wvar(w) nograph
                assert r(max_vr_raw) == 2 & r(n_vr_imbalanced) == 0
                quietly psdash balance arm, covariates(x) wvar(w) ///
                    vrbounds(.5 1.9999999999999998) nograph
                assert r(max_vr_raw) == 2 & r(max_vr_adj) == 2
            }
            else {
                * [1,1,1,3] and [0,0,3,5] have sample variances 1 and 6.
                generate double x = cond(arm==1, 1 + 2*(j==3), 3*(j==2)+5*(j==3))
                quietly psdash balance arm, covariates(x) wvar(w) ///
                    vrbounds(.16666666666666669 2) nograph
                tempname B
                matrix `B' = r(balance)
                assert `B'[1,4] == 1/6 & `B'[1,5*(`arms'-1)+4] == 1/6
                assert r(max_vr_raw) == 1/6 & r(max_vr_adj) == 1/6
            }
            assert r(n_vr_imbalanced_raw) == 1 & r(n_vr_imbalanced_adj) == 1
            assert r(n_vr_imbalanced) == 1
        }
        local rc = _rc
        local ++tests
        if `rc' local ++fail
        display cond(`rc', "FAIL: ", "PASS: ") "`arms' arms, VR `test' precision"
    }
}

**# Equal sort keys must not randomize the order of floating-point sums.
foreach arms in 2 3 {
    capture noisily {
        clear
        set obs 800
        generate byte arm = mod(_n,`arms')
        generate double x = sin(_n) + .1*arm
        generate byte tied = mod(_n,7)
        generate double w = 1/(.02 + mod(193*_n, 809)/810)
        tempname first next
        forvalues attempt = 1/4 {
            quietly psdash balance arm, covariates(x tied) wvar(w) nograph
            if `attempt' == 1 matrix `first' = r(balance)
            else {
                matrix `next' = r(balance)
                mata: assert(all(st_matrix(st_local("first")) :== st_matrix(st_local("next"))))
            }
        }
        assert arm == mod(_n,`arms') & x == sin(_n) + .1*arm
    }
    local rc = _rc
    local ++tests
    if `rc' local ++fail
    display cond(`rc', "FAIL: ", "PASS: ") "`arms' arms, repeated weighted balance is identical"
}

_psdash_qa_cleanup
local pass = `tests' - `fail'
display "RESULT: test_review_balance tests=`tests' pass=`pass' fail=`fail' skip=0"
log close _all
if `fail' exit 1
