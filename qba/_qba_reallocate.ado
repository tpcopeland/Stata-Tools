*! _qba_reallocate Version 1.2.2  2026/12/15
*! Reallocate one stratum by two binomial draws (Fox, MacLehose & Lash 2023)
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: nclass

capture program drop _qba_reallocate
program define _qba_reallocate
    version 16.0
    local original = c(varabbrev)
    set varabbrev off
    capture noisily {
        syntax , POSitive(string) NEGative(string) PPV(varname numeric) ///
            FORate(varname numeric) MEASure(varname numeric) GENerate(name)

        * The search and complementary cell both require unit precision
        * at every possible allocation, including the full stratum total.
        if `positive' > 2^53 - `negative' {
            display as error "totalerror requires stratum totals no larger than 2^53"
            exit 198
        }

        * The observed positives and negatives have different probabilities
        * of being truly positive. A probability of 0 or 1 is deterministic.
        quietly generate double `generate' = ///
            cond(`ppv' == 1, `positive', cond(`ppv' == 0, 0, rbinomial(`positive', `ppv'))) + ///
            cond(`forate' == 1, `negative', cond(`forate' == 0, 0, rbinomial(`negative', `forate')))

        * [FN] rbinomial() excludes extreme interior probabilities. On
        * those rows invert the binomial CDF, without rounding p to 0 or 1.
        quietly count if missing(`generate') & !missing(`measure')
        if r(N) {
            tempvar retry u low high mid cdf
            quietly generate byte `retry' = missing(`generate') & !missing(`measure')
            foreach side in positive negative {
                tempvar draw
                local draw_`side' `draw'
                local n ``side''
                local p `ppv'
                if "`side'" == "negative" local p `forate'
                quietly generate double `draw' = cond(`p' == 1, `n', 0) if `retry' & inrange(`p', 0, 1)
                quietly count if `retry' & `p' > 0 & `p' < 1
                if r(N) == 0 continue
                quietly generate double `u' = runiform() if `retry' & `p' > 0 & `p' < 1
                quietly generate double `low' = 0 if !missing(`u')
                quietly generate double `high' = `n' if !missing(`u')
                quietly generate double `mid' = .
                quietly generate double `cdf' = .
                local width = `n'
                while `width' >= 1 {
                    quietly replace `mid' = `low' + floor((`high' - `low') / 2) if `low' < `high'
                    quietly replace `cdf' = binomial(`n', `mid', `p') if `low' < `high'
                    quietly count if `low' < `high' & missing(`cdf')
                    if r(N) {
                        display as error "binomial CDF is undefined during total-error reallocation"
                        exit 498
                    }
                    quietly replace `high' = `mid' if `low' < `high' & `cdf' >= `u'
                    quietly replace `low' = `mid' + 1 if `low' < `high' & `cdf' < `u'
                    local width = floor(`width' / 2)
                }
                quietly replace `draw' = `low' if !missing(`u')
                drop `u' `low' `high' `mid' `cdf'
            }
            quietly replace `generate' = `draw_positive' + `draw_negative' if `retry'
        }
    }
    local rc = _rc
    set varabbrev `original'
    if `rc' exit `rc'
end
