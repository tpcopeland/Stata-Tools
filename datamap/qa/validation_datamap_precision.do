*! validation_datamap_precision.do -- precise numerical payload, independent input arithmetic
*! Author: Timothy P Copeland, Karolinska Institutet
* Phase2 S1 probe; no session-hygiene or cosmetic contract claim.
* 2026-11-10 (datamap 2.0.0): JSON and datadict are removed; see the dated
* notes on tests 1 and 3.
version 16.0
clear all
set more off
capture log close _all
log using "validation_datamap_precision.log", text replace
local pkg_dir=substr("`c(pwd)'",1,strlen("`c(pwd)'")-3)
do _datamap_qa_install.do "`2'"
local tests 0
local pass 0
local fail 0
do _qa_fx_a7.do
* Reuse the same source values for the document, metadata, and ledger.
qa_fx_a7_labelled, clear seed(37)
keep if id<=4
keep id x
replace x=0.12345678912345 in 1
replace x=0.99999998099999998 in 2
replace x=1.2345678912345e-12 in 3
replace x=2.3456789012344998 in 4
generate double tiny=.
replace tiny=1.2345678912345e-12 in 1
replace tiny=1.9e-12 in 2
replace tiny=9.8765432198764995e-12 in 3
replace tiny=1.2345678912345e-11 in 4
generate double nearone=.
replace nearone=0.99999998099999998 in 1
replace nearone=0.99999999912344995 in 2
replace nearone=1.0000000187 in 3
replace nearone=0.98765432198765002 in 4
generate double big=.
replace big=1234567891234.5 in 1
replace big=1234567891235.75 in 2
replace big=1234567891240.125 in 3
replace big=1234567891250.625 in 4

* Direct arithmetic on the four inputs is the independent oracle.
* Each column of tol retains the absolute double-precision tolerances
* for the corresponding mean, sample SD, minimum, and maximum.
tempname truth tol mu ss expanded
matrix `truth' = J(4,4,.)
matrix `tol' = (3.5527136788005009e-15, 7.1054273576010019e-15, 1e-25, 1.4210854715202004e-14 \ ///
    1e-25, 1e-25, 1e-25, 1e-25 \ ///
    3.5527136788005009e-15, 2.7755575615628914e-17, 3.5527136788005009e-15, 7.1054273576010019e-15 \ ///
    0.0078125, 2.8421709430404007e-14, 0.0078125, 0.0078125)
local i 0
foreach v in x tiny nearone big {
    local ++i
    scalar `mu' = (`v'[1] + `v'[2] + `v'[3] + `v'[4]) / 4
    scalar `ss' = (`v'[1] - `mu')^2 + (`v'[2] - `mu')^2 + ///
        (`v'[3] - `mu')^2 + (`v'[4] - `mu')^2
    matrix `truth'[`i',1] = (`mu', sqrt(`ss'/3), min(`v'[1], `v'[2], `v'[3], `v'[4]), ///
        max(`v'[1], `v'[2], `v'[3], `v'[4]))
    if "`v'" == "nearone" scalar `expanded' = sqrt(5 * `ss' / 19)
}
tempfile fixture output metadata
quietly save "`fixture'"
**# Markdown statistics cells show tiny and large doubles at their scale
* 2026-11-10 (datamap 2.0.0): this was "JSON full stored double numerical
* summaries" (unrounded 17-digit JSON summaries checked in Python).  format(json)
* is removed; the unrounded values are asserted through saving() below.  What
* the Markdown cell owes is scale: a 1e-12 variable must not read 0 and a
* 1.2e12 mean must keep its integer digits.  Oracles: the values written into
* the fixture (mean of the four tiny values 6.339e-12, SD 5.608e-12; big mean
* 1234567891240.25, SD 7.325), rounded to the three significant digits the
* cell carries.
local ++tests
capture noisily {
    * Keep the report-only path independent of the two metadata layouts.
    quietly datamap, output("`output'") continuous(x tiny nearone big) mincell(0)
    assert r(nfiles)==1 & r(nobs)==4 & r(nvars)==5
    do "`c(pwd)'/_qa_md.do"
    qa_md_contains using "`output'", needle("N=4; mean=6.34e-12; SD=5.61e-12;")
    assert r(n)==1
    qa_md_contains using "`output'", needle("range=1.23e-12 to 1.23e-11")
    assert r(n)==1
    qa_md_contains using "`output'", needle("N=4; mean=1,234,567,891,240; SD=7.33;")
    assert r(n)==1
    qa_md_contains using "`output'", needle("N=4; mean=0.867; SD=1.08;")
    assert r(n)==1
    qa_md_contains using "`output'", needle("range=1.23e-12 to 2.35")
    assert r(n)==1
    erase "`output'"

}
if _rc {
    local ++fail
    display as error "FAIL: Markdown statistics cells show tiny and large doubles at their scale; rc=" _rc
}
else {
    local ++pass
    display as result "PASS: Markdown statistics cells show tiny and large doubles at their scale"
}

**# The two document layouts must store the same unrounded values.
foreach layout in standard compact {
    local ++tests
    capture noisily {
        quietly use "`fixture'", clear
        local options ""
        if "`layout'" == "compact" local options `"compact title("Precision")"'
        quietly datamap, output("`output'") saving("`metadata'", replace) ///
            continuous(x tiny nearone big) mincell(0) `options'
        erase "`output'"
        use "`metadata'", clear
        assert _N == 5
        isid variable
        local i 0
        foreach v in x tiny nearone big {
            local ++i
            quietly count if variable == "`v'"
            assert r(N) == 1
            local j 0
            foreach stat in mean sd min max {
                local ++j
                assert !missing(`stat') & abs(`stat' - `truth'[`i',`j']) <= `tol'[`i',`j'] if variable == "`v'"
            }
        }
        erase "`metadata'"
    }
    local rc = _rc
    if `rc' {
        local ++fail
        display as error "FAIL: exact numeric metadata, `layout' document (rc=`rc')"
    }
    else {
        local ++pass
        display as result "PASS: exact numeric metadata, `layout' document"
    }
}

**# dataprobe dataqa valid masked numeric ledger transport
local ++tests
capture noisily {
    quietly use "`fixture'", clear
    * Genuine release-copy masking domain: five copies of each stored IEEE
    * value give twenty rows; means unchanged, sum and sampleSD rederived.
    expand 5
    assert _N==20
    tempfile ledger exported
    quietly dataprobe, gatesonly maskrare mincell(5) stat(mean x 0 3 \ sum tiny 0 1 \ sd nearone 0 1) ledger("`ledger'", run(precision)) name(precise)
    * Three stat entries belong to one evaluated gate family.
    assert r(n_checks)==1 & r(n_passed)==1 & r(n_failed)==0
    quietly dataqa export using "`ledger'", run(precision) saving("`exported'") threshold(5)
    local exported_path `"`r(saving)'"'
    use "`exported_path'", clear
    format observed_num %21x
    noisily list family label observed_num status masked, noobs
    assert _N==3 & family=="stat" & status=="pass" & masked==1 & mincell==5 & obs_masked==0 & n_scope==20
    quietly count if label=="mean x"
    assert r(N)==1
    assert !missing(observed_num) & abs(observed_num-`truth'[1,1])<=3.5527136788005009e-15 if label=="mean x"
    quietly count if label=="sum tiny"
    assert r(N)==1
    assert !missing(observed_num) & abs(observed_num-20*`truth'[2,1])<=8.2718061255302767e-25 if label=="sum tiny"
    quietly count if label=="sd nearone"
    assert r(N)==1
    assert !missing(observed_num) & abs(observed_num-`expanded')<=2.7755575615628914e-17 if label=="sd nearone"
    erase "`ledger'"
    erase "`exported_path'"

}
if _rc {
    local ++fail
    display as error "FAIL: dataprobe dataqa valid masked numeric ledger transport; rc=" _rc
}
else {
    local ++pass
    display as result "PASS: dataprobe dataqa valid masked numeric ledger transport"
}

**# datamvp nonterminating missingness counts
local ++tests
capture noisily {
    qa_fx_a7_labelled, clear seed(37)
    expand 2 if id==40
    generate double partial=1
    replace partial=. in 1
    tempfile patterns
    quietly datamvp x partial, nodrop save("`patterns'")
    assert r(N)==41 & r(N_complete)==40 & r(N_incomplete)==1 & r(N_patterns)==2
    assert !missing(r(mean_miss)) & abs(r(mean_miss)-1/41)<1e-15
    use "`patterns'",clear
    assert _N==2
    assert freq==40 & nmiss==0 & abs(percent-4000/41)<1e-12 if pattern=="++"
    assert freq==1 & nmiss==1 & abs(percent-100/41)<1e-12 if pattern=="+."
    quietly count if pattern=="++"
    assert r(N)==1
    quietly count if pattern=="+."
    assert r(N)==1
    erase "`patterns'"

}
if _rc {
    local ++fail
    display as error "FAIL: datamvp nonterminating missingness counts; rc=" _rc
}
else {
    local ++pass
    display as result "PASS: datamvp nonterminating missingness counts"
}

local qa_result "RESULT: validation_datamap_precision tests=`tests' pass=`pass' fail=`fail' skip=0"
include _qa_result.do
log close
if `fail' exit 1
