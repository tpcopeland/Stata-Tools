*! outtab Version 1.2.6  2026/12/27
*! Binary outcomes by a binary exposure: events/N (%) per group and one ratio per model
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: rclass

/*
SYNTAX
    outtab outcomes [if] [in], EXPosure(varname) [MODels(spec \ spec ...)
        MODELLabels(lab \ lab ...) ESTimator(cmd[, options]) EFORM
        MINEvents(#) MINText(str) SMALLcells(#) NOSMALLcells PANels(varlist)
        OBSprefix(str) GROUPLabels(exposed \ comparator) RATIOLabel(str)
        Format(%fmt) SEP(str) NONCONVtext(str) FAILtext(str)
        frame(name[, replace]) and puttab output options]

One row per outcome (and per panel when panels() names sample indicators).
Each model is fitted with the estimator the user names (default
poisson, irr vce(robust): modified Poisson, Chen et al. 2018); the ratio is read from
r(table) for the exposure and formatted by tabcell, so a failed, non-converged
or non-estimable fit prints text, never ". (., .)". Rows are written by
puttab.
*/

capture program drop outtab
program define outtab, rclass
    version 17.0
    * outtab posts r() only once the table is complete; any refusal or
    * failure before that leaves the caller's r() as it was.
    tempname _caller_r
    _return hold `_caller_r'
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    tempname _stage _res _hold
    local _stage_made 0
    local _held 0
    capture noisily {
        * Auto-load shared helper programs (_tabtools_smallcells_opt)
        capture _tabtools_helpers_ready
        if !_rc capture mata: assert(findexternal("_tt_sep_parse()") != NULL)
        if !_rc capture mata: assert(_tt_bundle_build() == "1.2.6")
        if _rc {
            capture findfile _tabtools_common.ado
            if _rc == 0 {
                run "`r(fn)'"
                capture _tabtools_helpers_ready
                if !_rc capture mata: assert(_tt_bundle_build() == "1.2.6")
                if _rc {
                    display as error "_tabtools_common.ado failed to load fully; reinstall tabtools"
                    exit 111
                }
            }
            else {
                display as error "_tabtools_common.ado not found; reinstall tabtools"
                exit 111
            }
        }

        syntax varlist(numeric min=1) [if] [in] , EXPosure(varname numeric) ///
            [MODels(string asis) MODELLabels(string asis) ESTimator(string asis) EFORM ///
            MINEvents(integer 0) MINText(string asis) SMALLcells(string) NOSMALLcells ///
            PANels(varlist numeric) OBSprefix(name) GROUPLabels(string asis) ///
            RATIOLabel(string) Format(string) SEP(string) ///
            NONCONVtext(string asis) FAILtext(string asis) DROPtext(string asis) FRAme(string) ///
            XLSX(string) EXCEL(string) SHeet(string) TItle(string) FOOTnote(string) ///
            CSV(string) MARKdown(string) MDAPPend LATEX(string) TEXAPPend texdocument texopts(string asis) BORDERstyle(string) HEADERShade ///
            FONT(string) FONTSIZE(string)]

        **# Options
        _tabtools_validate_outputs "xlsx()" `"`macval(xlsx)'"' `"`macval(excel)'"' ///
            `"`macval(csv)'"' `"`macval(markdown)'"' `"`macval(latex)'"'

        * excel() is a synonym for xlsx(); two different workbooks are two
        * destinations, so the pair is refused rather than one silently dropped.
        if `"`macval(xlsx)'"' != "" & `"`macval(excel)'"' != "" & `"`macval(xlsx)'"' != `"`macval(excel)'"' {
            noisily display as error "xlsx() and excel() are synonyms; specify one"
            exit 198
        }
        if `"`macval(excel)'"' != "" & `"`macval(xlsx)'"' == "" local xlsx : copy local excel
        * fontsize(): checked here, before any work; puttab range-checks it
        * again when it is forwarded. An integer -1 default read a typed
        * fontsize(-1) as "not given" at rc 0.
        if `"`fontsize'"' != "" {
            local fontsize = strtrim(`"`fontsize'"')
            capture confirm integer number `fontsize'
            if _rc {
                display as error "option fontsize() incorrectly specified"
                exit 198
            }
            if `fontsize' < 1 | `fontsize' > 72 {
                display as error "fontsize() must be between 1 and 72"
                exit 198
            }
            local fontsize = `fontsize'
        }
        * smallcells(): a typed value is never the "not given" sentinel. With
        * an integer -1 default, smallcells(-1) took the session default at
        * rc 0; an empty smallcells() reads as absent and is refused.
        if `"`smallcells'"' == "" {
            _tabtools_smallcells_opt __empty `macval(0)'
            local smallcells -1
        }
        else {
            local smallcells = strtrim(`"`smallcells'"')
            capture confirm integer number `smallcells'
            if _rc | real(`"`smallcells'"') < 0 {
                display as error "smallcells() must be a nonnegative integer"
                exit 198
            }
            local smallcells = `smallcells'
        }
        if `minevents' < 0 {
            display as error "minevents() must be a nonnegative integer"
            exit 198
        }
        if `smallcells' != -1 & "`nosmallcells'" != "" {
            display as error "smallcells() and nosmallcells may not be combined"
            exit 198
        }
        if `smallcells' == -1 & "`nosmallcells'" == "" & `"$TABTOOLS_set_smallcells"' != "" {
            capture confirm integer number $TABTOOLS_set_smallcells
            if _rc | real(`"$TABTOOLS_set_smallcells"') < 0 {
                display as error `"session smallcells default "$TABTOOLS_set_smallcells" is not a nonnegative integer"'
                exit 198
            }
            local smallcells = $TABTOOLS_set_smallcells
            display as text "(tabtools: using session smallcells `smallcells')"
        }
        if `smallcells' == -1 local smallcells 0
        if `smallcells' < 0 {
            display as error "smallcells() must be a nonnegative integer"
            exit 198
        }
        * A threshold of 2 prints <2, which names the count 1, and 1 masks
        * nothing: as in the other commands, it is 3 or more (0 = none).
        if inlist(`smallcells', 1, 2) {
            display as error "smallcells() must be 3 or more (0 = none): smallcells(2) prints <2, which identifies a count of 1"
            exit 198
        }
        * frame(): checked here, before any fit or file; only the rename is
        * left for the end. Checked after the files were written, a bad
        * name or an occupied frame refused only once the exports were on
        * disk, and frame(<current>, replace) failed on frame drop (r(119)).
        local _fname ""
        if `"`frame'"' != "" {
            gettoken _fname _fopt : frame, parse(",")
            local _fname = strtrim("`_fname'")
            local _fopt = strtrim(subinstr("`_fopt'", ",", "", 1))
            capture confirm name `_fname'
            if _rc | !inlist("`_fopt'", "", "replace") {
                display as error "frame() must be name[, replace]"
                exit 198
            }
            capture confirm frame `_fname'
            if !_rc & "`_fopt'" != "replace" {
                display as error "frame `_fname' already exists; specify frame(`_fname', replace)"
                exit 110
            }
            if !_rc & "`_fname'" == "`c(frame)'" {
                display as error "frame(): cannot replace the current frame (`_fname')"
                exit 198
            }
            if !_rc & "`_fname'" == "default" {
                display as error "frame(): output frames cannot replace the default frame"
                exit 198
            }
        }
        if `"`format'"' == "" local format "%4.2f"
        * sep() is data (help tabtools##sep): read and written in Mata only,
        * never re-expanded; _sep_opt hands it to tabcell unchanged
        mata: st_local("sep", st_local("sep") == "" ? ", " : st_local("sep"))
        mata: st_local("_sep_opt", "sep(" + (strpos(st_local("sep"), char(34)) ? char(96) + char(34) + st_local("sep") + char(34) + char(39) : char(34) + st_local("sep") + char(34)) + ")")
        * a decimal-comma format() with a comma in sep(): a warning, as before
        * printed (regtab and effecttab refuse it)
        mata: st_local("_sep_comma", strofreal(strpos(st_local("sep"), ",") > 0))
        if `_sep_comma' & ustrregexm(`"`format'"', "^%-?0?[0-9]*,") {
            display as text "(outtab: format(`format') writes a decimal comma and the interval separator holds a comma: the two limits are hard to tell apart (help tabtools##sep))"
        }
        if `"`ratiolabel'"' == "" local ratiolabel "RR"
        capture confirm numeric format `format'
        if _rc | regexm(`"`format'"', "^%-?t") {
            display as error `"format(): "`format'" is not a numeric display format"'
            exit 198
        }
        foreach _t in mintext nonconvtext failtext droptext {
            local _has_`_t' = (`"`macval(`_t')'"' != "")
            if `_has_`_t'' {
                gettoken _a _b : `_t', qed(_q)
                if `_q' & strtrim(`"`macval(_b)'"') == "" {
                    local `_t' : copy local _a
                }
            }
        }
        if !`_has_mintext' local mintext "–"
        if !`_has_nonconvtext' local nonconvtext "did not converge"
        if !`_has_failtext' local failtext "failed, r(#)"
        if !`_has_droptext' local droptext "not estimable (sample reduced)"

        **# Estimator: command and options
        if `"`estimator'"' == "" local estimator "poisson, irr vce(robust)"
        gettoken _ecmd _eopt : estimator, parse(",")
        local _ecmd = strtrim(`"`_ecmd'"')
        local _eopt = strtrim(subinstr(`"`_eopt'"', ",", "", 1))
        capture which `_ecmd'
        if _rc | `"`_ecmd'"' == "" {
            display as error `"estimator(): "`_ecmd'" is not a command"'
            exit 199
        }
        * the interval level is the one the fits used: read back from each
        * fitted r(table) (crit, df) below. Without a fitted table, Stata's
        * own parse of the estimator's level() option (Level(cilevel), the
        * c(level) default); option text that does not parse leaves it
        * unknown, and outtab refuses rather than print a guessed level.
        local _lvl_fit = .
        local _lvl_opt = .
        capture _outtab_optlevel `_eopt'
        if !_rc local _lvl_opt = r(level)

        **# Model specifications (\ separated; "" is the crude model)
        local _K 0
        if `"`models'"' == "" local models `""""'
        local _rest `"`models'"'
        while `"`macval(_rest)'"' != "" {
            gettoken _m _rest : _rest, parse("\") qed(_mq)
            if `"`macval(_m)'"' == "\" & !`_mq' continue
            local ++_K
            local _spec`_K' = strtrim(`"`_m'"')
            if `"`_spec`_K''"' != "" {
                capture fvunab _tmp : `_spec`_K''
                if _rc {
                    display as error `"models(): "`_spec`_K''" is not a list of covariates"'
                    exit 111
                }
            }
        }
        if `_K' == 0 {
            display as error "models() is empty"
            exit 198
        }
        local _nl 0
        if `"`macval(modellabels)'"' != "" {
            local _rest : copy local modellabels
            while `"`macval(_rest)'"' != "" {
                gettoken _m _rest : _rest, parse("\") qed(_mq)
                if `"`macval(_m)'"' == "\" & !`_mq' continue
                local ++_nl
                local _mlab`_nl' = strtrim(`"`macval(_m)'"')
            }
            if `_nl' != `_K' {
                display as error "modellabels() needs `_K' labels separated by \"
                exit 198
            }
        }
        else {
            forvalues _k = 1/`_K' {
                local _mlab`_k' = cond(`_K' == 1 & `"`_spec1'"' == "", "Crude", "Model `_k'")
            }
        }

        **# Group labels: exposed (1) first, then comparator (0)
        if `"`macval(grouplabels)'"' != "" {
            local _rest : copy local grouplabels
            local _ng 0
            while `"`macval(_rest)'"' != "" {
                gettoken _m _rest : _rest, parse("\") qed(_mq)
                if `"`macval(_m)'"' == "\" & !`_mq' continue
                local ++_ng
                local _glab`_ng' = strtrim(`"`macval(_m)'"')
            }
            if `_ng' != 2 {
                display as error "grouplabels() needs two labels: exposed \ comparator"
                exit 198
            }
        }
        else {
            local _vl : value label `exposure'
            forvalues _g = 1/2 {
                local _code = 2 - `_g'
                * extended function, not cond(): an inline label lookup is
                * rescanned, so "$name" in a value label was expanded away
                if "`_vl'" != "" local _glab`_g' : label (`exposure') `_code'
                else local _glab`_g' "`exposure' = `_code'"
            }
        }

        **# Sample checks
        marksample touse, novarlist
        markout `touse' `exposure'
        quietly count if `touse'
        if r(N) == 0 {
            display as error "no observations"
            exit 2000
        }
        quietly count if `touse' & !inlist(`exposure', 0, 1)
        if r(N) {
            display as error "exposure() must be coded 0/1; `r(N)' observation(s) are not"
            exit 459
        }
        * Both groups must exist: with one value the table would print the
        * absent group as 0/0 under a label invented from its code.
        forvalues _code = 0/1 {
            quietly count if `touse' & `exposure' == `_code'
            if r(N) == 0 {
                display as error "exposure() is never `_code' in the sample; outtab compares exposure = 1 with exposure = 0"
                exit 2000
            }
        }
        foreach _y of local varlist {
            quietly count if `touse' & !missing(`_y') & !inlist(`_y', 0, 1)
            if r(N) {
                display as error "outcome `_y' must be coded 0/1; `r(N)' observation(s) are not"
                exit 459
            }
            if "`obsprefix'" != "" {
                capture confirm numeric variable `obsprefix'`_y', exact
                if _rc {
                    display as error "obsprefix(): variable `obsprefix'`_y' not found"
                    exit 111
                }
            }
        }
        local _npan 1
        if "`panels'" != "" {
            local _npan : word count `panels'
            foreach _p of local panels {
                quietly count if `touse' & !missing(`_p') & !inlist(`_p', 0, 1)
                if r(N) {
                    display as error "panel indicator `_p' must be coded 0/1"
                    exit 459
                }
            }
        }
        local _ny : word count `varlist'

        **# Fit and format, one row per panel x outcome
        local _ncol = 2 + `_K'
        frame create `_stage' strL rowlabel
        local _stage_made 1
        forvalues _c = 1/`_ncol' {
            frame `_stage': quietly gen strL c`_c' = ""
        }
        local _row 0
        local _head_rows ""
        local _nres = `_npan' * `_ny'
        matrix `_res' = J(`_nres', 4 + 4 * `_K', .)
        * per fit: table row, model, e(N), complete-case N, e(N_clust),
        * e(df_m), e(converged), code
        tempname _fits
        matrix `_fits' = J(`_nres' * `_K', 8, .)
        tempvar _cc
        local _ri 0
        tempvar _s
        quietly gen byte `_s' = 0
        _estimates hold `_hold', nullok
        local _held 1
        forvalues _pi = 1/`_npan' {
            local _pv ""
            if "`panels'" != "" {
                local _pv : word `_pi' of `panels'
                local _plab : variable label `_pv'
                if `"`macval(_plab)'"' == "" local _plab "`_pv'"
                local ++_row
                frame `_stage': quietly set obs `_row'
                frame `_stage': mata: st_sstore(`_row', "rowlabel", st_local("_plab"))
                local _head_rows "`_head_rows' `_row'"
            }
            foreach _y of local varlist {
                local ++_ri
                quietly replace `_s' = `touse' & !missing(`_y')
                if "`_pv'" != "" quietly replace `_s' = `_s' & `_pv' == 1
                if "`obsprefix'" != "" quietly replace `_s' = `_s' & `obsprefix'`_y' == 1
                quietly count if `_s' & `exposure' == 1
                local n1 = r(N)
                quietly count if `_s' & `exposure' == 1 & `_y' == 1
                local e1 = r(N)
                quietly count if `_s' & `exposure' == 0
                local n0 = r(N)
                quietly count if `_s' & `exposure' == 0 & `_y' == 1
                local e0 = r(N)
                matrix `_res'[`_ri', 1] = (`n1', `e1', `n0', `e0')
                local _ylab : variable label `_y'
                if `"`macval(_ylab)'"' == "" local _ylab "`_y'"
                * macval(): a plain `_ylab' re-expands "$name" in the label
                if "`panels'" != "" {
                    local _ylab `"   `macval(_ylab)'"'
                }
                local ++_row
                frame `_stage': quietly set obs `_row'
                frame `_stage': mata: st_sstore(`_row', "rowlabel", st_local("_ylab"))
                quietly tabcell enp, e(`e1') n(`n1') mincell(`smallcells')
                local _t1 `"`r(cell)'"'
                quietly tabcell enp, e(`e0') n(`n0') mincell(`smallcells')
                local _t0 `"`r(cell)'"'
                frame `_stage': mata: st_sstore(`_row', "c1", st_local("_t1"))
                frame `_stage': mata: st_sstore(`_row', "c2", st_local("_t0"))
                local _masked = `smallcells' > 0 & ((`e1' >= 1 & `e1' < `smallcells') | ///
                    (`e0' >= 1 & `e0' < `smallcells') | (`n1' >= 1 & `n1' < `smallcells') | ///
                    (`n0' >= 1 & `n0' < `smallcells'))
                forvalues _k = 1/`_K' {
                    local _col = 2 + `_k'
                    local _cellk ""
                    local _fe1 1
                    local _fe0 1
                    local _has_rt 1
                    if `e1' < `minevents' {
                        local _cellk : copy local mintext
                        local _frc = -1
                    }
                    else {
                        * the model's complete-case sample: the analysis rows with
                        * every covariate of this model observed, i.e. what the
                        * estimator receives before its own drops
                        capture drop `_cc'
                        quietly gen byte `_cc' = `_s'
                        * the operator-expanded terms (L.x, D.x, i.g), not the
                        * underlying names: L.x is missing where x is not
                        if `"`_spec`_k''"' != "" {
                            _outtab_ccmark `_cc' `_spec`_k''
                        }
                        * Also markout estimator-option variables (vce(cluster id),
                        * cluster(id), offset(v), exposure(v), group(v)) so
                        * missingness in those options is not misreported as
                        * model-induced sample reduction (droptext).
                        if `"`_eopt'"' != "" {
                            local _eo_vars ""
                            foreach _pat in "vce[ ]*\([ ]*cl[a-z]*[ ]+([A-Za-z_][A-Za-z0-9_]*)[ ]*\)" ///
                                "cl[a-z]*[ ]*\([ ]*([A-Za-z_][A-Za-z0-9_]*)[ ]*\)" ///
                                "off[a-z]*[ ]*\([ ]*([A-Za-z_][A-Za-z0-9_]*)[ ]*\)" ///
                                "exp[a-z]*[ ]*\([ ]*([A-Za-z_][A-Za-z0-9_]*)[ ]*\)" ///
                                "gr[a-z]*[ ]*\([ ]*([A-Za-z_][A-Za-z0-9_]*)[ ]*\)" {
                                if ustrregexm(`"`_eopt'"', "(?i)`_pat'") {
                                    local _ev = ustrregexs(1)
                                    capture confirm variable `_ev', exact
                                    if !_rc local _eo_vars "`_eo_vars' `_ev'"
                                }
                            }
                            if "`_eo_vars'" != "" markout `_cc' `_eo_vars', strok
                        }
                        quietly count if `_cc'
                        local _ncc = r(N)
                        local _fi = (`_ri' - 1) * `_K' + `_k'
                        matrix `_fits'[`_fi', 4] = `_ncc'
                        capture quietly `_ecmd' `_y' `exposure' `_spec`_k'' if `_s', `_eopt'
                        local _frc = _rc
                        if (`_frc' == 0) & !missing(e(converged)) & e(converged) != 1 local _frc = 430
                        if (`_frc' == 0) | `_frc' == 430 {
                            matrix `_fits'[`_fi', 3] = e(N)
                            matrix `_fits'[`_fi', 5] = (e(N_clust), e(df_m), e(converged))
                        }
                        * the estimator dropped complete-case rows (perfect
                        * prediction and the like): its ratio describes a
                        * sample other than the one the model was given
                        if (`_frc' == 0) & e(N) < `_ncc' local _frc = -2
                        if `_frc' == 430 local _cellk : copy local nonconvtext
                        else if `_frc' == -2 local _cellk : copy local droptext
                        else if `_frc' {
                            local _cellk = subinstr(`"`macval(failtext)'"', "#", "`_frc'", .)
                        }
                        else {
                            * r(table) is copied before any r-class call below
                            tempname _rt
                            capture matrix `_rt' = r(table)
                            local _has_rt = !_rc
                            * the level behind this fit's limits: crit (and df,
                            * for a t interval) in its r(table) column
                            if `_has_rt' {
                                local _jl = colnumb(`_rt', "`exposure'")
                                local _rcr = rownumb(`_rt', "crit")
                                local _rdf = rownumb(`_rt', "df")
                                if !missing(`_jl') & !missing(`_rcr') {
                                    * stata-dev-ignore: omitted-coef-display — crit and df only give the interval level for the heading, never displayed or exported; an omitted exposure column is named o.<exposure>, so colnumb() misses it and no level is read
                                    local _crit = el(`_rt', `_rcr', `_jl')
                                    local _df = cond(missing(`_rdf'), ., el(`_rt', `_rdf', `_jl'))
                                    if !missing(`_crit') {
                                        local _lv = cond(missing(`_df'), 200 * normal(`_crit'), 200 * t(`_df', `_crit')) - 100
                                        local _lvr = round(`_lv', .01)
                                        if abs(`_lv' - `_lvr') > 1e-6 | `_lvr' < 10 | `_lvr' > 99.99 {
                                            display as error "outtab: the `_y' fit's interval (r(table) crit `_crit') is not a confidence level outtab can label"
                                            exit 498
                                        }
                                        if !missing(`_lvl_fit') & `_lvr' != `_lvl_fit' {
                                            display as error "outtab: the fits report different confidence levels (`_lvl_fit'%, `_lvr'%)"
                                            exit 498
                                        }
                                        local _lvl_fit = `_lvr'
                                    }
                                }
                            }
                            * eform on top of a ratio the estimator already
                            * reports (irr, or, eform) would exponentiate twice
                            if "`eform'" != "" & `_has_rt' {
                                local _jx = colnumb(`_rt', "`exposure'")
                                * stata-dev-ignore: omitted-coef-display — _bx is only compared with r(table) to refuse a doubled eform, never displayed or exported; an omitted exposure prints not estimable (459) through the tabcell est matrix() branch below
                                capture local _bx = _b[`exposure']
                                if !_rc & !missing(`_jx') {
                                    if reldif(el(`_rt', 1, `_jx'), exp(`_bx')) < 1e-8 {
                                        display as error "outtab: eform given, but estimator(`_ecmd', `_eopt') already reports the exponentiated coefficient; drop eform or the estimator's ratio option"
                                        exit 198
                                    }
                                }
                            }
                            * a group with no events in the fitted sample has a
                            * boundary estimate (b -> -/+ infinity): never a ratio
                            quietly count if e(sample) & `exposure' == 1 & `_y' == 1
                            local _fe1 = r(N)
                            quietly count if e(sample) & `exposure' == 0 & `_y' == 1
                            local _fe0 = r(N)
                        }
                        if (`_frc' == 0) & (`_fe1' == 0 | `_fe0' == 0 | !`_has_rt') {
                            local _cellk "not estimable"
                            local _frc = 459
                        }
                        else if (`_frc' == 0) {
                            capture quietly tabcell est, matrix(`_rt'' `exposure') ///
                                format(`format') `macval(_sep_opt)' `eform'
                            if _rc == 459 | _rc == 111 {
                                local _cellk "not estimable"
                                local _frc = 459
                            }
                            else if _rc {
                                local _trc = _rc
                                display as error "outtab: formatting the `_y' ratio failed (r(`_trc'))"
                                exit `_trc'
                            }
                            else {
                                * the cell as tabcell printed it, copied in Mata
                                mata: st_local("_cellk", st_global("r(cell)"))
                                matrix `_res'[`_ri', 4 + (`_k' - 1) * 4 + 1] = (r(estimate), r(lb), r(ub))
                            }
                        }
                    }
                    matrix `_res'[`_ri', 4 + `_k' * 4] = `_frc'
                    matrix `_fits'[(`_ri' - 1) * `_K' + `_k', 1] = (`_ri', `_k')
                    matrix `_fits'[(`_ri' - 1) * `_K' + `_k', 8] = `_frc'
                    if `_masked' local _cellk ""
                    frame `_stage': mata: st_sstore(`_row', "c`_col'", st_local("_cellk"))
                }
            }
        }
        _estimates unhold `_hold'
        local _held 0

        **# Interval level for the column labels: the fits', else the option's
        local level = cond(missing(`_lvl_fit'), `_lvl_opt', `_lvl_fit')
        if missing(`level') {
            display as error `"estimator(): no fit reported its confidence level and the options "`_eopt'" do not give a valid level()"'
            exit 198
        }

        **# Column labels and names
        local _cn "n1 e1 n0 e0"
        forvalues _k = 1/`_K' {
            local _cn "`_cn' b`_k' lb`_k' ub`_k' rc`_k'"
        }
        matrix colnames `_res' = `_cn'
        frame `_stage' {
            mata: st_varlabel("c1", st_local("_glab1") + ", events/N (%)")
            mata: st_varlabel("c2", st_local("_glab2") + ", events/N (%)")
            forvalues _k = 1/`_K' {
                local _lab `"`macval(_mlab`_k')', `macval(ratiolabel)' (`=strtrim(ustrregexra(string(`level', "%9.0g"), "-(?=[0.,]+\z)", ""))'% CI)"'
                mata: st_varlabel("c`=2 + `_k''", st_local("_lab"))
            }
            mata: st_varlabel("rowlabel", " ")
            quietly compress
            char _dta[tabtools_source] "outtab"
            char _dta[tabtools_layout] "flat"
            * Console preview: the column labels as a header row, since
            * list shows variable names (c1, c2, ...) otherwise
            preserve
            quietly {
                set obs `=_N + 1'
                tempvar _ord _hd
                generate long `_ord' = cond(_n == _N, 0, _n)
                sort `_ord'
                generate byte `_hd' = _n == 1
                foreach _v of varlist c* {
                    local _vl : variable label `_v'
                    replace `_v' = `"`macval(_vl)'"' in 1
                }
            }
            * The 2.4.0 layout (string(40)) unless a data cell is longer:
            * then wide enough that no result (a long sep() among it) is
            * cut to "..". The header row (obs 1) does not widen it.
            local _cw 40
            foreach _v of varlist c* {
                mata: st_local("_cw", strofreal(max((strtoreal(st_local("_cw")), (st_nobs() >= 2 ? max(udstrlen(st_sdata(2::st_nobs(), st_local("_v")))) : 0)))))
            }
            noisily list rowlabel c*, noobs noheader table sepby(`_hd') string(`_cw')
            restore
        }

        **# Sinks through puttab
        local _put_opts ""
        if `"`macval(csv)'"' != "" {
            local _put_opts `"`macval(_put_opts)' csv(`"`macval(csv)'"')"'
        }
        if `"`macval(markdown)'"' != "" {
            local _put_opts `"`macval(_put_opts)' markdown(`"`macval(markdown)'"')"'
        }
        * mdappend without markdown() has never been an error: with a session
        * Markdown file (tabtools set markdown) puttab appends to it; with
        * none, it is dropped with a note rather than forwarded (puttab itself
        * refuses a lone mdappend)
        if "`mdappend'" != "" & `"`markdown'"' == "" & `"$TABTOOLS_set_markdown"' == "" {
            display as text "(outtab: mdappend ignored; no markdown() and no session Markdown file)"
            local mdappend ""
        }
        if "`mdappend'" != "" {
            local _put_opts `"`macval(_put_opts)' mdappend"'
        }
        if `"`macval(latex)'"' != "" {
            local _put_opts `"`macval(_put_opts)' latex(`"`macval(latex)'"')"'
        }
        if "`texappend'" != "" {
            local _put_opts `"`macval(_put_opts)' texappend"'
        }
        if "`texdocument'" != "" {
            local _put_opts `"`macval(_put_opts)' texdocument"'
        }
        if `"`borderstyle'"' != "" {
            local _put_opts `"`macval(_put_opts)' borderstyle(`borderstyle')"'
        }
        if "`headershade'" != "" {
            local _put_opts `"`macval(_put_opts)' headershade"'
        }
        if `"`macval(font)'"' != "" {
            local _put_opts `"`macval(_put_opts)' font(`"`macval(font)'"')"'
        }
        * fontsize() is forwarded as typed (puttab range-checks it): with an
        * integer -1 sentinel, fontsize(-1) was dropped as not given at rc 0
        if `"`fontsize'"' != "" {
            local _put_opts `"`macval(_put_opts)' fontsize(`fontsize')"'
        }
        local _head_rows : list clean _head_rows
        if "`_head_rows'" != "" {
            * puttab's boldrows() numbers the exported data rows from 1, so a
            * panel heading at body row i is boldrows() row i (it was i + 1,
            * which bolded the first outcome under the heading instead)
            local _bold "`_head_rows'"
            local _put_opts `"`macval(_put_opts)' boldrows(`_bold')"'
        }
        if `"`xlsx'"' != "" | `"`csv'"' != "" | `"`markdown'"' != "" | `"`latex'"' != "" | "`mdappend'" != "" | "`texappend'" != "" | "`texdocument'" != "" | `"`macval(texopts)'"' != "" {
            * a lone mdappend/texappend reaches puttab only to resolve the
            * session Markdown/LaTeX file (tabtools set); texappend without one
            * is refused there ("texappend requires latex()")
            local _using ""
            if `"`xlsx'"' != "" local _using `"using `"`xlsx'"'"'
            * Add literal text after all single-line if statements, whose
            * second expansion would consume macro references already stored.
            foreach _opt in title footnote sheet {
                if `"`macval(`_opt')'"' != "" {
                    local _put_opts `"`macval(_put_opts)' `_opt'(`"`macval(`_opt')'"')"'
                }
            }
            * texopts() last, and in block form: the one-line "if ... local"
            * form expands its command a second time, which would turn a
            * user's \$name into the global's value.
            if `"`macval(texopts)'"' != "" {
                local _put_opts `"`macval(_put_opts)' texopts(`macval(texopts)')"'
            }
            capture noisily puttab rowlabel c* `_using', frame(`_stage') varlabels `macval(_put_opts)'
            if _rc {
                local _prc = _rc
                display as error "outtab: writing the table failed"
                exit `_prc'
            }
        }

        **# frame(): validated in Options, committed last
        if "`_fname'" != "" {
            capture confirm frame `_fname'
            if !_rc frame drop `_fname'
            frame rename `_stage' `_fname'
            local _stage_made 0
            return local frame "`_fname'"
        }

        return matrix table = `_res'
        matrix colnames `_fits' = row model N N_cc N_clust df_m converged rc
        return matrix fits = `_fits'
        return scalar N_rows = `_row'
        return scalar N_models = `_K'
        return scalar N_outcomes = `_ny'
        return scalar N_panels = `_npan'
        return scalar smallcells = `smallcells'
        return scalar minevents = `minevents'
        return local estimator `"`_ecmd', `_eopt'"'
        if `"`xlsx'"' != "" return local xlsx `"`xlsx'"'
    }
    local rc = _rc
    if `_held' capture _estimates unhold `_hold'
    if `_stage_made' capture frame drop `_stage'
    set varabbrev `_orig_varabbrev'
    if `rc' {
        _return restore `_caller_r'
        return add
        exit `rc'
    }
end

* the estimator's level() as Stata's own syntax reads it (Level(cilevel):
* any spacing, any abbreviation down to l(), the c(level) default). The
* argument is the option text after the estimator's first comma; a
* multilevel estimator (mepoisson, melogit, mixed) continues it with
* "|| id: [varlist] [, re-options]" equations, whose options follow their
* own comma, so each equation's option text is parsed separately. Two
* different level() values, or option text that does not parse, is an error.
capture program drop _outtab_optlevel
program define _outtab_optlevel, rclass
    version 17.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    capture noisily {
        local _txt `"`0'"'
        local _s 1
        local _inopt 1
        local _bar 0
        local _o1 ""
        while strtrim(`"`_txt'"') != "" {
            gettoken _t _txt : _txt, parse(" ,|") bind quotes
            if `"`_t'"' == "|" {
                if !`_bar' {
                    local ++_s
                    local _o`_s' ""
                    local _inopt 0
                }
                local _bar 1
                continue
            }
            local _bar 0
            if `"`_t'"' == "," & !`_inopt' local _inopt 1
            else if `_inopt' local _o`_s' `"`_o`_s'' `_t'"'
        }
        local _lvl = .
        forvalues _j = 1/`_s' {
            local 0 `", `_o`_j''"'
            syntax [, Level(passthru) *]
            if `"`level'"' == "" continue
            local 0 `", `level'"'
            syntax [, Level(cilevel)]
            if !missing(`_lvl') & `level' != `_lvl' {
                display as error "estimator(): level() is given more than once, with different values"
                exit 198
            }
            local _lvl = `level'
        }
        if missing(`_lvl') local _lvl = c(level)
        return scalar level = `_lvl'
    }
    local rc = _rc
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
end

* marks out the rows where any term of a model specification is missing,
* evaluated as the estimator sees it: fvrevar, tsonly materialises L.x, D.x,
* L2.x (also inside interactions) as temporary variables, dropped when this
* program returns; factor terms keep their underlying names, as before
capture program drop _outtab_ccmark
program define _outtab_ccmark, nclass
    version 17.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    capture noisily {
        gettoken _mark 0 : 0
        fvrevar `0' if `_mark', tsonly
        fvrevar `r(varlist)', list
        markout `_mark' `r(varlist)'
    }
    local rc = _rc
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
end
