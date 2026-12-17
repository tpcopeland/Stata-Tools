*! _psdash_weights_modify Version 1.9.7  2026/12/17
*! Create trimmed, truncated, or stabilized weights
*! Author: Timothy P Copeland, Karolinska Institutet
*! Internal helper

program define _psdash_weights_modify, rclass
    version 16.0
    local _vao = c(varabbrev)
    set varabbrev off
    capture noisily {
        syntax , Wvar(varname numeric) TREATment(varname numeric) ///
            SAMPLEvar(varname) N(real) GENerate(name) WVARLabel(string) ///
            [TRIM(real 0) TRUNCate(string) STABilize replace ///
             LEVELS(string asis) MULTIgroup(string)]

        if "`truncate'" == "" local truncate 0
        return clear

        quietly {
            * Build the modified weight in a tempvar and commit it to
            * generate() only after every check passes: a failing trim()
            * must neither destroy a replace() target nor leave a partly
            * built variable behind.
            local _target `generate'
            tempvar generate

            if `trim' != 0 {
                _pctile `wvar' if `samplevar', p(`trim')
                local trim_val : display %21x r(r1)
                gen double `generate' = min(`wvar', `trim_val') if `samplevar'
                label variable `generate' `"`wvarlabel' trimmed at p`trim'"'
                local action "Trimmed at p`trim' (cutoff: `=string(`trim_val', "%6.3f")')"
            }
            else if `truncate' != 0 {
                gen double `generate' = min(`wvar', `truncate') if `samplevar'
                label variable `generate' `"`wvarlabel' truncated at `truncate'"'
                local action "Truncated at `truncate'"
            }
            else if "`stabilize'" != "" {
                if "`multigroup'" == "" | "`multigroup'" == "0" {
                    summarize `treatment' if `samplevar'
                    local p_treat = r(mean)
                    gen double `generate' = cond(`treatment' == 1, ///
                        `p_treat' * `wvar', (1 - `p_treat') * `wvar') if `samplevar'
                    label variable `generate' `"`wvarlabel' stabilized"'
                    local action "Stabilized (P(T=1) = `=string(`p_treat', "%6.3f")')"
                }
                else {
                    gen double `generate' = . if `samplevar'
                    foreach lev of local levels {
                        count if `treatment' == `lev' & `samplevar'
                        local p_`lev' = r(N) / `n'
                        replace `generate' = `p_`lev'' * `wvar' ///
                            if `treatment' == `lev' & `samplevar'
                    }
                    label variable `generate' `"`wvarlabel' stabilized"'

                    local action "Stabilized ("
                    local first = 1
                    foreach lev of local levels {
                        if `first' {
                            local action "`action'P(A=`lev') = `=string(`p_`lev'', "%6.3f")'"
                            local first = 0
                        }
                        else {
                            local action "`action', P(A=`lev') = `=string(`p_`lev'', "%6.3f")'"
                        }
                    }
                    local action "`action')"
                }
            }

            summarize `generate' if `samplevar', detail
            local new_min : display %21x r(min)
            local new_max : display %21x r(max)
            local new_scale `new_max'
            if missing(`new_scale') | `new_scale' <= 0 {
                noisily display as error "modified weights must have positive total weight"
                exit 198
            }
            tempvar new_wt_scaled new_wt_scaled_sq
            gen double `new_wt_scaled' = `generate' / `new_scale' if `samplevar'
            summarize `new_wt_scaled' if `samplevar'
            local new_mean : display %21x r(mean) * `new_scale'
            local new_sd = r(sd) * `new_scale'
            local new_cv = r(sd) / r(mean)
            local new_sum_wt : display %21x r(sum)
            gen double `new_wt_scaled_sq' = `new_wt_scaled'^2 if `samplevar'
            summarize `new_wt_scaled_sq' if `samplevar'
            local new_sum_wt_sq : display %21x r(sum)
            local new_ess : display %21x (`new_sum_wt'^2) / `new_sum_wt_sq'
            local new_ess_pct : display %21x (100 * (`new_sum_wt'^2)) / (`n' * `new_sum_wt_sq')
            drop `new_wt_scaled' `new_wt_scaled_sq'

            if "`replace'" != "" {
                capture confirm variable `_target', exact
                if !_rc drop `_target'
            }
            rename `generate' `_target'
        }

        return scalar new_mean = `new_mean'
        return scalar new_sd = `new_sd'
        return scalar new_min = `new_min'
        return scalar new_max = `new_max'
        return scalar new_cv = `new_cv'
        return scalar new_ess = `new_ess'
        return scalar new_ess_pct = `new_ess_pct'
        return local action "`action'"
    }
    local rc = _rc
    set varabbrev `_vao'
    if `rc' exit `rc'
end
