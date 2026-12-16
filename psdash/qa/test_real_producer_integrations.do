* test_real_producer_integrations.do
* Execute each available producer and verify psdash accepts its genuine contract.

clear all
version 16.0
set more off
set varabbrev off

capture log close _all
log using "test_real_producer_integrations.log", replace nomsg

do "`c(pwd)'/_psdash_bootstrap.do"
discard

local repo_dir = substr("`pkg_dir'", 1, strlen("`pkg_dir'") - strlen("/psdash"))
local tests = 0
global PSDASH_RPI_PASS = 0
global PSDASH_RPI_FAIL = 0
local skip = 0
local failed ""

capture program drop _rpi_record
program define _rpi_record
    args id rc
    if `rc' == 0 {
        display as result "PASS: `id'"
        global PSDASH_RPI_PASS = $PSDASH_RPI_PASS + 1
    }
    else {
        display as error "FAIL: `id' (rc=`rc')"
        global PSDASH_RPI_FAIL = $PSDASH_RPI_FAIL + 1
        c_local failed "`failed' `id'"
    }
end

capture program drop _rpi_foreign_estimates
program define _rpi_foreign_estimates, eclass
    tempname foreign_b
    matrix `foreign_b' = 0
    ereturn post `foreign_b'
    ereturn local cmd "foreign_estimator"
    ereturn local contract_version "999"
end

local ++tests
if fileexists("`repo_dir'/iivw/iivw.pkg") {
    capture noisily {
        quietly net install iivw, from("`repo_dir'/iivw") replace
        clear
        set seed 2026072201
        set obs 320
        generate long id = ceil(_n / 4)
        bysort id: generate byte visit = _n
        generate double days = (visit - 1) * 90 + runiform() * 20
        replace days = 0 if visit == 1
        generate double edss_bl = 2 + 3 * runiform()
        bysort id: replace edss_bl = edss_bl[1]
        generate double age = 35 + 15 * runiform()
        bysort id: replace age = age[1]
        generate byte sex = runiform() > 0.5
        bysort id: replace sex = sex[1]
        generate byte treated = runiform() < invlogit(-0.8 + 0.5 * edss_bl)
        bysort id: replace treated = treated[1]
        generate double edss = edss_bl + 0.012 * days - 0.7 * treated + rnormal(0, 0.45)
        generate byte relapse = runiform() < invlogit(-2 + 0.4 * edss)
        quietly iivw_weight, endatlastvisit id(id) time(days) treat(treated) ///
            treat_cov(edss_bl age sex) visit_cov(edss relapse) ///
            wtype(fiptiw) nolog
        quietly psdash overlap, nograph
        assert "`r(source)'" == "iivw"
        assert "`: char _dta[_iivw_contract_version]'" == "3"
    }
    _rpi_record real_iivw_contract `=_rc'
}
else {
    local ++skip
    display as text "SKIP: iivw producer directory unavailable"
}

local ++tests
if fileexists("`repo_dir'/msm/msm.pkg") & fileexists("`repo_dir'/msm/msm_example.dta") {
    capture noisily {
        quietly net install msm, from("`repo_dir'/msm") replace
        use "`repo_dir'/msm/msm_example.dta", clear
        quietly msm_prepare, id(id) period(period) treatment(treatment) ///
            outcome(outcome) covariates(biomarker comorbidity age sex)
        quietly msm_weight, treat_d_cov(biomarker comorbidity age sex) ///
            treat_n_cov(age sex) nolog
        quietly psdash detect
        assert "`r(source)'" == "msm"
        assert "`: char _dta[_msm_contract_version]'" == "1.1"
    }
    _rpi_record real_msm_contract `=_rc'
}
else {
    local ++skip
    display as text "SKIP: msm producer fixture unavailable"
}

local ++tests
if fileexists("`repo_dir'/tte/tte.pkg") {
    capture noisily {
        quietly net install tte, from("`repo_dir'/tte") replace
        clear
        set seed 2026072204
        set obs 900
        generate long patid = ceil(_n / 3)
        bysort patid: generate byte period = _n - 1
        generate double age = 35 + 20 * runiform() if period == 0
        bysort patid (period): replace age = age[1]
        generate byte sex = runiform() > 0.5 if period == 0
        bysort patid (period): replace sex = sex[1]
        generate byte comorbidity = runiform() < 0.30 if period == 0
        bysort patid (period): replace comorbidity = comorbidity[1]
        generate double biomarker = rnormal(0.20 * period + 0.35 * comorbidity, 1)
        generate byte treatment = runiform() < ///
            invlogit(-0.35 + 0.25 * sex + 0.20 * comorbidity + ///
            0.15 * biomarker + 0.10 * period)
        generate byte eligible = period == 0
        generate byte outcome = period == 2 & runiform() < ///
            invlogit(-2.2 + 0.45 * treatment + 0.25 * comorbidity)
        quietly tte_prepare, id(patid) period(period) treatment(treatment) ///
            outcome(outcome) eligible(eligible) ///
            covariates(age sex comorbidity biomarker) ///
            estimand(PP)
        quietly tte_expand, maxfollowup(2) grace(1)
        quietly tte_weight, switch_d_cov(age sex comorbidity biomarker) ///
            switch_n_cov(age sex) save_ps ///
            truncate(1 99) nolog
        quietly psdash detect
        assert "`r(source)'" == "tte"
        assert "`: char _dta[_tte_contract_version]'" == "1.0"
    }
    _rpi_record real_tte_contract `=_rc'
}
else {
    local ++skip
    display as text "SKIP: tte development producer unavailable"
}

* Absorbing treatment: once treated, always treated. tte scores those later
* rows exactly 1 without a model (constant-action rule), and under a PP grace
* period it leaves the rows before the deadline without a score. Neither is a
* failure of positivity or an incomplete row. psdash 1.9.5 counted both and
* returned FAIL. The expected counts come from the source panel's treatment
* history, not from tte's marker.
foreach design in PP0 PP1 AT0 {
    local ++tests
    if fileexists("`repo_dir'/tte/tte.pkg") {
        capture noisily {
            quietly net install tte, from("`repo_dir'/tte") replace
            local grace = real(substr("`design'", 3, 1))
            clear
            set seed 4242
            set obs 3000
            generate long patid = ceil(_n / 4)
            bysort patid: generate byte period = _n - 1
            generate double age = 35 + 20 * runiform() if period == 0
            bysort patid (period): replace age = age[1]
            generate byte treatment = runiform() < .30
            bysort patid (period): replace treatment = ///
                max(treatment, treatment[_n-1]) if _n > 1
            bysort patid (period): generate byte eligible = ///
                period == 0 | treatment[_n-1] == 0
            generate byte outcome = period == 3 & runiform() < .15
            preserve
            bysort patid (period): generate byte src_prev = treatment[_n-1]
            keep patid period src_prev
            tempfile history
            quietly save "`history'"
            restore
            quietly tte_prepare, id(patid) period(period) treatment(treatment) ///
                outcome(outcome) eligible(eligible) covariates(age) ///
                estimand(`=substr("`design'", 1, 2)')
            local graceopt = cond(`grace', "grace(`grace')", "")
            quietly tte_expand, maxfollowup(2) `graceopt'
            quietly tte_weight, switch_d_cov(age) save_ps nolog
            * count before and after merging in a scratch copy: the contract
            * signature covers the data in memory
            preserve
            quietly merge m:1 patid period using "`history'", keep(match) nogenerate
            quietly count
            local n_all = r(N)
            quietly count if _tte_followup < `grace'
            local n_outside = r(N)
            quietly count if _tte_followup >= `grace' & _tte_followup > 0 & src_prev == 1
            local n_constant = r(N)
            quietly count if _tte_followup >= `grace' & period == 2 & ///
                !(_tte_followup > 0 & src_prev == 1)
            local n_scored2 = r(N)
            quietly summarize _tte_weight if _tte_followup >= `grace'
            local wmean = r(mean)
            restore
            assert `n_constant' > 0 & (`n_outside' > 0) == (`grace' > 0)
            quietly psdash combined
            assert "`r(verdict)'" == "PASS" & r(n_warnings) == 0
            assert r(n_constant_action) == `n_constant'
            assert r(n_outside_risk) == `n_outside'
            assert r(N) == `n_all' - `n_outside'
            assert r(n_excluded) == 0 & r(n_missing_ps) == 0
            assert r(n_ps_boundary) == 0 & r(n_single_arm_periods) == 0
            assert !missing(r(mean_wt), `wmean')
            assert reldif(r(mean_wt), `wmean') < 1e-12
            assert "`r(psexact)'" == "_tte_psexact"
            matrix O = r(overlap_by_period)
            assert O[rownumb(O, "p2"), 1] == `n_scored2'
            assert O[rownumb(O, "p2"), 11] < 1
            quietly psdash detect
            assert "`r(psexact)'" == "_tte_psexact"
            * a marker the weight signature does not cover is refused
            generate byte mymark = _tte_psexact
            char _dta[_tte_psexact_var] "mymark"
            capture noisily psdash combined
            assert _rc == 459
        }
        _rpi_record real_tte_absorbing_`design' `=_rc'
    }
    else {
        local ++skip
        display as text "SKIP: tte development producer unavailable"
    }
}

* Factor terms in the tmle treatment model are assessed level by level.
* Treatment favours the middle category, so the mean of the codes balances
* while the indicators do not (psdash 1.9.5 reported the codes: Adequate).
local ++tests
if fileexists("`repo_dir'/targetlearn/targetlearn.pkg") {
    capture noisily {
        quietly net install targetlearn, from("`repo_dir'/targetlearn") replace
        clear
        set seed 7
        set obs 3000
        generate byte cat = 1 + mod(_n, 3)
        generate double z = rnormal()
        generate byte treat = runiform() < cond(cat == 2, .75, .35)
        generate double y = 1 + treat + (cat == 2) + rnormal()
        quietly tmle i.cat c.z##c.z, outcome(y) treatment(treat) nolog
        generate byte is2 = cat == 2
        quietly summarize is2 if treat
        local p1 = r(mean)
        quietly summarize is2 if !treat
        local p0 = r(mean)
        local hand = (`p1' - `p0') / sqrt((`p1'*(1-`p1') + `p0'*(1-`p0')) / 2)
        drop is2
        foreach state in active persisted {
            if "`state'" == "persisted" _rpi_foreign_estimates
            quietly psdash balance, nowvar nograph
            assert "`r(source)'" == "tmle"
            assert "`r(varlist)'" == "2.cat 3.cat z c.z#c.z"
            assert r(n_imbalanced) == 2
            matrix S = r(smd)
            assert !missing(`hand', S[1,1])
            assert reldif(S[1,1], `hand') < 1e-8
        }
    }
    _rpi_record real_tmle_factor_terms `=_rc'
}
else {
    local ++skip
    display as text "SKIP: tmle development producer unavailable"
}

local ++tests
if fileexists("`repo_dir'/targetlearn/targetlearn.pkg") {
    capture noisily {
        quietly net install targetlearn, from("`repo_dir'/targetlearn") replace
        clear
        set seed 2026072202
        set obs 300
        generate double x1 = rnormal()
        generate double x2 = rnormal()
        generate double ps_true = invlogit(-0.25 + 0.45*x1 - 0.20*x2)
        generate byte treat = runiform() < ps_true
        generate double y = 1 + 1.25*treat + 0.40*x1 + 0.25*x2 + rnormal(0, 0.7)
        quietly tmle x1 x2, outcome(y) treatment(treat) nolog
        quietly psdash overlap, nograph
        assert "`r(source)'" == "tmle"
        _rpi_foreign_estimates
        quietly psdash overlap, nograph
        assert "`r(source)'" == "tmle"
        assert "`: char _dta[_tmle_contract_version]'" == "1.0"
        tempfile tmle_saved
        save "`tmle_saved'", replace
        ereturn clear
        use "`tmle_saved'", clear
        foreach helper in _tmle_get_context _tmle_check_estimated _tmle_lib {
            capture program drop `helper'
        }
        quietly psdash overlap, nograph
        assert "`r(source)'" == "tmle"
    }
    _rpi_record real_tmle_contract `=_rc'
}
else {
    local ++skip
    display as text "SKIP: tmle development producer unavailable"
}

local ++tests
if fileexists("`repo_dir'/targetlearn/targetlearn.pkg") {
    capture noisily {
        quietly net install targetlearn, from("`repo_dir'/targetlearn") replace
        clear
        set seed 2026072203
        set obs 360
        generate long pid = ceil(_n / 3)
        bysort pid: generate byte period = _n
        generate double bl_x = rnormal() if period == 1
        bysort pid (period): replace bl_x = bl_x[1]
        generate double tv_x = rnormal() + 0.10*period + 0.15*bl_x
        * Balanced assignment keeps this contract test focused on producer
        * persistence/provenance rather than intentionally triggering a weight warning.
        generate byte a_treat = runiform() < 0.5
        generate byte y_out = runiform() < ///
            invlogit(-1.2 + 0.35*bl_x + 0.25*tv_x + 0.70*a_treat)
        generate byte y_terminal = y_out if period == 3
        quietly ltmle, id(pid) period(period) outcome(y_terminal) ///
            treatment(a_treat) covariates(tv_x) baseline(bl_x) nolog
        quietly psdash detect
        assert "`r(source)'" == "ltmle"

        * Longitudinal producer contracts may run combined diagnostics, but
        * cannot honor cross-sectional graph/report or threshold controls.
        quietly psdash combined
        assert "`r(source)'" == "ltmle"
        local forbidden_report "`c(tmpdir)'/psdash_ltmle_forbidden.xlsx"
        local forbidden_graph "`c(tmpdir)'/psdash_ltmle_forbidden.pdf"
        capture erase "`forbidden_report'"
        capture erase "`forbidden_graph'"
        capture noisily psdash combined, report("`forbidden_report'")
        assert _rc == 198
        capture noisily psdash combined, saving("`forbidden_graph'")
        assert _rc == 198
        capture noisily psdash combined, scheme(s2color)
        assert _rc == 198
        capture noisily psdash combined, nooverlap
        assert _rc == 198
        capture noisily psdash combined, nobalance
        assert _rc == 198
        capture noisily psdash combined, noweights
        assert _rc == 198
        capture noisily psdash combined, nosupport
        assert _rc == 198
        capture noisily psdash combined, threshold(.2)
        assert _rc == 198
        capture noisily psdash combined, overlapmax(20)
        assert _rc == 198
        capture noisily psdash combined, essmin(60)
        assert _rc == 198
        capture noisily psdash combined, imbalmax(1)
        assert _rc == 198
        capture noisily psdash combined, gpsfloor(.02)
        assert _rc == 198
        quietly psdash combined, dryrun
        assert "`r(source)'" == "ltmle"
        quietly psdash combined, title("LTMLE diagnostic contract")
        assert "`r(source)'" == "ltmle"
        capture graph drop _all
        capture erase "`forbidden_report'"
        capture erase "`forbidden_graph'"

        * ltmle_surv is a valid active LTMLE contract too.  Its e(cmd) differs
        * from ltmle, so this exercises psdash's producer gate rather than the
        * ordinary ltmle path above.
        quietly ltmle_surv, id(pid) period(period) event(y_out) ///
            treatment(a_treat) covariates(tv_x) baseline(bl_x) nolog
        assert "`e(cmd)'" == "ltmle_surv"
        quietly psdash detect
        assert "`r(source)'" == "ltmle"
        _rpi_foreign_estimates
        quietly psdash detect
        assert "`r(source)'" == "ltmle"
        assert "`: char _dta[_ltmle_contract_version]'" == "1.0"
        tempfile ltmle_saved
        save "`ltmle_saved'", replace
        ereturn clear
        use "`ltmle_saved'", clear
        foreach helper in _ltmle_get_context _ltmle_check_estimated _ltmle_lib {
            capture program drop `helper'
        }
        quietly psdash detect
        assert "`r(source)'" == "ltmle"
    }
    _rpi_record real_ltmle_contract `=_rc'
}
else {
    local ++skip
    display as text "SKIP: ltmle development producer unavailable"
}

display as text _n "RESULT: test_real_producer_integrations tests=`tests' pass=$PSDASH_RPI_PASS fail=$PSDASH_RPI_FAIL skip=`skip'"
if $PSDASH_RPI_FAIL > 0 {
    display as error "Failed tests:`failed'"
    _psdash_qa_cleanup
    macro drop PSDASH_RPI_PASS PSDASH_RPI_FAIL
    capture log close _all
    exit 9
}

_psdash_qa_cleanup
macro drop PSDASH_RPI_PASS PSDASH_RPI_FAIL
capture log close _all
if `skip' > 0 exit 77
