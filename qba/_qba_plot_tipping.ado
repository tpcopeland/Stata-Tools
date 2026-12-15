*! _qba_plot_tipping Version 1.2.2  2026/12/15
*! Internal helper: qba tipping plot branch
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: rclass

capture program drop _qba_plot_tipping
program define _qba_plot_tipping, rclass
    version 16.0
    local _saved_varabbrev = c(varabbrev)
    local _restore_needed = 0
    local n_missing = .
    set varabbrev off
    capture noisily {

        syntax , A(string) B(string) C(string) D(string) ///
            MEAsure(string) TYpe(string) ///
            PARAM1(string) RANGE1(string) ///
            PARAM2(string) RANGE2(string) ///
            P1type(string) P2type(string) ///
            P1label(string) P2label(string) ///
            Steps(integer) BASE_se(string) BASE_sp(string) ///
            BASE_p1(string) BASE_p0(string) BASE_conf_rr(string) ///
            NUll(string) SCHeme(string) MEASURElabel(string) ///
            [TItle(string) RENDERname(name) PLOTOPTSFILE(string)]

        local param1type "`p1type'"
        local param2type "`p2type'"
        local param1label `"`p1label'"'
        local param2label `"`p2label'"'
        local graph_name ""
        if "`rendername'" != "" local graph_name "name(`rendername')"

        local plotopts ""
        if `"`plotoptsfile'"' != "" {
            tempname _plotopts_fh
            file open `_plotopts_fh' using "`plotoptsfile'", read text
            file read `_plotopts_fh' plotopts
            file close `_plotopts_fh'
        }

        _qba_plot_validate_cells, plot(tipping) a(`a') b(`b') c(`c') d(`d')

        if "`param1'" == "" | "`range1'" == "" | "`param2'" == "" | "`range2'" == "" {
            display as error "tipping requires param1() range1() param2() range2()"
            exit 198
        }
        if "`param1type'" != "`param2type'" {
            display as error "tipping requires param1() and param2() to be the same bias type"
            display as error "use two misclassification parameters or two confounding parameters"
            exit 198
        }
        if "`param1type'" == "selection" {
            display as error "tipping does not support selection parameters"
            display as error "use two misclassification parameters or two confounding parameters"
            exit 198
        }
        if inlist("`param1'", "rrcd", "rrud") & inlist("`param2'", "rrcd", "rrud") {
            display as error "tipping cannot sweep rrcd() and rrud() together"
            display as error "use one confounder-disease parameterization per plot"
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
        local obs_meas "scalar(`observed_value')"
        * Every tile is classified against the observed measure ("crosses
        * null" and "above/below observed"); with an undefined observed value
        * those comparisons against missing would label tiles at rc=0.
        if missing(`obs_meas') {
            display as error ///
                "observed `measurelabel' is undefined for these cells (zero denominator cell)"
            display as error ///
                "tipping tiles are classified against the observed value; supply cells with a defined observed measure"
            exit 198
        }

        preserve
        local _restore_needed = 1
        quietly {
            clear
            local total = `steps' * `steps'
            set obs `total'

            local lo1 : word 1 of `range1'
            local hi1 : word 2 of `range1'
            local lo2 : word 1 of `range2'
            local hi2 : word 2 of `range2'

            * x changes once per block of steps() rows, y within each block.
            * Assign the last grid coordinate directly to retain each endpoint.
            gen double x = cond(_n > `total' - `steps', `hi1', ///
                `lo1' + (`hi1' - `lo1') * (floor((_n - 1) / `steps') / (`steps' - 1)))
            gen double y = cond(mod(_n, `steps') == 0, `hi2', ///
                `lo2' + (`hi2' - `lo2') * (mod(_n - 1, `steps') / (`steps' - 1)))
            gen double z = .
            _qba_plot_grid z, family(`param1type') type(`type') measure(`measure') ///
                a(`a') b(`b') c(`c') d(`d') observed(scalar(`observed_value')) ///
                param1(`param1') x(x) param2(`param2') y(y) ///
                se(`base_se') sp(`base_sp') p1(`base_p1') p0(`base_p0') ///
                rrcd(`base_conf_rr')

            gen byte crosses_null = (z < `null' & `obs_meas' > `null') | ///
                (z > `null' & `obs_meas' < `null') if z < .
            gen byte above_obs = z > `obs_meas' if z < .

            count if z < .
            local n_usable = r(N)
            if `n_usable' == 0 {
                noisily display as error "all grid points are infeasible or undefined"
                exit 198
            }

            if `"`title'"' == "" local title "Tipping Point Analysis: `measurelabel'"

            twoway (scatter y x if crosses_null == 1, ///
                    mcolor(cranberry*.6) mlwidth(none) msymbol(square) msize(large)) ///
                (scatter y x if crosses_null == 0 & above_obs == 1, ///
                    mcolor(navy*.4) mlwidth(none) msymbol(square) msize(large)) ///
                (scatter y x if crosses_null == 0 & above_obs == 0, ///
                    mcolor(dkgreen*.4) mlwidth(none) msymbol(square) msize(large)), ///
                title(`"`title'"') ///
                xtitle("`param1label'") ytitle("`param2label'") ///
                legend(order(1 "Opposite side of null" 2 "Above observed" 3 "At or below observed") rows(1) pos(6)) ///
                scheme(`scheme') `graph_name' ///
                `plotopts'

            count if missing(z)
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
