*! _psdash_validate_levels Version 1.9.7  2026/12/17
*! Validate multi-group treatment levels for psdash result-name contracts
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: nclass

program define _psdash_validate_levels, nclass
    version 16.0
    local _vao = c(varabbrev)
    set varabbrev off
    capture noisily {

        syntax , [LEVELS(string asis) VARiable(varname numeric) ///
            CARDinality(varname numeric) SAMPLEvar(varname)]

        * psdash diagnoses at most 100 treatment groups. Larger counts are
        * refused before any caller runs levelsof: an identifier given as the
        * treatment has one level per row, and listing them can exceed the
        * longest line Stata accepts (r(920)) or run for minutes.
        local _maxk 100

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
            local cardinality "`variable'"
        }

        * cardinality(): the group cap alone, for callers whose own checks
        * (binary 0/1, fitted levels) follow the level list.
        if "`cardinality'" != "" {
            local _sv ""
            if "`samplevar'" != "" local _sv "& `samplevar'"
            quietly summarize `cardinality' if !missing(`cardinality') `_sv', meanonly
            local _cn = r(N)
            local _crange = r(max) - r(min)
            * An integer range no wider than the cap cannot hold more levels
            * (variable() has already proved the values are integers);
            * otherwise count the distinct values without building a list.
            local _cint = ("`variable'" != "")
            if !`_cint' & `_cn' > 0 & `_crange' < `_maxk' {
                quietly count if !missing(`cardinality') & ///
                    `cardinality' != floor(`cardinality') `_sv'
                local _cint = (r(N) == 0)
            }
            if `_cn' > 0 & !(`_cint' & `_crange' < `_maxk') {
                tempvar _cs
                quietly gen byte `_cs' = !missing(`cardinality') `_sv'
                tempname _nk
                mata: st_numscalar("`_nk'", rows(uniqrows(st_data(., "`cardinality'", "`_cs'"))))
                if `_nk' > `_maxk' {
                    local _nks = strtrim(string(`_nk', "%15.0fc"))
                    display as error "treatment `cardinality' has `_nks' distinct levels; psdash supports at most `_maxk' treatment groups"
                    display as error "  check that `cardinality' is the treatment and not an identifier or a score"
                    exit 134
                }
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
