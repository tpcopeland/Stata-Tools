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

capture estimates drop _all
capture graph drop _all
_eplot_qa_result test_eplot_estimates_review, tests(`test_count') ///
    pass(`pass_count') fail(`fail_count')
log close
if `fail_count' exit 1
