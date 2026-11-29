* test_review_20261128_f.do -- psdash review 2026-11-28, follow-up round F
* Author: Timothy P Copeland, Karolinska Institutet
*
*   F1  combined after a K>2 teffects atet fit forwards the detected
*       reference (e(treated)) to its panels
*   F2  psdash balance and psdash combined ledger supplied-weight rows dropped
*       for a missing PS in r(n_wt_dropped) and report them as findings
*   F4  an [fweight] is refused on the logit/probit/mlogit routes, as after teffects
*   F7  support compare ESS weights fold a pweight and refuse an fweight
*   F5b support compare keeps 1b.cat#c.x for i.cat#c.x
*
* Oracles are hand-derived or come from a standalone command already pinned
* against a hand-derived oracle, never from the route under test.
*
* Usage: cd psdash/qa && stata-mp -b do test_review_20261128_f.do
version 16.0
capture log close _all
log using test_review_20261128_f.log, replace nomsg
do "`c(pwd)'/_psdash_bootstrap.do"
local tests = 0
local pass = 0
local fail = 0
local skip = 0
global R1128F_FAILED ""

capture program drop _r1128f_rec
program define _r1128f_rec
    args name rc
    if `rc' {
        display as error "FAIL: `name' (rc=`rc')"
        global R1128F_FAILED "$R1128F_FAILED `name'"
    }
    else display as result "PASS: `name'"
end

**# F1: combined after K=3 teffects atet uses reference e(treated) in its panels
capture noisily {
    clear
    set seed 12345
    set obs 3000
    generate double x1 = rnormal()
    generate double x2 = rnormal()
    generate double u = runiform()
    generate double e1 = exp(0.8*x1)
    generate double e2 = exp(-0.6*x1 + 0.5*x2)
    generate double den = 1 + e1 + e2
    generate byte arm = 0
    replace arm = 1 if u > 1/den & u <= (1+e1)/den
    replace arm = 2 if u > (1+e1)/den
    generate double y = x1 + arm + rnormal()
    quietly teffects ipw (y) (arm x1 x2), atet
    assert e(treated) == 1
    estimates store _r1128f_te3
    * standalone references (D1a pins the weight against a hand oracle)
    quietly psdash balance, covariates(x1 x2) nograph
    assert "`r(reference)'" == "1"
    local sa_smd = r(max_smd_adj)
    estimates restore _r1128f_te3
    quietly psdash weights
    local sa_maxw = r(max_wt)
    * the balance panel alone
    estimates restore _r1128f_te3
    quietly psdash combined, covariates(x1 x2) nooverlap noweights nosupport
    assert "`r(reference)'" == "1"
    display "balance: combined=" r(max_smd_adj) " standalone=`sa_smd'"
    assert !missing(r(max_smd_adj)) & !missing(`sa_smd')
    assert abs(r(max_smd_adj) - `sa_smd') < 1e-9
    * the weights panel alone
    estimates restore _r1128f_te3
    quietly psdash combined, nooverlap nobalance nosupport
    display "weights: combined=" r(max_wt) " standalone=`sa_maxw'"
    assert !missing(r(max_wt)) & !missing(`sa_maxw')
    assert abs(r(max_wt) - `sa_maxw') < 1e-9
    estimates drop _r1128f_te3
}
local rc = _rc
local ++tests
if `rc' local ++fail
else local ++pass
_r1128f_rec "F1: combined K=3 atet panels use e(treated) reference" `rc'

* F2 data: binary treatment, supplied IPW weight, 5 rows missing PS only,
* 3 other rows missing the weight only
capture program drop _r1128f_bin
program define _r1128f_bin
    clear
    set seed 2028
    set obs 800
    generate double x1 = rnormal()
    generate double x2 = rnormal()
    generate byte t = runiform() < invlogit(.5*x1)
    generate double ps = invlogit(.5*x1)
    generate double w = cond(t, 1/ps, 1/(1-ps))
    replace ps = . in 1/5
    replace w = . in 11/13
end

**# F2a: psdash balance (binary) ledgers missing-PS rows under wvar()
capture noisily {
    _r1128f_bin
    quietly psdash balance t ps, covariates(x1 x2) wvar(w) nograph
    assert r(N) == 792
    assert r(n_wt_dropped) == 8
    assert strpos(`"`r(warnings)'"', "3 obs dropped (missing weight)") > 0
    assert strpos(`"`r(warnings)'"', "5 obs dropped (missing PS)") > 0
    * standalone weights agrees (slice B3 route)
    quietly psdash weights t ps, wvar(w)
    assert r(n_wt_dropped) == 8
}
local rc = _rc
local ++tests
if `rc' local ++fail
else local ++pass
_r1128f_rec "F2a: balance binary missing-PS ledger and finding" `rc'

**# F2b: psdash balance (multi-group, after mlogit) ledgers missing-PS rows
capture noisily {
    clear
    set seed 3
    set obs 900
    generate double x1 = rnormal()
    generate byte arm = cond(runiform() < .33, 0, cond(runiform() < .5, 1, 2))
    quietly mlogit arm x1
    quietly predict double q0 q1 q2, pr
    generate double w = cond(arm==0, 1/q0, cond(arm==1, 1/q1, 1/q2))
    replace q1 = . in 1/4
    replace w = . in 21/22
    quietly psdash balance, psvars(q0 q1 q2) wvar(w) nograph
    assert r(N) == 894
    assert r(n_wt_dropped) == 6
    assert strpos(`"`r(warnings)'"', "2 obs dropped (missing weight)") > 0
    assert strpos(`"`r(warnings)'"', "4 obs dropped (missing PS)") > 0
}
local rc = _rc
local ++tests
if `rc' local ++fail
else local ++pass
_r1128f_rec "F2b: balance multigroup missing-PS ledger and finding" `rc'

**# F2c: psdash combined reports the dropped supplied-weight rows as findings
capture noisily {
    _r1128f_bin
    quietly psdash combined t ps, covariates(x1 x2) wvar(w)
    assert r(N_analysis) == 792
    assert r(n_common_excluded) == 8
    assert r(n_wt_dropped) == 8
    assert "`r(verdict)'" == "FAIL"
    assert strpos(`"`r(warnings)'"', "[weights] 3 obs dropped (missing weight)") > 0
    assert strpos(`"`r(warnings)'"', "[weights] 5 obs dropped (missing PS)") > 0
    local wp "`r(warning_panels)'"
    assert `: list posof "weights" in wp' > 0
    local nw_all = r(n_warnings)
    * under noweights the balance panel consumes the weight
    quietly psdash combined t ps, covariates(x1 x2) wvar(w) noweights
    assert r(n_wt_dropped) == 8
    assert strpos(`"`r(warnings)'"', "[balance] 5 obs dropped (missing PS)") > 0
    assert strpos(`"`r(warnings)'"', "[balance] 3 obs dropped (missing weight)") > 0
    * the two findings are counted in n_warnings: same data without the
    * missing rows has exactly two fewer findings
    drop in 1/13
    quietly psdash combined t ps, covariates(x1 x2) wvar(w)
    assert r(n_wt_dropped) == 0
    assert !missing(`nw_all') & r(n_warnings) == `nw_all' - 2
}
local rc = _rc
local ++tests
if `rc' local ++fail
else local ++pass
_r1128f_rec "F2c: combined missing-PS / missing-weight findings" `rc'

**# F2d: no false ledger when the weight is generated from the PS
capture noisily {
    _r1128f_bin
    quietly psdash balance t ps, covariates(x1 x2) nograph
    assert r(N) == 795
    assert r(n_wt_dropped) == 0
    assert strpos(`"`r(warnings)'"', "obs dropped") == 0
    quietly psdash combined t ps, covariates(x1 x2)
    assert r(n_wt_dropped) == 0
    assert strpos(`"`r(warnings)'"', "obs dropped") == 0
}
local rc = _rc
local ++tests
if `rc' local ++fail
else local ++pass
_r1128f_rec "F2d: generated weights do not enter the dropped ledger" `rc'

**# F4: an fweight is refused on the logit/probit/mlogit routes, as after teffects
capture noisily {
    clear
    set seed 99
    set obs 3000
    generate double x1 = rnormal()
    generate byte t = runiform() < invlogit(0.8*x1)
    generate int fw = cond(x1 > 0, 5, 1)
    quietly logit t x1 [fw=fw]
    quietly predict double ps, pr
    generate double w_plain = cond(t == 1, 1/ps, 1/(1 - ps))
    quietly summarize w_plain
    local or_max = r(max)
    local or_mean = r(mean)
    capture psdash weights ps
    assert _rc == 198
    capture psdash balance ps
    assert _rc == 198
    quietly probit t x1 [fw=fw]
    capture psdash weights ps
    assert _rc == 198
    * the documented way out: name the treatment and PS and supply wvar()
    quietly logit t x1 [fw=fw]
    quietly psdash weights t ps, wvar(w_plain)
    assert !missing(r(max_wt)) & abs(r(max_wt) - `or_max') < 1e-6
    assert !missing(r(mean_wt)) & abs(r(mean_wt) - `or_mean') < 1e-6
    * mlogit [fw=] with per-level psvars(): refused
    generate byte g = cond(t == 1, 1, cond(runiform() < .5, 2, 3))
    quietly mlogit g x1 [fw=fw]
    quietly predict double m1 m2 m3, pr
    capture psdash weights, psvars(m1 m2 m3)
    assert _rc == 198
}
local rc = _rc
local ++tests
if `rc' local ++fail
else local ++pass
_r1128f_rec "F4: fweight refused on logit/probit/mlogit routes" `rc'

**# F7: support compare ESS weights follow the fit's sampling weight
capture noisily {
    clear
    set seed 71
    set obs 2000
    generate double x1 = rnormal()
    generate byte t = runiform() < invlogit(0.8*x1)
    generate double sw = 0.5 + 2*runiform()
    quietly logit t x1 [pw=sw]
    quietly predict double ps, pr
    * oracle: ATE IPTW weight times the sampling weight, overall Kish ESS %
    generate double w_or = cond(t == 1, 1/ps, 1/(1 - ps)) * sw
    quietly summarize w_or
    local s1 = r(sum)
    generate double w_or2 = w_or^2
    quietly summarize w_or2
    local or_ess = 100 * (`s1'^2 / r(sum)) / _N
    quietly psdash support ps, compare threshold(0.1)
    assert !missing(r(ess_pct_pre)) & abs(r(ess_pct_pre) - `or_ess') < 1e-6
    * discrimination: the unweighted IPTW ESS differs
    generate double w_un = cond(t == 1, 1/ps, 1/(1 - ps))
    quietly summarize w_un
    local u1 = r(sum)
    generate double w_un2 = w_un^2
    quietly summarize w_un2
    local un_ess = 100 * (`u1'^2 / r(sum)) / _N
    assert abs(`or_ess' - `un_ess') > .5
    * an fweight fit is refused for compare, but plain support still runs
    generate int fw = 1 + (x1 > 0)
    quietly logit t x1 [fw=fw]
    capture psdash support ps, compare threshold(0.1)
    assert _rc == 198
    quietly psdash support ps
}
local rc = _rc
local ++tests
if `rc' local ++fail
else local ++pass
_r1128f_rec "F7: support compare ESS folds pweight, refuses fweight" `rc'

**# F5b: support compare keeps the base-marked cell 1b.cat#c.x
capture noisily {
    clear
    set seed 12
    set obs 1500
    generate byte cat = 1 + mod(_n, 3)
    generate double x = rnormal()
    generate byte t = runiform() < invlogit(1.5*x*(cat==1) + .2*x*(cat==2))
    quietly logit t i.cat#c.x
    quietly predict double ps, pr
    * hand oracle: raw |SMD| of each cell z_k = (cat==k)*x
    local or_pre = .
    local or_pre_no1 = .
    local or_post = .
    forvalues k = 1/3 {
        tempvar z
        generate double `z' = (cat == `k') * x
        foreach smp in pre post {
            local cond ""
            if "`smp'" == "post" local cond "& ps >= .1 & ps <= .9"
            quietly summarize `z' if t == 1 `cond'
            local mt = r(mean)
            local vt = r(Var)
            quietly summarize `z' if t == 0 `cond'
            local mc = r(mean)
            local vc = r(Var)
            local s = abs(`mt' - `mc') / sqrt((`vt' + `vc') / 2)
            if missing(`or_`smp'') | `s' > `or_`smp'' local or_`smp' = `s'
            if "`smp'" == "pre" & `k' > 1 {
                if missing(`or_pre_no1') | `s' > `or_pre_no1' local or_pre_no1 = `s'
            }
        }
        drop `z'
    }
    quietly count if ps >= .1 & ps <= .9
    local or_npost = r(N)
    display "oracle pre=`or_pre' post=`or_post' pre-without-1b=`or_pre_no1'"
    * the fixture discriminates: the 1b cell carries the maximum
    assert !missing(`or_pre') & !missing(`or_pre_no1')
    assert abs(`or_pre' - `or_pre_no1') > .05
    quietly psdash support t ps, covariates(i.cat#c.x) threshold(0.1) compare nograph
    assert r(n_post) == `or_npost'
    display "support: pre=" r(max_smd_pre) " post=" r(max_smd_post)
    assert !missing(r(max_smd_pre)) & abs(r(max_smd_pre) - `or_pre') < 1e-6
    assert !missing(r(max_smd_post)) & abs(r(max_smd_post) - `or_post') < 1e-6
}
local rc = _rc
local ++tests
if `rc' local ++fail
else local ++pass
_r1128f_rec "F5b: support compare keeps 1b.cat#c.x" `rc'

**# F6: a failed combined run restores the previous report() workbook
capture noisily {
    sysuse auto, clear
    quietly logit foreign mpg weight
    quietly predict double ps, pr
    tempfile f6
    local f6x "`f6'.xlsx"
    capture erase "`f6x'"
    quietly putexcel set "`f6x'", sheet(MyNotes) replace
    quietly putexcel A1 = "keep me"
    putexcel clear
    * a negative supplied weight makes the weights panel fail (r(198))
    generate double w = cond(_n == 1, -1, 1)
    capture psdash combined foreign ps, covariates(mpg weight) wvar(w) report("`f6x'")
    assert _rc == 198
    quietly import excel using "`f6x'", describe
    assert r(N_worksheet) == 1
    assert "`r(worksheet_1)'" == "MyNotes"
    * a successful run still replaces the workbook with this run's sheets
    drop w
    quietly psdash combined foreign ps, covariates(mpg weight) report("`f6x'")
    assert `"`r(report)'"' == "`f6x'"
    quietly import excel using "`f6x'", describe
    local has_notes 0
    forvalues j = 1/`r(N_worksheet)' {
        if "`r(worksheet_`j')'" == "MyNotes" local has_notes 1
    }
    assert `has_notes' == 0
    erase "`f6x'"
}
local rc = _rc
local ++tests
if `rc' local ++fail
else local ++pass
_r1128f_rec "F6: failed run restores the previous report() workbook" `rc'

graph drop _all
display "RESULT: test_review_20261128_f tests=`tests' pass=`pass' fail=`fail' skip=`skip'"
if `fail' display as error "Failed:$R1128F_FAILED"
global R1128F_FAILED
_psdash_qa_cleanup
log close
if `fail' {
    exit 1
}
