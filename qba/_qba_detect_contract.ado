*! _qba_detect_contract Version 1.2.3  2026/12/16
*! Internal helper: detect active estimator contracts consumable by qba
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: rclass

capture program drop _qba_detect_contract
program define _qba_detect_contract, rclass
    version 16.0
    local _saved_varabbrev = c(varabbrev)
    set varabbrev off
    capture noisily {

        local has_contract = 0
        local estimate .
        local se .
        local ci_lo .
        local ci_hi .
        local source ""
        local cmd ""
        local measure ""
        local outcome ""
        local treatment ""
        local estimand ""

        local cmd "`e(cmd)'"
        local cmd_l = lower("`cmd'")

        if inlist("`cmd_l'", "tmle", "ltmle") {
            if !missing(e(tau)) {
                local has_contract = 1
                local source "`cmd_l'"

                * Keep the scalar references, including missing optional
                * fields. A decimal round trip can move a CI limit to 1.
                local estimate e(tau)
                local se e(se)
                local ci_lo e(ci_lo)
                local ci_hi e(ci_hi)

                local outcome "`e(outcome)'"
                local treatment "`e(treatment)'"
                local estimand "`e(estimand)'"

                foreach _name in measure effect_measure qba_measure {
                    local _candidate "`e(`_name')'"
                    local _candidate = upper(strtrim(`"`_candidate'"'))
                    if "`_candidate'" == "" continue
                    if inlist("`_candidate'", "OR", "ODDS RATIO", "ODDS_RATIO") {
                        local declared "OR"
                    }
                    else if inlist("`_candidate'", "RR", "RISK RATIO", ///
                        "RISK_RATIO", "RELATIVE RISK", "RELATIVE_RISK") {
                        local declared "RR"
                    }
                    else if inlist("`_candidate'", "RD", "RISK DIFFERENCE", "RISK_DIFFERENCE") {
                        local declared "RD"
                    }
                    else if inlist("`_candidate'", "MD", "MEAN DIFFERENCE", "MEAN_DIFFERENCE") {
                        local declared "MD"
                    }
                    else if "`_candidate'" == "COEFFICIENT" {
                        local declared "coefficient"
                    }
                    else {
                        display as error "unsupported effect measure in e(`_name')"
                        exit 198
                    }
                    if "`measure'" != "" & "`measure'" != "`declared'" {
                        display as error "the active `source' contract declares conflicting effect measures"
                        exit 198
                    }
                    local measure "`declared'"
                }
                if inlist("`measure'", "", "RD", "MD") local measure "coefficient"
            }
        }

        return scalar has_contract = `has_contract'
        return scalar estimate = `estimate'
        return scalar se = `se'
        return scalar ci_lo = `ci_lo'
        return scalar ci_hi = `ci_hi'
        return local source "`source'"
        return local cmd "`cmd'"
        return local measure "`measure'"
        return local outcome "`outcome'"
        return local treatment "`treatment'"
        return local estimand "`estimand'"

    }
    local rc = _rc
    set varabbrev `_saved_varabbrev'
    if `rc' exit `rc'
end
