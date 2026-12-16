*! test_eplot_estimates_review.do - Estimates identity and inference regressions
*! Timothy P Copeland, Karolinska Institutet

version 16.0
clear all
set graphics off
capture log close _all
log using "test_eplot_estimates_review.log", replace text nomsg
do "`c(pwd)'/_eplot_qa_common.do"
quietly _eplot_qa_bootstrap

local test_count 0
local pass_count 0
local fail_count 0

* Post a small, well-defined model independent of data variable names.
capture program drop _eplot_review_post
program define _eplot_review_post, eclass
    version 16.0
    args b v d
    ereturn post `b' `v', dof(36)
    if "`d'" != "" ereturn matrix df = `d'
    ereturn local cmd "fixture"
end

**# Every dot denotes the active fit, even after a named model is restored
local ++test_count
capture noisily {
    sysuse auto, clear
    quietly regress price mpg weight
    matrix S = r(table)
    estimates store earlier
    quietly regress price mpg weight foreign if rep78 < .
    matrix A = r(table)
    assert !missing(A[1,1], S[1,1]) & A[1,1] != S[1,1]
    eplot earlier . ., keep(mpg) nodraw
    matrix E = r(table)
    assert r(k) == 1 & r(n_models) == 3 & colsof(E) == 9
    assert E[1,1] == S[1,1] & E[1,4] == A[1,1] & E[1,7] == A[1,1]
    assert abs(E[1,5] - A[5,1]) < 1e-10 & abs(E[1,9] - A[6,1]) < 1e-10
    assert e(sample) == !missing(rep78)
    assert _b[mpg] == A[1,1]
}
if _rc == 0 local ++pass_count
else {
    local ++fail_count
    display as error "FAIL repeated active estimates"
}

**# A multirow matrix sharing the coefficient stripe is not a df vector
local ++test_count
capture noisily {
    sysuse auto, clear
    matrix b = (1, 2, 3)
    matrix colnames b = a b c
    matrix V = I(3)
    matrix colnames V = a b c
    matrix rownames V = a b c
    matrix D = (1,2,3 \ 2,3,4)
    matrix colnames D = a b c
    _eplot_review_post b V D
    quietly ereturn display
    matrix S = r(table)
    assert S[7,1] == 36 & S[7,3] == 36
    estimates store custom
    foreach fit in . custom {
        eplot `fit', nodraw
        matrix E = r(table)
        matrix P = r(pvalues)
        forvalues j = 1/3 {
            assert abs(E[`j',2] - S[5,`j']) < 1e-12
            assert abs(E[`j',3] - S[6,`j']) < 1e-12
            assert abs(P[`j',1] - S[4,`j']) < 1e-12
        }
    }
}
if _rc == 0 local ++pass_count
else {
    local ++fail_count
    display as error "FAIL nonvector degrees of freedom"
}

**# The effect label and estimate stay together when a name contains spaces
local ++test_count
capture noisily {
    sysuse auto, clear
    matrix b = (1, 2, 3)
    matrix colnames b = "age group" b c
    matrix V = I(3)
    matrix colnames V = "age group" b c
    matrix rownames V = "age group" b c
    _eplot_review_post b V
    estimates store named
    tempname rows
    eplot ., nodraw export(`rows')
    frame `rows': assert _N == 3 & label[1] == "age group" & estimate[1] == 1
    frame `rows': assert label[2] == "b" & estimate[2] == 2
    frame `rows': assert label[3] == "c" & estimate[3] == 3
    eplot named ., keep("age group" c) nodraw
    matrix E = r(table)
    assert rowsof(E) == 2 & colsof(E) == 6
    assert E[1,1] == 1 & E[1,4] == 1 & E[2,1] == 3 & E[2,4] == 3
}
if _rc == 0 local ++pass_count
else {
    local ++fail_count
    display as error "FAIL names containing spaces"
}

**# A full stripe repeated within a model cannot be aligned to a single row
local ++test_count
capture noisily {
    sysuse auto, clear
    matrix b = (1, 2, 3)
    matrix colnames b = a a c
    matrix V = I(3)
    matrix colnames V = a a c
    matrix rownames V = a a c
    _eplot_review_post b V
    estimates store duplicate
    capture noisily eplot duplicate ., nodraw
    local rc = _rc
    assert `rc' == 498
    matrix B = e(b)
    assert B[1,1] == 1 & B[1,2] == 2 & B[1,3] == 3
    eplot duplicate ., keep(c) nodraw
    matrix E = r(table)
    assert r(k) == 1 & E[1,1] == 3 & E[1,4] == 3
}
if _rc == 0 local ++pass_count
else {
    local ++fail_count
    display as error "FAIL duplicate coefficient identity"
}

**# Word boundaries distinguish df stripes with the same flattened text
local ++test_count
capture noisily {
    sysuse auto, clear
    matrix b = (1, 2, 3)
    matrix colnames b = "age group" b c
    matrix V = I(3)
    matrix colnames V = "age group" b c
    matrix rownames V = "age group" b c
    matrix D = (1,2,3)
    matrix colnames D = age "group b" c
    _eplot_review_post b V D
    quietly ereturn display
    matrix S = r(table)
    assert S[7,1] == 36 & S[7,3] == 36
    eplot ., nodraw
    matrix E = r(table)
    assert abs(E[1,2] - S[5,1]) < 1e-12
    assert abs(E[2,3] - S[6,2]) < 1e-12
}
if _rc == 0 local ++pass_count
else {
    local ++fail_count
    display as error "FAIL df stripe boundaries"
}

**# Equation names with spaces remain intact under eform
local ++test_count
capture noisily {
    sysuse auto, clear
    matrix b = (1, 2, 3)
    matrix colnames b = a b a
    matrix coleq b = "first eq" "first eq" "second eq"
    matrix V = I(3)
    matrix colnames V = a b a
    matrix rownames V = a b a
    matrix coleq V = "first eq" "first eq" "second eq"
    matrix roweq V = "first eq" "first eq" "second eq"
    _eplot_review_post b V
    tempname rows
    eplot ., eform nodraw export(`rows')
    matrix E = r(table)
    assert rowsof(E) == 2 & abs(E[2,1] - exp(2)) < 1e-12
    frame `rows': assert label[1] == "first eq:a" & label[2] == "first eq:b"
}
if _rc == 0 local ++pass_count
else {
    local ++fail_count
    display as error "FAIL equation boundaries"
}

**# A coefficient that does not vary across imputations has a huge e(df_mi)
* ttail() and invttail() are missing above 2e17 df; the reference is then normal.
foreach o in "" "eform" {
    local ++test_count
    capture noisily {
        clear
        set seed 5
        quietly set obs 500
        quietly generate x = rnormal()
        quietly generate z = rnormal()
        quietly generate byte y = runiform() < invlogit(.5 * x)
        quietly generate aux = rnormal() + z if _n > 40
        quietly mi set mlong
        quietly mi register imputed aux
        quietly mi impute regress aux = x z y, add(5) rseed(3)
        * The model does not use aux, so every imputation gives the same fit.
        quietly mi estimate, post: logit y x z
        matrix F = e(df_mi)
        local hit 0
        forvalues j = 1/2 {
            if F[1,`j'] > 2e17 & !missing(F[1,`j']) local hit 1
        }
        assert `hit'
        eplot ., `o' drop(_cons) nodraw
        matrix E = r(table)
        matrix P = r(pvalues)
        assert rowsof(E) == 2 & rowsof(P) == 2
        local j 0
        foreach v in x z {
            local ++j
            local lo = _b[`v'] - invnormal(.975) * _se[`v']
            local hi = _b[`v'] + invnormal(.975) * _se[`v']
            if "`o'" == "eform" {
                local lo = exp(`lo')
                local hi = exp(`hi')
            }
            assert !missing(E[`j',2], E[`j',3], P[`j',1], `lo', `hi')
            assert reldif(E[`j',2], `lo') < 1e-10 & reldif(E[`j',3], `hi') < 1e-10
            assert abs(P[`j',1] - 2 * normal(-abs(_b[`v'] / _se[`v']))) < 1e-10
        }
    }
    if _rc == 0 {
        local ++pass_count
        display as result "PASS df_mi above the t limit `o'"
    }
    else {
        local ++fail_count
        display as error "FAIL df_mi above the t limit `o'"
    }
}

**# 2e17 df is still a t reference; only larger values are normal
local ++test_count
capture noisily {
    sysuse auto, clear
    matrix b = (1, 2, 3)
    matrix colnames b = a b c
    matrix V = I(3)
    matrix colnames V = a b c
    matrix rownames V = a b c
    matrix D = (5, 2e17, 3e17)
    matrix colnames D = a b c
    _eplot_review_post b V D
    eplot ., nodraw
    matrix E = r(table)
    matrix P = r(pvalues)
    assert !missing(E[1,3], E[2,3], E[3,3], P[1,1], P[3,1])
    assert abs(E[1,3] - 1 - invttail(5, .025)) < 1e-12
    assert abs(E[2,3] - 2 - invttail(2e17, .025)) < 1e-12
    assert abs(E[3,3] - 3 - invnormal(.975)) < 1e-12
    assert abs(P[1,1] - 2 * ttail(5, 1)) < 1e-12
    assert abs(P[3,1] - 2 * normal(-3)) < 1e-12
}
if _rc == 0 {
    local ++pass_count
    display as result "PASS df boundary"
}
else {
    local ++fail_count
    display as error "FAIL df boundary"
}

**# A category with no events keeps its row, as in Stata's own table
capture program drop _eplot_noevent
program define _eplot_noevent
    version 16.0
    clear
    set seed 1
    quietly set obs 300
    quietly generate byte arm = mod(_n, 3)
    quietly generate double age = 50 + 10 * rnormal()
    quietly generate double pt = rexponential(5)
    quietly generate byte ev = runiform() < .6 & arm != 2
end

* One note names the coefficient; the limits are Stata's 0 and missing.
* The notes are read back from a log, so they must not wrap.
set linesize 255
foreach o in "" "logscale" "values" "values logscale" "noci" "rescale(-1)" {
    local ++test_count
    capture noisily {
        _eplot_noevent
        quietly poisson ev i.arm age, exposure(pt) irr
        matrix S = r(table)
        assert S[5,3] == 0 & missing(S[6,3]) & S[1,3] > 0
        tempfile out
        log using "`out'", replace text name(ke2)
        capture noisily eplot ., eform nodraw name(ke2g, replace) `o'
        local erc = _rc
        matrix E = r(table)
        log close ke2
        assert `erc' == 0
        assert rowsof(E) == 3 & E[2,2] == 0 & missing(E[2,3])
        assert !missing(E[2,1], E[1,2], E[3,3], S[1,3], S[5,2], S[6,4])
        if "`o'" != "rescale(-1)" {
            assert reldif(E[2,1], S[1,3]) < 1e-10
            assert reldif(E[1,2], S[5,2]) < 1e-10 & reldif(E[3,3], S[6,4]) < 1e-10
        }
        else assert reldif(E[2,1], 1 / S[1,3]) < 1e-10
        mata: st_local("named", strofreal(sum(strpos(cat(st_local("out")), "limit after exponentiation: 2.arm;") :> 0)))
        assert `named' == ("`o'" != "noci")
        * A zero must not stretch the log axis to the smallest double.
        if strpos("`o'", "logscale") {
            local lo "`.ke2g.plotregion1.xscale.min'"
            assert inrange(`lo', S[1,3] / 1000, S[1,3])
        }
    }
    local crc = _rc
    capture log close ke2
    if `crc' == 0 {
        local ++pass_count
        display as result "PASS no-event row kept: `o'"
    }
    else {
        local ++fail_count
        display as error "FAIL no-event row kept: `o'"
    }
}

**# With two models the note names each row and its model
local ++test_count
capture noisily {
    _eplot_noevent
    quietly poisson ev i.arm age, exposure(pt)
    estimates store adj
    quietly poisson ev i.arm, exposure(pt)
    estimates store crude
    tempfile out
    log using "`out'", replace text name(ke2)
    capture noisily eplot crude adj, eform nodraw
    local erc = _rc
    matrix E = r(table)
    log close ke2
    assert `erc' == 0
    assert E[2,2] == 0 & E[2,5] == 0 & missing(E[2,3]) & missing(E[2,6])
    assert E[2,1] > 0 & E[2,4] > 0 & E[1,3] < 2
    mata: st_local("named", strofreal(sum(strpos(cat(st_local("out")), "2.arm (crude), 2.arm (adj)") :> 0)))
    assert `named' == 1
}
local crc = _rc
capture log close ke2
if `crc' == 0 {
    local ++pass_count
    display as result "PASS no-event row in two models"
}
else {
    local ++fail_count
    display as error "FAIL no-event row in two models"
}

**# An estimate that cannot be drawn still stops the plot, and is named
local ++test_count
capture noisily {
    sysuse auto, clear
    matrix b = (1, 800, 2)
    matrix colnames b = a huge c
    matrix V = I(3)
    matrix colnames V = a huge c
    matrix rownames V = a huge c
    _eplot_review_post b V
    tempfile out
    log using "`out'", replace text name(ke2)
    capture noisily eplot ., eform nodraw
    local erc = _rc
    log close ke2
    assert `erc' == 198
    mata: st_local("named", strofreal(sum(strpos(cat(st_local("out")), "1 row(s) affected: huge;") :> 0)))
    assert `named' == 1
    eplot ., eform drop(huge) nodraw
    matrix E = r(table)
    assert rowsof(E) == 2
}
local crc = _rc
capture log close ke2
if `crc' == 0 {
    local ++pass_count
    display as result "PASS refused estimate is named"
}
else {
    local ++fail_count
    display as error "FAIL refused estimate is named"
}

capture estimates drop _all
capture graph drop _all
_eplot_qa_result test_eplot_estimates_review, tests(`test_count') ///
    pass(`pass_count') fail(`fail_count')
log close
if `fail_count' exit 1
