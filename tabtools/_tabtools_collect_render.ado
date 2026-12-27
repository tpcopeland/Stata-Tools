*! _tabtools_collect_render Version 1.2.6  2026/12/27
*! Render selected collect layouts from collect save .stjson into current dataset
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: rclass

program define _tabtools_collect_render, rclass
    version 17.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    tempfile _collect_json
    local _json "`_collect_json'.stjson"
    capture noisily {
        syntax , TYPE(string) ROWDIM(string) RESULTS(string) ///
            [ROWLevels(string) COLDIM(string) COLLevels(string) SEP(string) DROPEmpty FACTORParents OMITMap ROWKeys PARENTKeys UNIQUEKeys EQLevels(string)]

        local type = lower(strtrim("`type'"))
        if "`rowkeys'" != "" & "`type'" != "main" {
            noisily display as error "rowkeys requires type(main)"
            exit 198
        }
        if "`parentkeys'" != "" & "`rowkeys'" == "" {
            noisily display as error "parentkeys requires rowkeys"
            exit 198
        }
        if !inlist("`type'", "meta", "stats", "main", "icc", "desctab", "raw") {
            noisily display as error "type() must be meta, stats, main, icc, desctab, or raw"
            exit 198
        }
        if inlist("`type'", "meta", "stats") & `"`coldim'"' != "" {
            noisily display as error "coldim() is not supported with type(`type')"
            exit 198
        }
        * sep() is read in Mata only: the text is never re-expanded
        mata: st_local("sep", st_local("sep") == "" ? ", " : st_local("sep"))

        quietly collect save "`_json'", replace

        local _rowdims = subinstr(strtrim(`"`rowdim'"'), "#", " ", .)
        local _rowdims : list retokenize _rowdims
        local _row_dim_n : word count `_rowdims'
        if `_row_dim_n' == 0 {
            noisily display as error "rowdim() must specify at least one collect dimension"
            exit 198
        }
        if `_row_dim_n' > 1 & `"`rowlevels'"' != "" {
            noisily display as error "rowlevels() is not supported with compound rowdim()"
            exit 198
        }
        if `_row_dim_n' > 1 & !inlist("`type'", "main", "desctab") {
            noisily display as error "compound rowdim() is supported only for type(main) and type(desctab)"
            exit 198
        }

        local _tt_row_dim_n = `_row_dim_n'
        local _row_n = 1
        local _tt_rowdim_label ""
        forvalues _d = 1/`_row_dim_n' {
            local _dim : word `_d' of `_rowdims'
            local _tt_row_dim_`_d' `"`_dim'"'
            if `_row_dim_n' == 1 {
                _tt_collect_dim_locals `"`_dim'"', levels(`"`rowlevels'"')
            }
            else {
                _tt_collect_dim_locals `"`_dim'"'
            }
            local _dim_n = r(n)
            if `_dim_n' == 0 {
                noisily display as error "collect dimension `_dim' has no levels"
                exit 459
            }
            local _tt_row_dim_`_d'_n = `_dim_n'
            * C1 (codex audit 2026-09-26): labels are copied from r() in
            * Mata, never re-expanded, so a $word or a backtick in a
            * collected label reaches the table as typed.
            if `_d' == 1 mata: st_local("_tt_rowdim_label", st_global("r(dimlabel)"))
            else mata: st_local("_tt_rowdim_label", st_local("_tt_rowdim_label") + "#" + st_global("r(dimlabel)"))
            forvalues _i = 1/`_dim_n' {
                local _tt_row_dim_`_d'_level_`_i' `"`r(level_`_i')'"'
                mata: st_local("_tt_row_dim_`_d'_label_`_i'", st_global("r(label_`_i')"))
                if `_row_dim_n' == 1 {
                    local _tt_row_level_`_i' `"`r(level_`_i')'"'
                    mata: st_local("_tt_row_label_`_i'", st_global("r(label_`_i')"))
                }
            }
            local _row_n = `_row_n' * `_dim_n'
        }

        local _col_n = 0
        local _tt_col_dim_n = 0
        local _tt_coldim_label ""
        if `"`coldim'"' != "" {
            local _coldims = subinstr(strtrim(`"`coldim'"'), "#", " ", .)
            local _coldims : list retokenize _coldims
            local _col_dim_n : word count `_coldims'
            if `_col_dim_n' == 0 {
                noisily display as error "coldim() must specify at least one collect dimension"
                exit 198
            }
            if `_col_dim_n' > 1 & `"`collevels'"' != "" {
                noisily display as error "collevels() is not supported with compound coldim()"
                exit 198
            }
            if `_col_dim_n' > 1 & !inlist("`type'", "desctab") {
                noisily display as error "compound coldim() is supported only for type(desctab)"
                exit 198
            }

            local _tt_col_dim_n = `_col_dim_n'
            local _col_n = 1
            forvalues _d = 1/`_col_dim_n' {
                local _dim : word `_d' of `_coldims'
                local _tt_col_dim_`_d' `"`_dim'"'
                if `_col_dim_n' == 1 {
                    _tt_collect_dim_locals `"`_dim'"', levels(`"`collevels'"')
                }
                else {
                    _tt_collect_dim_locals `"`_dim'"'
                }
                local _dim_n = r(n)
                if `_dim_n' == 0 {
                    noisily display as error "collect dimension `_dim' has no levels"
                    exit 459
                }
                local _tt_col_dim_`_d'_n = `_dim_n'
                if `_d' == 1 mata: st_local("_tt_coldim_label", st_global("r(dimlabel)"))
                else mata: st_local("_tt_coldim_label", st_local("_tt_coldim_label") + "#" + st_global("r(dimlabel)"))
                forvalues _i = 1/`_dim_n' {
                    local _tt_col_dim_`_d'_level_`_i' `"`r(level_`_i')'"'
                    mata: st_local("_tt_col_dim_`_d'_label_`_i'", st_global("r(label_`_i')"))
                    if `_col_dim_n' == 1 {
                        local _tt_col_level_`_i' `"`r(level_`_i')'"'
                        mata: st_local("_tt_col_label_`_i'", st_global("r(label_`_i')"))
                    }
                }
                local _col_n = `_col_n' * `_dim_n'
            }
        }

        _tt_collect_result_locals, results(`"`results'"')
        local _res_n = r(n)
        if `_res_n' == 0 {
            noisily display as error "no result levels specified"
            exit 198
        }
        forvalues _i = 1/`_res_n' {
            local _tt_res_level_`_i' `"`r(level_`_i')'"'
            mata: st_local("_tt_res_label_`_i'", st_global("r(label_`_i')"))
        }

        local _dropempty = ("`dropempty'" != "")
        local _factorparents = ("`factorparents'" != "")
        local _omitmap = ("`omitmap'" != "")
        local _tt_omit_n = 0
        mata: _tt_collect_render_mata(`"`_json'"', `"`type'"', `"`rowdim'"', ///
            `"`coldim'"', st_local("sep"), `_row_n', `_col_n', `_res_n', `_dropempty', ///
            `_factorparents', `_omitmap')

        * desctab must filter totals and missing categories by raw collect
        * identity, never by rendered labels such as "Total" or "Missing".
        * Row keys and flags were posted directly from Mata during rendering;
        * attach column flags as variable characteristics here.
        if "`type'" == "desctab" {
            quietly ds A _tt_row_key _tt_row_total _tt_row_missing, not
            local _data_vars `r(varlist)'
            local _data_pos = 0
            foreach _v of local _data_vars {
                local ++_data_pos
                local _group = ceil(`_data_pos' / `_res_n')
                local _col_key ""
                local _col_total = 0
                local _col_missing = 0
                if `"`coldim'"' != "" {
                    local _q = `_group' - 1
                    forvalues _d = `_col_dim_n'(-1)1 {
                        local _dn = `_tt_col_dim_`_d'_n'
                        local _pi = mod(`_q', `_dn') + 1
                        local _q = floor(`_q' / `_dn')
                        local _ci_lev_`_d' `"`_tt_col_dim_`_d'_level_`_pi''"'
                    }
                    forvalues _d = 1/`_col_dim_n' {
                        local _dim `"`_tt_col_dim_`_d''"'
                        local _lev `"`_ci_lev_`_d''"'
                        if `_d' == 1 local _col_key `"`_dim'[`_lev']"'
                        else local _col_key `"`_col_key'#`_dim'[`_lev']"'
                        if `"`_lev'"' == ".m" local _col_total = 1
                        if `"`_lev'"' != ".m" & regexm(`"`_lev'"', "^[.][a-z]?$") local _col_missing = 1
                    }
                }
                char `_v'[_tabtools_col_key] `"`_col_key'"'
                char `_v'[_tabtools_col_total] "`_col_total'"
                char `_v'[_tabtools_col_missing] "`_col_missing'"
            }
        }

        quietly ds
        local _vars `r(varlist)'
        return scalar N = _N
        return scalar k = c(k)
        return scalar n_rows = _N
        return scalar n_cols = c(k)
        return local varlist "`_vars'"
        return local source "collect_stjson"
        * omitmap: per (model column, colname level) constraint class recorded by
        * collect itself -- "base", "omit", or "empty". Stata's collection strips
        * the b./o. markers from the colname level it exposes, so a constrained
        * factor level cannot be classified from the rendered table; this is the
        * only place the distinction survives.
        if `_omitmap' {
            return scalar omit_n = `_tt_omit_n'
            forvalues _ok = 1/`_tt_omit_n' {
                return local omit_key_`_ok' `"`_tt_omit_key_`_ok''"'
                return local omit_val_`_ok' `"`_tt_omit_val_`_ok''"'
            }
        }
        else return scalar omit_n = 0
    }
    local rc = _rc
    capture erase "`_json'"
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
end

cap program drop _tt_collect_dim_locals
program define _tt_collect_dim_locals, rclass
    version 17.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    capture noisily {
    syntax anything(name=args) [, LEVELS(string)]
    gettoken dim args : args
    if `"`dim'"' == "" | strtrim(`"`args'"') != "" {
        exit 198
    }

    local _explicit_levels = (`"`levels'"' != "")
    if !`_explicit_levels' {
        quietly collect levelsof `dim'
        local levels `"`s(levels)'"'
    }
    else {
        local levels `"`levels'"'
    }
    * Tokenize levels preserving multi-word quoted levels and original string
    * spellings (e.g. "0.5" stays "0.5", never round-tripped to ".5"). Re-sort
    * purely numeric levels numerically only when levels() was not explicitly
    * supplied by the caller.
    local _n_ord = 0
    local _n_tot = 0
    local _all_numeric = 1
    local _rem : copy local levels
    while `: length local _rem' {
        gettoken _lev _rem : _rem
        if `"`macval(_lev)'"' == ".m" {
            local ++_n_tot
            local _tot_`_n_tot' `"`macval(_lev)'"'
        }
        else {
            local ++_n_ord
            local _ord_`_n_ord' `"`macval(_lev)'"'
            if missing(real(`"`macval(_lev)'"')) local _all_numeric = 0
        }
    }
    if !`_explicit_levels' & `_all_numeric' & `_n_ord' > 1 {
        mata: _tt_collect_sort_ord(`_n_ord')
    }
    local n = `_n_ord' + `_n_tot'
    local _out_levels ""
    forvalues _i = 1/`_n_ord' {
        local _lv_`_i' : copy local _ord_`_i'
        if strpos(`"`macval(_lv_`_i')'"', " ") local _out_levels `"`macval(_out_levels)' "`macval(_lv_`_i')'""'
        else local _out_levels `"`macval(_out_levels)' `macval(_lv_`_i')'"'
    }
    forvalues _i = 1/`_n_tot' {
        local _idx = `_n_ord' + `_i'
        local _lv_`_idx' : copy local _tot_`_i'
        local _out_levels `"`macval(_out_levels)' `macval(_lv_`_idx')'"'
    }
    local levels = strtrim(`"`macval(_out_levels)'"')

    * C1 (codex audit 2026-09-26): collect label list hands back each
    * label as typed; it is copied and compared in Mata and returned with
    * macval(), so a $word or a backtick in a label is never expanded.
    local dimlabel `"`dim'"'
    local k = 0
    capture quietly collect label list `dim'
    if _rc == 0 {
        mata: st_local("dimlabel", (st_global("s(label)") != "" ? st_global("s(label)") : st_local("dimlabel")))
        local k = real("`s(k)'")
        forvalues i = 1/`k' {
            local _map_level_`i' `"`s(level`i')'"'
            mata: st_local("_map_label_`i'", st_global("s(label`i')"))
        }
    }

    forvalues i = 1/`n' {
        local lev : copy local _lv_`i'
        local lab ""
        forvalues j = 1/`k' {
            if `"`macval(_map_level_`j')'"' == `"`macval(lev)'"' local lab : copy local _map_label_`j'
        }
        if `"`macval(lab)'"' == "" local lab : copy local lev
        return local level_`i' `"`macval(lev)'"'
        return local label_`i' `"`macval(lab)'"'
    }

    return scalar n = `n'
    return local levels `"`macval(levels)'"'
    return local dimlabel `"`macval(dimlabel)'"'
    }
    local _rc_outer = _rc
    set varabbrev `_orig_varabbrev'
    if `_rc_outer' exit `_rc_outer'
end

cap program drop _tt_collect_result_locals
program define _tt_collect_result_locals, rclass
    version 17.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    capture noisily {
    syntax , RESULTS(string)

    local k = 0
    capture quietly collect label list result
    if _rc == 0 {
        local k = real("`s(k)'")
        forvalues i = 1/`k' {
            local _map_level_`i' `"`s(level`i')'"'
            mata: st_local("_map_label_`i'", st_global("s(label`i')"))
        }
    }

    local n : word count `results'
    forvalues i = 1/`n' {
        local lev : word `i' of `results'
        local lab ""
        forvalues j = 1/`k' {
            if `"`_map_level_`j''"' == `"`lev'"' local lab : copy local _map_label_`j'
        }
        if `"`macval(lab)'"' == "" local lab `"`lev'"'
        return local level_`i' `"`lev'"'
        return local label_`i' `"`macval(lab)'"'
    }

    return scalar n = `n'
    return local levels `"`results'"'
    }
    local _rc_outer = _rc
    set varabbrev `_orig_varabbrev'
    if `_rc_outer' exit `_rc_outer'
end

version 17.0
capture mata: mata drop _tt_collect_render_mata()
capture mata: mata drop _tt_collect_sort_ord()
capture mata: mata drop _tt_collect_has_frag()
capture mata: mata drop _tt_collect_items()
capture mata: mata drop _tt_collect_scan()
capture mata: mata drop _tt_collect_filter_results()
capture mata: mata drop _tt_collect_index()
capture mata: mata drop _tt_collect_render_meta()
capture mata: mata drop _tt_collect_render_icc()
capture mata: mata drop _tt_collect_render_main()
capture mata: mata drop _tt_collect_render_main_multirow()
capture mata: mata drop _tt_collect_render_desctab()
capture mata: mata drop _tt_collect_render_desc_multi()
capture mata: mata drop _tt_collect_render_raw()
capture mata: mata drop _tt_collect_item()
capture mata: mata drop _tt_collect_sum_items()
capture mata: mata drop _tt_collect_ci()
capture mata: mata drop _tt_collect_lookup_key()
capture mata: mata drop _tt_collect_key_fragment()
capture mata: mata drop _tt_collect_dim_tokens()
capture mata: mata drop _tt_collect_has_any()
capture mata: mata drop _tt_collect_row_dims()
capture mata: mata drop _tt_collect_row_levels()
capture mata: mata drop _tt_collect_row_labels()
capture mata: mata drop _tt_collect_col_dims()
capture mata: mata drop _tt_collect_col_levels()
capture mata: mata drop _tt_collect_col_labels()
capture mata: mata drop _tt_collect_parent_label()
capture mata: mata drop _tt_collect_join_labels()
capture mata: mata drop _tt_collect_factor_parent()
capture mata: mata drop _tt_collect_factor_prefix()
capture mata: mata drop _tt_collect_frag()
capture mata: mata drop _tt_collect_post()
capture mata: mata drop _tt_collect_colname()
capture mata: mata drop _tt_collect_strtype()
capture mata: mata drop _tt_json_object_body()
capture mata: mata drop _tt_json_matching()
capture mata: mata drop _tt_json_skip_ws()
capture mata: mata drop _tt_json_string_end()
capture mata: mata drop _tt_json_unescape()
capture mata: mata drop _tt_json_member_value()
capture mata: mata drop _tt_json_member_pos()
capture mata: mata drop _tt_json_value_at()
capture mata: mata drop _tt_json_member_named()
capture mata: mata drop _tt_collect_omit_locals()

* matastrict is a session setting: save the caller's value here and
* restore it after the block, so loading this file never leaks it.
local _tt_ms0 = c(matastrict)
mata:
mata set matastrict on

void _tt_collect_render_mata(
    string scalar filepath,
    string scalar type,
    string scalar rowdim,
    string scalar coldim,
    string scalar sep,
    real scalar row_n,
    real scalar col_n,
    real scalar res_n,
    real scalar dropempty,
    real scalar factorparents,
    real scalar omitmap)
{
    string matrix items, out
    string colvector rawkeys, rawparents
    real colvector rawtot, rawmis
    string rowvector equations
    real colvector eqkeep
    real scalar ei, ej
    transmorphic scalar index

    items = _tt_collect_items(filepath, res_n)
    if (rows(items) == 0) _error(2000)
    items = _tt_collect_filter_results(items, res_n)
    if (rows(items) == 0) _error(2000)
    equations = tokens(st_local("eqlevels"))
    if (cols(equations)) {
        eqkeep = J(rows(items), 1, 0)
        for (ei = 1; ei <= rows(items); ei++) {
            for (ej = 1; ej <= cols(equations); ej++) {
                if (_tt_collect_key_fragment(items[ei, 1], "coleq") ==
                    _tt_collect_frag("coleq", equations[ej])) eqkeep[ei] = 1
            }
        }
        items = select(items, eqkeep)
        if (rows(items) == 0) _error(2000)
    }
    // uniquekeys: refuse a layout key that holds two different values
    // instead of keeping the last one. Opt-in: type(icc) sums duplicate
    // random-intercept variances itself, and regtab's colname layout lets an
    // ancillary equation's _cons fall under the model's intercept.
    index = _tt_collect_index(items, rowdim, coldim, st_local("uniquekeys") != "")

    if (type == "meta" | type == "stats") {
        out = _tt_collect_render_meta(index, items, rowdim, coldim, sep, row_n,
            col_n, res_n, dropempty)
    }
    else if (type == "icc") {
        out = _tt_collect_render_icc(index, items, rowdim, coldim, sep,
            row_n, col_n)
    }
    else if (type == "main") {
        out = _tt_collect_render_main(index, items, rowdim, coldim, sep, row_n,
            col_n, res_n, factorparents, rawkeys, rawparents)
    }
    else if (type == "desctab") {
        out = _tt_collect_render_desctab(index, items, rowdim, coldim, sep,
            row_n, col_n, res_n, rawkeys, rawtot, rawmis)
    }
    else if (type == "raw") {
        out = _tt_collect_render_raw(index, items, rowdim, coldim, sep,
            row_n, col_n, res_n)
    }
    else {
        _error(198)
    }

    if (rows(out) == 0 | cols(out) == 0) _error(2000)
    if (omitmap) _tt_collect_omit_locals(items, coldim, col_n)
    _tt_collect_post(out)
    if (type == "desctab") {
        if (rows(rawkeys) != rows(out)) _error(459)
        (void) st_addvar("strL", "_tt_row_key")
        (void) st_addvar("byte", "_tt_row_total")
        (void) st_addvar("byte", "_tt_row_missing")
        st_sstore(., "_tt_row_key", rawkeys)
        st_store(., "_tt_row_total", rawtot)
        st_store(., "_tt_row_missing", rawmis)
    }
    if (type == "main" & st_local("rowkeys") != "") {
        if (rows(rawkeys) != rows(out)) _error(459)
        (void) st_addvar("strL", "_raw_colname")
        st_sstore(., "_raw_colname", rawkeys)
        // parentkeys: the raw level(s) of the outer row dimension(s), tab
        // separated, on every row of a compound rowdim(); empty otherwise.
        if (st_local("parentkeys") != "") {
            if (rows(rawparents) != rows(out)) _error(459)
            (void) st_addvar("strL", "_raw_parent")
            st_sstore(., "_raw_parent", rawparents)
        }
    }
}

// Record the constraint class collect stamped on each coefficient cell.
// collect exposes a factor level as "4.grp" whether the model treated it as the
// base category or dropped it for collinearity, and both render as a zero (or a
// one after eform) with an empty CI, so the rendered table cannot tell them
// apart. The saved collection keeps the distinction on the _r_b cell as
// "omit-type": base, omit, or empty. Levels are keyed by model column index and
// raw colname level; a level whose class differs across equations of the same
// model is reported as "mixed" so the caller falls back rather than guessing.
void _tt_collect_omit_locals(
    string matrix items,
    string scalar coldim,
    real scalar col_n)
{
    transmorphic scalar map
    string colvector keys
    string rowvector coldims
    string scalar key, cdim, frag, clev, cname, otype, prior
    real scalar i, j, n, mi

    // stata-dev-ignore: shape-dispatch — width guard on items, which _tt_collect_items always builds with 3 columns (key, value, omit-type); a missing omit-type column means no omit information, not a second layout
    if (cols(items) < 3) {
        st_local("_tt_omit_n", "0")
        return
    }

    cdim = ""
    if (coldim != "") {
        coldims = _tt_collect_dim_tokens(coldim)
        if (cols(coldims) == 1) cdim = coldims[1]
    }

    map = asarray_create("string", 1)
    for (i = 1; i <= rows(items); i++) {
        otype = items[i, 3]
        if (otype == "") continue
        key = items[i, 1]
        if (strpos(key, _tt_collect_frag("result", "_r_b")) == 0) continue
        frag = _tt_collect_key_fragment(key, "colname")
        if (frag == "") continue
        cname = substr(frag, 9, strlen(frag) - 9)
        if (cname == "") continue
        mi = 0
        if (cdim != "") {
            frag = _tt_collect_key_fragment(key, cdim)
            if (frag != "") {
                clev = substr(frag, strlen(cdim) + 2,
                    strlen(frag) - strlen(cdim) - 2)
                for (j = 1; j <= col_n; j++) {
                    if (st_local("_tt_col_level_" + strofreal(j)) == clev) {
                        mi = j
                        break
                    }
                }
                if (mi == 0) continue
            }
        }
        key = strofreal(mi) + "|" + cname
        if (asarray_contains(map, key)) {
            prior = asarray(map, key)
            if (prior != otype) otype = "mixed"
            else otype = prior
        }
        asarray(map, key, otype)
    }

    keys = asarray_keys(map)
    n = rows(keys)
    st_local("_tt_omit_n", strofreal(n))
    for (i = 1; i <= n; i++) {
        st_local("_tt_omit_key_" + strofreal(i), keys[i])
        st_local("_tt_omit_val_" + strofreal(i), asarray(map, keys[i]))
    }
}

string matrix _tt_collect_render_raw(
    transmorphic scalar index,
    string matrix items,
    string scalar rowdim,
    string scalar coldim,
    string scalar sep,
    real scalar row_n,
    real scalar col_n,
    real scalar res_n)
{
    string matrix out
    string scalar rowlev, clev, rlev
    real scalar i, j

    if (coldim == "" | col_n <= 0 | res_n != 1) _error(198)
    rlev = st_local("_tt_res_level_1")
    out = J(row_n, col_n, "")
    for (i = 1; i <= row_n; i++) {
        rowlev = st_local("_tt_row_level_" + strofreal(i))
        for (j = 1; j <= col_n; j++) {
            clev = st_local("_tt_col_level_" + strofreal(j))
            out[i, j] = _tt_collect_item(index, items,
                (rowdim, coldim), (rowlev, clev), rlev, sep)
        }
    }
    return(out)
}

string matrix _tt_collect_render_meta(
    transmorphic scalar index,
    string matrix items,
    string scalar rowdim,
    string scalar coldim,
    string scalar sep,
    real scalar row_n,
    real scalar col_n,
    real scalar res_n,
    real scalar dropempty)
{
    string rowvector keep
    string matrix out
    string scalar lev, lab, val, rlev, rlab
    real scalar i, j, jj, nkeep

    keep = J(1, res_n, "1")
    if (dropempty) {
        for (j = 1; j <= res_n; j++) {
            rlev = st_local("_tt_res_level_" + strofreal(j))
            keep[j] = "0"
            for (i = 1; i <= row_n; i++) {
                lev = st_local("_tt_row_level_" + strofreal(i))
                if (coldim == "") {
                    val = _tt_collect_item(index, items, (rowdim), (lev), rlev, sep)
                }
                else {
                    val = _tt_collect_item(index, items, (rowdim, coldim),
                        (lev, st_local("_tt_col_level_1")), rlev, sep)
                }
                if (val != "") {
                    keep[j] = "1"
                    break
                }
            }
        }
    }

    nkeep = 0
    for (j = 1; j <= res_n; j++) if (keep[j] == "1") nkeep++
    if (nkeep == 0) _error(2000)

    out = J(row_n + 1, nkeep + 1, "")
    jj = 1
    for (j = 1; j <= res_n; j++) {
        if (keep[j] != "1") continue
        jj++
        rlab = st_local("_tt_res_label_" + strofreal(j))
        out[1, jj] = rlab
    }

    for (i = 1; i <= row_n; i++) {
        lev = st_local("_tt_row_level_" + strofreal(i))
        out[i + 1, 1] = lev
        jj = 1
        for (j = 1; j <= res_n; j++) {
            if (keep[j] != "1") continue
            jj++
            rlev = st_local("_tt_res_level_" + strofreal(j))
            if (coldim == "") {
                val = _tt_collect_item(index, items, (rowdim), (lev), rlev, sep)
            }
            else {
                lab = st_local("_tt_col_level_1")
                val = _tt_collect_item(index, items, (rowdim, coldim),
                    (lev, lab), rlev, sep)
            }
            out[i + 1, jj] = val
        }
    }

    return(out)
}

string matrix _tt_collect_render_icc(
    transmorphic scalar index,
    string matrix items,
    string scalar rowdim,
    string scalar coldim,
    string scalar sep,
    real scalar row_n,
    real scalar col_n)
{
    string matrix out
    string scalar rowlev, clev, clab
    real scalar i, j

    if (coldim == "" | col_n == 0) _error(198)
    out = J(row_n + 1, col_n + 1, "")
    for (j = 1; j <= col_n; j++) {
        clab = st_local("_tt_col_label_" + strofreal(j))
        out[1, j + 1] = clab
    }
    for (i = 1; i <= row_n; i++) {
        rowlev = st_local("_tt_row_level_" + strofreal(i))
        out[i + 1, 1] = rowlev
        for (j = 1; j <= col_n; j++) {
            clev = st_local("_tt_col_level_" + strofreal(j))
            if (clev == "var(_cons)") {
                out[i + 1, j + 1] = _tt_collect_sum_items(items,
                    (rowdim, coldim), (rowlev, clev), "_r_b")
            }
            else {
                out[i + 1, j + 1] = _tt_collect_item(index, items,
                    (rowdim, coldim), (rowlev, clev), "_r_b", sep)
            }
        }
    }
    return(out)
}

string matrix _tt_collect_render_main(
    transmorphic scalar index,
    string matrix items,
    string scalar rowdim,
    string scalar coldim,
    string scalar sep,
    real scalar row_n,
    real scalar col_n,
    real scalar res_n,
    real scalar factorparents,
    string colvector rawkeys,
    string colvector rawparents)
{
    string matrix out
    string rowvector vals
    string scalar rlev, rlab, clev, clab, rowlev, rowlab, val, parent, last_parent
    real scalar i, j, k, c, rowout, kept, row_dim_n

    row_dim_n = strtoreal(st_local("_tt_row_dim_n"))
    if (row_dim_n > 1) {
        return(_tt_collect_render_main_multirow(index, items, coldim, sep,
            row_n, col_n, res_n, rawkeys, rawparents))
    }

    if (coldim == "") col_n = 1
    out = J(row_n * 2 + 2, 1 + col_n * res_n, "")
    rawkeys = J(rows(out), 1, "")

    c = 1
    for (j = 1; j <= col_n; j++) {
        if (coldim != "") {
            clev = st_local("_tt_col_level_" + strofreal(j))
            clab = st_local("_tt_col_label_" + strofreal(j))
        }
        else {
            clev = ""
            clab = ""
        }
        for (k = 1; k <= res_n; k++) {
            c++
            rlab = st_local("_tt_res_label_" + strofreal(k))
            out[1, c] = clab
            out[2, c] = rlab
        }
    }

    rowout = 2
    last_parent = ""
    for (i = 1; i <= row_n; i++) {
        rowlev = st_local("_tt_row_level_" + strofreal(i))
        rowlab = st_local("_tt_row_label_" + strofreal(i))
        parent = ""
        if (factorparents & rowdim == "colname") parent = _tt_collect_factor_parent(rowlev)
        vals = J(1, col_n * res_n, "")
        kept = 0
        c = 1
        for (j = 1; j <= col_n; j++) {
            if (coldim != "") clev = st_local("_tt_col_level_" + strofreal(j))
            else clev = ""
            for (k = 1; k <= res_n; k++) {
                c++
                rlev = st_local("_tt_res_level_" + strofreal(k))
                if (coldim != "") {
                    val = _tt_collect_item(index, items, (rowdim, coldim),
                        (rowlev, clev), rlev, sep)
                }
                else {
                    val = _tt_collect_item(index, items, (rowdim), (rowlev),
                        rlev, sep)
                }
                vals[c - 1] = val
                if (val != "") kept = 1
            }
        }
        if (kept) {
            if (parent != "" & parent != last_parent) {
                rowout++
                out[rowout, 1] = parent
                rawkeys[rowout] = parent
            }
            if (parent == "") last_parent = ""
            else last_parent = parent
            rowout++
            out[rowout, 1] = rowlab
            rawkeys[rowout] = rowlev
            for (c = 2; c <= cols(out); c++) out[rowout, c] = vals[c - 1]
        }
    }

    if (rowout < rows(out)) out = out[|1, 1 \ rowout, cols(out)|]
    rawkeys = rawkeys[|1 \ rowout|]
    rawparents = J(rows(rawkeys), 1, "")
    return(out)
}

string matrix _tt_collect_render_main_multirow(
    transmorphic scalar index,
    string matrix items,
    string scalar coldim,
    string scalar sep,
    real scalar row_n,
    real scalar col_n,
    real scalar res_n,
    string colvector rawkeys,
    string colvector rawparents)
{
    string matrix out
    string rowvector rowdims, rowlevels, rowlabels, vals
    string scalar rlev, rlab, clev, clab, val, parent_key, last_parent
    real scalar row_dim_n, i, j, k, d, c, rowout, kept

    row_dim_n = strtoreal(st_local("_tt_row_dim_n"))
    if (row_dim_n <= 1) _error(198)
    if (coldim == "") col_n = 1

    rowdims = _tt_collect_row_dims(row_dim_n)
    out = J(row_n * row_dim_n + 2, 1 + col_n * res_n, "")
    rawkeys = J(rows(out), 1, "")
    rawparents = J(rows(out), 1, "")

    c = 1
    for (j = 1; j <= col_n; j++) {
        if (coldim != "") {
            clev = st_local("_tt_col_level_" + strofreal(j))
            clab = st_local("_tt_col_label_" + strofreal(j))
        }
        else {
            clev = ""
            clab = ""
        }
        for (k = 1; k <= res_n; k++) {
            c++
            rlab = st_local("_tt_res_label_" + strofreal(k))
            out[1, c] = clab
            out[2, c] = rlab
        }
    }

    rowout = 2
    last_parent = ""
    for (i = 1; i <= row_n; i++) {
        rowlevels = _tt_collect_row_levels(i, row_dim_n)
        rowlabels = _tt_collect_row_labels(i, row_dim_n)

        vals = J(1, col_n * res_n, "")
        kept = 0
        c = 1
        for (j = 1; j <= col_n; j++) {
            if (coldim != "") clev = st_local("_tt_col_level_" + strofreal(j))
            else clev = ""
            for (k = 1; k <= res_n; k++) {
                c++
                rlev = st_local("_tt_res_level_" + strofreal(k))
                if (coldim != "") {
                    val = _tt_collect_item(index, items, (rowdims, coldim),
                        (rowlevels, clev), rlev, sep)
                }
                else {
                    val = _tt_collect_item(index, items, rowdims, rowlevels,
                        rlev, sep)
                }
                vals[c - 1] = val
                if (val != "") kept = 1
            }
        }
        if (kept) {
            parent_key = rowlevels[1]
            for (d = 2; d < row_dim_n; d++) {
                parent_key = parent_key + char(9) + rowlevels[d]
            }
            if (parent_key != last_parent) {
                rowout++
                out[rowout, 1] = _tt_collect_parent_label(rowlabels, row_dim_n)
                rawparents[rowout] = parent_key
                last_parent = parent_key
            }
            rowout++
            out[rowout, 1] = rowlabels[row_dim_n]
            rawkeys[rowout] = rowlevels[row_dim_n]
            rawparents[rowout] = parent_key
            for (c = 2; c <= cols(out); c++) out[rowout, c] = vals[c - 1]
        }
    }

    if (rowout < rows(out)) out = out[|1, 1 \ rowout, cols(out)|]
    rawkeys = rawkeys[|1 \ rowout|]
    rawparents = rawparents[|1 \ rowout|]
    return(out)
}

string rowvector _tt_collect_row_dims(real scalar row_dim_n)
{
    string rowvector out
    real scalar d

    out = J(1, row_dim_n, "")
    for (d = 1; d <= row_dim_n; d++) {
        out[d] = st_local("_tt_row_dim_" + strofreal(d))
        if (out[d] == "") _error(198)
    }
    return(out)
}

string rowvector _tt_collect_row_levels(real scalar idx, real scalar row_dim_n)
{
    string rowvector out
    real scalar d, n, p, q

    out = J(1, row_dim_n, "")
    q = idx - 1
    for (d = row_dim_n; d >= 1; d--) {
        n = strtoreal(st_local("_tt_row_dim_" + strofreal(d) + "_n"))
        if (n <= 0) _error(198)
        p = mod(q, n) + 1
        q = floor(q / n)
        out[d] = st_local("_tt_row_dim_" + strofreal(d) + "_level_" + strofreal(p))
    }
    return(out)
}

string rowvector _tt_collect_row_labels(real scalar idx, real scalar row_dim_n)
{
    string rowvector out
    real scalar d, n, p, q

    out = J(1, row_dim_n, "")
    q = idx - 1
    for (d = row_dim_n; d >= 1; d--) {
        n = strtoreal(st_local("_tt_row_dim_" + strofreal(d) + "_n"))
        if (n <= 0) _error(198)
        p = mod(q, n) + 1
        q = floor(q / n)
        out[d] = st_local("_tt_row_dim_" + strofreal(d) + "_label_" + strofreal(p))
    }
    return(out)
}

string rowvector _tt_collect_col_dims(real scalar col_dim_n)
{
    string rowvector out
    real scalar d

    out = J(1, col_dim_n, "")
    for (d = 1; d <= col_dim_n; d++) {
        out[d] = st_local("_tt_col_dim_" + strofreal(d))
        if (out[d] == "") _error(198)
    }
    return(out)
}

string rowvector _tt_collect_col_levels(real scalar idx, real scalar col_dim_n)
{
    string rowvector out
    real scalar d, n, p, q

    out = J(1, col_dim_n, "")
    q = idx - 1
    for (d = col_dim_n; d >= 1; d--) {
        n = strtoreal(st_local("_tt_col_dim_" + strofreal(d) + "_n"))
        if (n <= 0) _error(198)
        p = mod(q, n) + 1
        q = floor(q / n)
        out[d] = st_local("_tt_col_dim_" + strofreal(d) + "_level_" + strofreal(p))
    }
    return(out)
}

string rowvector _tt_collect_col_labels(real scalar idx, real scalar col_dim_n)
{
    string rowvector out
    real scalar d, n, p, q

    out = J(1, col_dim_n, "")
    q = idx - 1
    for (d = col_dim_n; d >= 1; d--) {
        n = strtoreal(st_local("_tt_col_dim_" + strofreal(d) + "_n"))
        if (n <= 0) _error(198)
        p = mod(q, n) + 1
        q = floor(q / n)
        out[d] = st_local("_tt_col_dim_" + strofreal(d) + "_label_" + strofreal(p))
    }
    return(out)
}

string scalar _tt_collect_parent_label(string rowvector labels, real scalar row_dim_n)
{
    string scalar out
    real scalar d

    out = labels[1]
    for (d = 2; d < row_dim_n; d++) {
        out = out + " > " + labels[d]
    }
    return(out)
}

string scalar _tt_collect_join_labels(string rowvector labels, real scalar label_n)
{
    string scalar out
    real scalar d

    out = labels[1]
    for (d = 2; d <= label_n; d++) {
        out = out + " > " + labels[d]
    }
    return(out)
}

// Parent row for a factor level: the term the level belongs to, so every
// level of one term is grouped under a single header. An interaction level
// such as 1.grp#0.sex contributes the variable names of all its components
// (grp#sex); taking only the first, as this once did, made the "parent" carry
// the second factor's level, so each row of the interaction printed its own
// header row instead of sharing one.
string scalar _tt_collect_factor_parent(string scalar level)
{
    real scalar p, i, n, hasfactor
    string scalar prefix, parent, part
    string rowvector parts

    if (strpos(level, "#") == 0) {
        p = strpos(level, ".")
        if (p <= 1) return("")
        prefix = substr(level, 1, p - 1)
        if (!_tt_collect_factor_prefix(prefix)) return("")
        parent = substr(level, p + 1, .)
        if (parent == "") return("")
        return(parent)
    }

    parts = tokens(subinstr(level, "#", " ", .))
    n = cols(parts)
    if (n == 0) return("")
    parent = ""
    hasfactor = 0
    for (i = 1; i <= n; i++) {
        part = parts[i]
        p = strpos(part, ".")
        if (p > 1 & _tt_collect_factor_prefix(substr(part, 1, p - 1))) {
            part = substr(part, p + 1, .)
            hasfactor = 1
        }
        else if (p == 2 & substr(part, 1, 1) == "c") {
            part = substr(part, p + 1, .)
        }
        if (part == "") return("")
        if (i == 1) parent = part
        else parent = parent + "#" + part
    }
    if (!hasfactor) return("")
    if (parent == level) return("")
    return(parent)
}

real scalar _tt_collect_factor_prefix(string scalar prefix)
{
    real scalar i, hasdigit
    string scalar ch

    hasdigit = 0
    for (i = 1; i <= strlen(prefix); i++) {
        ch = substr(prefix, i, 1)
        if (ch >= "0" & ch <= "9") {
            hasdigit = 1
        }
        else if (ch != "b" & ch != "o" & ch != "n") {
            return(0)
        }
    }
    return(hasdigit)
}

string matrix _tt_collect_render_desctab(
    transmorphic scalar index,
    string matrix items,
    string scalar rowdim,
    string scalar coldim,
    string scalar sep,
    real scalar row_n,
    real scalar col_n,
    real scalar res_n,
    string colvector rawkeys,
    real colvector rawtot,
    real colvector rawmis)
{
    string matrix out
    string scalar rowlev, rowlab, clev, clab, rlev, rlab, val
    real scalar i, j, k, c, rowout, kept, row_dim_n, col_dim_n

    row_dim_n = strtoreal(st_local("_tt_row_dim_n"))
    col_dim_n = strtoreal(st_local("_tt_col_dim_n"))
    if (row_dim_n > 1 | col_dim_n > 1) {
        return(_tt_collect_render_desc_multi(index, items, coldim, sep,
            row_n, col_n, res_n, rawkeys, rawtot, rawmis))
    }

    if (coldim == "") {
        out = J(row_n + 2, 1 + res_n, "")
        rawkeys = J(row_n + 2, 1, "")
        rawtot = J(row_n + 2, 1, 0)
        rawmis = J(row_n + 2, 1, 0)
        for (k = 1; k <= res_n; k++) {
            out[1, k + 1] = st_local("_tt_res_label_" + strofreal(k))
        }
        out[2, 1] = st_local("_tt_rowdim_label")
        rowout = 2
        for (i = 1; i <= row_n; i++) {
            rowlev = st_local("_tt_row_level_" + strofreal(i))
            rowlab = st_local("_tt_row_label_" + strofreal(i))
            kept = 0
            for (k = 1; k <= res_n; k++) {
                rlev = st_local("_tt_res_level_" + strofreal(k))
                val = _tt_collect_item(index, items, (rowdim), (rowlev),
                    rlev, sep)
                out[rowout + 1, k + 1] = val
                if (val != "") kept = 1
            }
            if (kept) {
                rowout++
                out[rowout, 1] = rowlab
                rawkeys[rowout] = rowdim + "[" + rowlev + "]"
                rawtot[rowout] = (rowlev == ".m")
                rawmis[rowout] = (rowlev != ".m" & regexm(rowlev, "^[.][a-z]?$"))
            }
        }
    }
    else {
        out = J(row_n + 4, 1 + col_n * res_n, "")
        rawkeys = J(row_n + 4, 1, "")
        rawtot = J(row_n + 4, 1, 0)
        rawmis = J(row_n + 4, 1, 0)
        c = 1
        for (j = 1; j <= col_n; j++) {
            clab = st_local("_tt_col_label_" + strofreal(j))
            for (k = 1; k <= res_n; k++) {
                c++
                out[1, c] = st_local("_tt_coldim_label")
                out[2, c] = clab
                out[3, c] = st_local("_tt_res_label_" + strofreal(k))
            }
        }
        out[4, 1] = st_local("_tt_rowdim_label")
        rowout = 4
        for (i = 1; i <= row_n; i++) {
            rowlev = st_local("_tt_row_level_" + strofreal(i))
            rowlab = st_local("_tt_row_label_" + strofreal(i))
            kept = 0
            c = 1
            for (j = 1; j <= col_n; j++) {
                clev = st_local("_tt_col_level_" + strofreal(j))
                for (k = 1; k <= res_n; k++) {
                    c++
                    rlev = st_local("_tt_res_level_" + strofreal(k))
                    val = _tt_collect_item(index, items, (rowdim, coldim),
                        (rowlev, clev), rlev, sep)
                    out[rowout + 1, c] = val
                    if (val != "") kept = 1
                }
            }
            if (kept) {
                rowout++
                out[rowout, 1] = rowlab
                rawkeys[rowout] = rowdim + "[" + rowlev + "]"
                rawtot[rowout] = (rowlev == ".m")
                rawmis[rowout] = (rowlev != ".m" & regexm(rowlev, "^[.][a-z]?$"))
            }
        }
    }

    if (rowout < rows(out)) {
        out = out[|1, 1 \ rowout, cols(out)|]
        rawkeys = rawkeys[|1 \ rowout|]
        rawtot = rawtot[|1 \ rowout|]
        rawmis = rawmis[|1 \ rowout|]
    }
    return(out)
}

string matrix _tt_collect_render_desc_multi(
    transmorphic scalar index,
    string matrix items,
    string scalar coldim,
    string scalar sep,
    real scalar row_n,
    real scalar col_n,
    real scalar res_n,
    string colvector rawkeys,
    real colvector rawtot,
    real colvector rawmis)
{
    string matrix out
    string rowvector rowdims, rowlevels, rowlabels, coldims, collevels, collabels
    string scalar clev, clab, rlev, val, rkey
    real scalar row_dim_n, col_dim_n, i, j, k, c, d, rowout, kept, rtot, rmis

    row_dim_n = strtoreal(st_local("_tt_row_dim_n"))
    col_dim_n = strtoreal(st_local("_tt_col_dim_n"))
    if (row_dim_n <= 0) _error(198)
    rowdims = _tt_collect_row_dims(row_dim_n)

    if (coldim == "") {
        out = J(row_n + 2, 1 + res_n, "")
        rawkeys = J(row_n + 2, 1, "")
        rawtot = J(row_n + 2, 1, 0)
        rawmis = J(row_n + 2, 1, 0)
        for (k = 1; k <= res_n; k++) {
            out[1, k + 1] = st_local("_tt_res_label_" + strofreal(k))
        }
        out[2, 1] = st_local("_tt_rowdim_label")
        rowout = 2
        for (i = 1; i <= row_n; i++) {
            rowlevels = _tt_collect_row_levels(i, row_dim_n)
            rowlabels = _tt_collect_row_labels(i, row_dim_n)
            kept = 0
            for (k = 1; k <= res_n; k++) {
                rlev = st_local("_tt_res_level_" + strofreal(k))
                val = _tt_collect_item(index, items, rowdims, rowlevels,
                    rlev, sep)
                out[rowout + 1, k + 1] = val
                if (val != "") kept = 1
            }
            if (kept) {
                rowout++
                out[rowout, 1] = _tt_collect_join_labels(rowlabels, row_dim_n)
                rkey = ""
                rtot = 0
                rmis = 0
                for (d = 1; d <= row_dim_n; d++) {
                    if (d == 1) rkey = rowdims[d] + "[" + rowlevels[d] + "]"
                    else rkey = rkey + "#" + rowdims[d] + "[" + rowlevels[d] + "]"
                    if (rowlevels[d] == ".m") rtot = 1
                    else if (regexm(rowlevels[d], "^[.][a-z]?$")) rmis = 1
                }
                rawkeys[rowout] = rkey
                rawtot[rowout] = rtot
                rawmis[rowout] = rmis
            }
        }
    }
    else {
        if (col_dim_n <= 0) _error(198)
        coldims = _tt_collect_col_dims(col_dim_n)
        out = J(row_n + 4, 1 + col_n * res_n, "")
        rawkeys = J(row_n + 4, 1, "")
        rawtot = J(row_n + 4, 1, 0)
        rawmis = J(row_n + 4, 1, 0)
        c = 1
        for (j = 1; j <= col_n; j++) {
            collabels = _tt_collect_col_labels(j, col_dim_n)
            clab = _tt_collect_join_labels(collabels, col_dim_n)
            for (k = 1; k <= res_n; k++) {
                c++
                out[1, c] = st_local("_tt_coldim_label")
                out[2, c] = clab
                out[3, c] = st_local("_tt_res_label_" + strofreal(k))
            }
        }
        out[4, 1] = st_local("_tt_rowdim_label")
        rowout = 4
        for (i = 1; i <= row_n; i++) {
            rowlevels = _tt_collect_row_levels(i, row_dim_n)
            rowlabels = _tt_collect_row_labels(i, row_dim_n)
            kept = 0
            c = 1
            for (j = 1; j <= col_n; j++) {
                collevels = _tt_collect_col_levels(j, col_dim_n)
                for (k = 1; k <= res_n; k++) {
                    c++
                    rlev = st_local("_tt_res_level_" + strofreal(k))
                    val = _tt_collect_item(index, items, (rowdims, coldims),
                        (rowlevels, collevels), rlev, sep)
                    out[rowout + 1, c] = val
                    if (val != "") kept = 1
                }
            }
            if (kept) {
                rowout++
                out[rowout, 1] = _tt_collect_join_labels(rowlabels, row_dim_n)
                rkey = ""
                rtot = 0
                rmis = 0
                for (d = 1; d <= row_dim_n; d++) {
                    if (d == 1) rkey = rowdims[d] + "[" + rowlevels[d] + "]"
                    else rkey = rkey + "#" + rowdims[d] + "[" + rowlevels[d] + "]"
                    if (rowlevels[d] == ".m") rtot = 1
                    else if (regexm(rowlevels[d], "^[.][a-z]?$")) rmis = 1
                }
                rawkeys[rowout] = rkey
                rawtot[rowout] = rtot
                rawmis[rowout] = rmis
            }
        }
    }

    if (rowout < rows(out)) {
        out = out[|1, 1 \ rowout, cols(out)|]
        rawkeys = rawkeys[|1 \ rowout|]
        rawtot = rawtot[|1 \ rowout|]
        rawmis = rawmis[|1 \ rowout|]
    }
    return(out)
}

void _tt_collect_sort_ord(real scalar n)
{
    string colvector raw
    real colvector num, o
    real scalar i

    raw = J(n, 1, "")
    num = J(n, 1, .)
    for (i = 1; i <= n; i++) {
        raw[i] = st_local("_ord_" + strofreal(i))
        num[i] = strtoreal(raw[i])
    }
    o = order(num, 1)
    for (i = 1; i <= n; i++) {
        st_local("_ord_" + strofreal(i), raw[o[i]])
    }
}

real scalar _tt_collect_has_frag(string scalar key, string scalar frag)
{
    real scalar b
    string scalar padded, qfrag

    padded = "#" + key + "#"
    if (strpos(padded, "#" + frag + "#") > 0) return(1)
    b = strpos(frag, "[")
    if (b > 0 & substr(frag, strlen(frag), 1) == "]") {
        qfrag = substr(frag, 1, b) + char(96) + char(34) +
            substr(frag, b + 1, strlen(frag) - b - 1) + char(34) + char(39) + "]"
        if (strpos(padded, "#" + qfrag + "#") > 0) return(1)
    }
    return(0)
}

string scalar _tt_collect_item(
    transmorphic scalar index,
    string matrix items,
    string rowvector dims,
    string rowvector levels,
    string scalar result,
    string scalar sep)
{
    string scalar key, frag, lookup_key
    real scalar i, j, ok

    if (result == "_r_ci") return(_tt_collect_ci(index, items, dims, levels, sep))

    lookup_key = _tt_collect_lookup_key(dims, levels, result)
    if (lookup_key != "" & asarray_contains(index, lookup_key)) {
        return(asarray(index, lookup_key))
    }

    for (i = 1; i <= rows(items); i++) {
        key = items[i, 1]
        ok = 1
        for (j = 1; j <= cols(dims); j++) {
            frag = _tt_collect_frag(dims[j], levels[j])
            if (!_tt_collect_has_frag(key, frag)) {
                ok = 0
                break
            }
        }
        if (result != "" & !_tt_collect_has_frag(key, _tt_collect_frag("result", result))) ok = 0
        if (ok) return(items[i, 2])
    }

    return("")
}

string scalar _tt_collect_sum_items(
    string matrix items,
    string rowvector dims,
    string rowvector levels,
    string scalar result)
{
    string scalar key, frag, val
    real scalar i, j, ok, hits, total, x

    total = 0
    hits = 0
    for (i = 1; i <= rows(items); i++) {
        key = items[i, 1]
        ok = 1
        for (j = 1; j <= cols(dims); j++) {
            frag = _tt_collect_frag(dims[j], levels[j])
            if (!_tt_collect_has_frag(key, frag)) {
                ok = 0
                break
            }
        }
        if (result != "" & !_tt_collect_has_frag(key, _tt_collect_frag("result", result))) ok = 0
        if (!ok) continue

        val = subinstr(items[i, 2], ",", "", .)
        x = strtoreal(val)
        if (x < .) {
            total = total + x
            hits++
        }
    }

    if (hits == 0) return("")
    return(strtrim(ustrregexra(strofreal(total, "%21.16g"), "-(?=[0.,]+\z)", "")))
}

string scalar _tt_collect_ci(
    transmorphic scalar index,
    string matrix items,
    string rowvector dims,
    string rowvector levels,
    string scalar sep)
{
    string scalar lo, hi

    lo = _tt_collect_item(index, items, dims, levels, "_r_lb", sep)
    hi = _tt_collect_item(index, items, dims, levels, "_r_ub", sep)
    if (lo == "" | hi == "") return("")
    return("(" + lo + sep + hi + ")")
}

string scalar _tt_collect_lookup_key(
    string rowvector dims,
    string rowvector levels,
    string scalar result)
{
    string scalar out, frag
    real scalar j

    if (cols(dims) != cols(levels)) return("")
    out = ""
    for (j = 1; j <= cols(dims); j++) {
        frag = _tt_collect_frag(dims[j], levels[j])
        if (out == "") out = frag
        else out = out + "#" + frag
    }
    if (result != "") {
        frag = _tt_collect_frag("result", result)
        if (out == "") out = frag
        else out = out + "#" + frag
    }

    return(out)
}

string scalar _tt_collect_key_fragment(string scalar key, string scalar dim)
{
    string scalar padded, needle, inner
    real scalar p, q, ilen

    padded = "#" + key + "#"
    needle = "#" + dim + "["
    p = strpos(padded, needle)
    if (p == 0) return("")
    q = strpos(substr(padded, p + strlen(needle), .), "]#")
    if (q == 0) return("")
    inner = substr(padded, p + strlen(needle), q - 1)
    ilen = strlen(inner)
    if (ilen >= 4 & substr(inner, 1, 2) == char(96) + char(34) &
        substr(inner, ilen - 1, 2) == char(34) + char(39)) {
        inner = substr(inner, 3, ilen - 4)
    }
    return(dim + "[" + inner + "]")
}

string rowvector _tt_collect_dim_tokens(string scalar dims)
{
    string scalar txt

    txt = strtrim(dims)
    if (txt == "") return(J(1, 0, ""))
    txt = subinstr(txt, "#", " ", .)
    return(tokens(txt))
}

string scalar _tt_collect_frag(string scalar dim, string scalar level)
{
    return(dim + "[" + level + "]")
}

void _tt_collect_post(string matrix out)
{
    string rowvector vnames
    string scalar vtype
    real scalar i, j, maxlen

    vnames = J(1, cols(out), "")
    for (j = 1; j <= cols(out); j++) vnames[j] = _tt_collect_colname(j)

    stata("drop _all")
    for (j = 1; j <= cols(out); j++) {
        maxlen = 0
        for (i = 1; i <= rows(out); i++) {
            if (strlen(out[i, j]) > maxlen) maxlen = strlen(out[i, j])
        }
        vtype = _tt_collect_strtype(maxlen)
        (void) st_addvar(vtype, vnames[j])
    }
    st_addobs(rows(out))
    for (j = 1; j <= cols(out); j++) st_sstore(., vnames[j], out[, j])
}

string scalar _tt_collect_colname(real scalar colnum)
{
    string scalar out
    real scalar n, rem

    out = ""
    n = colnum
    while (n > 0) {
        rem = mod(n - 1, 26)
        out = char(rem + 65) + out
        n = floor((n - 1) / 26)
    }
    return(out)
}

string scalar _tt_collect_strtype(real scalar maxlen)
{
    if (maxlen < 1) return("str1")
    if (maxlen <= 2045) return("str" + strofreal(maxlen))
    return("strL")
}

// F12 (codex audit 2026-09-27): the saved collection is read once and only the
// requested result families are materialized. The file used to be joined line
// by line (quadratic in its size), every item was unpacked, and the item
// matrix grew one row at a time; a GEE fit's working-correlation matrix (tens
// of thousands of result[R] items) made a four-row table take minutes.
// collect save writes Items with one key per line, indented four spaces, and
// each item object closed by a four-space "}" line. When the file has that
// shape, the key lines holding a wanted result fragment are found with
// vectorized strpos() and only their objects are scanned; otherwise, or when
// force_scan is set, the whole Items body is scanned character by character.
// Both paths keep exactly the items _tt_collect_filter_results keeps.
string matrix _tt_collect_items(string scalar filepath, | real scalar res_n,
    real scalar force_scan)
{
    string colvector lines, region, pieces
    string rowvector wanted
    string scalar rlev, body
    real colvector iskey, hit, isclose, nextclose, idx
    real scalar k, st, en, i, n, c, fast

    if (args() < 2) res_n = 0
    if (args() < 3) force_scan = 0

    wanted = J(1, 0, "")
    for (k = 1; k <= res_n; k++) {
        rlev = st_local("_tt_res_level_" + strofreal(k))
        if (rlev == "") continue
        if (rlev == "_r_ci") {
            wanted = wanted, _tt_collect_frag("result", "_r_lb")
            wanted = wanted, _tt_collect_frag("result", "_r_ub")
        }
        else {
            wanted = wanted, _tt_collect_frag("result", rlev)
        }
    }

    lines = cat(filepath)
    n = rows(lines)
    fast = 0
    st = 0
    en = 0
    if (!force_scan & n > 2) {
        idx = selectindex(lines :== "  " + char(34) + "Items" + char(34) + ": {")
        if (rows(idx) == 1) {
            st = idx[1]
            idx = selectindex((lines :== "  }") :| (lines :== "  },"))
            idx = select(idx, idx :> st)
            if (rows(idx) > 0) {
                en = idx[1]
                fast = 1
            }
        }
    }
    if (fast & en - st < 2) return(J(0, 3, ""))
    if (fast) {
        region = lines[|st + 1 \ en - 1|]
        iskey = (substr(region, 1, 5) :== "    " + char(34))
        isclose = (region :== "    }") :| (region :== "    },")
        // every line of the region is a key line, an object member (six or
        // more spaces), or a four-space closing line; anything else means an
        // unexpected layout, so fall back to the full scan
        if (sum(iskey) + sum(isclose) + sum(substr(region, 1, 6) :== "      ")
            != rows(region)) fast = 0
    }
    if (fast) {
        if (cols(wanted)) {
            hit = J(rows(region), 1, 0)
            for (k = 1; k <= cols(wanted); k++) {
                hit = hit :| (strpos(region, wanted[k]) :> 0)
            }
            iskey = iskey :& hit
        }
        idx = selectindex(iskey)
        if (rows(idx) == 0) return(J(0, 3, ""))
        nextclose = J(rows(region), 1, .)
        c = .
        for (i = rows(region); i >= 1; i--) {
            if (isclose[i]) c = i
            nextclose[i] = c
        }
        pieces = J(rows(idx), 1, "")
        for (k = 1; k <= rows(idx); k++) {
            i = idx[k]
            // a key line that closes its own object ("key": {...})
            if (substr(strrtrim(region[i]), -1, 1) == "}" |
                substr(strrtrim(region[i]), -2, 2) == "},") {
                pieces[k] = region[i]
                continue
            }
            if (nextclose[i] >= .) _error(198)
            pieces[k] = invtokens(region[|i \ nextclose[i]|]', char(10))
        }
        return(_tt_collect_scan(invtokens(pieces', char(10)), wanted))
    }
    body = _tt_json_object_body(invtokens(lines', char(10)), "Items")
    return(_tt_collect_scan(body, wanted))
}

string matrix _tt_collect_scan(string scalar body, string rowvector wanted)
{
    string scalar key, val, obj
    string matrix out
    real scalar p, q, e, len, n, want, rlk

    out = J(1024, 3, "")
    n = 0
    p = 1
    len = strlen(body)
    while (p <= len) {
        p = _tt_json_skip_ws(body, p)
        if (p > len) break
        if (substr(body, p, 1) == ",") {
            p++
            continue
        }
        if (substr(body, p, 1) != char(34)) break
        e = _tt_json_string_end(body, p)
        key = _tt_json_unescape(substr(body, p + 1, e - p - 1))
        p = _tt_json_skip_ws(body, e + 1)
        if (substr(body, p, 1) != ":") _error(198)
        p = _tt_json_skip_ws(body, p + 1)
        if (substr(body, p, 1) != "{") _error(198)
        q = _tt_json_matching(body, p)
        want = (cols(wanted) == 0)
        for (rlk = 1; rlk <= cols(wanted) & !want; rlk++) {
            if (strpos(key, wanted[rlk]) > 0) want = 1
        }
        if (want) {
            obj = substr(body, p, q - p + 1)
            val = _tt_json_member_value(obj)
            n++
            if (n > rows(out)) out = out \ J(rows(out), 3, "")
            out[n, .] = (key, val, _tt_json_member_named(obj, "omit-type"))
        }
        p = q + 1
    }

    if (n == 0) return(J(0, 3, ""))
    return(out[|1, 1 \ n, 3|])
}

string matrix _tt_collect_filter_results(string matrix items, real scalar res_n)
{
    string rowvector wanted
    string matrix out
    string scalar rlev
    real colvector keep
    real scalar i, k, n, want_n

    wanted = J(1, 0, "")
    for (k = 1; k <= res_n; k++) {
        rlev = st_local("_tt_res_level_" + strofreal(k))
        if (rlev == "") continue
        if (rlev == "_r_ci") {
            wanted = wanted, _tt_collect_frag("result", "_r_lb")
            wanted = wanted, _tt_collect_frag("result", "_r_ub")
        }
        else {
            wanted = wanted, _tt_collect_frag("result", rlev)
        }
    }

    want_n = cols(wanted)
    if (want_n == 0) return(items)

    keep = J(rows(items), 1, 0)
    n = 0
    for (i = 1; i <= rows(items); i++) {
        for (k = 1; k <= want_n; k++) {
            if (strpos(items[i, 1], wanted[k]) > 0) {
                keep[i] = 1
                n++
                break
            }
        }
    }

    if (n == rows(items)) return(items)
    if (n == 0) return(J(0, cols(items), ""))

    out = J(n, cols(items), "")
    k = 0
    for (i = 1; i <= rows(items); i++) {
        if (keep[i]) {
            k++
            out[k, .] = items[i, .]
        }
    }

    return(out)
}

transmorphic scalar _tt_collect_index(
    string matrix items,
    string scalar rowdim,
    string scalar coldim,
    | real scalar strict)
{
    transmorphic scalar index
    string rowvector dims
    string scalar key, frag
    real scalar i, j, ok

    if (args() < 4) strict = 0
    index = asarray_create("string", 1)
    dims = _tt_collect_dim_tokens(rowdim)
    if (coldim != "") dims = dims, _tt_collect_dim_tokens(coldim)
    dims = dims, "result"

    for (i = 1; i <= rows(items); i++) {
        key = ""
        ok = 1
        for (j = 1; j <= cols(dims); j++) {
            frag = _tt_collect_key_fragment(items[i, 1], dims[j])
            if (frag == "") {
                ok = 0
                break
            }
            if (key == "") key = frag
            else key = key + "#" + frag
        }
        // F03 (codex audit 2026-09-27): an item projected onto a key that
        // already holds a different value means the layout dropped a
        // dimension that tells them apart (two equations' x, say). The
        // later value used to overwrite the earlier one silently.
        if (ok) {
            if (strict & asarray_contains(index, key)) {
                if (asarray(index, key) != items[i, 2]) {
                    errprintf("collection holds more than one value for %s;\n", key)
                    errprintf("the requested layout omits a dimension that distinguishes them\n")
                    _error(459)
                }
            }
            else asarray(index, key, items[i, 2])
        }
    }

    return(index)
}

string scalar _tt_json_object_body(string scalar txt, string scalar key)
{
    string scalar needle
    real scalar p, b, e

    needle = char(34) + key + char(34)
    p = strpos(txt, needle)
    if (p == 0) _error(198)
    b = p + strlen(needle)
    while (b <= strlen(txt) & substr(txt, b, 1) != "{") b++
    if (b > strlen(txt)) _error(198)
    e = _tt_json_matching(txt, b)
    return(substr(txt, b + 1, e - b - 1))
}

real scalar _tt_json_matching(string scalar s, real scalar p)
{
    real scalar i, depth
    string scalar ch

    depth = 0
    i = p
    while (i <= strlen(s)) {
        ch = substr(s, i, 1)
        if (ch == char(34)) {
            i = _tt_json_string_end(s, i) + 1
            continue
        }
        if (ch == "{") depth++
        else if (ch == "}") {
            depth--
            if (depth == 0) return(i)
        }
        i++
    }
    _error(198)
    return(.)
}

real scalar _tt_json_skip_ws(string scalar s, real scalar p)
{
    while (p <= strlen(s) & strpos(" " + char(9) + char(10) + char(13), substr(s, p, 1)) > 0) p++
    return(p)
}

real scalar _tt_json_string_end(string scalar s, real scalar p)
{
    real scalar i
    string scalar ch

    i = p + 1
    while (i <= strlen(s)) {
        ch = substr(s, i, 1)
        if (ch == char(92)) {
            i = i + 2
            continue
        }
        if (ch == char(34)) return(i)
        i++
    }
    _error(198)
    return(.)
}

string scalar _tt_json_unescape(string scalar s)
{
    string scalar out, ch, esc
    real scalar i

    out = ""
    i = 1
    while (i <= strlen(s)) {
        ch = substr(s, i, 1)
        if (ch == char(92) & i < strlen(s)) {
            esc = substr(s, i + 1, 1)
            if (esc == char(34)) out = out + char(34)
            else if (esc == char(92)) out = out + char(92)
            else if (esc == "/") out = out + "/"
            else if (esc == "n") out = out + char(10)
            else if (esc == "r") out = out + char(13)
            else if (esc == "t") out = out + char(9)
            else out = out + esc
            i = i + 2
        }
        else {
            out = out + ch
            i++
        }
    }
    return(out)
}

string scalar _tt_json_member_named(string scalar obj, string scalar name)
{
    string scalar needle
    real scalar p, e

    needle = char(34) + name + char(34)
    p = strpos(obj, needle)
    if (p == 0) return("")
    p = _tt_json_skip_ws(obj, p + strlen(needle))
    if (p > strlen(obj)) return("")
    if (substr(obj, p, 1) != ":") return("")
    p = _tt_json_skip_ws(obj, p + 1)
    if (p > strlen(obj)) return("")
    if (substr(obj, p, 1) != char(34)) return("")
    e = _tt_json_string_end(obj, p)
    return(_tt_json_unescape(substr(obj, p + 1, e - p - 1)))
}

// Character position of the value belonging to member `name`, or 0 when the
// object has no such member. Members are walked from the start of the object
// rather than matched with strpos(), so a name appearing inside a string value
// cannot be mistaken for a member of its own.
real scalar _tt_json_member_pos(string scalar obj, string scalar name)
{
    real scalar p, e, n
    string scalar ch, key

    n = strlen(obj)
    p = _tt_json_skip_ws(obj, 1)
    if (substr(obj, p, 1) != "{") return(0)
    p = _tt_json_skip_ws(obj, p + 1)
    while (p <= n) {
        ch = substr(obj, p, 1)
        if (ch == "}") return(0)
        if (ch == ",") {
            p = _tt_json_skip_ws(obj, p + 1)
            continue
        }
        if (ch != char(34)) return(0)
        e = _tt_json_string_end(obj, p)
        key = _tt_json_unescape(substr(obj, p + 1, e - p - 1))
        p = _tt_json_skip_ws(obj, e + 1)
        if (substr(obj, p, 1) != ":") return(0)
        p = _tt_json_skip_ws(obj, p + 1)
        if (key == name) return(p)
        ch = substr(obj, p, 1)
        if (ch == char(34)) p = _tt_json_string_end(obj, p) + 1
        else if (ch == "{") p = _tt_json_matching(obj, p) + 1
        else {
            while (p <= n & strpos(",}", substr(obj, p, 1)) == 0) p++
        }
        p = _tt_json_skip_ws(obj, p)
    }
    return(0)
}

// Parse the JSON scalar that starts at position p.
string scalar _tt_json_value_at(string scalar obj, real scalar p)
{
    real scalar q, e
    string scalar ch, val

    if (p < 1 | p > strlen(obj)) return("")
    ch = substr(obj, p, 1)
    if (ch == char(34)) {
        e = _tt_json_string_end(obj, p)
        return(_tt_json_unescape(substr(obj, p + 1, e - p - 1)))
    }
    q = p
    while (q <= strlen(obj) & strpos(",}", substr(obj, q, 1)) == 0) q++
    val = strtrim(substr(obj, p, q - p))
    val = subinstr(val, char(10), "", .)
    val = subinstr(val, char(13), "", .)
    val = subinstr(val, char(9), "", .)
    val = strtrim(val)
    if (val == "null") val = ""
    return(val)
}

// A collect item carries its value in "d" (numeric) or "s" (string) and may
// carry metadata members - "omit-type", "term-type" - in the same object.
// Reading whichever member comes first is wrong whenever the metadata sorts
// ahead of the value: a not-estimable margins cell is {"omit-type": "omit",
// "s": "."}, which rendered the literal "omit" as the point estimate and
// "(omit, omit)" as its confidence interval. Ask for the value members by
// name; only an object carrying neither falls back to the first member.
string scalar _tt_json_member_value(string scalar obj)
{
    real scalar p

    p = _tt_json_member_pos(obj, "d")
    if (p == 0) p = _tt_json_member_pos(obj, "s")
    if (p == 0) {
        p = strpos(obj, ":")
        if (p == 0) return("")
        p = _tt_json_skip_ws(obj, p + 1)
    }
    return(_tt_json_value_at(obj, p))
}

end
mata: mata set matastrict `_tt_ms0'
