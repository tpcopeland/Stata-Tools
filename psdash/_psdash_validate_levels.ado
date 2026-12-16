*! _psdash_validate_levels Version 1.9.6  2026/12/16
*! Validate multi-group treatment levels for psdash result-name contracts
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: nclass

program define _psdash_validate_levels, nclass
    version 16.0
    local _vao = c(varabbrev)
    set varabbrev off
    capture noisily {

        syntax , [LEVELS(string asis) VARiable(varname numeric) SAMPLEvar(varname)]

        * variable(): check the values before the caller lists them. A
        * continuous variable given as the treatment (usually the propensity
        * score) has one level per row, and in a large sample that list is
        * longer than any line Stata accepts (r(920)).
        if "`variable'" != "" {
            local _sv ""
            if "`samplevar'" != "" local _sv "& `samplevar'"
            quietly summarize `variable' if !missing(`variable') & ///
                (`variable' < 0 | `variable' != floor(`variable')) `_sv', meanonly
            if r(N) > 0 {
                local _bad = strtrim(string(r(min), "%18.0g"))
                display as error "multi-group treatment levels must be nonnegative integers"
                display as error "  unsupported level of `variable': `_bad'"
                display as error "  if `variable' is the propensity score, name the treatment before it;"
                display as error "  otherwise recode treatment levels before using psdash multi-group diagnostics"
                exit 198
            }
        }

        foreach _lv of local levels {
            capture confirm integer number `_lv'
            local _int_rc = _rc
            capture confirm name ps_`_lv'
            local _name_rc = _rc
            if `_int_rc' | `_name_rc' | real("`_lv'") < 0 {
                display as error "multi-group treatment levels must be nonnegative integers"
                display as error "  unsupported level: `_lv'"
                display as error "  recode treatment levels before using psdash multi-group diagnostics"
                exit 198
            }
        }
    }
    local rc = _rc
    set varabbrev `_vao'
    if `rc' == 0 return clear
    if `rc' exit `rc'
end
