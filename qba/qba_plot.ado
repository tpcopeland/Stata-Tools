*! qba_plot Version 1.2.3  2026/12/16
*! Visualization for quantitative bias analysis
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: rclass

/*
Creates visualizations for QBA results:
  - tornado: Tornado plot showing parameter sensitivity
  - distribution: Histogram/density of Monte Carlo corrected estimates
  - tipping: Tipping point contour plot

References:
  Fox MP, MacLehose RF, Lash TL. Applying Quantitative Bias Analysis to
    Epidemiologic Data. 2nd ed. Springer; 2021.
*/

capture program drop qba_plot
program define qba_plot, rclass
    version 16.0
    * Native graph initialization may create this global. Restore its exact
    * entry presence and opaque bytes on success and every refusal path.
    local _entry_globals : all globals
    local _had_gm_span : list posof "T_gm_fix_span" in _entry_globals
    mata: st_local("_old_gm_span", st_global("T_gm_fix_span"))
    local _saved_varabbrev = c(varabbrev)
    local _raw_syntax : copy local 0
    local scratch_graph ""
    local graph_created 0
    set varabbrev off
    capture noisily {

    * Presence pass: record which route-specific options the caller typed.
    * Several carry defaults (steps(20), base_se(.9), ...) or would otherwise
    * need a reserved "omitted" value (observed(), null(), a()-d(),
    * base_rrud()), so presence is read from the raw text, not the value.
    * The full grammar is validated by the typed parse that follows.
    syntax , [TORnado DISTribution TIPping ///
        A(string) B(string) C(string) D(string) TYpe(string) ///
        PARAM1(string) RANGE1(string) PARAM2(string) RANGE2(string) ///
        PARAM3(string) RANGE3(string) Steps(string) ///
        BASE_se(string) BASE_sp(string) ///
        BASE_sela(string) BASE_selb(string) BASE_selc(string) BASE_seld(string) ///
        BASE_p1(string) BASE_p0(string) BASE_rrcd(string) BASE_rrud(string) ///
        USing(string) OBServed(string) NUll(string) *]
    foreach _o in a b c d type param1 range1 param2 range2 param3 range3 ///
        steps base_se base_sp base_sela base_selb base_selc base_seld ///
        base_p1 base_p0 base_rrcd base_rrud using observed null {
        local has_`_o' = (`"`macval(`_o')'"' != "")
    }
    foreach _o in a b c d base_se base_sp base_sela base_selb base_selc ///
        base_seld base_p1 base_p0 base_rrcd base_rrud observed null range1 range2 range3 {
        local _raw_`_o' : copy local `_o'
    }
    local 0 : copy local _raw_syntax

    syntax , [TORnado DISTribution TIPping ///
        A(real -1) B(real -1) C(real -1) D(real -1) ///
        MEAsure(string) TYpe(string) ///
        PARAM1(string) RANGE1(numlist min=2 max=2) ///
        PARAM2(string) RANGE2(numlist min=2 max=2) ///
        PARAM3(string) RANGE3(numlist min=2 max=2) ///
        Steps(integer 20) ///
        BASE_se(real 0.9) BASE_sp(real 0.9) ///
        BASE_sela(real 1) BASE_selb(real 1) BASE_selc(real 1) BASE_seld(real 1) ///
        BASE_p1(real 0.3) BASE_p0(real 0.1) BASE_rrcd(real 2) BASE_rrud(real -1) ///
        USing(string) OBServed(real -999) NUll(real -999) ///
        SCHeme(string) TItle(string) SAving(string) ///
        name(string) replace ///
        *]

    * The typed parse validates the grammar, but numlist can shorten a
    * literal endpoint enough to move it onto a zero-cell boundary. Keep
    * the caller's two literal values, retaining expanded numlist syntax.
    foreach _o in range1 range2 range3 {
        if `: word count `_raw_`_o''' == 2 {
            local _literal = 1
            foreach _v of local _raw_`_o' {
                capture confirm number `_v'
                if _rc local _literal = 0
            }
            if `_literal' local `_o' : copy local _raw_`_o'
        }
    }
    foreach _o in a b c d base_se base_sp base_sela base_selb base_selc ///
        base_seld base_p1 base_p0 base_rrcd base_rrud observed null {
        if `has_`_o'' local `_o' : copy local _raw_`_o'
    }

    * Must specify exactly one plot type
    local n_types = ("`tornado'" != "") + ("`distribution'" != "") + ("`tipping'" != "")
    if `n_types' != 1 {
        display as error "specify exactly one of: tornado, distribution, tipping"
        exit 198
    }

    * Refuse options that belong to another plot type: each would otherwise
    * be accepted at rc=0 and silently ignored.
    local _offroute ""
    if "`distribution'" != "" {
        foreach _o in a b c d type param1 range1 param2 range2 param3 range3 ///
            steps base_se base_sp base_sela base_selb base_selc base_seld ///
            base_p1 base_p0 base_rrcd base_rrud {
            if `has_`_o'' local _offroute "`_offroute' `_o'()"
        }
    }
    else {
        foreach _o in using observed {
            if `has_`_o'' local _offroute "`_offroute' `_o'()"
        }
        if "`tipping'" != "" {
            foreach _o in base_sela base_selb base_selc base_seld {
                if `has_`_o'' local _offroute "`_offroute' `_o'()"
            }
        }
    }
    if "`_offroute'" != "" {
        local _route "`tornado'`distribution'`tipping'"
        display as error "option(s)`_offroute' not allowed with `_route' plots"
        exit 198
    }
    * Explicit values are validated on their own domain, never mistaken for
    * an omitted option.
    if `has_observed' & missing(`observed') {
        display as error "observed() must be nonmissing"
        exit 198
    }
    if `has_null' & missing(`null') {
        display as error "null() must be nonmissing"
        exit 198
    }
    * Tornado and tipping plots are on the OR/RR scale, where a reference
    * line must be positive.
    if "`tornado'`tipping'" != "" & `has_null' & `null' <= 0 {
        display as error "null() must be > 0 for OR/RR plots"
        exit 198
    }
    if `has_base_rrud' & (missing(`base_rrud') | `base_rrud' <= 0) {
        display as error "base_rrud() must be > 0"
        exit 198
    }
    if "`tornado'`tipping'" != "" & !(`has_a' & `has_b' & `has_c' & `has_d') {
        display as error "`tornado'`tipping' plot requires a() b() c() d()"
        exit 198
    }
    if "`distribution'" != "" & !`has_observed' {
        display as error "observed() required for distribution plot"
        exit 198
    }
    * The distribution helper picks its measure-specific default null line
    * when null() is omitted.
    if "`distribution'" != "" & !`has_null' local null .

	    if `steps' < 2 {
	        display as error "steps() must be at least 2"
	        exit 198
	    }
	    if missing(`steps') {
	        display as error "steps() must be a nonmissing integer"
	        exit 198
	    }

    if "`scheme'" == "" local scheme "`c(scheme)'"
    local measure_user = ("`measure'" != "")
	    if "`measure'" == "" local measure "OR"
	    local measure = strupper("`measure'")
	    if "`type'" == "" local type "exposure"
	    local type = strlower("`type'")

    * Only the parsed name() option controls graph-only replacement.
    * Titles, notes and filenames can themselves contain "name(..., replace)".
    if `"`macval(name)'"' != "" {
        gettoken _graph_name _graph_name_opts : name, parse(",")
        local _graph_name = strtrim(`"`macval(_graph_name)'"')
        confirm name `macval(_graph_name)'
        local _graph_name_opts = subinstr(`"`macval(_graph_name_opts)'"', ",", "", 1)
        local _graph_name_opts = strtrim(`"`macval(_graph_name_opts)'"')
        if `"`macval(_graph_name_opts)'"' != "" {
            if lower(`"`macval(_graph_name_opts)'"') == "replace" {
                local name_replace "replace"
            }
            else {
                display as error "name() supports only the replace suboption"
                exit 198
            }
        }
        local name : copy local _graph_name
    }
    local graph_replace "`replace'"
    if "`name_replace'" != "" local graph_replace "replace"

    if !inlist("`measure'", "OR", "RR", "HR", "IRR", "COEFFICIENT") {
        display as error "measure() must be OR, RR, HR, IRR, or coefficient"
        exit 198
    }
    if "`distribution'" == "" & !inlist("`measure'", "OR", "RR") {
        display as error "tornado and tipping plots require measure(OR) or measure(RR)"
        exit 198
    }
    if !inlist("`type'", "exposure", "outcome") {
        display as error "type() must be exposure or outcome"
        exit 198
    }
    if ("`tornado'" != "" | "`tipping'" != "") & !`has_null' {
        local null 1
    }

    local measure_label "`measure'"
    if "`measure'" == "COEFFICIENT" local measure_label "Coefficient"

    * Ensure param/range options are paired before using them.
	    forvalues _i = 1/3 {
	        if "`param`_i''" != "" & "`range`_i''" == "" {
	            display as error "param`_i'() requires range`_i'()"
            exit 198
        }
        if "`param`_i''" == "" & "`range`_i''" != "" {
            display as error "range`_i'() requires param`_i'()"
            exit 198
        }
    }
	    if "`tipping'" != "" & "`param3'" != "" {
	        display as error "param3() is only supported with tornado plots"
	        exit 198
	    }
        if "`param3'" != "" & "`param2'" == "" {
            display as error "param3() requires param2() and range2()"
            exit 198
        }
	    foreach _p in param1 param2 param3 {
	        if "``_p''" != "" {
	            local `_p' = strlower("``_p''")
	        }
	    }

    * Validate parameter names
    local valid_params "se seca sp spca secb spcb sela selb selc seld p1 p0 rrcd rrud"
    foreach _p in param1 param2 param3 {
        if "``_p''" != "" {
            local _found = 0
            foreach _vp of local valid_params {
                if "``_p''" == "`_vp'" local _found = 1
            }
            if !`_found' {
                display as error "`_p'(``_p'') is not a recognized bias parameter"
                display as error "valid: `valid_params'"
                exit 198
            }
        }
    }

    * Reject secb/spcb as sweep parameters (not implemented for differential)
    if "`tornado'" != "" | "`tipping'" != "" {
        foreach _p in param1 param2 param3 {
            if inlist("``_p''", "secb", "spcb") {
                display as error "``_p'' is not supported for tornado/tipping plots"
                display as error "use seca/spca for nondifferential sensitivity analysis"
                exit 198
            }
        }
    }

    * Normalize aliases and check for duplicates
    local _norm_params ""
    foreach _p in param1 param2 param3 {
        if "``_p''" != "" {
            local _np = "``_p''"
            if "`_np'" == "se" local _np "seca"
            if "`_np'" == "sp" local _np "spca"
            * rrcd() and rrud() name one bias factor (Schneeweiss 2006 eq.
            * 1a): sweeping both would draw the same curve twice.
            if "`_np'" == "rrud" local _np "rrcd"
            if strpos(" `_norm_params' ", " `_np' ") > 0 {
                display as error "duplicate parameter: ``_p'' maps to same parameter as another"
                exit 198
            }
            local _norm_params "`_norm_params' `_np'"
        }
    }

    * Map short parameter names to readable labels
    foreach _p in param1 param2 param3 {
        local _lab ""
        if "``_p''" == "se" | "``_p''" == "seca"  local _lab "Sensitivity"
        if "``_p''" == "sp" | "``_p''" == "spca"  local _lab "Specificity"
        if "``_p''" == "secb"  local _lab "Sensitivity (group B)"
        if "``_p''" == "spcb"  local _lab "Specificity (group B)"
        if "``_p''" == "sela"  local _lab "Sel: exposed cases"
        if "``_p''" == "selb"  local _lab "Sel: unexposed cases"
        if "``_p''" == "selc"  local _lab "Sel: exposed non-cases"
        if "``_p''" == "seld"  local _lab "Sel: unexposed non-cases"
        if "``_p''" == "p1"    local _lab "P(confounder|exposed)"
        if "``_p''" == "p0"    local _lab "P(confounder|unexposed)"
        if "``_p''" == "rrcd"  local _lab "RR(confounder-disease)"
        if "``_p''" == "rrud"  local _lab "RR(confounder-disease)"
        if "`_lab'" == "" local _lab "``_p''"
        local `_p'_label "`_lab'"
    }

    * Classify parameter type
    * Returns: "misclass", "selection", or "confound"
    foreach _p in param1 param2 param3 {
        local _ptype ""
        if inlist("``_p''", "se", "seca", "sp", "spca", "secb", "spcb") {
            local _ptype "misclass"
        }
        else if inlist("``_p''", "sela", "selb", "selc", "seld") {
            local _ptype "selection"
        }
        else if inlist("``_p''", "p1", "p0", "rrcd", "rrud") {
            local _ptype "confound"
        }
        local `_p'_type "`_ptype'"
    }

    * Validate sweep ranges and baselines against parameter support.
    if "`tornado'" != "" | "`tipping'" != "" {
        forvalues _i = 1/3 {
            if "`param`_i''" != "" {
                local _np "`param`_i''"
                if "`_np'" == "se" local _np "seca"
                if "`_np'" == "sp" local _np "spca"
	                local _lo : word 1 of `range`_i''
	                local _hi : word 2 of `range`_i''
	                if missing(`_lo') | missing(`_hi') {
	                    display as error "range`_i'() values must be nonmissing"
	                    exit 198
	                }
	                if `_lo' > `_hi' {
	                    display as error "range`_i'() lower bound must be <= upper bound"
	                    exit 198
	                }
	                foreach _val in `_lo' `_hi' {
                    if "`param`_i'_type'" == "misclass" {
                        if `_val' <= 0 | `_val' > 1 {
                            display as error "range`_i'() values for `param`_i'' must be in (0,1]"
                            exit 198
                        }
                    }
                    else if "`param`_i'_type'" == "selection" {
                        if `_val' <= 0 | `_val' > 1 {
                            display as error "range`_i'() values for `param`_i'' must be in (0,1]"
                            exit 198
                        }
                    }
                    else if "`param`_i'_type'" == "confound" {
                        if inlist("`_np'", "p1", "p0") {
                            if `_val' < 0 | `_val' > 1 {
                                display as error "range`_i'() values for `param`_i'' must be in [0,1]"
                                exit 198
                            }
                        }
                        else if inlist("`_np'", "rrcd", "rrud") {
                            if `_val' <= 0 {
                                display as error "range`_i'() values for `param`_i'' must be > 0"
                                exit 198
                            }
                        }
                    }
                }
            }
        }

        foreach _base in base_se base_sp base_sela base_selb base_selc base_seld {
            if ``_base'' <= 0 | ``_base'' > 1 {
                display as error "`_base'() must be in (0,1]"
                exit 198
            }
        }
        foreach _base in base_p1 base_p0 {
            if !inrange(``_base'', 0, 1) {
                display as error "`_base'() must be in [0,1]"
                exit 198
            }
        }
        if missing(`base_rrcd') | `base_rrcd' <= 0 {
            display as error "base_rrcd() must be > 0"
            exit 198
        }
    }

    local base_conf_rr "`base_rrcd'"
    if `has_base_rrud' local base_conf_rr "`base_rrud'"
    local graph_rc = 0
    local n_missing ""
    local measure_branch "`measure'"

    * Native graph parsing reinterprets macro characters. Encode the title
    * characters as SMCL, which the graph renderer resolves after parsing.
    local _plot_title ""
    if `"`macval(title)'"' != "" {
        local title = subinstr(`"`macval(title)'"', char(36), "{c 36}", .)
        local title = subinstr(`"`macval(title)'"', char(96), "{c 96}", .)
        local _plot_title `"title(`"`title'"')"'
    }

    * A named plot renders under a fresh name, so either the rename
    * succeeds or the caller's original graph remains intact.
    local _plot_name ""
    local rendered_graph "Graph"
    local name_taken 0
    if "`name'" != "" {
        quietly graph dir
        local _graph_list " `r(list)' "
        local name_taken = strpos("`_graph_list'", " `name' ") > 0
        tempname _graph_candidate
        while strpos("`_graph_list'", " `_graph_candidate' ") | "`_graph_candidate'" == "`name'" {
            tempname _graph_candidate
        }
        local scratch_graph "`_graph_candidate'"
        local _plot_name "rendername(`scratch_graph')"
        local rendered_graph "`scratch_graph'"
    }

    * Native graph export reparses the filename. Stage macro-like names
    * and use the built-in copy command for the literal destination.
    local _stage_export = strpos(`"`macval(saving)'"', char(36)) | ///
        strpos(`"`macval(saving)'"', char(96))
    local export_path : copy local saving
    if `_stage_export' {
        tempfile _graph_file
        local export_path "`_graph_file'"
    }
    * graph export can treat everything after the first dot as the
    * suffix. Use the actual final format for names such as results.v2.svg.
    local _export_options "`replace'"
    if regexm(lower(`"`macval(saving)'"'), "[.](ps|eps|svg|emf|pdf|png|tif|gif|jpg)$") {
        local _export_options "as(`=regexs(1)') `replace'"
    }
    local _plotopts ""
    if `"`macval(options)'"' != "" {
        * Preserve compound quotes in option syntax when escaping literal
        * macro characters within option text.
        local options = subinstr(`"`macval(options)'"', char(36), "{c 36}", .)
        local options = ustrregexra(`"`macval(options)'"', char(96)+"(?!"+char(34)+")", "{c 96}")
        tempfile _plotopts_file
        tempname _plotopts_fh
        file open `_plotopts_fh' using "`_plotopts_file'", write text replace
        file write `_plotopts_fh' `"`macval(options)'"' _n
        file close `_plotopts_fh'
        local _plotopts `"plotoptsfile(`"`_plotopts_file'"')"'
    }

    if "`tornado'" != "" {
        local _plot_param2 ""
        if "`param2'" != "" {
            local _plot_param2 `"param2(`"`param2'"') range2(`range2') "'
            local _plot_param2 `"`_plot_param2'p2type(`"`param2_type'"') p2label(`"`param2_label'"')"'
        }
        local _plot_param3 ""
        if "`param3'" != "" {
            local _plot_param3 `"param3(`"`param3'"') range3(`range3') "'
            local _plot_param3 `"`_plot_param3'p3type(`"`param3_type'"') p3label(`"`param3_label'"')"'
        }
        _qba_plot_tornado, a(`a') b(`b') c(`c') d(`d') ///
            measure("`measure'") type("`type'") ///
            param1("`param1'") range1(`range1') ///
            p1type("`param1_type'") p1label(`"`param1_label'"') ///
            `_plot_param2' `_plot_param3' ///
            steps(`steps') ///
            base_se(`base_se') base_sp(`base_sp') ///
            base_sela(`base_sela') base_selb(`base_selb') ///
            base_selc(`base_selc') base_seld(`base_seld') ///
            base_p1(`base_p1') base_p0(`base_p0') ///
            base_conf_rr(`base_conf_rr') ///
            null(`null') scheme("`scheme'") measurelabel(`"`measure_label'"') ///
            `_plot_title' `_plot_name' `_plotopts'
        local n_missing = r(n_missing)
    }

    if "`distribution'" != "" {
        _qba_plot_distribution, using(`"`macval(using)'"') observed(`observed') ///
            null(`null') measure("`measure'") measureuser(`measure_user') ///
            scheme("`scheme'") `_plot_title' `_plot_name' `_plotopts'
        local measure_branch "`r(measure)'"
    }

    if "`tipping'" != "" {
        _qba_plot_tipping, a(`a') b(`b') c(`c') d(`d') ///
            measure("`measure'") type("`type'") ///
            param1("`param1'") range1(`range1') ///
            param2("`param2'") range2(`range2') ///
            p1type("`param1_type'") p2type("`param2_type'") ///
            p1label(`"`param1_label'"') p2label(`"`param2_label'"') ///
            steps(`steps') base_se(`base_se') base_sp(`base_sp') ///
            base_p1(`base_p1') base_p0(`base_p0') ///
            base_conf_rr(`base_conf_rr') ///
            null(`null') scheme("`scheme'") measurelabel(`"`measure_label'"') ///
            `_plot_title' `_plot_name' `_plotopts'
        local n_missing = r(n_missing)
    }
    local graph_created 1

    * Export by the rendered name while its window is still available.
    * A name collision must not create an export from the rejected plot.
    if (!`name_taken' | "`graph_replace'" != "") & `"`macval(export_path)'"' != "" {
        capture noisily graph export `"`macval(export_path)'"', name(`rendered_graph') `_export_options'
        local graph_rc = _rc
    }
    if "`scratch_graph'" != "" {
        capture noisily graph rename `scratch_graph' `name', `graph_replace'
        local rename_rc = _rc
        if !`rename_rc' local scratch_graph ""
        else if !`graph_rc' local graph_rc = `rename_rc'
    }
    if `_stage_export' & !`graph_rc' {
        capture noisily copy `"`_graph_file'"' `"`macval(saving)'"', `replace'
        local graph_rc = _rc
    }

    }
    local rc = _rc
    if "`scratch_graph'" != "" {
        capture graph drop `scratch_graph'
        if _rc & `graph_created' {
            noisily display as error "could not drop temporary graph `scratch_graph'"
        }
    }
    local span_restore_rc = 0
    if `_had_gm_span' {
        capture mata: st_global("T_gm_fix_span", st_local("_old_gm_span"))
        local span_restore_rc = _rc
    }
    else {
        local _exit_globals : all globals
        local _has_gm_span : list posof "T_gm_fix_span" in _exit_globals
        if `_has_gm_span' {
            capture macro drop T_gm_fix_span
            local span_restore_rc = _rc
        }
    }
    set varabbrev `_saved_varabbrev'
    if `span_restore_rc' {
        display as error "could not restore graphics session state"
    }
    if `rc' exit `rc'

    return local plot_type "`tornado'`distribution'`tipping'"
    return local scheme "`scheme'"
    local measure_return "`measure_branch'"
    if "`measure_branch'" == "COEFFICIENT" local measure_return "coefficient"
    return local measure "`measure_return'"
    if "`n_missing'" != "" return scalar n_missing = `n_missing'
    if `graph_rc' {
        display as error "graph export or rename failed; plot metadata are posted in r()"
        exit `graph_rc'
    }
    if `span_restore_rc' exit `span_restore_rc'
end
