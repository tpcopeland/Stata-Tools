*! _qba_near_pair Version 1.2.3  2026/12/16
*! Compensate rounding in the two numerators of a nearly singular inverse
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: nclass

capture program drop _qba_near_pair
program define _qba_near_pair
    version 16.0
    local original = c(varabbrev)
    set varabbrev off
    capture noisily {
        syntax anything(name=cells), SE(string) SP(string) DENOM(name) ///
            TOTAL(name) POS(name) NEG(name) [MASK(varname numeric)]
        gettoken x y : cells
        local y = strtrim("`y'")
        local make "scalar"
        local write "scalar"
        local scratch "tempname"
        if "`mask'" != "" {
            local make "quietly generate double"
            local write "quietly replace"
            local scratch "tempvar"
            local where "if `mask'"
        }

        * For a small determinant even one rounding error in Sp*(x+y)-y
        * can move a whole observation. Retain the low part of the sum
        * (FastTwoSum) and each product (Dekker split, Ogita, Rump &
        * Oishi 2005, algorithms 3.2 and 3.3). Store each high part first.
        * Scale by an exact power of two to leave room for splitting
        * large inputs and to retain the low product of tiny inputs.
        `scratch' scale sx sy sum tail
        `make' `scale' = cond(`total' > 1e150, (1.0000000000000X+200), ///
            cond(`total' < 1e-150, (1.0000000000000X-200), 1)) `where'
        `make' `sx' = `x' / `scale' `where'
        `make' `sy' = `y' / `scale' `where'
        `make' `sum' = `total' / `scale' `where'
        local x `sx'
        local y `sy'
        local total `sum'
        `make' `tail' = min(`x',`y') - (`total' - max(`x',`y')) `where'
        foreach v in total sp se {
            `scratch' split rem hi_`v' lo_`v'
            `make' `split' = 134217729 * ``v'' `where'
            `make' `rem' = `split' - ``v'' `where'
            `make' `hi_`v'' = `split' - `rem' `where'
            `make' `lo_`v'' = ``v'' - `hi_`v'' `where'
        }
        foreach v in sp se {
            local subtract "`y'"
            local out "`pos'"
            if "`v'" == "se" {
                local subtract "`x'"
                local out "`neg'"
            }
            `scratch' product error
            `make' `product' = ``v'' * `total' `where'
            `make' `error' = `lo_`v'' * `lo_total' - (((`product' - ///
                `hi_`v'' * `hi_total') - `lo_`v'' * `hi_total') - ///
                `hi_`v'' * `lo_total') `where'
            `write' `out' = ((`product' - `subtract') + ///
                (`error' + ``v'' * `tail')) / `denom' * `scale' `where'
        }
    }
    local rc = _rc
    set varabbrev `original'
    if `rc' exit `rc'
end
