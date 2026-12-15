* test_review_20261128_d.do -- psdash review 2026-11-28, slice D (router/detect/producers)
* Author: Timothy P Copeland, Karolinska Institutet
*
* D1  teffects atet target arm follows e(treated)/e(control) for K>2 and non-0/1 K=2
* D2  binary 0/1 positional PS inside psvars() is mapped to level 1 and validated
* D3  ltmle refuses an explicit estimand() that differs from the producer estimand
* D4  a persisted tmle contract plus an active teffects fit is refused as ambiguous
* D5  pweight/iweight (e(wexp)) are carried into auto weights after teffects,
*     logit and mlogit; an fweight is refused on every route
* D6  psvars() without a treatment is not silently discarded under teffects
* D7  binary 0/1 positional PS is range-checked in detect/dryrun
*
* Oracles are hand-derived, never psdash output.
*
* Usage: cd psdash/qa && stata-mp -b do test_review_20261128_d.do
version 16.0
capture log close _all
log using test_review_20261128_d.log, replace nomsg
do "`c(pwd)'/_psdash_bootstrap.do"
local repo_dir = substr("`pkg_dir'", 1, strlen("`pkg_dir'") - strlen("/psdash"))
local tests = 0
local pass = 0
local fail = 0
local skip = 0
global R1128D_FAILED ""

capture program drop _r1128d_rec
program define _r1128d_rec
    args name rc
    if `rc' {
        display as error "FAIL: `name' (rc=`rc')"
        global R1128D_FAILED "$R1128D_FAILED `name'"
    }
    else display as result "PASS: `name'"
end

**# D1a: K=3 teffects atet, e(treated)=1 -> target arm is level 1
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
    estimates store _r1128d_te3
    quietly psdash detect, covariates(x1 x2)
    assert "`r(reference)'" == "1"
    assert "`r(estimand)'" == "att"
    * oracle: K>2 ATT toward arm 1 is w = P(A=1|X) / P(A=a|X)
    quietly predict double tp0 tp1 tp2, ps
    generate double w_or = tp1 / cond(arm == 0, tp0, cond(arm == 1, tp1, tp2))
    quietly summarize w_or
    local or_max = r(max)
    local or_mean = r(mean)
    estimates restore _r1128d_te3
    quietly psdash weights
    local got_max = r(max_wt)
    local got_mean = r(mean_wt)
    display "D1a weight max: oracle `or_max' psdash `got_max'; mean: oracle `or_mean' psdash `got_mean'"
    * relative tolerance: predict, ps (all levels) and predict, ps tlevel() differ at ~1e-8
    assert !missing(`got_max', `or_max') & reldif(`got_max', `or_max') < 1e-6
    assert !missing(`got_mean', `or_mean') & reldif(`got_mean', `or_mean') < 1e-6
}
local rc = _rc
local ++tests
if `rc' local ++fail
else local ++pass
_r1128d_rec D1a_teffects_atet_K3_target_arm_weight_oracle `rc'

**# D1c: a reference() that contradicts the atet fit is refused; explicit estimand() allows it
capture noisily {
    estimates restore _r1128d_te3
    capture psdash detect, covariates(x1 x2) reference(0)
    assert _rc == 198
    estimates restore _r1128d_te3
    quietly psdash detect, covariates(x1 x2) reference(0) estimand(att)
    assert "`r(reference)'" == "0"
    estimates restore _r1128d_te3
    quietly psdash detect, covariates(x1 x2) reference(1)
    assert "`r(reference)'" == "1"
    estimates drop _r1128d_te3
}
local rc = _rc
local ++tests
if `rc' local ++fail
else local ++pass
_r1128d_rec D1c_contradicting_reference_refused `rc'

**# D1b: K=2 levels 1/2 with control(2) -> control arm 2 is the reference
capture noisily {
    keep if arm != 0
    quietly teffects ipw (y) (arm x1 x2), atet control(2)
    assert e(control) == 2 & e(treated) == 1
    quietly psdash detect, covariates(x1 x2)
    assert "`r(reference)'" == "2"
    assert "`r(estimand)'" == "att"
}
local rc = _rc
local ++tests
if `rc' local ++fail
else local ++pass
_r1128d_rec D1b_teffects_atet_K2_control2 `rc'

**# D2: positional P(A=0) with psvars(p0 p1) does not invert weights
capture noisily {
    clear
    set seed 777
    set obs 2000
    generate double x1 = rnormal()
    generate double p1 = invlogit(-0.3 + 0.9*x1)
    generate double p0 = 1 - p1
    generate byte t = runiform() < p1
    quietly psdash weights t p1
    local ref_mean = r(mean_wt)
    capture quietly psdash weights t p0, psvars(p0 p1)
    assert _rc == 198
    * happy path: the level-1 column as the positional PS
    quietly psdash weights t p1, psvars(p0 p1)
    assert !missing(r(mean_wt)) & abs(r(mean_wt) - `ref_mean') < 1e-6
    quietly psdash detect t p1, psvars(p0 p1)
    assert "`r(psvar)'" == "p1"
    * junk columns that do not sum to 1 must not pass validation
    generate double junk1 = 0.9
    generate double junk2 = 0.9
    capture psdash detect t junk1, psvars(junk1 junk2)
    assert _rc != 0
}
local rc = _rc
local ++tests
if `rc' local ++fail
else local ++pass
_r1128d_rec D2_binary_positional_psvars_mapped_validated `rc'

**# D3: ltmle refuses a mismatching explicit estimand()
local tl_ok = fileexists("`repo_dir'/targetlearn/targetlearn.pkg")
if `tl_ok' {
    capture ado uninstall targetlearn
    quietly net install targetlearn, from("`repo_dir'/targetlearn") replace
    capture noisily {
        clear
        set seed 2026072203
        set obs 360
        generate long pid = ceil(_n / 3)
        bysort pid: generate byte period = _n
        generate double bl_x = rnormal() if period == 1
        bysort pid (period): replace bl_x = bl_x[1]
        generate double tv_x = rnormal() + 0.10*period + 0.15*bl_x
        generate byte a_treat = runiform() < 0.5
        generate byte y_out = runiform() < invlogit(-1.2 + 0.35*bl_x + 0.25*tv_x + 0.70*a_treat)
        generate byte y_terminal = y_out if period == 3
        quietly ltmle, id(pid) period(period) outcome(y_terminal) treatment(a_treat) covariates(tv_x) baseline(bl_x) nolog
        assert upper("`e(estimand)'") == "ATE"
        capture psdash combined, estimand(att)
        assert _rc != 0
        capture psdash detect, estimand(att)
        assert _rc != 0
        capture psdash combined, dryrun estimand(att)
        assert _rc != 0
    }
    local rc = _rc
    local ++tests
    if `rc' local ++fail
    else local ++pass
    _r1128d_rec D3_ltmle_estimand_mismatch_refused `rc'

**# D4: a persisted tmle contract plus an active teffects fit is refused as ambiguous (r(198))
    capture noisily {
        clear
        set seed 2026072202
        set obs 600
        generate double x1 = rnormal()
        generate double x2 = rnormal()
        generate byte treat = runiform() < invlogit(-0.25 + 0.45*x1 - 0.20*x2)
        generate byte other = runiform() < invlogit(0.6*x2)
        generate double y = 1 + 1.25*treat + 0.40*x1 + 0.25*x2 + rnormal(0, 0.7)
        quietly tmle x1 x2, outcome(y) treatment(treat) nolog
        quietly teffects ipw (y) (other x1 x2)
        capture psdash detect
        assert _rc == 198
        * explicit variables still resolve the active fit's treatment
        quietly predict double ps_o, ps tlevel(1)
        quietly psdash detect other ps_o
        assert "`r(treatment)'" == "other"
    }
    local rc = _rc
    local ++tests
    if `rc' local ++fail
    else local ++pass
    _r1128d_rec D4_persisted_tmle_plus_active_teffects_refused `rc'

**# D4b: no regression -- the tmle contract alone is still detected
    capture noisily {
        clear
        set seed 2026072202
        set obs 600
        generate double x1 = rnormal()
        generate double x2 = rnormal()
        generate byte treat = runiform() < invlogit(-0.25 + 0.45*x1 - 0.20*x2)
        generate double y = 1 + 1.25*treat + 0.40*x1 + 0.25*x2 + rnormal(0, 0.7)
        quietly tmle x1 x2, outcome(y) treatment(treat) nolog
        quietly psdash detect
        assert "`r(source)'" == "tmle"
        assert "`r(treatment)'" == "treat"
    }
    local rc = _rc
    local ++tests
    if `rc' local ++fail
    else local ++pass
    _r1128d_rec D4b_tmle_contract_alone_still_detected `rc'
    capture ado uninstall targetlearn
}
else {
    display as text "SKIP: targetlearn sibling not available (D3, D4, D4b)"
    local skip = `skip' + 3
}

**# D5: teffects pweight is carried into the auto-detected weight
capture noisily {
    clear
    set seed 99
    set obs 3000
    generate double x1 = rnormal()
    generate double sw = cond(x1 > 0, 5, 1)
    generate byte t = runiform() < invlogit(0.8*x1)
    generate double y = x1 + t + rnormal()
    quietly teffects ipw (y) (t x1) [pw=sw]
    quietly predict double ps_ref, ps tlevel(1)
    generate double w_ref = cond(t == 1, 1/ps_ref, 1/(1 - ps_ref)) * sw
    quietly summarize w_ref
    local ref_max = r(max)
    quietly psdash weights
    assert !missing(r(max_wt)) & abs(r(max_wt) - `ref_max') < 1e-6
    * an fweight is a row count, not a multiplier: refused
    generate int fw = round(sw)
    quietly teffects ipw (y) (t x1) [fw=fw]
    capture psdash weights
    assert _rc == 198
}
local rc = _rc
local ++tests
if `rc' local ++fail
else local ++pass
_r1128d_rec D5_teffects_pweight_carried_fweight_refused `rc'

**# D5b: logit [pw] and mlogit [pw] routes carry the sampling weight
capture noisily {
    clear
    set seed 99
    set obs 3000
    generate double x1 = rnormal()
    generate double sw = cond(x1 > 0, 5, 1)
    generate byte t = runiform() < invlogit(0.8*x1)
    quietly logit t x1 [pw=sw]
    quietly predict double ps, pr
    generate double w_ate = cond(t == 1, 1/ps, 1/(1 - ps)) * sw
    generate double w_att = cond(t == 1, 1, ps/(1 - ps)) * sw
    quietly summarize w_ate
    local or_ate = r(max)
    quietly summarize w_att
    local or_att = r(max)
    quietly psdash weights ps
    assert !missing(r(max_wt)) & abs(r(max_wt) - `or_ate') < 1e-6
    quietly psdash weights ps, estimand(att)
    assert !missing(r(max_wt)) & abs(r(max_wt) - `or_att') < 1e-6
    generate int fw = round(sw)
    * fweight on the logit route: refused like the teffects route (1.9.4)
    quietly logit t x1 [fw=fw]
    capture psdash weights ps
    assert _rc == 198
    * unweighted fit: unchanged plain IPW weight
    quietly logit t x1
    generate double w_plain = cond(t == 1, 1/ps, 1/(1 - ps))
    quietly summarize w_plain
    local or_plain = r(max)
    quietly psdash weights ps
    assert !missing(r(max_wt)) & abs(r(max_wt) - `or_plain') < 1e-6

    clear
    set seed 3
    set obs 3000
    generate double x1 = rnormal()
    generate double sw = cond(x1 > 0, 3, 1)
    generate byte arm = cond(runiform() < .33, 0, cond(runiform() < .5, 1, 2))
    quietly mlogit arm x1 [pw=sw]
    quietly predict double q0 q1 q2, pr
    generate double w_or = cond(arm == 0, 1/q0, cond(arm == 1, 1/q1, 1/q2)) * sw
    quietly summarize w_or
    local or_ml = r(max)
    quietly psdash weights, psvars(q0 q1 q2)
    assert !missing(r(max_wt)) & abs(r(max_wt) - `or_ml') < 1e-6
}
local rc = _rc
local ++tests
if `rc' local ++fail
else local ++pass
_r1128d_rec D5b_logit_mlogit_pweight_carried `rc'

**# D6: psvars() with no treatment under active teffects is not silently dropped
capture noisily {
    clear
    set seed 5
    set obs 800
    generate double x1 = rnormal()
    generate double x2 = rnormal()
    generate byte t = runiform() < invlogit(0.5*x1)
    generate double y = x1 + t + rnormal()
    generate double junk1 = 0.9
    generate double junk2 = 0.9
    quietly teffects ipw (y) (t x1 x2)
    capture psdash detect, psvars(junk1 junk2)
    assert _rc == 198
}
local rc = _rc
local ++tests
if `rc' local ++fail
else local ++pass
_r1128d_rec D6_psvars_without_treatment_not_ignored `rc'

**# D7: binary 0/1 positional PS outside [0,1] is refused by detect and dryrun
capture noisily {
    clear
    set seed 5
    set obs 500
    generate double x1 = rnormal()
    generate byte t = runiform() < 0.5
    capture psdash combined t x1
    assert _rc == 198
    capture psdash detect t x1
    assert _rc == 198
    capture psdash combined t x1, dryrun
    assert _rc == 198
}
local rc = _rc
local ++tests
if `rc' local ++fail
else local ++pass
_r1128d_rec D7_binary_positional_ps_range_checked `rc'

graph drop _all
display "RESULT: test_review_20261128_d tests=`tests' pass=`pass' fail=`fail' skip=`skip'"
if `fail' display as error "Failed:$R1128D_FAILED"
global R1128D_FAILED
_psdash_qa_cleanup
log close
if `fail' {
    exit 1
}
* A skipped producer test leaves D3/D4 unexercised: not green (run_all: 77 = skipped)
if `skip' > 0 {
    exit 77
}
