*! test_eplot_matrix_review.do - Row identity, ordering and numerical range
*! Timothy P Copeland, Karolinska Institutet
version 16.0
clear all
set graphics off
capture log close _all
log using "test_eplot_matrix_review.log", replace text nomsg
do "`c(pwd)'/_eplot_qa_common.do"
quietly _eplot_qa_bootstrap
local tests 0
local pass 0
local fail 0

**## Data labels have no equation prefix or base-level operators
local ++tests
capture noisily {
    clear
    input str12 label double(estimate ll ul)
    "arm:x" 1 0 2
    "x" 2 1 3
    "1b.group" 3 2 4
    end
    eplot estimate ll ul, labels(label) keep(x) nodraw
    assert r(k) == 1 & r(table)[1,1] == 2
    eplot estimate ll ul, labels(label) drop(x) nodraw
    assert r(k) == 2 & r(table)[1,1] == 1 & r(table)[2,1] == 3
    capture noisily eplot estimate ll ul, labels(label) keep(x) drop(1.group) nodraw
    assert _rc == 198
    frame put _all, into(colon_data)
    eplot, frame(colon_data) keep(x*) nodraw
    assert r(k) == 1 & r(table)[1,1] == 2
    frame drop colon_data
}
if _rc == 0 local ++pass
else {
    display as error "FAIL: matrix review case `tests' (rc=`=_rc')"
    local ++fail
}

**## A colon in a removed frame label must not legitimize a misspelled drop
local ++tests
capture noisily {
    clear
    input str12 label double(estimate ll ul)
    "arm:x" 1 0 2
    "y" 2 1 3
    end
    frame put _all, into(removed_data)
    capture noisily eplot, frame(removed_data) keep(y) drop(x) nodraw
    assert _rc == 198
    frame drop removed_data
}
if _rc == 0 local ++pass
else {
    display as error "FAIL: matrix review case `tests' (rc=`=_rc')"
    local ++fail
}

**## Tied matrix labels keep input order in the table, p-values and export
local ++tests
capture noisily {
    clear
    set obs 1
    matrix M = (1,1 \ 2,1 \ 3,1 \ 4,1 \ 5,1 \ 6,1)
    matrix rownames M = a b b b b b
    set sortseed 4567
    eplot, matrix(M) order(b) stars export(tie_rows) nodraw
    matrix T = r(table)
    matrix P = r(pvalues)
    forvalues i=1/6 {
        local expected = mod(`i',6) + 1
        assert T[`i',1] == `expected'
        assert abs(P[`i',1] - 2*normal(-`expected')) < 1e-14
        frame tie_rows: assert estimate[`i'] == `expected' & pvalue[`i'] == P[`i',1]
    }
    frame drop tie_rows
}
if _rc == 0 local ++pass
else {
    display as error "FAIL: matrix review case `tests' (rc=`=_rc')"
    local ++fail
}

**## Long order lists keep every listed term ahead of unlisted rows
local ++tests
capture noisily {
    clear
    input str1 label double(estimate ll ul)
    "a" 1 0 2
    "b" 2 1 3
    "c" 3 2 4
    end
    * Repeated names keep the fixture small while exercising ranks above 1000.
    local terms = "b " * 1001 + "c"
    eplot estimate ll ul, labels(label) order(`terms') nodraw
    assert r(table)[1,1] == 2 & r(table)[2,1] == 3 & r(table)[3,1] == 1
    matrix M = (1,1 \ 2,1 \ 3,1)
    matrix rownames M = a b c
    eplot, matrix(M) order(`terms') nodraw
    assert r(table)[1,1] == 2 & r(table)[2,1] == 3 & r(table)[3,1] == 1
    sysuse auto, clear
    quietly regress price weight mpg foreign
    local terms = "mpg " * 1001 + "foreign"
    eplot ., noconstant order(`terms') nodraw
    assert r(table)[1,1] == _b[mpg] & r(table)[2,1] == _b[foreign] & r(table)[3,1] == _b[weight]
}
if _rc == 0 local ++pass
else {
    display as error "FAIL: matrix review case `tests' (rc=`=_rc')"
    local ++fail
}

**## Finite input whose upper limit overflows under eform is kept and named
local ++tests
capture noisily {
    clear
    input double(estimate ll ul)
    1 0 2
    2 1 800
    end
    frame create target
    frame target: set obs 1
    frame target: generate byte sentinel = 7
    * Since 1.1.3 data and frame modes keep such a row, as estimates and
    * matrix modes do, with the open-limit note (1.1.2 refused with 198).
    capture noisily eplot estimate ll ul, eform export(target, replace) nodraw
    assert _rc == 0
    matrix E = r(table)
    assert !missing(E[2,2]) & abs(E[2,2] / exp(1) - 1) < 1e-12 & missing(E[2,3])
    frame target: assert _N == 2 & missing(ul[2]) & !missing(ul[1])
    assert _N == 2 & ul[2] == 800
    * An estimate that overflows is still refused, before the export frame
    * is replaced.
    frame drop target
    frame create target
    frame target: set obs 1
    frame target: generate byte sentinel = 7
    quietly replace estimate = 800 in 2
    capture noisily eplot estimate ll ul, eform export(target, replace) nodraw
    assert _rc == 198
    frame target: assert sentinel == 7
    quietly replace estimate = 2 in 2
    frame drop target
    eplot estimate ll ul, eform keep("Row 1") nodraw
    assert r(k) == 1 & r(table)[1,3] == exp(2)
}
if _rc == 0 local ++pass
else {
    display as error "FAIL: matrix review case `tests' (rc=`=_rc')"
    local ++fail
}

**## Prediction limits must remain drawable and missing pairs stay optional
local ++tests
capture noisily {
    clear
    input double(estimate ll ul plo phi)
    1 0 2 . .
    2 1 3 -800 4
    end
    frame put _all, into(pi_data)
    capture noisily eplot, frame(pi_data) pi(plo phi) eform nodraw
    assert _rc == 198
    frame pi_data: replace plo = 0 in 2
    eplot, frame(pi_data) pi(plo phi) eform nodraw
    assert r(k) == 2 & r(table)[2,1] == exp(2)
    frame drop pi_data
}
if _rc == 0 local ++pass
else {
    display as error "FAIL: matrix review case `tests' (rc=`=_rc')"
    local ++fail
}

**## Matrix transformations reject overflow and exponentiation to zero
local ++tests
capture noisily {
    clear
    set obs 1
    matrix M = (1,.2 \ 800,.2)
    capture noisily eplot, matrix(M) eform nodraw
    assert _rc == 198
    matrix M = (1,.2 \ -800,.2)
    capture noisily eplot, matrix(M) eform nodraw
    assert _rc == 198
    * A limit, unlike an estimate, may reach zero or overflow under eform.
    matrix M = (1,.2 \ -44,1e9)
    eplot, matrix(M) eform nodraw
    matrix E = r(table)
    assert !missing(E[1,1], E[2,1])
    assert rowsof(E) == 2 & abs(E[2,1] / exp(-44) - 1) < 1e-12
    assert E[2,2] == 0 & missing(E[2,3]) & abs(E[1,1] - exp(1)) < 1e-12
    matrix M = (1,0,2 \ -44,-1e9,1e9)
    eplot, matrix(M) eform logscale nodraw
    matrix E = r(table)
    assert E[2,2] == 0 & missing(E[2,3])
    matrix M = (1,0,2 \ 2,1,1e307)
    capture noisily eplot, matrix(M) rescale(100) nodraw
    assert _rc == 198
    matrix M = (1,1 \ 2,6e307)
    capture noisily eplot, matrix(M) nodraw
    assert _rc == 198
}
if _rc == 0 local ++pass
else {
    display as error "FAIL: matrix review case `tests' (rc=`=_rc')"
    local ++fail
}

**## Exponentiation cannot silently omit coefficients from a fitted model
local ++tests
capture noisily {
    sysuse auto, clear
    quietly regress price weight mpg
    matrix before = e(b)
    * exp(10*(b +/- t*se)) runs from 0 to missing for mpg. Since 1.1.2 the row
    * stays, as in Stata's own table, with a note; 1.1.1 refused the plot.
    local bm = _b[mpg]
    eplot ., eform rescale(10) nodraw
    matrix E = r(table)
    assert !missing(E[2,1], `bm')
    assert r(k) == 2 & abs(E[2,1] / exp(10 * `bm') - 1) < 1e-10
    assert E[2,2] == 0 & missing(E[2,3])
    assert "`e(cmd)'" == "regress" & _b[mpg] == before[1,2] & _N == 74
    eplot ., eform keep(weight) nodraw
    assert r(k) == 1 & r(table)[1,1] == exp(_b[weight])
}
if _rc == 0 local ++pass
else {
    display as error "FAIL: matrix review case `tests' (rc=`=_rc')"
    local ++fail
}

**## Zero standard errors give aligned missing p-values even when all are zero
local ++tests
capture noisily {
    clear
    set obs 1
    matrix M = (1,0 \ 2,0)
    matrix rownames M = a b
    eplot, matrix(M) stars export(zero_rows) nodraw
    matrix P = r(pvalues)
    assert rowsof(P) == 2 & missing(P[1,1]) & missing(P[2,1])
    local names : rownames P
    assert "`names'" == "a b"
    frame zero_rows: assert missing(pvalue) & ll == estimate & ul == estimate
    frame drop zero_rows
}
if _rc == 0 local ++pass
else {
    display as error "FAIL: matrix review case `tests' (rc=`=_rc')"
    local ++fail
}

**## Matrix stripes reset the equation for every unqualified label
local ++tests
capture noisily {
    clear
    input str12 label double(estimate ll ul p)
    "arm:x" 1 0 2 .3
    "x" 2 1 3 .1
    "other:y" 3 2 4 .01
    "z" 4 3 5 .4
    end
    eplot estimate ll ul, labels(label) pvalue(p) nodraw
    foreach result in table pvalues {
        mata: st_local("ok",strofreal(all(st_matrixrowstripe("r(`result')") :== (("arm","x") \ ("","x") \ ("other","y") \ ("","z")))))
        assert `ok' == 1
    }
}
if _rc == 0 local ++pass
else {
    display as error "FAIL: matrix review case `tests' (rc=`=_rc')"
    local ++fail
}

**## Nonzero measurements cannot collapse to zero under rescale()
local ++tests
capture noisily {
    clear
    set obs 1
    matrix M = (1,0,2 \ 1e-250,0,2e-250)
    capture noisily eplot, matrix(M) rescale(1e-100) nodraw
    assert _rc == 198
}
if _rc == 0 local ++pass
else {
    display as error "FAIL: matrix review case `tests' (rc=`=_rc')"
    local ++fail
}

**## Generated headers never substitute for a source label
local ++tests
capture noisily {
    clear
    input str8 label double(estimate ll ul)
    "A" 1 0 2
    "B" 2 1 3
    end
    eplot estimate ll ul, labels(label) groups(A = "B") ///
        coeflabels(B = "Beta") export(hdrrows) nodraw
    frame hdrrows {
        assert label[1] == "B" & type[1] == 0
        assert label[2] == "A" & label[3] == "Beta"
    }
    frame drop hdrrows
    capture noisily eplot estimate ll ul, labels(label) headers(A = "Intro") ///
        coeflabels(Intro = "Bad") nodraw
    assert _rc == 198
}
if _rc == 0 local ++pass
else {
    display as error "FAIL: matrix review case `tests' (rc=`=_rc')"
    local ++fail
}

**## A model index above 100 stays distinct in the graph and export
local ++tests
capture noisily {
    sysuse auto, clear
    quietly regress price mpg
    local models = ". " * 101
    eplot `models', noconstant noci legendopts(off) export(many) nodraw
    matrix T = r(table)
    assert r(n_models) == 101 & r(k) == 1
    assert colsof(T) == 303 & T[1,301] == _b[mpg]
    frame many: assert _N == 101 & model_id == _n & !missing(pos)
    frame drop many
}
if _rc == 0 local ++pass
else {
    display as error "FAIL: matrix review case `tests' (rc=`=_rc')"
    local ++fail
}

**## headers() must resolve original rows in data and estimates
local ++tests
capture noisily {
    clear
    input str8 label double(estimate ll ul)
    "A" 1 0 2
    "B" 2 1 3
    end
    capture noisily eplot estimate ll ul, labels(label) headers(A = "Intro" Intro = "Bad") nodraw
    assert _rc == 198
    eplot estimate ll ul, labels(label) groups(A = "B") headers(B = "Next") export(hdrpos) nodraw
    frame hdrpos: assert label[1] == "B" & label[2] == "A" & label[3] == "Next" & label[4] == "B"
    frame drop hdrpos
    sysuse auto, clear
    quietly regress price mpg weight
    capture noisily eplot ., groups(mpg = "Intro") headers(Intro = "Bad") nodraw
    assert _rc == 198
}
if _rc == 0 local ++pass
else {
    display as error "FAIL: matrix review case `tests' (rc=`=_rc')"
    local ++fail
}

**## Overflow of a normal test statistic cannot turn its p-value into missing
local ++tests
capture noisily {
    clear
    set obs 1
    matrix Z = (1,1 \ 1e10,1e-300 \ -1e10,1e-300)
    eplot, matrix(Z) stars values export(tails) nodraw
    matrix P = r(pvalues)
    * For b = se = 1, the squared standard normal score is chi-squared with 1 df.
    assert rowsof(P) == 3 & abs(P[1,1] - chi2tail(1,1)) < 1e-14
    assert P[2,1] == 0 & P[3,1] == 0
    frame tails: assert pvalue == 0 & substr(values,-3,.) == "***" if _n > 1
    frame drop tails
}
if _rc == 0 local ++pass
else {
    display as error "FAIL: matrix review case `tests' (rc=`=_rc')"
    local ++fail
}

**## Extreme normal scores retain every estimates-mode p-value
local ++tests
capture noisily {
    clear
    set obs 2
    matrix b = (1, 1e160)
    matrix V = (1,0 \ 0,1e-300)
    matrix colnames b = a b
    matrix colnames V = a b
    matrix rownames V = a b
    ereturn post b V
    eplot ., rescale(1e-160) nodraw
    matrix P = r(pvalues)
    * The first coefficient has z = 1 before rescaling.
    assert rowsof(P) == 2 & abs(P[1,1] - chi2tail(1,1)) < 1e-14
    assert P[2,1] == 0
}
if _rc == 0 local ++pass
else {
    display as error "FAIL: matrix review case `tests' (rc=`=_rc')"
    local ++fail
}

**## Estimates headers precede the effect and fractional gap sizes survive
local ++tests
capture noisily {
    sysuse auto, clear
    quietly regress price weight mpg foreign
    eplot ., noconstant groups(weight mpg = "Size" foreign = "Origin") ///
        gap(.5) export(grouped) nodraw
    assert r(N) == 6 & r(k) == 3
    frame grouped {
        assert label[1] == "Size" & type[1] == 0 & pos[1] == 1
        assert type[2] == 1 & type[3] == 1 & pos[3] == 3
        assert type[4] == 6 & pos[4] == 3.5
        assert label[5] == "Origin" & type[5] == 0 & pos[5] == 4.5
        assert type[6] == 1 & pos[6] == 5.5
    }
    frame drop grouped
    eplot ., noconstant headers(weight = "First" weight = "Second") export(headed) nodraw
    frame headed: assert label[1] == "First" & label[2] == "Second" & type[3] == 1
    frame drop headed
}
if _rc == 0 local ++pass
else {
    display as error "FAIL: matrix review case `tests' (rc=`=_rc')"
    local ++fail
}

**## A finite-df score outside Stata's numeric range must not shorten the p-value vector
local ++tests
capture noisily {
    clear
    set obs 2
    matrix b = (1, 1e160)
    matrix V = (1,0 \ 0,1e-300)
    matrix colnames b = a b
    matrix colnames V = a b
    matrix rownames V = a b
    ereturn post b V, dof(36)
    capture noisily eplot ., rescale(1e-160) nodraw
    assert _rc == 198
}
if _rc == 0 local ++pass
else {
    display as error "FAIL: matrix review case `tests' (rc=`=_rc')"
    local ++fail
}

**## A removed row label containing a dollar sign stays literal during drop()
local ++tests
capture noisily {
    clear
    input str12 label double(estimate ll ul)
    "a" 1 0 2
    "b" 2 1 3
    end
    replace label = "AB" + char(36) + "ZZ" in 2
    frame put _all, into(dollar_rows)
    eplot estimate ll ul, labels(label) keep(a) drop(*ZZ) nodraw
    assert r(k) == 1 & r(table)[1,1] == 1
    eplot, frame(dollar_rows) keep(a) drop(*ZZ) nodraw
    assert r(k) == 1 & r(table)[1,1] == 1
    frame drop dollar_rows
}
if _rc == 0 local ++pass
else {
    display as error "FAIL: matrix review case `tests' (rc=`=_rc')"
    local ++fail
}

**## Drop cannot match the expansion of a removed row label
local ++tests
capture noisily {
    clear
    input str24 label double(estimate ll ul)
    "a" 1 0 2
    "b" 2 1 3
    end
    tempname suffix
    local token "EP`suffix'"
    global `token' "Expanded"
    replace label = "AB" + char(36) + "`token'" in 2
    frame put _all, into(ambient_rows)
    capture noisily eplot, frame(ambient_rows) keep(a) drop(ABExpanded) nodraw
    local rc = _rc
    macro drop `token'
    assert `rc' == 198
    frame drop ambient_rows
}
if _rc == 0 local ++pass
else {
    display as error "FAIL: matrix review case `tests' (rc=`=_rc')"
    local ++fail
}

**## A finite score can overflow inside the Student t calculation
* For t = 1e200 and .01 df the two-sided tail is between .001 and .01.
* Stata 17 ttail() returns zero here, which would add a spurious third star.
capture program drop _eplot_review_heavytail
program define _eplot_review_heavytail, eclass
    version 16.0
    tempname b V
    matrix `b' = (1, 1e200)
    matrix `V' = I(2)
    matrix colnames `b' = a b
    matrix colnames `V' = a b
    matrix rownames `V' = a b
    ereturn post `b' `V'
    ereturn scalar df_r = .01
end

local ++tests
capture noisily {
    clear
    set obs 2
    _eplot_review_heavytail
    capture noisily eplot ., keep(b) values stars nodraw
    assert _rc == 198
    eplot ., keep(a) nodraw
    assert r(k) == 1 & abs(r(pvalues)[1,1] - 2*ttail(.01,1)) < 1e-14
}
if _rc == 0 local ++pass
else {
    display as error "FAIL: matrix review case `tests' (rc=`=_rc')"
    local ++fail
}

_eplot_qa_result test_eplot_matrix_review, tests(`tests') pass(`pass') fail(`fail')
log close
if `fail' exit 1
