*! _qba_plot_distribution Version 1.2.3  2026/12/16
*! Internal helper: qba distribution plot branch
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: rclass

capture program drop _qba_plot_distribution
program define _qba_plot_distribution, rclass
    version 16.0
    local _saved_varabbrev = c(varabbrev)
    local _restore_needed = 0
    local measure_return ""
    set varabbrev off
    capture noisily {

        syntax , USing(string) OBServed(string) NUll(string) MEAsure(string) ///
            MEASUREuser(integer) SCHeme(string) ///
            [TItle(string) RENDERname(name) PLOTOPTSFILE(string)]

        local graph_name ""
        if "`rendername'" != "" local graph_name "name(`rendername')"

        local plotopts ""
        if `"`plotoptsfile'"' != "" {
            tempname _plotopts_fh
            file open `_plotopts_fh' using "`plotoptsfile'", read text
            file read `_plotopts_fh' plotopts
            file close `_plotopts_fh'
        }

        if `"`macval(using)'"' == "" {
            display as error "distribution plot requires using(filename)"
            exit 198
        }
        * qba_plot checks presence; observed() is always supplied here and
        * a missing null() means "use the measure's null".
        if missing(`observed') {
            display as error "observed() must be nonmissing"
            exit 198
        }

        preserve
        local _restore_needed = 1
        quietly {
            use `"`macval(using)'"', clear

            local result_var ""
            local result_count = 0
            foreach v in corrected_or corrected_rr corrected_hr corrected_irr corrected_coefficient {
                capture confirm variable `v'
                if !_rc {
                    local ++result_count
                    local result_var "`v'"
                }
            }
            if `result_count' == 0 {
                noisily display as error `"no supported corrected result variable found in `macval(using)'"'
                noisily display as error "expected corrected_or, corrected_rr, corrected_hr, corrected_irr, or corrected_coefficient"
                exit 198
            }
            if `measureuser' {
                local requested_measure = lower("`measure'")
                local requested_var "corrected_`requested_measure'"
                if "`measure'" == "COEFFICIENT" local requested_var "corrected_coefficient"
                capture confirm variable `requested_var'
                if _rc {
                    noisily display as error `"measure(`requested_measure') requested, but `requested_var' was not found in `macval(using)'"'
                    exit 198
                }
                local result_var "`requested_var'"
            }
            else if `result_count' > 1 {
                noisily display as error `"`macval(using)' contains multiple corrected result variables"'
                noisily display as error "choose measure(OR), measure(RR), measure(HR), measure(IRR), or measure(coefficient)"
                exit 198
            }
            capture confirm numeric variable `result_var'
            if _rc {
                noisily display as error "`result_var' must be numeric"
                exit 198
            }

            count if `result_var' < .
            if r(N) == 0 {
                noisily display as error "`result_var' contains no nonmissing values"
                exit 198
            }

            local inferred_measure = strupper(subinstr("`result_var'", "corrected_", "", 1))
            if !`measureuser' local measure "`inferred_measure'"
            if `measureuser' & "`measure'" != "`inferred_measure'" {
                noisily display as error `"measure() does not match `result_var' in `macval(using)'"'
                exit 198
            }
            local measurelabel "`measure'"
            if "`measure'" == "COEFFICIENT" local measurelabel "Coefficient"
            if missing(`null') {
                if "`measure'" == "COEFFICIENT" local null 0
                else local null 1
            }
            if "`measure'" != "COEFFICIENT" {
                if `observed' < 0 | `null' <= 0 {
                    noisily display as error ///
                        "observed() must be >= 0 and null() must be > 0 for an `measure' distribution plot"
                    exit 198
                }
                count if `result_var' < 0
                if r(N) > 0 {
                    noisily display as error "`result_var' contains negative ratios"
                    exit 198
                }
            }

            summarize `result_var', detail
            local med : display %24.17g r(p50)
            local vertical_label "Density"
            local legend_entries `"1 "Monte Carlo" 2 "Density""'
            local distributions `"(histogram `result_var', fcolor(navy%25) lcolor(navy%80) bin(50) density) (kdensity `result_var', lcolor(navy) lwidth(medthick))"'
            if r(min) == r(max) {
                * A constant sample has probability one at its single value.
                local distributions "(scatteri 1 `med', mcolor(navy) msymbol(O))"
                local vertical_label "Probability mass"
                local legend_entries `"1 "Monte Carlo""'
            }

            if `"`title'"' == "" local title "Distribution of Corrected `measurelabel'"

            twoway `distributions', ///
                xscale(range(`null' `observed')) ///
                xline(`observed', lcolor(red) lwidth(medthick) lpattern(dash)) ///
                xline(`null', lcolor(gs6) lwidth(medthick) lpattern(solid)) ///
                xline(`med', lcolor("0 150 60") lwidth(medthick) lpattern(dash)) ///
                title(`"`title'"') ///
                xtitle("Corrected `measurelabel'") ///
                ytitle("`vertical_label'") ///
                legend(order(`legend_entries') ///
                    note("Red dashed=observed, Gray solid=null, Green dashed=median") pos(6) rows(1)) ///
                scheme(`scheme') `graph_name' ///
                `plotopts'

            local measure_return "`measure'"
        }

    }
    local rc = _rc
    if `_restore_needed' {
        capture restore
    }
    set varabbrev `_saved_varabbrev'
    if `rc' exit `rc'

    return local measure "`measure_return'"
end
