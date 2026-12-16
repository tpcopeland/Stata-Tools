*! _qba_plot_tornado Version 1.2.3  2026/12/16
*! Internal helper: qba tornado plot branch
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: rclass

capture program drop _qba_plot_tornado
program define _qba_plot_tornado, rclass
    version 16.0
    local _saved_varabbrev = c(varabbrev)
    local _restore_needed = 0
    local n_missing = .
    set varabbrev off
    capture noisily {

        syntax , A(string) B(string) C(string) D(string) ///
            MEAsure(string) TYpe(string) ///
            PARAM1(string) RANGE1(string) ///
            P1type(string) P1label(string) ///
            Steps(integer) BASE_se(string) BASE_sp(string) ///
            BASE_sela(string) BASE_selb(string) BASE_selc(string) BASE_seld(string) ///
            BASE_p1(string) BASE_p0(string) BASE_conf_rr(string) ///
            NUll(string) SCHeme(string) MEASURElabel(string) ///
            [PARAM2(string) RANGE2(string) ///
             P2type(string) P2label(string) ///
             PARAM3(string) RANGE3(string) ///
             P3type(string) P3label(string) ///
             TItle(string) RENDERname(name) PLOTOPTSFILE(string)]

        local param1type "`p1type'"
        local param1label `"`p1label'"'
        local param2type "`p2type'"
        local param2label `"`p2label'"'
        local param3type "`p3type'"
        local param3label `"`p3label'"'
        local graph_name ""
        if "`rendername'" != "" local graph_name "name(`rendername')"

        local plotopts ""
        if `"`plotoptsfile'"' != "" {
            tempname _plotopts_fh
            file open `_plotopts_fh' using "`plotoptsfile'", read text
            file read `_plotopts_fh' plotopts
            file close `_plotopts_fh'
        }

        _qba_plot_validate_cells, plot(tornado) a(`a') b(`b') c(`c') d(`d')

        if "`param1'" == "" | "`range1'" == "" {
            display as error "tornado requires at least param1() and range1()"
            exit 198
        }

        tempname observed_value
        if "`measure'" == "RR" {
            _qba_rr `a' `b' `c' `d'
            scalar `observed_value' = r(rr)
        }
        else {
            _qba_or `a' `b' `c' `d'
            scalar `observed_value' = r(or)
        }
        local obs_meas = scalar(`observed_value')

        local n_params = 0
        forvalues p = 1/3 {
            if "`param`p''" != "" {
                local ++n_params
            }
        }

        preserve
        local _restore_needed = 1
        quietly {
            clear
            local total_rows = `n_params' * `steps'
            set obs `total_rows'

            gen double param_value = .
            gen double corrected = .
            gen byte param_id = ceil(_n / `steps')

            forvalues p = 1/`n_params' {
                local lo : word 1 of `range`p''
                local hi : word 2 of `range`p''
                local first = (`p' - 1) * `steps' + 1
                local last = `p' * `steps'
                replace param_value = cond(_n == `last', `hi', ///
                    `lo' + (`hi' - `lo') * ((_n - `first') / (`steps' - 1))) in `first'/`last'

                _qba_plot_grid corrected in `first'/`last', ///
                    family(`param`p'type') type(`type') measure(`measure') ///
                    a(`a') b(`b') c(`c') d(`d') observed(scalar(`observed_value')) ///
                    param1(`param`p'') x(param_value) se(`base_se') sp(`base_sp') ///
                    sela(`base_sela') selb(`base_selb') selc(`base_selc') seld(`base_seld') ///
                    p1(`base_p1') p0(`base_p0') rrcd(`base_conf_rr')
            }

            count if corrected < .
            local n_usable = r(N)
            if `n_usable' == 0 {
                noisily display as error "all grid points are infeasible or undefined"
                exit 198
            }

            local obs_line "yline(`obs_meas', lcolor(red) lpattern(dash))"
            local null_line "yline(`null', lcolor(gs6) lwidth(medium) lpattern(solid))"

            * Label the reference lines at the right edge of the plot and keep
            * them inside the y range so they are always visible.
            summarize param_value if corrected < ., meanonly
            local _xmax = r(max)
            local _nullfmt : display %5.2f `null'
            local _yrange "`null'"
            summarize corrected, meanonly
            local _ylo = min(r(min), `null')
            local _yhi = max(r(max), `null')
            if `obs_meas' < . {
                local _ylo = min(`_ylo', `obs_meas')
                local _yhi = max(`_yhi', `obs_meas')
            }
            local _dy = 0.02 * (`_yhi' - `_ylo')
            local _nully = `null' + `_dy'
            local _ref_text `"text(`_nully' `_xmax' "Null (`=strtrim("`_nullfmt'")')", placement(nw) size(small) color(gs6))"'
            if `obs_meas' < . {
                local _obsfmt : display %5.2f `obs_meas'
                * When the observed line sits on (or next to) the null line,
                * hang its label below the line so the two labels never
                * share coordinates.
                local _obsy = `obs_meas' + `_dy'
                local _obspl "nw"
                if abs(`obs_meas' - `null') <= 2 * `_dy' {
                    local _obsy = `obs_meas' - `_dy'
                    local _obspl "sw"
                }
                local _ref_text `"`_ref_text' text(`_obsy' `_xmax' "Observed `measurelabel' (`=strtrim("`_obsfmt'")')", placement(`_obspl') size(small) color(red))"'
                local _yrange "`_yrange' `obs_meas'"
            }
            local null_line `"`null_line' `_ref_text' yscale(range(`_yrange'))"'

            if `"`title'"' == "" local title "Sensitivity of `measurelabel' to Bias Parameters"

            if `n_params' == 1 {
                twoway (line corrected param_value, lwidth(medthick)), ///
                    `obs_line' `null_line' ///
                    ytitle("Corrected `measurelabel'") ///
                    xtitle("`param1label'") ///
                    title(`"`title'"') ///
                    scheme(`scheme') `graph_name' ///
                    `plotopts'
            }
            else if `n_params' == 2 {
                twoway (line corrected param_value if param_id == 1, lwidth(medthick)) ///
                    (line corrected param_value if param_id == 2, lwidth(medthick)), ///
                    `obs_line' `null_line' ///
                    ytitle("Corrected `measurelabel'") ///
                    xtitle("Parameter value") ///
                    title(`"`title'"') ///
                    legend(order(1 "`param1label'" 2 "`param2label'") rows(1) pos(6)) ///
                    scheme(`scheme') `graph_name' ///
                    `plotopts'
            }
            else {
                twoway (line corrected param_value if param_id == 1, lwidth(medthick)) ///
                    (line corrected param_value if param_id == 2, lwidth(medthick)) ///
                    (line corrected param_value if param_id == 3, lwidth(medthick)), ///
                    `obs_line' `null_line' ///
                    ytitle("Corrected `measurelabel'") ///
                    xtitle("Parameter value") ///
                    title(`"`title'"') ///
                    legend(order(1 "`param1label'" 2 "`param2label'" 3 "`param3label'") rows(1) pos(6)) ///
                    scheme(`scheme') `graph_name' ///
                    `plotopts'
            }

            count if missing(corrected)
            local n_missing = r(N)
        }

    }
    local rc = _rc
    if `_restore_needed' {
        capture restore
    }
    set varabbrev `_saved_varabbrev'
    if `rc' exit `rc'

    return scalar n_missing = `n_missing'
end
