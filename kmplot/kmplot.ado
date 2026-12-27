*! kmplot Version 1.0.6  2026/12/27
*! Publication-ready Kaplan-Meier survival, cumulative failure and cumulative incidence plots
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: rclass (returns results in r())

/*
Basic syntax:
  kmplot [if] [in] , [by(varname) failure compete(exp) ci risktable median
                       censor pvalue export(string) options]

Description:
  Kaplan-Meier survival or cumulative failure curves, or Aalen-Johansen
  cumulative incidence curves with a competing event, with confidence bands,
  number-at-risk tables (optionally unweighted and masked), median lines,
  censoring marks, and log-rank p-values.

Method:
  Estimates the Kaplan-Meier product-limit survival function S(t), or 1-S(t)
  with failure. Greenwood standard errors come from sts generate.
  Reference: Kaplan EL, Meier P. JASA 1958;53:457-481.
  With compete(exp): the Aalen-Johansen cumulative incidence of the stset
  failure, F1(t) = sum_{t_j <= t} S(t_j-) d1_j / n_j, with S the all-cause
  Kaplan-Meier (Aalen and Johansen, Scand J Stat 1978;5:141-150).  Variance
  of Marubini and Valsecchi (1995, eq. 10.12) with ln(-ln) bounds (Choudhury,
  Stat Med 2002;21:1129-1144), as in stcompet (Coviello and Boggess, Stata
  Journal 2004;4:103-112).  Computed in _kmplot_cif.ado.

Requires: Data must be stset

See help kmplot for complete documentation
*/

program define kmplot, rclass
    version 16.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    local _kmplot_preserved = 0
    local _kmplot_side_rc = 0
    forvalues _s = 1/6 {
        local _S_exists`_s' : all globals "S_`_s'"
        local _S_saved`_s' : copy global S_`_s'
    }
    tempname _kmplot_main_graph _kmplot_risk_graph
    capture noisily {

        syntax [if] [in] , [BY(varname) FAILure ///
            CI Level(string) CIStyle(string) CIOpacity(string) CITRansform(string) ///
            MEDian MEDIANAnnotate MEDIANFormat(string) ///
            RISKtable RISKEVents RISKCOMpact RISKMono RISKHeight(string) TIMEpoints(string) ///
            LANDmark(string) ///
            CENsor CENSORThin(string) ///
            PVALue PVALUEPOs(string) PVALUEFormat(string) PVALUEText(string asis) PVALUEAT(string asis) ///
            COLors(string asis) LWidth(string) LPattern(string asis) ///
            TItle(string asis) SUBtitle(string asis) ///
            XTItle(string asis) YTItle(string asis) ///
            XLAbel(string asis) YLAbel(string asis) ///
            LEGend(string asis) LEGENDPos(string) NOTE(string asis) ///
            SCHeme(string) NAME(string asis) ASPectratio(string) ///
            EXPort(string asis) SAVing(string asis) RISKSAVing(string asis) ///
            COMPete(string asis) RISKWeight(string) RISKMASK(string asis) NORISKMASK ///
            PERcent YMAX(string) TMAX(string) BYOrder(string) COMBineopts(string asis) *]

        * Validate numlist grammar, retaining double precision through dispatch.
        foreach _times in timepoints landmark {
            if "``_times''" != "" {
                _kmplot_times, values("``_times''")
                local `_times' "`r(times)'"
            }
        }
        local has_compete = (`"`compete'"' != "")
        local st_wt : char _dta[st_wt]
        local is_pweight = ("`st_wt'" == "pweight")
        if `is_pweight' & ("`ci'" != "" | "`pvalue'" != "") {
            noisily display as error "ci and pvalue are not supported with stset probability weights"
            exit 198
        }
        if `has_compete' {
            * compete() is one expression: a comma outside parentheses and
            * quotes would reach -generate- as its option list.
            local _crest `"`compete'"'
            while `"`_crest'"' != "" {
                gettoken _ctok _crest : _crest, parse(",") bind quotes
                if `"`_ctok'"' == "," {
                    noisily display as error `"compete() must be a single expression; found a comma in compete(`compete')"'
                    exit 198
                }
            }
            if "`st_wt'" == "iweight" & ("`ci'" != "" | "`pvalue'" != "") {
                noisily display as error "ci and pvalue are not supported with compete() and stset importance weights"
                exit 198
            }
            if "`pvalue'" != "" {
                noisily display as error "pvalue is not supported with compete(); the log-rank test does not compare cumulative incidence (Gray's test is not implemented)"
                exit 198
            }
            if "`median'" != "" | "`medianannotate'" != "" {
                noisily display as error "median and medianannotate are not supported with compete()"
                exit 198
            }
            * compete() implies a cumulative incidence plot; failure is redundant.
            local failure "failure"
        }
        local estimator = cond(`has_compete', "aalen_johansen", ///
            cond("`failure'" != "", "km_failure", "km"))
        local plot_scale = cond("`percent'" != "", 100, 1)

        * ymax(), tmax()
        local ymax_user = .
        if "`ymax'" != "" {
            capture confirm number `ymax'
            if _rc {
                noisily display as error "ymax() must be numeric"
                exit 198
            }
            local ymax_user = real("`ymax'")
            if `ymax_user' <= 0 {
                noisily display as error "ymax() must be greater than 0"
                exit 198
            }
        }
        local tmax_user = .
        if "`tmax'" != "" {
            capture confirm number `tmax'
            if _rc {
                noisily display as error "tmax() must be numeric"
                exit 198
            }
            * Keep the typed double through the time comparisons and r(tmax).
            local tmax_user "`tmax'"
            if `tmax_user' <= 0 {
                noisily display as error "tmax() must be greater than 0"
                exit 198
            }
            * tmax() stops the x axis, so the risk table cannot have a column
            * beyond it.
            foreach _tp of local timepoints {
                if `_tp' > `tmax_user' {
                    noisily display as error "timepoints() value `_tp' is beyond tmax(`tmax'); risk-table times must not exceed tmax()"
                    exit 198
                }
            }
            * Default x-label grid up to tmax(), the one _kmplot_risktable
            * builds for its default timepoints.  Stata's own default labels
            * run on to the next tick past tmax() (0 5 10 15 for tmax(12)).
            local _tg_step = `tmax_user' / 5
            if `_tg_step' >= 100      local _tg_step = round(`_tg_step', 50)
            else if `_tg_step' >= 10  local _tg_step = round(`_tg_step', 5)
            else if `_tg_step' >= 1   local _tg_step = round(`_tg_step', 1)
            else                      local _tg_step = round(`_tg_step', 0.5)
            if `_tg_step' <= 0 local _tg_step = `tmax_user' / 5
            numlist "0(`_tg_step')`tmax_user'"
            local tmax_grid "`r(numlist)'"
            * xlabel() with sub-options only, such as xlabel(, angle(45)),
            * gives no positions, so Stata's default ones would apply: label
            * timepoints(), else the grid.
            if `"`macval(xlabel)'"' != "" {
                gettoken _xl_first : xlabel, parse(",") quotes
                if `"`macval(_xl_first)'"' == "," {
                    local _xl_pos "`tmax_grid'"
                    if "`timepoints'" != "" local _xl_pos "`timepoints'"
                    local xlabel `"`_xl_pos'`macval(xlabel)'"'
                }
            }
        }
        * graphregion(), plotregion(), xsize(), ysize() among the passthrough
        * options; reused for the risk-table panel and the combined graph.
        _kmplot_regionopts `macval(options)'
        * nodraw is applied by kmplot to the final graph only (the combined
        * graph with risktable); the main panel is always built with nodraw.
        local user_nodraw = 0
        _kmplot_nodraw `macval(options)'
        if `_km_nodraw' {
            local user_nodraw = 1
            local options `"`macval(_km_opts_nd)'"'
        }
        local nodraw_opt = cond(`user_nodraw', "nodraw", "")
        if `user_nodraw' & `"`export'"' != "" {
            noisily display as error "export() cannot be combined with nodraw: graph export needs a drawn graph"
            noisily display as error "omit nodraw, or run {bf:graph display} and {bf:graph export} afterwards"
            exit 198
        }
        if `"`combineopts'"' != "" & "`risktable'" == "" {
            noisily display as error "combineopts() requires risktable"
            exit 198
        }
        * combineopts(nodraw) leaves the combined graph undrawn too
        if `"`export'"' != "" & `"`macval(combineopts)'"' != "" {
            _kmplot_nodraw `macval(combineopts)'
            if `_km_nodraw' {
                noisily display as error "export() cannot be combined with nodraw: graph export needs a drawn graph"
                noisily display as error "omit nodraw, or run {bf:graph display} and {bf:graph export} afterwards"
                exit 198
            }
        }

        * Risk-table count basis and masking
        local need_rt = ("`risktable'" != "" | `"`risksaving'"' != "")
        if "`riskweight'" != "" & !`need_rt' {
            noisily display as error "riskweight() requires risktable or risksaving()"
            exit 198
        }
        if "`riskweight'" != "" & !inlist("`riskweight'", "none", "stset") {
            noisily display as error "riskweight() must be {bf:none} or {bf:stset}"
            exit 198
        }
        if "`riskweight'" == "" {
            local riskweight = cond("`st_wt'" == "fweight", "stset", "none")
        }
        if "`st_wt'" == "" local riskweight "none"
        if `"`macval(riskmask)'"' != "" & "`noriskmask'" != "" {
            noisily display as error "riskmask() and noriskmask may not be combined"
            exit 198
        }
        if (`"`macval(riskmask)'"' != "" | "`noriskmask'" != "") & !`need_rt' {
            noisily display as error "riskmask() and noriskmask require risktable or risksaving()"
            exit 198
        }
        local riskmask_k = 0
        local riskmask_text ""
        local riskmask_source ""
        if `"`macval(riskmask)'"' != "" {
            _kmplot_parse_mask `macval(riskmask)'
            local riskmask_k = `_km_mask_k'
            local riskmask_text `"`macval(_km_mask_text)'"'
        }
        else if "`noriskmask'" == "" & `need_rt' & `"$TABTOOLS_set_smallcells"' != "" {
            * Session default set by -tabtools set smallcells #-.
            capture confirm integer number $TABTOOLS_set_smallcells
            if _rc | real(`"$TABTOOLS_set_smallcells"') < 2 {
                noisily display as error `"session smallcells default "$TABTOOLS_set_smallcells" is not an integer of 2 or more; reset it with tabtools set smallcells #"'
                exit 198
            }
            local riskmask_k = real(`"$TABTOOLS_set_smallcells"')
            local riskmask_source "tabtools"
            display as text "(kmplot: using tabtools session smallcells(`riskmask_k') for riskmask())"
        }
        if `riskmask_k' > 0 & "`riskweight'" == "stset" & "`st_wt'" != "fweight" {
            noisily display as error "riskmask() requires people counts; it cannot be combined with riskweight(stset) under `st_wt's"
            if "`riskmask_source'" == "tabtools" {
                noisily display as error "masking comes from the tabtools session default (smallcells(`riskmask_k')); add noriskmask to turn it off for this call, or use riskweight(none)"
            }
            exit 198
        }

        local _level_specified = ("`level'" != "")
        local _ciopacity_specified = ("`ciopacity'" != "")
        local _censorthin_specified = ("`censorthin'" != "")
        local _riskheight_specified = ("`riskheight'" != "")

        * Stata's cilevel rules: default c(level), range [10, 99.99], at most
        * two decimal places.  Checked here rather than by re-running -syntax-,
        * which would reset `if', `in' and `options'.
        if `_level_specified' {
            capture confirm number `level'
            if _rc {
                noisily display as error "level() must be numeric"
                exit 198
            }
            local level = real("`level'")
            if `level' < 10 | `level' > 99.99 {
                noisily display as error "level() must be between 10 and 99.99 inclusive"
                exit 198
            }
            if abs(`level' * 100 - round(`level' * 100)) > 1e-6 {
                noisily display as error "level() can have at most two digits after the decimal point"
                exit 198
            }
        }
        else local level = c(level)

        if `_ciopacity_specified' {
            capture confirm integer number `ciopacity'
            if _rc {
                noisily display as error "ciopacity() must be an integer"
                exit 198
            }
            local ciopacity = real("`ciopacity'")
        }
        else local ciopacity = 12

        if `_censorthin_specified' {
            capture confirm integer number `censorthin'
            if _rc {
                noisily display as error "censorthin() must be an integer"
                exit 198
            }
            local censorthin = real("`censorthin'")
        }
        else local censorthin = 1

        if `_riskheight_specified' {
            capture confirm number `riskheight'
            if _rc {
                noisily display as error "riskheight() must be numeric"
                exit 198
            }
            local riskheight = real("`riskheight'")
        }
        else local riskheight = -1

        * =========================================================================
        * VALIDATE PREREQUISITES
        * =========================================================================

        capture st_is 2 analysis
        if _rc {
            noisily display as error "data not stset"
            noisily display as error ""
            noisily display as error "You must {bf:stset} your data before using kmplot."
            noisily display as error "Example:"
            noisily display as error "  {cmd:stset time, failure(event)}"
            exit 119
        }

        marksample touse, novarlist
        quietly replace `touse' = 0 if _st != 1
        if "`by'" != "" {
            capture confirm numeric variable `by'
            if _rc == 0 {
                markout `touse' `by'
            }
            else {
                quietly replace `touse' = 0 if `by' == ""
            }
        }
        quietly count if `touse'
        if r(N) == 0 {
            noisily display as error "no observations"
            exit 2000
        }
        local N = r(N)
        local _st_wv : char _dta[st_wv]
        if "`_st_wv'" != "" {
            quietly summarize `_st_wv' if `touse', meanonly
            if r(N) != `N' {
                noisily display as error "missing stset weight in the analysis sample"
                exit 459
            }
        }

        local has_medians_mat = 0
        local ymax_used = .
        local n_compete = 0
        local has_landmarks_mat = 0
        local has_risktable_mat = 0
        local has_stepband = 0
        local n_landmarks = 0
        local n_timepoints = 0
        local riskheight_used = .
        local risk_timepoints ""
        local curve_saved ""
        local risk_saved ""
        local pvalue_label "Log-rank p"
        local pvalue_format "%5.3f"
        local pvalue_y = .
        local pvalue_x = .
        local pvalue_place ""

        tempname medians_mat landmarks_mat risktable_mat risktable_w_mat risktable_f_mat

        * File options: "filename[, suboptions]".  All three are parsed and
        * checked here, before anything is drawn, exported or saved.
        local export_file ""
        local export_opts ""
        local saving_file ""
        local saving_opts ""
        local risksaving_file ""
        local risksaving_opts ""
        foreach _fo in export saving risksaving {
            mata: st_local("_spec", st_local(st_local("_fo")))
            if `"`_spec'"' == "" continue
            local _f `"`_spec'"'
            local _o ""
            local cpos = 0
            local _inquote = 0
            forvalues _pos = 1/`=strlen(`"`_spec'"')' {
                local _ch = substr(`"`_spec'"', `_pos', 1)
                if `"`_ch'"' == char(34) local _inquote = !`_inquote'
                if `"`_ch'"' == "," & !`_inquote' {
                    local cpos = `_pos'
                    continue, break
                }
            }
            if `cpos' > 0 {
                local _o = strtrim(substr(`"`_spec'"', `cpos' + 1, .))
                local _f = strtrim(substr(`"`_spec'"', 1, `cpos' - 1))
            }
            local _f_len = strlen(`"`_f'"')
            if `_f_len' >= 2 & ///
                substr(`"`_f'"', 1, 1) == char(34) & ///
                substr(`"`_f'"', `_f_len', 1) == char(34) {
                local _f = substr(`"`_f'"', 2, `_f_len' - 2)
            }
            if strtrim(`"`_f'"') == "" {
                noisily display as error "`_fo'() requires a filename"
                exit 198
            }
            if "`_fo'" != "export" & `"`_o'"' != "" & lower(`"`_o'"') != "replace" {
                noisily display as error "`_fo'() only supports the replace suboption (spelled out, as with save)"
                exit 198
            }
            foreach _bad_ascii in 34 36 38 39 59 60 62 96 124 {
                if strpos(`"`_f'"', char(`_bad_ascii')) {
                    noisily display as error "`_fo'() path contains unsupported shell metacharacters or quote characters"
                    exit 198
                }
            }
            local `_fo'_file `"`_f'"'
            local `_fo'_opts `"`_o'"'
        }
        * export(), saving() and risksaving() must name different files, or
        * one write replaces another.  Each name is compared as its writer
        * resolves it: relative to the working directory, .dta added to a
        * saving()/risksaving() name without an extension (graph export
        * writes export() under the name given), and the directory part
        * resolved through symbolic links by changing into it and reading
        * the physical working directory back, so that two spellings of one
        * directory compare equal.  Case is ignored where the file system
        * does.  save and graph export replace a symbolic link at the file
        * itself rather than write through it, so only directories are
        * resolved.  A directory that cannot be entered is compared as
        * typed; writing into it fails anyway.
        local _abs_export ""
        local _abs_saving ""
        local _abs_risksaving ""
        foreach _fo in export saving risksaving {
            mata: st_local("_p", st_local(st_local("_fo") + "_file"))
            if `"`_p'"' == "" continue
            if substr(`"`_p'"', 1, 2) == "~/" {
                local _p `"`: environment HOME'`=substr(`"`_p'"', 2, .)'"'
            }
            mata: st_local("_pf", pathbasename(st_local("_p"))); st_local("_pd", substr(st_local("_p"), 1, strlen(st_local("_p")) - strlen(st_local("_pf"))))
            if "`_fo'" != "export" {
                mata: st_local("_pf", st_local("_pf") + (pathsuffix(st_local("_pf")) == "" ? ".dta" : ""))
            }
            mata: st_local("_pwd0", pwd()); st_local("_pd_rc", strofreal(_chdir(st_local("_pd") == "" ? "." : st_local("_pd")))); st_local("_pd_real", pwd()); chdir(st_local("_pwd0"))
            if "`_pd_rc'" == "0" {
                mata: st_local("_p", st_local("_pd_real") + st_local("_pf"))
            }
            else {
                mata: st_local("_p", pathresolve(c("pwd"), st_local("_pd") + st_local("_pf")))
            }
            if "`c(os)'" != "Unix" local _p = lower(`"`_p'"')
            local _abs_`_fo' `"`_p'"'
        }
        foreach _pair in "saving risksaving" "export saving" "export risksaving" {
            gettoken _fa _fb : _pair
            local _fb = strtrim("`_fb'")
            if `"`_abs_`_fa''"' != "" & `"`_abs_`_fa''"' == `"`_abs_`_fb''"' {
                noisily display as error `"`_fa'() and `_fb'() name the same file, `_abs_`_fa''; give two file names"'
                exit 198
            }
        }

        * Reject subordinate options that would otherwise be silently ignored
        if "`medianannotate'" != "" & "`median'" == "" {
            noisily display as error "medianannotate requires median"
            exit 198
        }
        if "`medianformat'" != "" & "`median'" == "" {
            noisily display as error "medianformat() requires median"
            exit 198
        }
        if ("`riskevents'" != "" | "`riskcompact'" != "" | ///
            "`riskmono'" != "") & "`risktable'" == "" {
            noisily display as error "riskevents, riskcompact, and riskmono require risktable"
            exit 198
        }
        if "`timepoints'" != "" & "`risktable'" == "" & `"`risksaving'"' == "" {
            noisily display as error "timepoints() requires risktable or risksaving()"
            exit 198
        }
        if `_riskheight_specified' & "`risktable'" == "" {
            noisily display as error "riskheight() requires risktable"
            exit 198
        }
        if `_censorthin_specified' & "`censor'" == "" {
            noisily display as error "censorthin() requires censor"
            exit 198
        }
        if `censorthin' < 1 {
            noisily display as error "censorthin() must be at least 1"
            exit 198
        }
        if "`pvalue'" == "" & ("`pvaluepos'" != "" | "`pvalueformat'" != "" | ///
            `"`macval(pvaluetext)'"' != "" | `"`pvalueat'"' != "") {
            noisily display as error "pvaluepos(), pvalueformat(), pvaluetext(), and pvalueat() require pvalue"
            exit 198
        }
        if "`pvalue'" != "" & "`by'" == "" {
            noisily display as error "pvalue requires by()"
            exit 198
        }
        if "`pvaluepos'" != "" & `"`pvalueat'"' != "" {
            noisily display as error "pvaluepos() and pvalueat() may not be combined"
            exit 198
        }
        if "`ci'" == "" & ("`cistyle'" != "" | "`citransform'" != "" | ///
            `_ciopacity_specified' | `_level_specified') {
            noisily display as error "level(), cistyle(), ciopacity(), and citransform() require ci"
            exit 198
        }
        if "`ci'" != "" & "`cistyle'" == "line" & `_ciopacity_specified' {
            noisily display as error "ciopacity() is not supported with cistyle(line)"
            exit 198
        }

        * Validate cistyle
        if "`cistyle'" != "" & !inlist("`cistyle'", "band", "line") {
            noisily display as error "cistyle() must be {bf:band} or {bf:line}"
            exit 198
        }

        local zcrit = invnormal(1 - (100 - `level') / 200)

        * Validate citransform
        if "`citransform'" != "" & !inlist("`citransform'", "loglog", "log", "plain") {
            noisily display as error "citransform() must be {bf:loglog}, {bf:log}, or {bf:plain}"
            exit 198
        }

        * =========================================================================
        * SET DEFAULTS
        * =========================================================================

        if "`scheme'" == "" local scheme "`c(scheme)'"
        if "`cistyle'" == "" local cistyle "band"
        if "`citransform'" == "" local citransform "loglog"
        if "`lwidth'" == "" local lwidth "medthick"
        local _km_pvpos_given = ("`pvaluepos'" != "")
        if "`pvaluepos'" == "" local pvaluepos "bottomright"
        * legendpos(): auto puts the legend where the curves are not --
        * top right for survival curves (which start at the top left and
        * fall), top left for failure and incidence curves (which start at
        * the bottom left and rise).
        * auto names no corner: only an explicit corner counts as given
        local _km_legpos_given = !inlist(lower(strtrim("`legendpos'")), "", "auto")
        local legendpos = lower(strtrim("`legendpos'"))
        if "`legendpos'" == "" local legendpos "auto"
        if !inlist("`legendpos'", "auto", "topleft", "topright", "bottomleft", "bottomright") {
            noisily display as error "legendpos() must be {bf:auto}, {bf:topleft}, {bf:topright}, {bf:bottomleft}, or {bf:bottomright}"
            exit 198
        }
        if "`legendpos'" == "auto" {
            local legendpos = cond(`has_compete' | "`failure'" != "", "topleft", "topright")
        }
        local _km_legclock = cond("`legendpos'" == "topleft", 11, ///
            cond("`legendpos'" == "topright", 1, cond("`legendpos'" == "bottomleft", 7, 5)))
        if "`pvaluepos'" != "" & ///
            !inlist("`pvaluepos'", "topleft", "topright", "bottomleft", "bottomright") {
            noisily display as error "pvaluepos() must be {bf:topleft}, {bf:topright}, {bf:bottomleft}, or {bf:bottomright}"
            exit 198
        }
        if `_riskheight_specified' & (`riskheight' <= 0 | `riskheight' > 80) {
            noisily display as error "riskheight() must be greater than 0 and no more than 80"
            exit 198
        }
        foreach _tp of local timepoints {
            if `_tp' < 0 {
                noisily display as error "timepoints() values must be nonnegative"
                exit 198
            }
        }
        foreach _lm of local landmark {
            if `_lm' < 0 {
                noisily display as error "landmark() timepoints must be nonnegative"
                exit 198
            }
        }
        if "`pvalueformat'" != "" local pvalue_format "`pvalueformat'"
        local median_format "%9.0g"
        if "`medianformat'" != "" {
            capture confirm numeric format `medianformat'
            if _rc | !regexm(lower("`medianformat'"), "^%-?0?[0-9]+[.,][0-9]+[fge]c?$") {
                noisily display as error "medianformat() must be a numeric (%f, %g, %e) display format"
                exit 198
            }
            local median_format "`medianformat'"
        }
        capture confirm numeric format `pvalue_format'
        if _rc | !regexm(lower("`pvalue_format'"), "^%-?0?[0-9]+[.,][0-9]+[fge]c?$") {
            noisily display as error "pvalueformat() must be a numeric (%f, %g, %e) display format"
            exit 198
        }
        if `"`macval(pvaluetext)'"' != "" {
            local pvalue_label `"`macval(pvaluetext)'"'
        }
        if `"`pvalueat'"' != "" {
            capture numlist `"`pvalueat'"', min(2) max(2)
            if _rc {
                noisily display as error "pvalueat() must contain exactly two numeric values: y x"
                exit 198
            }
            * numlist rounds its serialized output. Retain the supplied pair
            * in y,x order, including two distinct adjacent double values.
            local pvalueat = stritrim(subinstr("`pvalueat'", ",", " ", .))
            if `: word count `pvalueat'' != 2 local pvalueat "`r(numlist)'"
            local pvalue_y : word 1 of `pvalueat'
            local pvalue_x : word 2 of `pvalueat'
            local pvalue_place "c"
        }
        if `ciopacity' < 0 | `ciopacity' > 100 {
            noisily display as error "ciopacity() must be between 0 and 100"
            exit 198
        }

        * Default: Okabe & Ito (2008) colour-universal-design palette (yellow
        * omitted), ordered so that groups stay distinguishable under simulated
        * protanopia and deuteranopia (Machado et al. 2009); see
        * qa/test_kmplot_v140.do.  Colours are quoted at every graph sink so RGB
        * triplets survive as one colour.
        if `"`colors'"' == "" {
            local colors `""0 114 178" "213 94 0" "0 0 0" "86 180 233" "204 121 167" "230 159 0" "0 158 115""'
        }
        local ncolors : word count `colors'
        if `ncolors' == 0 {
            noisily display as error "colors() must contain at least one color"
            exit 198
        }
        * Title-type options: text [, sub-options].  `x' keeps the plain text
        * (r(xtitle), r(ytitle)), _plot_`x' the graph copy (one compound-
        * quoted string per line, macro characters encoded), _size_`x' a
        * user size(), which replaces kmplot's default, and _sub_`x' the
        * other sub-options.  An explicit "" suppresses a title; no text at
        * all keeps the default x and y titles.
        foreach _ttl in xtitle ytitle title subtitle note {
            _kmplot_textopt `macval(`_ttl')'
            mata: st_local(st_local("_ttl"), st_local("_km_tx_plain"))
            mata: st_local("_plot_" + st_local("_ttl"), st_local("_km_tx_graph"))
            mata: st_local("_sub_" + st_local("_ttl"), st_local("_km_tx_opts"))
            local _size_`_ttl' "`_km_tx_size'"
            local _given_`_ttl' = `_km_tx_given'
        }
        * With a risk table kmplot sets the y title's margin to line the two
        * panels up; a second margin() made Stata stop with r(198).
        if "`risktable'" != "" & ///
            ustrregexm(lower(`"`macval(_sub_ytitle)'"'), "(^|[^a-z_])m(a(r(g(in?)?)?)?)?[ ]*\(") {
            noisily display as error "ytitle() sub-option margin() is not allowed with risktable;"
            noisily display as error "kmplot sets the y title's margin to align the curve and risk-table panels"
            exit 198
        }
        if !`_given_ytitle' {
            if `has_compete' {
                local ytitle "Cumulative incidence"
            }
            else if "`failure'" != "" {
                local ytitle "Cumulative failure"
            }
            else if "`percent'" != "" {
                local ytitle "Survival"
            }
            else {
                local ytitle "Survival probability"
            }
            if "`percent'" != "" local ytitle "`ytitle' (%)"
            local _plot_ytitle `"`"`ytitle'"'"'
        }
        if !`_given_xtitle' {
            local xtitle "Analysis time"
            local _plot_xtitle `"`"`xtitle'"'"'
        }
        * Strip outer quotes from pvaluetext() (asis preserves user quotes)
        foreach _ttl in pvalue_label {
            mata: st_local("_text", st_local(st_local("_ttl")))
            mata: st_local("_compound", strofreal(substr(st_local("_text"), 1, 2) == char(96)+char(34) & substr(st_local("_text"), -2, 2) == char(34)+char(39)))
            if `_compound' {
                mata: st_local(st_local("_ttl"), substr(st_local("_text"), 3, strlen(st_local("_text"))-4))
            }
            else {
                mata: st_local("_quoted", strofreal(substr(st_local("_text"), 1, 1) == char(34) & substr(st_local("_text"), -1, 1) == char(34)))
                if `_quoted' {
                    mata: st_local(st_local("_ttl"), substr(st_local("_text"), 2, strlen(st_local("_text"))-2))
                }
            }
        }
        * Parse name option (handle "name, replace" syntax)
        * kmplot always replaces a graph of this name, so ", replace" is
        * accepted and redundant.
        if `"`name'"' == "" {
            local name "kmplot"
        }
        else {
            local _nm `"`name'"'
            local _nmopt ""
            local cpos = strpos(`"`_nm'"', ",")
            if `cpos' > 0 {
                local _nmopt = strtrim(substr(`"`_nm'"', `cpos' + 1, .))
                local _nm = strtrim(substr(`"`_nm'"', 1, `cpos' - 1))
            }
            local _nm_ok = 0
            if `: word count `_nm'' == 1 & inlist(`"`_nmopt'"', "", "replace") {
                capture confirm name `_nm'
                local _nm_ok = (_rc == 0)
            }
            if !`_nm_ok' {
                noisily display as error `"name() must be a single graph name, optionally followed by , replace; found name(`name')"'
                exit 198
            }
            local name "`_nm'"
        }

        * =========================================================================
        * COMPUTE P-VALUE (before preserve)
        * =========================================================================

        local pval = .
        local pval_text ""
        if "`pvalue'" != "" {
            quietly tab `by' if `touse'
            if r(r) < 2 {
                noisily display as error "pvalue requires at least two groups in the analysis sample"
                exit 198
            }
            else {
                capture noisily quietly sts test `by' if `touse', logrank
                if _rc {
                    local _pvalue_rc = _rc
                    noisily display as error "p-value computation failed"
                    exit `_pvalue_rc'
                }
                else {
                    local pval = chi2tail(r(df), r(chi2))
                    local _plsep = cond(`"`macval(pvalue_label)'"' == "", "", " ")
                    if `pval' < 0.001 {
                        local pval_text `"`macval(pvalue_label)'`_plsep'< 0.001"'
                    }
                    else {
                        local pval_fmt : display `pvalue_format' `pval'
                        local pval_fmt = strtrim("`pval_fmt'")
                        local pval_text `"`macval(pvalue_label)'`_plsep'= `pval_fmt'"'
                    }
                }
            }
        }
        * =========================================================================
        * PREPARE DATA
        * =========================================================================

        preserve
        local _kmplot_preserved = 1

        quietly keep if `touse'

        tempvar grpid km_s km_se km_lb km_ub km_cens km_anchor

        * Create numeric group ID
        if "`by'" != "" {
            tempvar _grpid_tmp
            quietly egen int `_grpid_tmp' = group(`by'), label
            quietly gen int `grpid' = `_grpid_tmp'
            quietly tab `grpid'
            local ngroups = r(r)

            * Get group labels
            local bylbl : value label `by'
            * Unlabelled numeric levels are shown in the variable's display
            * format, so a float 0.1 reads "x=.1" rather than its binary
            * expansion; if that format would merge two levels, every label
            * keeps the full-precision value instead.  String levels are
            * read from the data in group order (levelsof would re-expand
            * macro characters in them).
            capture confirm numeric variable `by'
            local by_numeric = (_rc == 0)
            if `by_numeric' {
                * Labels and byorder() must use the same exact levels.
                * levelsof's default decimal text can merge adjacent doubles.
                tempname _bo_L
                matrix `_bo_L' = J(`ngroups', 1, .)
                local bylevels ""
                local levfmt = cond("`: type `by''" == "double", "%24.17g", "%21.16g")
                forvalues g = 1/`ngroups' {
                    quietly summarize `by' if `grpid' == `g', meanonly
                    matrix `_bo_L'[`g', 1] = r(min)
                    local lev = strtrim(string(r(min), "`levfmt'"))
                    local bylevels "`bylevels' `lev'"
                }
            }
            else {
                local bylevels ""
                forvalues g = 1/`ngroups' {
                    local bylevels "`bylevels' `g'"
                }
            }
            local byfmt : format `by'
            local g = 0
            local lbl_merge = 0
            foreach lev of local bylevels {
                local ++g
                local grpfull`g' `"`by'=`macval(lev)'"'
                if "`bylbl'" != "" {
                    local grplbl`g' : label `bylbl' `lev'
                }
                else if `by_numeric' {
                    local levtxt = strtrim(string(`lev', "`byfmt'"))
                    local grplbl`g' "`by'=`levtxt'"
                    forvalues h = 1/`=`g' - 1' {
                        if `"`macval(grplbl`h')'"' == `"`macval(grplbl`g')'"' local lbl_merge = 1
                    }
                }
                else {
                    * A string level is read from the data: levelsof has
                    * already re-expanded macro characters in the values.
                    mata: st_local("grplbl`g'", st_sdata(selectindex(st_data(., st_local("grpid")) :== `g')[1], st_local("by")))
                }
            }
            if `lbl_merge' {
                forvalues h = 1/`g' {
                    mata: st_local("grplbl`h'", st_local("grpfull`h'"))
                }
            }
        }
        else {
            quietly gen byte `grpid' = 1
            local ngroups = 1
            local grplbl1 = cond(`has_compete', "Cumulative incidence", "KM estimate")
        }

        * byorder(): renumber the groups so that drawing, legend, colours,
        * patterns and risk-table rows follow the requested level order.
        if "`byorder'" != "" {
            if "`by'" == "" {
                noisily display as error "byorder() requires by()"
                exit 198
            }
            if !`by_numeric' {
                noisily display as error "byorder() requires a numeric by() variable"
                exit 109
            }
            capture numlist "`byorder'"
            if _rc {
                noisily display as error "byorder() must be a numeric list of by() levels"
                exit 198
            }
            local _bo_list "`r(numlist)'"
            * numlist shows its result rounded (1.000000000000002 comes back
            * as 1), so it only validates.  A list of plain numbers is read
            * from the typed text with real(), which is exact.  A list with a
            * range (1/3, 1(1)3, 1 2 to 4, ...) is read from numlist and must
            * consist of whole numbers shown in full; anything else could
            * have been rounded and is refused rather than matched.
            local _bo_typed = subinstr(`"`byorder'"', ",", " ", .)
            local _bo_plain = 1
            foreach _bo of local _bo_typed {
                if missing(real(`"`_bo'"')) local _bo_plain = 0
            }
            if `_bo_plain' local _bo_req `"`_bo_typed'"'
            else {
                * Check the typed range operands before numlist can
                * round a fractional endpoint or step to an integer.
                local _bo_args = ustrregexra("`_bo_typed'", "[^0-9eE+.-]", " ")
                foreach _bo of local _bo_args {
                    if !missing(real(`"`_bo'"')) & real(`"`_bo'"') != floor(real(`"`_bo'"')) {
                        noisily display as error "byorder(): with a range, every value must be a whole number; list other levels one by one"
                        exit 198
                    }
                }
                foreach _bo of local _bo_list {
                    if !ustrregexm(`"`_bo'"', "^-?[0-9]+$") {
                        noisily display as error "byorder(): with a range, every value must be a whole number; list other levels one by one"
                        exit 198
                    }
                }
                local _bo_req `"`_bo_list'"'
            }
            tempname _bo_x
            local _bo_float = ("`: type `by''" == "float")
            local _bo_new ""
            foreach _bo of local _bo_req {
                * The level equal to the typed value.  A float by() variable
                * holds a decimal such as .1 only to float precision, so it
                * is also matched there; one float value can equal at most
                * one float level.  Other storage types match exactly.
                scalar `_bo_x' = real(`"`_bo'"')
                local _bo_hit = 0
                forvalues g = 1/`ngroups' {
                    if el(`_bo_L', `g', 1) == scalar(`_bo_x') local _bo_hit = `g'
                }
                if `_bo_hit' == 0 & `_bo_float' {
                    forvalues g = 1/`ngroups' {
                        if el(`_bo_L', `g', 1) == float(scalar(`_bo_x')) local _bo_hit = `g'
                    }
                }
                if `_bo_hit' == 0 {
                    * Name the levels equal at float precision in full, so
                    * that one of them can be typed.
                    local _bo_near ""
                    forvalues g = 1/`ngroups' {
                        if float(el(`_bo_L', `g', 1)) == float(scalar(`_bo_x')) {
                            local _bo_label = strtrim(string(el(`_bo_L', `g', 1), "%24.17g"))
                            local _bo_near "`_bo_near' `_bo_label'"
                        }
                    }
                    if "`_bo_near'" != "" {
                        noisily display as error "byorder(): `_bo' is not a level of `by' in the analysis sample; levels close to it, in full:`_bo_near'"
                    }
                    else {
                        noisily display as error "byorder(): `_bo' is not a level of `by' in the analysis sample"
                    }
                    exit 198
                }
                if `: list _bo_hit in _bo_new' {
                    noisily display as error "byorder(): `_bo' names a level that is already listed"
                    exit 198
                }
                local _bo_new "`_bo_new' `_bo_hit'"
            }
            forvalues g = 1/`ngroups' {
                if !`: list g in _bo_new' local _bo_new "`_bo_new' `g'"
            }
            tempvar _grp_new
            quietly gen int `_grp_new' = .
            local h = 0
            foreach g of local _bo_new {
                local ++h
                quietly replace `_grp_new' = `h' if `grpid' == `g'
                mata: st_local("_bo_lbl`h'", st_local("grplbl`g'"))
            }
            forvalues h = 1/`ngroups' {
                mata: st_local("grplbl`h'", st_local("_bo_lbl`h'"))
            }
            quietly replace `grpid' = `_grp_new'
            drop `_grp_new'
        }

        * Group labels stay literal (macval() at every use); _glbl# is the
        * graph copy, with macro characters encoded for graph's second parse.
        forvalues g = 1/`ngroups' {
            mata: st_local("_glbl`g'", subinstr(subinstr(st_local("grplbl`g'"), char(96), "{c 96}"), char(36), "{c 36}"))
        }

        * Skip p-value for single group
        if `ngroups' == 1 & "`pvalue'" != "" {
            display as text "(p-value skipped: only one group)"
            local pvalue ""
            local pval_text ""
        }

        * Time range; tmax() caps the plotted range only
        quietly summarize _t
        local tmax = strtrim(string(r(max), "%24.17g"))
        * Without tmax() nothing is cut (_t <= . holds for every record).
        local tmax_cmp = .
        if `tmax_user' < . {
            local tmax "`tmax_user'"
            * tmax_cmp: tmax() at the precision of the stset time variable,
            * for comparisons with _t (see _kmplot_times, stmatch).
            _kmplot_times, values("`tmax_user'") stmatch
            local tmax_cmp "`r(cmptimes)'"
        }
        * Exact administrative boundaries keep their order. A float-recorded
        * endpoint equal to tmax() at the data's precision also counts as a tie.
        local through_tmax "(_t <= `tmax_user' | _t == `tmax_cmp')"

        * =========================================================================
        * COMPETING EVENT INDICATOR
        * =========================================================================
        * A record is a competing event when _d == 0, compete() is true on it,
        * and stset exit() did not cut the record short.

        tempvar km_comp km_sall
        quietly gen byte `km_comp' = 0
        if `has_compete' {
            tempvar _cexp
            capture gen double `_cexp' = (`compete')
            if _rc {
                local _crc = _rc
                noisily display as error `"compete() is not a valid expression: `compete'"'
                exit `_crc'
            }
            quietly count if missing(`_cexp')
            if r(N) > 0 {
                noisily display as error "compete() evaluates to missing for `r(N)' observations"
                exit 416
            }
            quietly count if `_cexp' != 0 & _d == 1
            if r(N) > 0 {
                noisily display as error "compete() is true on `r(N)' records that are also stset failures; an event cannot be both the failure of interest and the competing event"
                exit 459
            }
            local _st_exit : char _dta[st_exit]
            local _st_exexp : char _dta[st_exexp]
            local _st_bt : char _dta[st_bt]
            local _cut ""
            if `"`_st_exit'"' != "" & `"`_st_exit'"' != "failure" {
                if substr(`"`_st_exit'"', 1, 5) == "time " & `"`_st_exexp'"' != "" {
                    * With id(), stset uses the subject's earliest exit,
                    * which may have come from another (even excluded) row.
                    * Compare the actual endpoint on the analysis time scale.
                    local _origin : char _dta[st_o]
                    local _scale : char _dta[st_s]
                    local _cut "& _t == (`_st_bt' - (`_origin')) / (`_scale')"
                }
                else {
                    noisily display as error `"compete() supports stset exit() only in the form exit(time exp); found exit(`_st_exit')"'
                    exit 198
                }
            }
            quietly replace `km_comp' = 1 if _d == 0 & `_cexp' != 0 `_cut'
            local _st_id_c : char _dta[st_id]
            if `"`_st_id_c'"' != "" {
                * Either event ends follow-up: the cumulative incidence is of
                * a subject's first event (Coviello and Boggess 2004, 103-104).
                * Any later record of the same subject, contiguous or after a
                * gap, is refused (the sample has no overlapping records).
                tempvar _cnext
                quietly bysort `_st_id_c' (_t0 _t): gen byte `_cnext' = (_n < _N)
                quietly count if `km_comp' & `_cnext'
                if r(N) > 0 {
                    noisily display as error "compete() is true on `r(N)' records that are followed by further follow-up for the same `_st_id_c'; a competing event must end follow-up"
                    exit 459
                }
                quietly count if _d == 1 & `_cnext'
                if r(N) > 0 {
                    noisily display as error "compete(): `r(N)' failure records are followed by further follow-up for the same `_st_id_c'; with compete(), the failure of interest must end follow-up (the cumulative incidence counts a subject's first event only)"
                    exit 459
                }
                drop `_cnext'
            }
            drop `_cexp'
            quietly count if `km_comp'
            local n_compete = r(N)
            if `n_compete' == 0 {
                display as text "(note: compete() is true on no records in the analysis sample; the cumulative incidence equals 1 minus the Kaplan-Meier estimate)"
            }
        }

        * =========================================================================
        * GENERATE KM ESTIMATES
        * =========================================================================

        * Sum each weighted risk set directly. Subtracting a large earlier
        * censor from a running total can wipe out the entire remaining arm.
        * Compensate products for medians so that an exact half is a crossing
        * even after thousands of small jumps, without a tolerance around .5
        * (float weights aside; see COMPUTE MEDIANS).
        local direct_km = !`has_compete' & ("`_st_wv'" != "" | "`median'" != "")
        tempvar km_f
        if `has_compete' | `direct_km' {
            local _cif_w ""
            if `"`_st_wv'"' != "" local _cif_w "wvar(`_st_wv')"
            local _cif_se "se(`km_se')"
            if `is_pweight' | (`has_compete' & "`st_wt'" == "iweight") local _cif_se ""
            local _outputs "generate(`km_s') sall(`km_sall')"
            if `direct_km' local _outputs "km generate(`km_f') sall(`km_s')"
            _kmplot_cif, grpvar(`grpid') compvar(`km_comp') ///
                `_outputs' `_cif_se' `_cif_w'
            if "`_cif_se'" == "" quietly gen double `km_se' = .
        }
        else if `ngroups' > 1 {
            quietly sts generate `km_s' = s, by(`grpid')
            quietly sts generate `km_se' = se(s), by(`grpid')
        }
        else {
            quietly sts generate `km_s' = s
            quietly sts generate `km_se' = se(s)
        }

        * sts generate carries the last Greenwood SE onto rows where S has
        * reached 0; -sts list- reports no SE there, and neither do we.
        quietly replace `km_se' = . if `km_s' == 0

        * Handle all-censored groups (no events -> S = 1)
        forvalues g = 1/`ngroups' {
            quietly count if `grpid' == `g' & !missing(`km_s')
            if r(N) == 0 {
                quietly replace `km_s' = 1 if `grpid' == `g'
            }
        }

        * =========================================================================
        * CONFIDENCE INTERVALS
        * =========================================================================

        if "`ci'" != "" & `has_compete' {
            quietly {
                gen double `km_lb' = .
                gen double `km_ub' = .
                * Bounds for the cumulative incidence F exist where 0 < F < 1.
                * loglog is the ln(-ln F) interval of stcompet (Choudhury 2002,
                * eq. 4): F^exp(-/+ z se / (F ln F)).
                local _fok "`km_s' > 0 & `km_s' < 1 & `km_se' > 0 & !missing(`km_se')"
                if "`citransform'" == "loglog" {
                    replace `km_lb' = `km_s' ^ exp(-`zcrit' * `km_se' / ///
                        (`km_s' * log(`km_s'))) if `_fok'
                    replace `km_ub' = `km_s' ^ exp(`zcrit' * `km_se' / ///
                        (`km_s' * log(`km_s'))) if `_fok'
                }
                else if "`citransform'" == "log" {
                    replace `km_lb' = `km_s' * exp(-`zcrit' * `km_se' / `km_s') if `_fok'
                    replace `km_ub' = `km_s' * exp(`zcrit' * `km_se' / `km_s') if `_fok'
                }
                else {
                    replace `km_lb' = `km_s' - `zcrit' * `km_se' if `_fok'
                    replace `km_ub' = `km_s' + `zcrit' * `km_se' if `_fok'
                }
                replace `km_lb' = 0 if `km_lb' < 0 & !missing(`km_lb')
                replace `km_ub' = 1 if `km_ub' > 1 & !missing(`km_ub')
            }
        }
        else if "`ci'" != "" {
            quietly {
                * Work on log(S) until the last step. Accumulated failure
                * mass distinguishes a tiny jump from a truly flat S = 1.
                tempvar logsurv
                gen double `logsurv' = log(`km_s') if `km_s' > 0
                if `direct_km' {
                    replace `logsurv' = ln1m(`km_f') if `km_s' > .75
                }
                local _sok "`logsurv' < 0 & `km_se' > 0 & !missing(`km_se')"
                gen double `km_lb' = .
                gen double `km_ub' = .

                if "`citransform'" != "plain" {
                    * Compute log survival limits before inverting them.
                    tempvar loglo loghi
                    local dz "`zcrit' * `km_se' / `km_s'"
                    if "`citransform'" == "loglog" {
                        * exp(-exp(7)) already rounds to zero. Capping the log
                        * cumulative hazard there keeps a wide interval finite.
                        local delta "`zcrit' * `km_se' / (`km_s' * abs(`logsurv'))"
                        gen double `loglo' = -exp(min(7, log(-`logsurv') + `delta')) if `_sok'
                        gen double `loghi' = -exp(log(-`logsurv') - `delta') if `_sok'
                    }
                    else {
                        gen double `loglo' = `logsurv' - `dz' if `_sok'
                        gen double `loghi' = min(0, `logsurv' + `dz') if `_sok'
                    }
                    if "`failure'" != "" {
                        * Reverse the endpoints without subtracting from 1.
                        replace `km_lb' = -expm1(`loghi') if `_sok'
                        replace `km_ub' = -expm1(`loglo') if `_sok'
                    }
                    else {
                        replace `km_lb' = exp(`loglo') if `_sok'
                        replace `km_ub' = exp(`loghi') if `_sok'
                    }
                    drop `loglo' `loghi'
                }
                else {
                    * Plain limits are symmetric on either plotting scale.
                    local center "`km_s'"
                    if "`failure'" != "" local center "-expm1(`logsurv')"
                    replace `km_lb' = max(0, `center' - `zcrit' * `km_se') if `_sok'
                    replace `km_ub' = min(1, `center' + `zcrit' * `km_se') if `_sok'
                }
                drop `logsurv'
            }
        }

        if "`failure'" != "" & !`has_compete' {
            * Accumulated jumps retain tiny probabilities lost in 1-S.
            if `direct_km' quietly replace `km_s' = cond(`km_s' > .75, `km_f', 1 - `km_s')
            else quietly replace `km_s' = 1 - `km_s' if !missing(`km_s')
        }

        * =========================================================================
        * CENSOR MARKS
        * =========================================================================

        if "`censor'" != "" | `"`saving'"' != "" {
            local _st_id : char _dta[st_id]
            if `"`_st_id'"' != "" {
                tempvar km_continues
                quietly bysort `_st_id' (_t0 _t): gen byte `km_continues' = ///
                    (_n < _N & _t0[_n + 1] <= _t & ///
                    `grpid'[_n + 1] == `grpid')
                quietly gen byte `km_cens' = ///
                    (_d == 0 & !`km_comp' & `km_continues' == 0 & !missing(`km_s'))
            }
            else {
                quietly gen byte `km_cens' = (_d == 0 & !`km_comp' & !missing(`km_s'))
            }
            if "`censor'" != "" & `censorthin' > 1 {
                tempvar _ccnt
                quietly bysort `grpid' (_t) : gen double `_ccnt' = ///
                    sum(`km_cens') if `km_cens' == 1
                quietly replace `km_cens' = 0 ///
                    if `km_cens' == 1 & mod(`_ccnt', `censorthin') != 0
            }
        }

        * =========================================================================
        * COMPUTE MEDIANS
        * =========================================================================

        local any_med = 0
        forvalues g = 1/`ngroups' {
            local median_`g' = .
        }

        if "`median'" != "" {
            * A weight stored as float is not the decimal that was typed: .4 is
            * .4000000059, enough to move S off an exact half. Where every
            * weight of a group is whole or a decimal of at most six digits
            * (a float holds those uniquely), repeat the sums with the weights
            * times a power of ten, which are whole numbers, and compare
            * exactly. Other fractions, such as 4/3, are known only to a
            * relative error e = 2^-24. It can move S by at most
            * 2*e*S*(-ln S), e*ln(2) at one half, so a curve that close is a
            * tie. Whole-number and double weights keep the exact comparison.
            local _med_s "`km_s'"
            local _wt_float = 0
            if `"`_st_wv'"' != "" {
                if "`: type `_st_wv''" == "float" {
                    quietly count if `_st_wv' != floor(`_st_wv')
                    local _wt_float = (r(N) > 0)
                }
            }
            if `_wt_float' {
                tempvar _wint _wdig _med_f _med_sall
                quietly gen double `_wint' = `_st_wv'
                quietly gen byte `_wdig' = 0 if `_st_wv' == floor(`_st_wv')
                forvalues k = 1/10 {
                    quietly replace `_wint' = round(`_st_wv' * 10^`k') ///
                        if missing(`_wdig') & abs(`_st_wv') * 10^`k' < 1e6 & ///
                        float(round(`_st_wv' * 10^`k') / 10^`k') == `_st_wv'
                    quietly replace `_wdig' = `k' ///
                        if missing(`_wdig') & `_wint' != `_st_wv'
                }
            }
            forvalues g = 1/`ngroups' {
                tempname _half`g'
                scalar `_half`g'' = 0.5
                if `_wt_float' {
                    quietly summarize `_wdig' if `grpid' == `g', meanonly
                    local _wk = r(max)
                    quietly count if `grpid' == `g' & missing(`_wdig')
                    local _exact = (r(N) == 0)
                    if `_exact' {
                        quietly replace `_wint' = `_wint' * 10^(`_wk' - `_wdig') ///
                            if `grpid' == `g'
                        * Whole numbers add exactly in double up to 2^53.
                        quietly summarize `_wint' if `grpid' == `g', meanonly
                        local _exact = (`_wk' == 0 | ///
                            r(N) * max(abs(r(min)), abs(r(max))) <= 2^53)
                    }
                    if !`_exact' {
                        quietly replace `_wint' = `_st_wv' if `grpid' == `g'
                        scalar `_half`g'' = 0.5 + ///
                            cond("`failure'" != "", -1, 1) * 2^-24 * ln(2)
                    }
                }
            }
            if `_wt_float' {
                _kmplot_cif, grpvar(`grpid') compvar(`km_comp') km ///
                    generate(`_med_f') sall(`_med_sall') wvar(`_wint')
                if "`failure'" != "" quietly replace `_med_sall' = 1 - `_med_sall'
                local _med_s "`_med_sall'"
            }
            forvalues g = 1/`ngroups' {
                if "`failure'" != "" {
                    * Failure: first time where F(t) >= 0.5
                    quietly summarize _t if `grpid' == `g' & ///
                        `_med_s' >= `_half`g'' & !missing(`_med_s') & _t > 0
                }
                else {
                    * Survival: first time where S(t) <= 0.5
                    quietly summarize _t if `grpid' == `g' & ///
                        `_med_s' <= `_half`g'' & !missing(`_med_s') & _t > 0
                }
                if r(N) > 0 {
                    local median_`g' = strtrim(string(r(min), "%24.17g"))
                }
            }
            matrix `medians_mat' = J(`ngroups', 2, .)
            matrix colnames `medians_mat' = group median
            forvalues g = 1/`ngroups' {
                matrix `medians_mat'[`g', 1] = `g'
                matrix `medians_mat'[`g', 2] = `median_`g''
            }
            local has_medians_mat = 1
            * Medians beyond tmax() are returned but not drawn, since the
            * plot stops there.
            local max_med = 0
            forvalues g = 1/`ngroups' {
                local _med_drawn`g' = (`median_`g'' < . & ///
                    (`median_`g'' <= `tmax_user' | `median_`g'' == `tmax_cmp'))
                if `_med_drawn`g'' {
                    local any_med = 1
                    if `median_`g'' > `max_med' local max_med = `median_`g''
                }
            }
        }

        * =========================================================================
        * Y AXIS: automatic range, or the numeric positions of a user ylabel()
        * =========================================================================

        local ylab_auto ""
        local ylab_ok = 0
        local ylab_lo = 0
        local ylab_hi = `plot_scale'
        quietly summarize `km_s' if `through_tmax', meanonly
        local _ytop = cond(r(N) > 0, r(max), 0)
        if "`ci'" != "" {
            quietly summarize `km_ub' if `through_tmax', meanonly
            if r(N) > 0 local _ytop = max(`_ytop', r(max))
        }
        if "`failure'" == "" local _ytop = 1
        if `any_med' local _ytop = max(`_ytop', 0.5)
        local _ytop = `_ytop' * `plot_scale'
        * ymax() can only widen the axis (Stata never clips), so a limit below
        * what is drawn is refused rather than reported as the axis used.
        if `ymax_user' < . & `_ytop' - `ymax_user' > 1e-12 * max(1, `_ytop') {
            local _ytop_s = strtrim(string(`_ytop', "%12.0g"))
            local _yscale_s = cond(`plot_scale' == 100, " on the percent scale", "")
            noisily display as error "ymax(`ymax_user') is below the plotted maximum, `_ytop_s'`_yscale_s' (curves, drawn confidence limits, and median lines up to tmax())"
            exit 198
        }
        if `"`ylabel'"' == "" {
            if "`failure'" == "" & `ymax_user' >= . {
                if `plot_scale' == 100 {
                    local ylab_auto "0(25)100, format(%3.0f) angle(0) nogrid"
                }
                else {
                    local ylab_auto "0(0.25)1, format(%4.2f) angle(0) nogrid"
                }
            }
            else {
                if `ymax_user' < . local _ytop = `ymax_user'
                if !(`_ytop' > 0) local _ytop = `plot_scale'
                _natscale 0 `_ytop' 5
                local _ydelta = r(delta)
                if `ymax_user' < . {
                    local _yhi = `ymax_user'
                }
                else {
                    local _yhi = `_ydelta' * ceil(`_ytop' / `_ydelta' - 1e-9)
                    * a multiple of the step is a short decimal (.6, not
                    * 6 * .1 = .6000000000000001)
                    local _yhi = real(string(`_yhi', "%21.15g"))
                }
                * Fixed decimals must distinguish adjacent ticks. Use a
                * compact exponent when a step needs many leading zeros.
                local _yfmt "%9.2e"
                if `_ydelta' >= 1e-6 {
                    local _ydec = 0
                    while `_ydec' < 8 & ///
                        abs(`_ydelta' * 10^`_ydec' - round(`_ydelta' * 10^`_ydec')) > 1e-10 {
                        local ++_ydec
                    }
                    local _yint = max(1, floor(log10(max(`_yhi', 1))) + 1)
                    local _ywid = `_yint' + `_ydec' + (`_ydec' > 0)
                    local _yfmt "%`_ywid'.`_ydec'f"
                }
                local _yhi_s = strtrim(string(`_yhi', "%12.0g"))
                local _ydel_s = strtrim(string(`_ydelta', "%12.0g"))
                local ylab_auto "0(`_ydel_s')`_yhi_s', format(`_yfmt') angle(0) nogrid"
                local ylab_hi = `_yhi'
            }
            local ylab_ok = 1
            local ymax_used = `ylab_hi'
        }
        else {
            _kmplot_ylabnums `macval(ylabel)'
            local _yl_hasopts = `_km_yl_hasopts'
            if `_km_yl_ok' {
                local ylab_ok = 1
                local ylab_lo = `_km_yl_lo'
                local ylab_hi = `_km_yl_hi'
            }
            else {
                local ylab_lo = 0
                local ylab_hi = `_ytop'
                if !(`ylab_hi' > `ylab_lo') local ylab_hi = `plot_scale'
            }
            local ymax_used = max(`ylab_hi', `_ytop')
            if `ymax_user' < . local ymax_used = max(`ylab_hi', `ymax_user')
        }

        local need_risktable_data = ("`risktable'" != "" | `"`risksaving'"' != "")
        if `need_risktable_data' {
            * Store group labels in dataset characteristics
            forvalues g = 1/`ngroups' {
                mata: st_global("_dta[_kmplot_grplbl`g']", st_local("grplbl`g'"))
            }

            * An xlabel() with sub-options only (leading comma), such as
            * xlabel(, angle(45)), labels timepoints() or the default grid,
            * both with and without tmax().
            if `"`macval(xlabel)'"' != "" {
                gettoken _xl_first : xlabel, parse(",") quotes
                if `"`macval(_xl_first)'"' == "," {
                    if "`timepoints'" != "" {
                        local _xl_pos "`timepoints'"
                    }
                    else if `tmax_user' < . {
                        local _xl_pos "`tmax_grid'"
                        local timepoints "`tmax_grid'"
                    }
                    else {
                        if `tmax' <= 0 {
                            local _xl_pos "0"
                        }
                        else {
                            local _tg_step = `tmax' / 5
                            if `_tg_step' >= 100      local _tg_step = round(`_tg_step', 50)
                            else if `_tg_step' >= 10  local _tg_step = round(`_tg_step', 5)
                            else if `_tg_step' >= 1   local _tg_step = round(`_tg_step', 1)
                            else                      local _tg_step = round(`_tg_step', 0.5)
                            if `_tg_step' <= 0 local _tg_step = `tmax' / 5
                            if `_tg_step' <= 0 local _tg_step = `tmax'
                            _kmplot_times, values("0(`_tg_step')`tmax'")
                            local _xl_pos "`r(times)'"
                        }
                        local timepoints "`_xl_pos'"
                    }
                    local xlabel `"`_xl_pos'`macval(xlabel)'"'
                }
            }

            * If the user supplies explicit x-axis positions with risktable(),
            * use them as the default risk-table timepoints so counts and labels align.
            * The positions are the numbers before the first comma outside
            * quoted label text.  A drawn table whose columns cannot be put
            * under the labels (#, minmax, none) is refused.
            if `"`macval(xlabel)'"' != "" {
                _kmplot_ylabnums `macval(xlabel)'
                local _xl_hasopts = `_km_yl_hasopts'
            }
            if "`timepoints'" == "" & `"`macval(xlabel)'"' != "" {
                local _xl_ok = 0
                if `"`_km_yl_nums'"' != "" {
                    capture _kmplot_times, values(`"`_km_yl_nums'"')
                    if _rc == 0 {
                        local timepoints `r(times)'
                        local _xl_ok = 1
                    }
                }
                if !`_xl_ok' & "`risktable'" != "" {
                    noisily display as error "with risktable, xlabel() must give numeric positions (a numlist, optionally with label text), or specify timepoints()"
                    exit 198
                }
                if `_xl_ok' {
                    foreach _tp of local timepoints {
                        if `_tp' < 0 {
                            noisily display as error "xlabel() position `_tp' is negative; risk-table times must be nonnegative"
                            exit 198
                        }
                    }
                }
                if `_xl_ok' & `tmax_user' < . {
                    foreach _tp of local timepoints {
                        if `_tp' > `tmax_user' {
                            noisily display as error "xlabel() position `_tp' is beyond tmax(`tmax_user'); risk-table times must not exceed tmax(), so drop it or specify timepoints()"
                            exit 198
                        }
                    }
                }
            }

            local tp_opt ""
            if "`timepoints'" != "" {
                local tp_opt "timepoints(`timepoints')"
            }
            local rt_height_opt "riskheight(`riskheight')"
            local rt_xtitle_opt ""
            if `"`macval(xtitle)'"' != "" {
                local rt_xtitle_opt `"xtitle(`macval(_plot_xtitle)') xtopts(`macval(_sub_xtitle)') xtsize(`_size_xtitle')"'
            }
            * Give both panels a suboption list. A quoted label can contain
            * commas, so only the unquoted delimiter found above counts.
            * Add default labsize(small) and noticks only when the user did
            * not supply them (Stata rejects repeated labsize() in xlabel()).
            local rt_xlabel_opt ""
            local _xl_has_noticks = 0
            if `"`macval(xlabel)'"' != "" {
                if !`_xl_hasopts' {
                    local rt_xspec `"`macval(xlabel)', labsize(small) noticks"'
                    local _xl_has_noticks = 1
                }
                else {
                    local _xl_left ""
                    local _xl_right ""
                    local _xl_rest `"`macval(xlabel)'"'
                    while `"`macval(_xl_rest)'"' != "" {
                        gettoken _xl_tok _xl_rest : _xl_rest, parse(" ,") quotes
                        if `"`macval(_xl_tok)'"' == "," {
                            local _xl_right `"`macval(_xl_rest)'"'
                            continue, break
                        }
                        if `"`macval(_xl_tok)'"' == "" continue
                        local _xl_left `"`macval(_xl_left)' `macval(_xl_tok)'"'
                    }
                    local _xl_def ""
                    if !ustrregexm(lower(`"`macval(_xl_right)'"'), "(^|[^a-z_])labs(i(ze?)?)?[ ]*\(") {
                        local _xl_def "labsize(small)"
                    }
                    if !ustrregexm(lower(`"`macval(_xl_right)'"'), "(^|[^a-z_])(no)?ticks?($|[^a-z_])") {
                        local _xl_def "`_xl_def' noticks"
                        local _xl_has_noticks = 1
                    }
                    else if ustrregexm(lower(`"`macval(_xl_right)'"'), "(^|[^a-z_])noticks?($|[^a-z_])") {
                        local _xl_has_noticks = 1
                    }
                    local rt_xspec `"`macval(_xl_left)', `_xl_def' `macval(_xl_right)'"'
                }
                local rt_xlabel_opt `"xlabel(`macval(rt_xspec)')"'
            }
            local rt_ylabel_opt "ylabel(`ylab_auto')"
            if `"`macval(ylabel)'"' != "" {
                local rt_yspec `"`macval(ylabel)'"'
                if !`_yl_hasopts' local rt_yspec `"`macval(rt_yspec)',"'
                local rt_ylabel_opt `"ylabel(`macval(rt_yspec)')"'
            }

            * Reload the installed helper so an older in-memory definition cannot
            * survive a package update and mix layouts with the current command.
            capture findfile _kmplot_risktable.ado
            if _rc {
                noisily display as error "_kmplot_risktable.ado not found; reinstall kmplot"
                exit 111
            }
            local rt_helper_file `"`r(fn)'"'
            capture program drop _kmplot_risktable
            run `"`rt_helper_file'"'

            * riskcompact is a synonym for riskevents
            local rt_flags ""
            if "`riskcompact'" != "" | "`riskevents'" != "" {
                local rt_flags "`rt_flags' events"
            }
            if "`riskmono'" != "" local rt_flags "`rt_flags' mono"
            local rt_ylabhi_opt ""
            if `ylab_ok' local rt_ylabhi_opt "ylabhi(`ylab_hi')"
            char _dta[_kmplot_masktext]
            local rt_mask_opt ""
            if `riskmask_k' > 0 {
                mata: st_global("_dta[_kmplot_masktext]", st_local("riskmask_text"))
                local rt_mask_opt "mask(`riskmask_k')"
            }

            * Kept for a second call: kmplot may redraw the risk panel with a
            * wider title margin once it has measured both panels.  Rows added
            * after this point (plot anchors, band rows) are not in the sample.
            local _km_rt_args `"grpvar(`grpid') ngroups(`ngroups') colors(`colors') scheme(`scheme') xmax(`tmax') `tp_opt' graphname(`_kmplot_risk_graph') `macval(rt_xtitle_opt)' `macval(rt_xlabel_opt)' `macval(rt_ylabel_opt)' `rt_height_opt' `rt_flags' compvar(`km_comp') riskweight(`riskweight') `rt_mask_opt' regionopts(`macval(_km_region_only)') `rt_ylabhi_opt' callerversion("1.0.6") toptimeaxis"'
            tempvar _km_rt_row
            quietly gen byte `_km_rt_row' = 1
            _kmplot_risktable, `macval(_km_rt_args)'
            matrix `risktable_mat' = r(risktable)
            matrix `risktable_w_mat' = r(risktable_w)
            matrix `risktable_f_mat' = r(risktable_flag)
            local has_risktable_mat = 1
            local risk_timepoints "`r(timepoints)'"
            local n_timepoints = r(n_timepoints)
            * The height applies only to a drawn table; risksaving() alone
            * draws none, so no height is reported.
            if "`risktable'" != "" local riskheight_used = r(riskheight)
            local risk_plot_left = r(plot_margin_left)
            local risk_plot_right = r(plot_margin_right)
            local risk_row_offset = r(row_offset)
            local risk_row_labgap = r(row_labgap)
            local risk_title_gap = r(title_gap)
            * A helper left over in memory from an older install returns
            * fewer scalars; the layout options would then be built with
            * missing values and Stata would warn about gsize(.) rather
            * than fail.  Refuse the plot instead.
            if missing(`risk_plot_left', `risk_plot_right', ///
                `risk_row_offset', `risk_row_labgap', `risk_title_gap') {
                noisily display as error "kmplot installation contains inconsistent command and helper versions; reinstall kmplot"
                exit 498
            }
        }

        * =========================================================================
        * ADD TIME-ZERO ANCHORS
        * =========================================================================

        quietly gen byte `km_anchor' = 0
        local N_cur = _N
        quietly set obs `=`N_cur' + `ngroups''

        forvalues g = 1/`ngroups' {
            local row = `N_cur' + `g'
            quietly replace `grpid' = `g' in `row'
            quietly replace _t = 0 in `row'
            if "`failure'" != "" {
                quietly replace `km_s' = 0 in `row'
            }
            else {
                quietly replace `km_s' = 1 in `row'
            }
            if "`censor'" != "" {
                quietly replace `km_cens' = 0 in `row'
            }
            if `"`saving'"' != "" & "`censor'" == "" {
                quietly replace `km_cens' = 0 in `row'
            }
            quietly replace `km_anchor' = 1 in `row'
            if `has_compete' quietly replace `km_sall' = 1 in `row'
        }

        sort `grpid' _t

        * tmax(): carry each curve that continues past tmax() to exactly
        * tmax() with a plot-only row (dropped before saving()), and draw
        * nothing beyond it.
        tempvar km_tend km_inplot km_obs_t
        quietly gen byte `km_tend' = 0
        if `tmax_user' < . {
            quietly gen long `km_obs_t' = _n
            local _N_t = _N
            forvalues g = 1/`ngroups' {
                quietly count if `grpid' == `g' & `km_anchor' == 0 & !`through_tmax'
                if r(N) == 0 continue
                quietly summarize `km_obs_t' if `grpid' == `g' & ///
                    `through_tmax' & !missing(`km_s'), meanonly
                if r(N) == 0 continue
                local _src = r(max)
                if _t[`_src'] >= `tmax_user' continue
                local ++_N_t
                quietly set obs `_N_t'
                quietly replace `grpid' = `g' in `_N_t'
                quietly replace _t = `tmax_user' in `_N_t'
                foreach _v in `km_s' `km_se' `km_lb' `km_ub' `km_sall' {
                    capture confirm variable `_v'
                    if _rc == 0 quietly replace `_v' = `_v'[`_src'] in `_N_t'
                }
                capture confirm variable `km_cens'
                if _rc == 0 quietly replace `km_cens' = 0 in `_N_t'
                quietly replace `km_anchor' = 0 in `_N_t'
                quietly replace `km_tend' = 1 in `_N_t'
            }
            drop `km_obs_t'
            sort `grpid' _t `km_tend'
            quietly gen byte `km_inplot' = `through_tmax'
        }
        else {
            quietly gen byte `km_inplot' = 1
        }

        * =========================================================================
        * LANDMARK ESTIMATES
        * =========================================================================

        if "`landmark'" != "" {
            _kmplot_times, values("`landmark'") stmatch
            local landmark_cmp "`r(cmptimes)'"
            tempvar km_lm_obs
            quietly gen long `km_lm_obs' = _n
            local n_landmarks : word count `landmark'
            matrix `landmarks_mat' = J(`=`ngroups' * `n_landmarks'', 5, .)
            matrix colnames `landmarks_mat' = group time estimate lower upper
            local _lm_row = 0
            forvalues g = 1/`ngroups' {
                quietly summarize _t if `grpid' == `g' & `km_anchor' == 0 & !`km_tend', meanonly
                tempname lm_max
                scalar `lm_max' = r(max)
                forvalues _lmk = 1/`n_landmarks' {
                    local tp : word `_lmk' of `landmark'
                    local tc : word `_lmk' of `landmark_cmp'
                    local ++_lm_row
                    matrix `landmarks_mat'[`_lm_row', 1] = `g'
                    matrix `landmarks_mat'[`_lm_row', 2] = `tp'
                    quietly summarize `km_lm_obs' if `grpid' == `g' & ///
                        (_t <= `tp' | _t == `tc') & !`km_tend' & !missing(`km_s'), meanonly
                    if r(N) > 0 {
                        local _lm_obs = r(max)
                        * Past the group's last time the curve is known only
                        * if it has reached its end state: S = 0 (F = 1), or
                        * all-cause survival 0 for a cumulative incidence.
                        local supported = scalar(`lm_max') >= `tp' | scalar(`lm_max') == `tc'
                        if !`supported' & `tc' < scalar(`lm_max') {
                            * An exact censor can lie between the final float
                            * event and the nominal time to which that event belongs.
                            quietly count if `grpid' == `g' & !`km_anchor' & !`km_tend' & _t == `tc'
                            local supported = r(N) > 0
                        }
                        if !`supported' {
                            if `has_compete' {
                                if `km_sall'[`_lm_obs'] != 0 continue
                            }
                            else if `km_s'[`_lm_obs'] != ("`failure'" != "") continue
                        }
                        matrix `landmarks_mat'[`_lm_row', 3] = `km_s'[`_lm_obs']
                        if "`ci'" != "" {
                            if !missing(`km_lb'[`_lm_obs']) {
                                matrix `landmarks_mat'[`_lm_row', 4] = `km_lb'[`_lm_obs']
                            }
                            if !missing(`km_ub'[`_lm_obs']) {
                                matrix `landmarks_mat'[`_lm_row', 5] = `km_ub'[`_lm_obs']
                            }
                        }
                    }
                }
            }
            local has_landmarks_mat = 1
        }

        * Median annotation note: "Median: x" for one group, and
        * "Median: label: x; label: y" when by() is used
        local med_note ""
        if "`median'" != "" & "`medianannotate'" != "" {
            local med_parts ""
            forvalues g = 1/`ngroups' {
                if `median_`g'' < . {
                    local mfmt : display `median_format' `median_`g''
                    local mfmt = strtrim("`mfmt'")
                }
                else {
                    local mfmt "NR"
                }
                if `ngroups' > 1 {
                    local med_sep ""
                    if `g' > 1 local med_sep "; "
                    local med_parts `"`macval(med_parts)'`med_sep'`macval(_glbl`g')': `mfmt'"'
                }
                else {
                    local med_parts "`mfmt'"
                }
            }
            local med_note `"Median: `med_parts'"'
        }

        * =========================================================================
        * STEPPED CONFIDENCE-BAND COORDINATES
        * =========================================================================
        * rarea interpolates linearly between points and would cut diagonally across
        * the KM step function. Build explicit stepped coordinates in dedicated
        * columns so the shaded band tracks the staircase: at each event time carry
        * the previous bound forward (horizontal segment), then step to the new
        * bound (vertical riser). Drawn in data order (no sort).

        * Drawn bounds.  The stored bounds stay missing where the curve has
        * reached S = 0 (F = 1 in failure mode), as in -sts list-, but the
        * interval on [t(k-1), t(k)) belongs to S(t(k-1)) > 0.  As -sts graph-
        * does, the drawn band and CI lines carry the last bounds to the time
        * the curve reaches 0, so they end where the curve ends.
        tempvar km_y
        quietly gen double `km_y' = `km_s' * `plot_scale'
        if "`ci'" != "" {
            tempvar plb pub cseen cend cendn cendt clb cub
            quietly {
                gen double `plb' = `km_lb'
                gen double `pub' = `km_ub'
                local s_end = cond("`failure'" != "", 1, 0)
                bysort `grpid' (_t): gen long `cseen' = ///
                    sum(!missing(`km_lb', `km_ub'))
                by `grpid': gen byte `cend' = (`km_s' == `s_end' & ///
                    missing(`km_lb', `km_ub') & `cseen' > 0)
                by `grpid': gen long `cendn' = sum(`cend')
                by `grpid': gen double `cendt' = _t if `cend' & `cendn' == 1
                by `grpid': replace `cendt' = `cendt'[_n - 1] if missing(`cendt')
                gen double `clb' = `km_lb'
                gen double `cub' = `km_ub'
                by `grpid': replace `clb' = `clb'[_n - 1] if missing(`clb')
                by `grpid': replace `cub' = `cub'[_n - 1] if missing(`cub')
                replace `plb' = `clb' if `cend' & _t == `cendt'
                replace `pub' = `cub' if `cend' & _t == `cendt'
                drop `cseen' `cend' `cendn' `cendt' `clb' `cub'
                replace `plb' = `plb' * `plot_scale'
                replace `pub' = `pub' * `plot_scale'
            }
        }

        if "`ci'" != "" & "`cistyle'" == "band" {
            tempvar bgrp btime blo bhi btag
            * Use source row indices; event times and bounds never pass through text.
            quietly bysort `grpid' _t: gen byte `btag' = ///
                (_n == 1 & !missing(`plb', `pub') & `km_inplot' == 1)
            quietly count if `btag'
            local band_pts = 2 * r(N)
            if `band_pts' > 0 {
                local _bbase = _N
                quietly set obs `=`_bbase' + `band_pts''
                quietly gen double `btime' = .
                quietly gen double `blo' = .
                quietly gen double `bhi' = .
                quietly gen long `bgrp' = .
                local _br = `_bbase'
                local _prev = 0
                forvalues _src = 1/`_bbase' {
                    if `btag'[`_src'] != 1 continue
                    local ++_br
                    quietly replace `bgrp' = `grpid'[`_src'] in `_br'
                    quietly replace `btime' = _t[`_src'] in `_br'
                    local _carry = `_src'
                    if `_prev' > 0 {
                        if `grpid'[`_prev'] == `grpid'[`_src'] local _carry = `_prev'
                    }
                    quietly replace `blo' = `plb'[`_carry'] in `_br'
                    quietly replace `bhi' = `pub'[`_carry'] in `_br'
                    local ++_br
                    quietly replace `bgrp' = `grpid'[`_src'] in `_br'
                    quietly replace `btime' = _t[`_src'] in `_br'
                    quietly replace `blo' = `plb'[`_src'] in `_br'
                    quietly replace `bhi' = `pub'[`_src'] in `_br'
                    local _prev = `_src'
                }
                local has_stepband = 1
            }
        }

        * =========================================================================
        * BUILD TWOWAY COMMAND
        * =========================================================================

        local tw_layers ""
        local legend_offset = 0

        * --- CI bands (behind everything); stepped to track the KM staircase ---
        if "`ci'" != "" & "`cistyle'" == "band" & `has_stepband' {
            forvalues g = 1/`ngroups' {
                local colidx = mod(`g' - 1, `ncolors') + 1
                local col : word `colidx' of `colors'
                if "`col'" == "" local col "black"
                * ciopacity() sets the band's opacity; drop any opacity the
                * user gave the line colour so the two are not stacked.
                local bcol = regexr("`col'", "%[0-9.]+", "")
                local tw_layers `"`macval(tw_layers)' (rarea `bhi' `blo' `btime' if `bgrp' == `g', fcolor("`bcol'%`ciopacity'") lwidth(none))"'
            }
            local legend_offset = `ngroups'
        }

        * --- KM step lines ---
        forvalues g = 1/`ngroups' {
            local colidx = mod(`g' - 1, `ncolors') + 1
            local col : word `colidx' of `colors'
            if "`col'" == "" local col "black"
            local npatterns : word count `lpattern'
            if `npatterns' > 0 {
                local patidx = mod(`g' - 1, `npatterns') + 1
                local pat : word `patidx' of `lpattern'
            }
            else {
                local pat "solid"
            }
            local tw_layers `"`macval(tw_layers)' (line `km_y' _t if `grpid' == `g' & !missing(`km_y') & `km_inplot' == 1, lcolor("`col'") lwidth(`lwidth') lpattern(`pat') sort connect(J))"'
        }

        * --- CI lines (alternative to bands) ---
        if "`ci'" != "" & "`cistyle'" == "line" {
            forvalues g = 1/`ngroups' {
                local colidx = mod(`g' - 1, `ncolors') + 1
                local col : word `colidx' of `colors'
                if "`col'" == "" local col "black"
                local tw_layers `"`macval(tw_layers)' (line `plb' _t if `grpid' == `g' & !missing(`plb') & `km_inplot' == 1, lcolor("`col'") lwidth(thin) lpattern(dash) sort connect(J))"'
                local tw_layers `"`macval(tw_layers)' (line `pub' _t if `grpid' == `g' & !missing(`pub') & `km_inplot' == 1, lcolor("`col'") lwidth(thin) lpattern(dash) sort connect(J))"'
            }
        }

        * --- Censor marks ---
        if "`censor'" != "" {
            forvalues g = 1/`ngroups' {
                local colidx = mod(`g' - 1, `ncolors') + 1
                local col : word `colidx' of `colors'
                if "`col'" == "" local col "black"
                local tw_layers `"`macval(tw_layers)' (scatter `km_y' _t if `grpid' == `g' & `km_cens' == 1 & `km_inplot' == 1, msymbol(pipe) mcolor("`col'") msize(medsmall))"'
            }
        }

        * --- Median reference lines ---
        if "`median'" != "" {
            * Single subtle horizontal reference at y=0.5
            if `any_med' {
                * Thin horizontal line from x=0 to just past the rightmost
                * median, and not past tmax()
                local _med_hend = `max_med' * 1.05
                if `tmax_user' < . local _med_hend = min(`_med_hend', `tmax_user')
                local tw_layers `"`macval(tw_layers)' (pci `=0.5 * `plot_scale'' 0 `=0.5 * `plot_scale'' `_med_hend', lcolor(gs12) lpattern(shortdash) lwidth(vthin))"'
            }
            * Short vertical drop at each group's median
            forvalues g = 1/`ngroups' {
                if `_med_drawn`g'' {
                    local colidx = mod(`g' - 1, `ncolors') + 1
                    local col : word `colidx' of `colors'
                    if "`col'" == "" local col "black"
                    local tw_layers `"`macval(tw_layers)' (pci 0 `median_`g'' `=0.5 * `plot_scale'' `median_`g'', lcolor("`col'") lpattern(shortdash) lwidth(vthin))"'
                }
            }
        }

        * --- Legend ---
        local legend_items ""
        forvalues g = 1/`ngroups' {
            local elem = `legend_offset' + `g'
            local legend_items `"`macval(legend_items)' `elem' `"`macval(_glbl`g')'"'"'
        }
        * The corner kmplot places the legend in; empty when there is none
        * or when a legend() without legendpos() places it.
        local _km_legcorner ""
        if `ngroups' == 1 & `"`legend'"' == "" {
            local legend_cmd "legend(off)"
        }
        else if `"`legend'"' != "" {
            * A legend() that only places or styles the legend would otherwise
            * show Stata's default keys, which here are the temporary variables'
            * names.  Unless it names its own keys, lead with the group keys;
            * legend() is merged-implicit, so the user's spec merges on top.
            local legend_cmd `"legend(`legend')"'
            * Quoted text (titles, key labels) is not option syntax.
            mata: st_local("_km_lg", ustrregexra(ustrregexra(strlower(st_local("legend")), char(96) + `"".*?""' + char(39), ""), `""[^"]*""', ""))
            local _km_lg_raw `"`macval(_km_lg)'"'
            * Only top-level options count: collapse every parenthesised
            * argument, innermost first, so title("x", pos(6)) reads as
            * title<> and cannot pass for the legend's own position().
            local _km_lg_prev ""
            while `"`macval(_km_lg)'"' != `"`macval(_km_lg_prev)'"' {
                local _km_lg_prev `"`macval(_km_lg)'"'
                local _km_lg = ustrregexra(`"`macval(_km_lg)'"', "\([^()]*\)", "<>")
            }
            if !ustrregexm(`"`macval(_km_lg)'"', "(^|[^a-z_])(order|label|lastlabel)[ ]*<>") {
                local legend_cmd `"legend(order(`macval(legend_items)')) `macval(legend_cmd)'"'
            }
            * legendpos() with legend(): place it in that corner, inside the
            * plot; the user's own position() or ring() still wins.
            if `_km_legpos_given' & !ustrregexm(`"`macval(_km_lg)'"', "(^|[^a-z_])off($|[^a-z_])") {
                local legend_cmd `"legend(position(`_km_legclock') ring(0) cols(1)) `macval(legend_cmd)'"'
                * The legend stays in that corner unless the user's legend()
                * moves it: its own position(), or a ring() other than 0
                * (outside the plot).  ring(0) alone keeps the corner.
                local _km_legcorner "`legendpos'"
                if ustrregexm(`"`macval(_km_lg)'"', "(^|[^a-z_])pos(i(t(i(on?)?)?)?)?[ ]*<>") {
                    local _km_legcorner ""
                }
                if ustrregexm(`"`macval(_km_lg)'"', "(^|[^a-z_])ring[ ]*<>") & ///
                    !ustrregexm(`"`macval(_km_lg_raw)'"', "(^|[^a-z_])ring[ ]*\([ ]*0*[ ]*\)") {
                    local _km_legcorner ""
                }
            }
        }
        else {
            local legend_cmd `"legend(order(`macval(legend_items)') cols(1) position(`_km_legclock') ring(0) size(vsmall) region(lcolor(none) fcolor(none)) symxsize(8) keygap(1))"'
            local _km_legcorner "`legendpos'"
        }
        * The p-value text has a corner of its own (bottomright by default).
        * Never share one with the legend: an explicit clash is an error, and
        * whichever of the two kmplot placed moves to the next corner the
        * curves leave empty -- top left, then bottom right, for rising
        * failure and incidence curves; bottom left, then top right, for
        * falling survival curves.
        if "`pvalue'" != "" & `"`pvalueat'"' == "" & "`_km_legcorner'" == "`pvaluepos'" {
            if `_km_pvpos_given' & `_km_legpos_given' {
                noisily display as error "legendpos() and pvaluepos() may not name the same corner"
                exit 198
            }
            local _km_free "bottomleft topright topleft bottomright"
            if `has_compete' | "`failure'" != "" local _km_free "topleft bottomright topright bottomleft"
            local _km_taken "`pvaluepos'"
            foreach _km_c of local _km_free {
                if "`_km_c'" != "`_km_taken'" {
                    local _km_next "`_km_c'"
                    continue, break
                }
            }
            if `_km_pvpos_given' {
                * the legend's corner was automatic: move the legend
                local legendpos "`_km_next'"
                local _km_legclock = cond("`legendpos'" == "topleft", 11, ///
                    cond("`legendpos'" == "topright", 1, cond("`legendpos'" == "bottomleft", 7, 5)))
                local legend_cmd `"legend(order(`macval(legend_items)') cols(1) position(`_km_legclock') ring(0) size(vsmall) region(lcolor(none) fcolor(none)) symxsize(8) keygap(1))"'
                local _km_legcorner "`legendpos'"
            }
            else {
                local pvaluepos "`_km_next'"
            }
        }

        * Graph's internal parser expands macros again. Encode macro delimiters
        * only in graph copies; the returned labels retain the original bytes.
        * (Titles were encoded when parsed; see _kmplot_textopt.)
        foreach _label in pval_text {
            mata: st_local("_plot_"+st_local("_label"), subinstr(subinstr(st_local(st_local("_label")), char(96), "{c 96}"), char(36), "{c 36}"))
        }

        * --- Global options ---
        local tw_opts ""

        local _tsz_title = cond("`_size_title'" == "", "medium", "`_size_title'")
        local _tsz_subtitle = cond("`_size_subtitle'" == "", "small", "`_size_subtitle'")
        local _tsz_xtitle = cond("`_size_xtitle'" == "", "small", "`_size_xtitle'")
        local _tsz_ytitle = cond("`_size_ytitle'" == "", "small", "`_size_ytitle'")
        local _tsz_note = cond("`_size_note'" == "", "vsmall", "`_size_note'")
        if `"`macval(title)'"' != "" {
            local tw_opts `"`macval(tw_opts)' title(`macval(_plot_title)', size(`_tsz_title') `macval(_sub_title)')"'
        }
        if `"`macval(subtitle)'"' != "" {
            local tw_opts `"`macval(tw_opts)' subtitle(`macval(_plot_subtitle)', size(`_tsz_subtitle') `macval(_sub_subtitle)')"'
        }
        * With a risk table the y title keeps the risk panel's minimum title
        * gap (2, as in _kmplot_risktable), as through 1.0.1 with short group
        * labels; kmplot pads its left margin below to align the panels.
        local ytitle_margin ""
        if "`risktable'" != "" {
            local ytitle_margin "margin(r=2)"
        }
        local tw_opts `"`macval(tw_opts)' xtitle(`macval(_plot_xtitle)', size(`_tsz_xtitle') `macval(_sub_xtitle)') ytitle(`macval(_plot_ytitle)', size(`_tsz_ytitle') `ytitle_margin' `macval(_sub_ytitle)')"'

        if `"`macval(ylabel)'"' != "" {
            local tw_opts `"`macval(tw_opts)' ylabel(`macval(ylabel)')"'
        }
        else {
            local tw_opts `"`macval(tw_opts)' ylabel(`ylab_auto')"'
        }
        if `ymax_user' < . {
            local tw_opts `"`macval(tw_opts)' yscale(range(0 `ymax_user'))"'
        }
        if `tmax_user' < . & "`risktable'" == "" {
            local tw_opts `"`macval(tw_opts)' xscale(range(0 `tmax_user'))"'
            * range() only widens an axis: left to Stata's default labels,
            * tmax(12) was drawn as 0 5 10 15.  Label the default grid, so the
            * axis ends at tmax() and matches the same plot with risktable.
            if `"`macval(xlabel)'"' == "" {
                local tw_opts `"`macval(tw_opts)' xlabel(`tmax_grid')"'
            }
        }

        if `"`macval(xlabel)'"' != "" & "`risktable'" == "" {
            local tw_opts `"`macval(tw_opts)' xlabel(`macval(xlabel)')"'
        }

        * Note
        if `"`macval(note)'"' != "" {
            local tw_opts `"`macval(tw_opts)' note(`macval(_plot_note)', size(`_tsz_note') `macval(_sub_note)')"'
        }
        else if `"`macval(med_note)'"' != "" & "`risktable'" == "" {
            * Only show median note when no risktable (avoids clutter between graphs)
            local tw_opts `"`macval(tw_opts)' note(`"`macval(med_note)'"', size(vsmall) color(gs5))"'
        }

        * P-value text annotation
        if `"`macval(_plot_pval_text)'"' != "" {
            if `"`pvalueat'"' != "" {
                local p_place "`pvalue_place'"
                local p_y "`pvalue_y'"
                local p_x "`pvalue_x'"
            }
            else {
                * Keyword positions sit 5% inside the drawn y range, with the
                * text growing away from the nearer x axis edge.  text() at a
                * coordinate outside the axis range is not drawn, and
                * ylabel()/yscale(range()) can only widen that range, so the
                * union of the plotted values and the ylabel() numlist is
                * always on the axis.
                quietly summarize `km_y' if `km_inplot' == 1, meanonly
                local p_ylo = r(min)
                local p_yhi = r(max)
                * Both CI styles draw the same bounds on the visible rows.
                if "`ci'" != "" {
                    foreach _pv in `plb' `pub' {
                        quietly summarize `_pv' if `km_inplot' == 1, meanonly
                        if r(N) > 0 {
                            local p_ylo = min(`p_ylo', r(min))
                            local p_yhi = max(`p_yhi', r(max))
                        }
                    }
                }
                if `ymax_user' < . {
                    local p_ylo = min(`p_ylo', 0)
                    local p_yhi = max(`p_yhi', `ymax_user')
                }
                if `any_med' {
                    local p_ylo = min(`p_ylo', 0)
                    local p_yhi = max(`p_yhi', 0.5 * `plot_scale')
                }
                local p_lab_ok = `ylab_ok'
                local p_lab_lo = `ylab_lo'
                local p_lab_hi = `ylab_hi'
                if `p_lab_ok' {
                    local p_ylo = min(`p_ylo', `p_lab_lo')
                    local p_yhi = max(`p_yhi', `p_lab_hi')
                }
                if !(`p_yhi' > `p_ylo') {
                    local p_ylo = min(`p_ylo', 0)
                    local p_yhi = max(`p_yhi', `plot_scale')
                }
                local p_ytop = `p_yhi' - 0.05 * (`p_yhi' - `p_ylo')
                local p_ybot = `p_ylo' + 0.05 * (`p_yhi' - `p_ylo')
                if "`pvaluepos'" == "topleft" {
                    local p_y = `p_ytop'
                    local p_x = `tmax' * 0.05
                    local p_place "e"
                }
                else if "`pvaluepos'" == "bottomleft" {
                    local p_y = `p_ybot'
                    local p_x = `tmax' * 0.05
                    local p_place "ne"
                }
                else if "`pvaluepos'" == "bottomright" {
                    local p_y = `p_ybot'
                    local p_x = `tmax' * 0.98
                    local p_place "nw"
                }
                else {
                    * topright (fallthrough)
                    local p_y = `p_ytop'
                    local p_x = `tmax' * 0.95
                    local p_place "w"
                }
                local pvalue_y = `p_y'
                local pvalue_x = `p_x'
                local pvalue_place "`p_place'"
            }
            local tw_opts `"`macval(tw_opts)' text(`p_y' `p_x' `"`macval(_plot_pval_text)'"', placement(`p_place') size(vsmall) color(gs5))"'
        }

        if "`aspectratio'" != "" {
            local tw_opts `"`macval(tw_opts)' aspectratio(`aspectratio')"'
        }

        local tw_opts `"`macval(tw_opts)' scheme(`scheme') `legend_cmd'"'

        * Passthrough options
        if `"`macval(options)'"' != "" {
            local tw_opts `"`macval(tw_opts)' `macval(options)'"'
        }

        * =========================================================================
        * EXECUTE PLOT
        * =========================================================================

        if "`risktable'" != "" {
            * Match the risk panel's axis and plot-region geometry.  Invisible
            * labels reserve the same endpoint space while the visible labels sit
            * above the risk table.
            if `"`macval(xlabel)'"' != "" {
                local _rt_mn_nt = cond(`_xl_has_noticks', "", "noticks")
                local rt_main_xlabel `"xlabel(`macval(rt_xspec)' nogrid `_rt_mn_nt' labcolor(none))"'
            }
            else {
                local rt_main_xlabel "xlabel(`risk_timepoints', labsize(small) noticks nogrid labcolor(none))"
            }
            local rt_main_base `"xtitle("") `macval(rt_main_xlabel)' xscale(range(0 `tmax') noextend) plotregion(margin(l=`risk_plot_left' r=`risk_plot_right' t=2 b=0)) graphregion(margin(l=0 t=0 b=0))"'
            twoway `macval(tw_layers)', `macval(tw_opts)' `macval(rt_main_base)' ///
                nodraw name(`_kmplot_main_graph', replace)

            local combine_note `"note("")"'
            if `"`macval(note)'"' == "" & `"`macval(med_note)'"' != "" {
                local combine_note `"note(`"`macval(med_note)'"', size(vsmall) color(gs5))"'
            }
            * xcommon rescales both panels to one x range, and Stata rounds
            * that range up to its default ticks: tmax(12) was drawn on a 0-15
            * axis with blank space after 12.  With tmax() both panels are
            * built to span [0, tmax], and the padding below gives their plot
            * regions the same left edge, so they align without xcommon.  Read the
            * ranges the two panels were built with: when a passthrough option
            * such as xscale(range()) widened the main panel, they differ and
            * xcommon puts the risk table on the same range.
            local _km_xcommon "xcommon"
            if `tmax_user' < . {
                local _km_xsame = 1
                foreach _km_end in curmin curmax {
                    local _km_xm `.`_kmplot_main_graph'.plotregion1.xscale.`_km_end''
                    local _km_xr `.`_kmplot_risk_graph'.plotregion1.xscale.`_km_end''
                    capture confirm number `_km_xm'
                    if _rc local _km_xsame = 0
                    capture confirm number `_km_xr'
                    if _rc local _km_xsame = 0
                    if `_km_xsame' {
                        if missing(`_km_xm', `_km_xr') local _km_xsame = 0
                        else if reldif(`_km_xm', `_km_xr') > 1e-9 local _km_xsame = 0
                    }
                }
                if `_km_xsame' local _km_xcommon ""
            }
            * The risk panel's y-axis column holds the group labels, the curve
            * panel's the y labels and title, so the two plotting regions -- and
            * time axes -- start at different places.  Through 1.0.1 the curve
            * panel carried the group labels invisibly to equalise the columns,
            * which stranded its title far from its labels and still drifted
            * (graph combine sizes each column from its own text metrics: a
            * large title, wide y labels or a very long group label broke the
            * alignment).  Instead, lay both panels out in the very combine
            * drawn below, with graphics off, read where Stata put each
            * plotting region, and pad the y title's left margin (a signed
            * value is an increment) of the panel that starts further left,
            * until both start at the same x.  The title stays beside its
            * labels; the padding is blank space to its left.  Device units
            * convert to margin units through each panel's _gbeta *
            * drawn_gmult; once the labels need more width than the panel
            * has, Stata compresses the column and a margin unit moves it less,
            * so each step's measured response replaces that rate (secant).
            local _km_probe_opts `"cols(1) `_km_xcommon' imargin(0 0 0 0) scheme(`scheme') `macval(_km_region_opts)' `macval(combine_note)'"'
            if `"`macval(combineopts)'"' != "" {
                * A name() or saving() in combineopts must not act on the probe.
                _kmplot_probeopts `macval(combineopts)'
                local _km_probe_opts `"`macval(_km_probe_opts)' `s(opts)'"'
            }
            * An empty title ignores its margins; a blank one keeps them.
            local _km_yt_text ""
            if `"`macval(ytitle)'"' == "" local _km_yt_text `"" ""'
            local _km_main_pad = 0
            local _km_risk_pad = 0
            tempname _km_probe_comb
            local _km_graphics "`c(graphics)'"
            quietly set graphics off
            capture noisily {
                local _km_new_main = 0
                local _km_new_risk = 0
                local _km_last ""
                local _km_sm = .
                local _km_sr = .
                local _km_dx_prev = .
                local _km_dpad = 0
                local _km_squeezed = 0
                local _km_unaligned = 0
                forvalues _km_it = 1/8 {
                    if `_km_new_main' {
                        * = rather than a display format, which set dp comma
                        * would turn into a decimal comma inside margin()
                        local _km_l = round(`_km_main_pad', 1e-6)
                        twoway `macval(tw_layers)', `macval(tw_opts)' `macval(rt_main_base)' ///
                            ytitle(`_km_yt_text', margin(l=+`_km_l')) ///
                            nodraw name(`_kmplot_main_graph', replace)
                    }
                    if `_km_new_risk' {
                        _kmplot_rt_redraw `_km_rt_row' `_km_risk_pad' `macval(_km_rt_args)'
                    }
                    _kmplot_measure `_kmplot_main_graph' `_kmplot_risk_graph' `_km_probe_comb' `macval(_km_probe_opts)'
                    local _km_dx = r(main_x0) - r(risk_x0)
                    local _km_k = r(main_k)
                    local _km_rk = r(risk_k)
                    if missing(`_km_dx', `_km_k', `_km_rk') continue, break
                    if missing(`_km_sm') local _km_sm = `_km_k'
                    if missing(`_km_sr') local _km_sr = `_km_rk'
                    if "`_km_last'" != "" & `_km_dpad' != 0 {
                        local _km_obs = (`_km_dx' - `_km_dx_prev') / `_km_dpad'
                        if "`_km_last'" == "risk" local _km_obs = -`_km_obs'
                        local _km_ref = cond("`_km_last'" == "main", `_km_k', `_km_rk')
                        if `_km_obs' > 0.05 * `_km_ref' {
                            local _km_s`=substr("`_km_last'", 1, 1)' = min(`_km_obs', 2 * `_km_ref')
                        }
                        * Short of the full unit: the curve panel's plot cannot
                        * narrow that far (its legend sets a minimum width), so
                        * Stata squeezes the y-axis column and the title can
                        * land on its labels.  The table is still aligned (the
                        * note below says how to make room) unless even that
                        * runs out of room, which a second note reports.
                        if `_km_obs' < 0.9 * `_km_ref' & "`_km_last'" == "main" {
                            local _km_squeezed = 1
                        }
                    }
                    * A twentieth of a margin unit is well under a pixel.
                    if abs(`_km_dx') < 0.05 * `_km_k' continue, break
                    if `_km_it' == 8 {
                        local _km_unaligned = 1
                        continue, break
                    }
                    local _km_new_main = 0
                    local _km_new_risk = 0
                    local _km_dx_prev = `_km_dx'
                    * Pad the curve panel, or take back its padding, before
                    * redrawing the risk panel.
                    if `_km_dx' < 0 | `_km_main_pad' > 0 {
                        local _km_np = max(0, `_km_main_pad' - `_km_dx' / `_km_sm')
                        local _km_dpad = `_km_np' - `_km_main_pad'
                        local _km_main_pad = `_km_np'
                        local _km_new_main = 1
                        local _km_last "main"
                    }
                    else {
                        local _km_dpad = `_km_dx' / `_km_sr'
                        local _km_risk_pad = `_km_risk_pad' + `_km_dpad'
                        local _km_new_risk = 1
                        local _km_last "risk"
                    }
                }
            }
            local _km_probe_rc = _rc
            quietly set graphics `_km_graphics'
            * stata-dev-ignore: capture-rc, capture_rc — cleanup; the probe graph is absent if the first combine failed
            capture graph drop `_km_probe_comb'
            if `_km_probe_rc' exit `_km_probe_rc'
            if `_km_unaligned' {
                noisily display as text "note: the risk-table group labels leave the curve panel too little width to line the risk table up with the"
                noisily display as text "      curves' time axis; shorten the group labels or widen the graph, e.g. combineopts(xsize(#))"
            }
            else if `_km_squeezed' {
                noisily display as text "note: the risk-table group labels leave the curve panel too little width, so Stata squeezed its y axis and the"
                noisily display as text "      y title may overlap its labels; shorten the group labels or widen the graph, e.g. combineopts(xsize(#))"
            }

            * The user's region and size options also shape the combined
            * graph; combineopts() goes last, so it wins.
            graph combine `_kmplot_main_graph' `_kmplot_risk_graph', ///
                cols(1) `_km_xcommon' ///
                imargin(0 0 0 0) ///
                name(`name', replace) ///
                scheme(`scheme') `macval(_km_region_opts)' `macval(combine_note)' ///
                `nodraw_opt' `macval(combineopts)'
        }
        else {
            twoway `macval(tw_layers)', `macval(tw_opts)' `nodraw_opt' name(`name', replace)
        }

        * Remove the stepped-band helper rows now that the graph is rendered,
        * so they never leak into saving()/risksaving() output.
        if `has_stepband' {
            quietly drop if !missing(`bgrp')
        }
        quietly drop if `km_tend' == 1

        * =========================================================================
        * EXPORT
        * =========================================================================

        * export_file and export_opts were parsed and checked before drawing.
        if `"`export'"' != "" {
            local export_as_opt ""
            local _export_dot = strrpos(`"`export_file'"', ".")
            if `_export_dot' > 0 & `_export_dot' < strlen(`"`export_file'"') & ///
                strpos(lower(`"`export_opts'"'), "as(") == 0 {
                local _export_suffix = lower(substr(`"`export_file'"', `_export_dot' + 1, .))
                if inlist("`_export_suffix'", "ps", "eps", "svg", "emf", "pdf", "png", "tif", "gif", "jpg") {
                    local export_as_opt "as(`_export_suffix')"
                }
            }
            capture noisily quietly graph export `"`export_file'"', ///
                name(`name') `export_as_opt' `export_opts'
            local _kmplot_side_rc = _rc
            if `_kmplot_side_rc' == 0 {
                capture confirm file `"`export_file'"'
            }
            if `_kmplot_side_rc' == 0 & _rc == 0 {
                display as text "Graph saved to: " as result `"`export_file'"'
            }
        }

        * =========================================================================
        * SAVE REUSABLE DATASETS
        * =========================================================================

        * The file names were parsed and checked before drawing.
        if `"`saving'"' != "" {
            local curve_file `"`saving_file'"'
            local curve_opts `"`saving_opts'"'
            capture confirm variable `km_lb'
            if _rc {
                quietly gen double `km_lb' = .
            }
            capture confirm variable `km_ub'
            if _rc {
                quietly gen double `km_ub' = .
            }
            keep `grpid' _t `km_s' `km_se' `km_lb' `km_ub' `km_cens' `km_anchor'
            rename `grpid' group
            rename _t time
            rename `km_s' estimate
            rename `km_se' se
            rename `km_lb' lower
            rename `km_ub' upper
            rename `km_cens' censor
            rename `km_anchor' anchor
            quietly gen str1 group_label = ""
            forvalues g = 1/`ngroups' {
                quietly replace group_label = `"`macval(grplbl`g')'"' if group == `g'
            }
            label variable group "KM group index"
            label variable group_label "KM group label"
            label variable time "Analysis time"
            if `has_compete' {
                label variable estimate "Aalen-Johansen cumulative incidence"
                label variable se "Standard error (Marubini-Valsecchi)"
            }
            else {
                label variable estimate "KM survival or cumulative failure estimate"
                label variable se "Greenwood standard error"
            }
            label variable lower "Lower confidence bound"
            label variable upper "Upper confidence bound"
            label variable censor "Displayed censor marker"
            label variable anchor "Time-zero anchor row"
            order group group_label time estimate se lower upper censor anchor
            _kmplot_scrub
            if lower(`"`curve_opts'"') == "replace" {
                capture noisily quietly save `"`curve_file'"', replace
            }
            else {
                capture noisily quietly save `"`curve_file'"'
            }
            local _curve_save_rc = _rc
            if `_kmplot_side_rc' == 0 & `_curve_save_rc' != 0 {
                local _kmplot_side_rc = `_curve_save_rc'
            }
            if `_curve_save_rc' == 0 {
                local curve_saved `"`curve_file'"'
                display as text "Curve data saved to: " as result `"`curve_file'"'
            }
        }

        if `"`risksaving'"' != "" {
            local risk_file `"`risksaving_file'"'
            local risk_opts `"`risksaving_opts'"'
            clear
            quietly svmat double `risktable_mat', names(col)
            tempname _rt_extra
            matrix `_rt_extra' = `risktable_w_mat'
            if `riskmask_k' > 0 {
                matrix `_rt_extra' = `_rt_extra', `risktable_f_mat'
            }
            quietly svmat double `_rt_extra', names(col)
            quietly gen str1 group_label = ""
            forvalues g = 1/`ngroups' {
                quietly replace group_label = `"`macval(grplbl`g')'"' if group == `g'
            }
            local _rt_basis = cond("`riskweight'" == "stset", "summed stset weight", "people")
            label variable group "KM group index"
            label variable group_label "KM group label"
            label variable time "Analysis time"
            label variable at_risk "Number at risk (`_rt_basis')"
            label variable events "Cumulative events (`_rt_basis')"
            label variable censored "Cumulative censoring exits (`_rt_basis')"
            label variable at_risk_w "Number at risk (summed stset weight)"
            label variable events_w "Cumulative events (summed stset weight)"
            label variable censored_w "Cumulative censoring exits (summed stset weight)"
            local _rt_order "group group_label time at_risk events censored at_risk_w events_w censored_w"
            if `riskmask_k' > 0 {
                foreach _rv in at_risk events censored {
                    quietly recast byte `_rv'_masked
                    label variable `_rv'_masked "`_rv' masked by riskmask(`riskmask_k')"
                }
                local _rt_order "`_rt_order' at_risk_masked events_masked censored_masked"
            }
            order `_rt_order'
            _kmplot_scrub
            if lower(`"`risk_opts'"') == "replace" {
                capture noisily quietly save `"`risk_file'"', replace
            }
            else {
                capture noisily quietly save `"`risk_file'"'
            }
            local _risk_save_rc = _rc
            if `_kmplot_side_rc' == 0 & `_risk_save_rc' != 0 {
                local _kmplot_side_rc = `_risk_save_rc'
            }
            if `_risk_save_rc' == 0 {
                local risk_saved `"`risk_file'"'
                display as text "Risk-table data saved to: " as result `"`risk_file'"'
            }
        }

        * =========================================================================
        * DISPLAY SUMMARY
        * =========================================================================

        if `has_compete' {
            display as text "Aalen-Johansen cumulative incidence plot"
        }
        else {
            display as text "Kaplan-Meier plot"
        }
        display as text "  Observations: " as result `N'
        display as text "  Groups:       " as result `ngroups'
        if `has_compete' {
            display as text "  Competing:    " as result `"`compete'"' ///
                as text " (" as result `n_compete' as text " records)"
        }
        if "`ci'" != "" {
            display as text "  CI transform: " as result "`citransform'"
        }
        if `"`macval(pval_text)'"' != "" {
            display as text `"  `macval(pval_text)'"'
        }
        if "`median'" != "" {
            forvalues g = 1/`ngroups' {
                if `median_`g'' < . {
                    local mfmt : display `median_format' `median_`g''
                    local mfmt = strtrim("`mfmt'")
                    display as text `"  Median (`macval(grplbl`g')'): "' as result "`mfmt'"
                }
                else {
                    display as text `"  Median (`macval(grplbl`g')'): "' as result "NR"
                }
            }
        }

        * =========================================================================
        * RETURN RESULTS
        * =========================================================================

        restore
        local _kmplot_preserved = 0

    } // end capture noisily
    local rc = _rc
    capture graph drop `_kmplot_main_graph'
    local _drop_main_rc = _rc
    capture graph drop `_kmplot_risk_graph'
    local _drop_risk_rc = _rc
    if `_kmplot_preserved' {
        capture restore
    }
    forvalues _s = 1/6 {
        if "`_S_exists`_s''" != "" {
            global S_`_s' `"`macval(_S_saved`_s')'"'
        }
        else capture macro drop S_`_s'
    }
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'

    return scalar N = `N'
    return scalar n_groups = `ngroups'
    return scalar level = `level'
    return scalar failure = ("`failure'" != "")
    return scalar ci = ("`ci'" != "")
    return scalar n_landmarks = `n_landmarks'
    return scalar n_timepoints = `n_timepoints'
    if `riskheight_used' < . {
        return scalar riskheight = `riskheight_used'
    }
    if "`pvalue'" != "" {
        return scalar p = `pval'
        if `pvalue_y' < . {
            return scalar pvalue_y = `pvalue_y'
        }
        if `pvalue_x' < . {
            return scalar pvalue_x = `pvalue_x'
        }
    }
    forvalues g = 1/`ngroups' {
        if `median_`g'' < . {
            return scalar median_`g' = `median_`g''
        }
    }
    local group_labels ""
    forvalues g = 1/`ngroups' {
        local group_labels `"`macval(group_labels)'`macval(grplbl`g')'"'
        if `g' < `ngroups' {
            local group_labels `"`macval(group_labels)' | "'
        }
    }
    return local cmd "kmplot"
    return local estimator "`estimator'"
    return local scale = cond(`plot_scale' == 100, "percent", "proportion")
    if `has_compete' return local compete `"`compete'"'
    if `need_rt' return local riskweight "`riskweight'"
    if `riskmask_k' > 0 return scalar riskmask = `riskmask_k'
    if `ymax_used' < . return scalar ymax = `ymax_used'
    if `tmax_user' < . return scalar tmax = `tmax_user'
    return local graph_name `"`name'"'
    local plot_type = cond("`failure'" != "", "failure", "survival")
    return local plot_type "`plot_type'"
    return local scheme "`scheme'"
    return local cistyle "`cistyle'"
    return local citransform "`citransform'"
    return local colors `"`colors'"'
    return local lpattern `"`lpattern'"'
    return local timepoints "`risk_timepoints'"
    return local landmark_times "`landmark'"
    return local group_labels `"`macval(group_labels)'"'
    return local xtitle `"`macval(xtitle)'"'
    return local ytitle `"`macval(ytitle)'"'
    if `"`export_file'"' != "" {
        return local export `"`export_file'"'
    }
    if `"`curve_saved'"' != "" {
        return local saving `"`curve_saved'"'
    }
    if `"`risk_saved'"' != "" {
        return local risksaving `"`risk_saved'"'
    }
    if "`_km_legcorner'" != "" {
        return local legendpos "`_km_legcorner'"
    }
    if "`pvalue'" != "" {
        return local pvalue_text `"`macval(pval_text)'"'
        return local pvalue_label `"`macval(pvalue_label)'"'
        return local pvalue_format "`pvalue_format'"
        return local pvalue_pos "`pvaluepos'"
        return local pvalue_at `"`pvalueat'"'
        return local pvalue_placement "`pvalue_place'"
    }
    if "`by'" != "" {
        return local by "`by'"
    }
    if `has_medians_mat' {
        return matrix medians = `medians_mat'
    }
    if `has_landmarks_mat' {
        return matrix landmarks = `landmarks_mat'
    }
    if `has_risktable_mat' {
        return matrix risktable = `risktable_mat'
    }
    if `_kmplot_side_rc' exit `_kmplot_side_rc'
end

* Parse riskmask(# [, text(string)]).  Sets _km_mask_k and _km_mask_text in
* the caller; an invalid specification exits with 198 (the caller stops).
capture program drop _kmplot_parse_mask
program define _kmplot_parse_mask
    version 16.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    local k ""
    local text ""
    capture noisily {
        * Parse via Mata so literal macro characters or quotes inside text()
        * never reach Stata's macro/quote parser.
        mata: st_local("_raw", strtrim(st_local("0")))
        mata: st_local("_cpos", strofreal(strpos(st_local("_raw"), ",")))
        if `_cpos' > 0 {
            mata: st_local("k", strtrim(substr(st_local("_raw"), 1, `_cpos' - 1)))
            mata: st_local("_sub", strtrim(substr(st_local("_raw"), `_cpos' + 1, .)))
        }
        else {
            mata: st_local("k", st_local("_raw"))
            local _sub ""
        }
        capture confirm integer number `k'
        if _rc | `"`k'"' == "" {
            noisily display as error "riskmask() must be an integer of 2 or more, optionally followed by , text(string)"
            exit 198
        }
        if `k' < 2 {
            noisily display as error "riskmask() must be an integer of 2 or more"
            exit 198
        }
        if `"`macval(_sub)'"' != "" {
            mata: st_local("_sub_ok", strofreal( ///
                ustrregexm(strlower(st_local("_sub")), "^text[ ]*\(") & ///
                substr(st_local("_sub"), -1, 1) == ")"))
            if !`_sub_ok' {
                noisily display as error "riskmask() only supports the text(string) suboption"
                exit 198
            }
            mata: st_local("_p0", strofreal(strpos(st_local("_sub"), "(")))
            mata: st_local("_mt", strtrim(substr(st_local("_sub"), `_p0' + 1, strlen(st_local("_sub")) - `_p0' - 1)))
            mata: st_local("_mc", strofreal(substr(st_local("_mt"), 1, 2) == char(96)+char(34) & substr(st_local("_mt"), -2, 2) == char(34)+char(39)))
            if `_mc' {
                mata: st_local("text", substr(st_local("_mt"), 3, strlen(st_local("_mt"))-4))
            }
            else {
                mata: st_local("_mq", strofreal(substr(st_local("_mt"), 1, 1) == char(34) & substr(st_local("_mt"), -1, 1) == char(34)))
                if `_mq' {
                    mata: st_local("text", substr(st_local("_mt"), 2, strlen(st_local("_mt"))-2))
                }
                else {
                    mata: st_local("text", st_local("_mt"))
                }
            }
        }
    }
    local rc = _rc
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
    c_local _km_mask_k `k'
    c_local _km_mask_text `"`macval(text)'"'
end

* Numeric positions of a ylabel() or xlabel() specification: the numbers
* outside quoted label text, before the first comma.  Sets _km_yl_ok (1 when
* a numeric list was found), _km_yl_lo/_km_yl_hi and _km_yl_nums (the number
* tokens as typed) and _km_yl_hasopts (unquoted comma) in the caller.
capture program drop _kmplot_ylabnums
program define _kmplot_ylabnums
    version 16.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    local ok = 0
    local lo = .
    local hi = .
    capture noisily {
        local rest `"`macval(0)'"'
        local nums ""
        local hasopts = 0
        while `"`macval(rest)'"' != "" {
            gettoken tok rest : rest, parse(" ,") quotes
            if `"`macval(tok)'"' == "," {
                local hasopts = 1
                continue, break
            }
            if `"`tok'"' == "" continue
            mata: st_local("_isq", strofreal(anyof((char(34), char(96)), substr(st_local("tok"), 1, 1))))
            if `_isq' continue
            local nums `"`nums' `tok'"'
        }
        if `"`nums'"' != "" {
            capture numlist `"`nums'"', sort
            if _rc == 0 {
                local vals `r(numlist)'
                local n : word count `vals'
                local lo : word 1 of `vals'
                local hi : word `n' of `vals'
                local ok = 1
            }
        }
    }
    local rc = _rc
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
    c_local _km_yl_hasopts `hasopts'
    c_local _km_yl_ok `ok'
    c_local _km_yl_lo `lo'
    c_local _km_yl_hi `hi'
    c_local _km_yl_nums `"`nums'"'
end

* graphregion(), plotregion(), xsize() and ysize() from the passthrough
* options, for graph combine.  Sets _km_region_opts in the caller.
capture program drop _kmplot_regionopts
program define _kmplot_regionopts
    version 16.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    local keep ""
    local regs ""
    capture noisily {
        local rest `"`macval(0)'"'
        while `"`macval(rest)'"' != "" {
            gettoken tok rest : rest, bind quotes
            if `"`macval(tok)'"' == "" continue
            local p = strpos(`"`macval(tok)'"', "(")
            if `p' < 2 continue
            local nm = lower(substr(`"`macval(tok)'"', 1, `p' - 1))
            local l = strlen("`nm'")
            local hit = 0
            if `l' >= 6 & "`nm'" == substr("graphregion", 1, `l') local hit = 1
            if `l' >= 5 & "`nm'" == substr("plotregion", 1, `l') local hit = 1
            if inlist("`nm'", "xsize", "ysize") local hit = 1
            if `hit' local keep `"`macval(keep)' `macval(tok)'"'
            if `hit' & !inlist("`nm'", "xsize", "ysize") {
                local regs `"`macval(regs)' `macval(tok)'"'
            }
        }
    }
    local rc = _rc
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
    c_local _km_region_opts `"`macval(keep)'"'
    c_local _km_region_only `"`macval(regs)'"'
end

* Whole-token nodraw among the passthrough options.  A word nodraw inside an
* option's arguments, such as text(... "nodraw"), is not the option.  Sets
* _km_nodraw (1 when found) and _km_opts_nd (the options without it).
capture program drop _kmplot_nodraw
program define _kmplot_nodraw
    version 16.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    local keep ""
    local hit = 0
    capture noisily {
        local rest `"`macval(0)'"'
        while `"`macval(rest)'"' != "" {
            gettoken tok rest : rest, bind quotes
            if `"`macval(tok)'"' == "" continue
            if `"`macval(tok)'"' == "nodraw" {
                local hit = 1
                continue
            }
            local keep `"`macval(keep)' `macval(tok)'"'
        }
    }
    local rc = _rc
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
    c_local _km_nodraw `hit'
    c_local _km_opts_nd `"`macval(keep)'"'
end

* Split a title-type option, text [, sub-options], where text is one string
* or several quoted strings (one line each).  Sets in the caller:
*   _km_tx_given  0 when no text was typed (so a default title applies)
*   _km_tx_plain  the string itself when there is one, else the text as typed
*   _km_tx_graph  each string compound-quoted, with macro characters encoded
*                 for graph's second parse ("" when the text is empty)
*   _km_tx_size   a size() sub-option, which replaces kmplot's default size
*   _km_tx_opts   the other sub-options, passed to graph
capture program drop _kmplot_textopt
program define _kmplot_textopt
    version 16.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    local given = 0
    local plain ""
    local graph ""
    local size ""
    local opts ""
    capture noisily {
        mata: st_local("raw", strtrim(st_local("0")))
        local rest `"`macval(raw)'"'
        local ntok = 0
        local hascomma = 0
        while `"`macval(rest)'"' != "" {
            gettoken tok rest : rest, parse(",") bind quotes
            if `"`macval(tok)'"' == "," {
                local hascomma = 1
                continue, break
            }
            if `"`macval(tok)'"' == "" continue
            local ++ntok
            mata: st_local("tok`ntok'", st_local("tok"))
        }
        local sub ""
        if `hascomma' {
            mata: st_local("text", strtrim(substr(st_local("raw"), 1, ///
                strlen(st_local("raw")) - strlen(st_local("rest")) - 1)))
            mata: st_local("sub", strtrim(st_local("rest")))
        }
        else {
            mata: st_local("text", st_local("raw"))
        }
        local given = (`"`macval(text)'"' != "")
        mata: st_local("isq", strofreal(substr(st_local("text"), 1, 1) == char(34) | ///
            substr(st_local("text"), 1, 2) == char(96) + char(34)))
        if `isq' {
            forvalues i = 1/`ntok' {
                gettoken str : tok`i'
                if `i' == 1 mata: st_local("plain", st_local("str"))
                mata: st_local("graph", st_local("graph") + " " + char(96) + char(34) + ///
                    subinstr(subinstr(st_local("str"), char(96), "{c 96}"), char(36), "{c 36}") + ///
                    char(34) + char(39))
            }
            if `ntok' > 1 mata: st_local("plain", st_local("text"))
        }
        else if `given' {
            mata: st_local("plain", st_local("text"))
            mata: st_local("graph", char(96) + char(34) + ///
                subinstr(subinstr(st_local("text"), char(96), "{c 96}"), char(36), "{c 36}") + ///
                char(34) + char(39))
        }
        mata: st_local("graph", strtrim(st_local("graph")))
        if `"`macval(graph)'"' == "" local graph `""""'
        if `"`macval(sub)'"' != "" {
            local 0 `", `macval(sub)'"'
            capture syntax [, SIZE(string) *]
            if _rc {
                noisily display as error `"invalid title sub-options: `macval(sub)'"'
                exit 198
            }
            local opts `"`macval(options)'"'
        }
    }
    local rc = _rc
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
    c_local _km_tx_given `given'
    c_local _km_tx_plain `"`macval(plain)'"'
    c_local _km_tx_graph `"`macval(graph)'"'
    c_local _km_tx_size `"`size'"'
    c_local _km_tx_opts `"`macval(opts)'"'
end

* Clear dataset-level metadata before saving() or risksaving(): the dataset
* label, notes and characteristics of the source data (including its stset
* settings and kmplot's label store), variable characteristics, and value
* labels.  The saved file holds only the curve or the counts.
capture program drop _kmplot_scrub
program define _kmplot_scrub
    version 16.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    capture noisily {
        label data
        local _chars : char _dta[]
        foreach _c of local _chars {
            char _dta[`_c']
        }
        foreach _v of varlist _all {
            local _chars : char `_v'[]
            foreach _c of local _chars {
                char `_v'[`_c']
            }
        }
        label drop _all
    }
    local rc = _rc
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
end

* Lay out the curve and risk panels in the combine kmplot draws and return
* where Stata put them, in device units: each plotting region's left edge and
* each panel's device units per margin unit.
* Graphics must be off.  Arguments: main graph, risk graph, probe name, then
* the combine options.
capture program drop _kmplot_measure
program define _kmplot_measure, rclass
    gettoken _main 0 : 0
    gettoken _risk 0 : 0
    gettoken _pname 0 : 0
    graph combine `_main' `_risk', `macval(0)' name(`_pname', replace)
    return scalar main_x0 = `.`_pname'.plotregion1.graph1.plotregion1.gdi_x0'
    return scalar risk_x0 = `.`_pname'.plotregion1.graph2.plotregion1.gdi_x0'
    return scalar main_k = `.`_pname'.plotregion1.graph1._gbeta' * `.`_pname'.plotregion1.graph1.drawn_gmult'
    return scalar risk_k = `.`_pname'.plotregion1.graph2._gbeta' * `.`_pname'.plotregion1.graph2.drawn_gmult'
end

* Redraw the risk panel with a wider title margin, from the rows the first call
* saw (kmplot has since added plot-only rows).  Its r() results are the first
* call's and are not reread.  Arguments: row marker, title pad, helper options.
capture program drop _kmplot_rt_redraw
program define _kmplot_rt_redraw
    gettoken _row 0 : 0
    gettoken _pad 0 : 0
    preserve
    quietly keep if `_row' == 1
    quietly _kmplot_risktable, `macval(0)' titlepad(`_pad')
    restore
end

* combineopts() less the options that must not act on a layout probe.
capture program drop _kmplot_probeopts
program define _kmplot_probeopts, sclass
    sreturn clear
    local _all `"`macval(0)'"'
    local 0 `", `macval(0)'"'
    capture syntax [, SAVing(string asis) NAME(string asis) NODRAW *]
    if _rc local options `"`macval(_all)'"'
    sreturn local opts `"`macval(options)'"'
end

