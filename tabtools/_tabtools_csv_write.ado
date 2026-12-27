*! _tabtools_csv_write Version 1.2.6  2026/12/27
*! Write visible table columns as CSV without Stata variable names
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: nclass

program define _tabtools_csv_write, nclass
    version 17.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    tempname _rhold
    _return hold `_rhold'
    local _restore_needed = 0
    capture noisily {
        syntax using/ [, LABELVar(name) TITLE(string) FOOTnote(string) RESERVEDRow]

        capture program list _tabtools_validate_path
        if !_rc capture mata: assert(findexternal("_tt_sep_parse()") != NULL)
        if !_rc capture mata: assert(_tt_bundle_build() == "1.2.6")
        if _rc {
            capture findfile _tabtools_common.ado
            if _rc == 0 {
                run "`r(fn)'"
                capture _tabtools_helpers_ready
                if !_rc capture mata: assert(_tt_bundle_build() == "1.2.6")
                if _rc {
                    noisily display as error "_tabtools_common.ado failed to load fully; reinstall tabtools"
                    exit 111
                }
            }
            else {
                noisily display as error "_tabtools_common.ado not found; reinstall tabtools"
                exit 111
            }
        }

        * An empty dataset reached _tt_csv_hide_breaks(), whose strpos() on
        * a 0-row column stopped with a Mata conformability error, r(3200).
        * The other writers refuse it by name; so does this one.
        if _N == 0 {
            noisily display as error "No observations available for CSV export"
            exit 2000
        }

        _tabtools_validate_path `"`using'"' "csv()"

        * A labelvar() that names no variable was dropped silently by
        * _tabtools_visible_vars, so the CSV lost its stub column at rc 0.
        * The LaTeX writer refuses it; so does this one.
        if `"`labelvar'"' != "" {
            capture confirm variable `labelvar', exact
            if _rc {
                noisily display as error "labelvar(): variable `labelvar' not found; nothing was written"
                exit 111
            }
        }

        local _visible_opts ""
        if `"`labelvar'"' != "" local _visible_opts "labelvar(`labelvar')"
        _tabtools_visible_vars, `_visible_opts'
        local _vars `"`_tabtools_visible_vars'"'

        * The collect-style callers reserve data row 1 for the title and park
        * the text in a variable that is not one of the exported columns, and
        * they render footnote() only into the workbook. Exporting the visible
        * columns alone therefore dropped both and shipped an all-empty first
        * row. Materialise them into the first exported column here, once, so
        * every command's CSV has the same shape as its workbook: title row,
        * table body, note row. Callers whose title/footnote already occupy a
        * body cell (puttab) passes neither option and is unaffected.
        preserve
        local _restore_needed = 1

        * Drop leading rows that carry nothing in any exported column. Those are
        * the reserved title rows; their text lives outside `_vars'.
        *
        * Only a caller that actually reserves such a row may ask for this.
        * The rule "a leading row blank in every exported column is structural"
        * is true for a rendered table and false for a raw export: `puttab' and
        * Some callers hand this helper the user's own observations, where a first
        * row blank in every column is data. Dropping it there silently shipped
        * a CSV with one row fewer than the workbook -- so the drop is opt-in,
        * declared by the caller that built the reserved row, never inferred
        * from the contents of row 1.
        if "`reservedrow'" != "" {
            tempvar _tt_filled
            quietly generate byte `_tt_filled' = 0
            foreach _v of local _vars {
                capture confirm string variable `_v'
                if !_rc quietly replace `_tt_filled' = 1 if strtrim(`_v') != ""
                else    quietly replace `_tt_filled' = 1 if !missing(`_v')
            }
            quietly count if `_tt_filled'
            if r(N) > 0 {
                tempvar _tt_rowid
                quietly generate long `_tt_rowid' = _n
                quietly summarize `_tt_rowid' if `_tt_filled', meanonly
                local _tt_first_filled = r(min)
                if `_tt_first_filled' > 1 quietly drop in 1/`=`_tt_first_filled' - 1'
            }
        }

        * Title and footnote can only be written into a string column. Every
        * table-building command makes its first column a string; the guard
        * matters for puttab-style exports of a raw numeric varlist, which pass
        * neither option anyway.
        local _tt_first : word 1 of `_vars'
        capture confirm string variable `_tt_first'
        if !_rc & _N > 0 {
            * Read title and footnote inside Mata so "' or unbalanced
            * quotes/macros are never parsed as Stata syntax.
            mata: _tt_csv_has_title_fn()
            if `_tt_has_title' {
                quietly insobs 1, before(1)
                quietly recast strL `_tt_first'
                mata: st_sstore(1, st_local("_tt_first"), st_local("title"))
            }
            if `_tt_fn_n' > 0 {
                quietly recast strL `_tt_first'
                forvalues _tt_j = 1/`_tt_fn_n' {
                    quietly insobs 1
                    mata: st_sstore(st_nobs(), st_local("_tt_first"), st_local("_tt_fn_p`_tt_j'"))
                }
            }
        }

        * Stage export and line-break restoration in a tempfile with explicit
        * .csv suffix, then copy atomically to target on success.
        local _tt_csv_hasbrk 0
        mata: _tt_csv_hide_breaks(st_local("_vars"))
        tempfile _tt_csv_stage
        local _tt_csv_stage_file "`_tt_csv_stage'.csv"
        quietly export delimited `_vars' using `"`_tt_csv_stage_file'"', replace novarnames
        if `_tt_csv_hasbrk' {
            mata: _tt_csv_show_breaks(st_local("_tt_csv_stage_file"), st_local("_tt_csv_mark"))
        }
        local _tt_csv_dest `"`using'"'
        mata: st_local("_tt_csv_dest", _tt_csv_ensure_ext(st_local("_tt_csv_dest")))
        quietly copy `"`_tt_csv_stage_file'"' `"`_tt_csv_dest'"', replace
        capture erase `"`_tt_csv_stage_file'"'
    }
    local rc = _rc
    if `"`_tt_csv_stage_file'"' != "" capture erase `"`_tt_csv_stage_file'"'
    if `_restore_needed' capture restore
    capture _return restore `_rhold'
    local _rhold_rc = _rc
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
end

version 17.0
capture mata: mata drop _tt_csv_has_title_fn()
capture mata: mata drop _tt_csv_ensure_ext()
capture mata: mata drop _tt_csv_fn_rows()
capture mata: mata drop _tt_csv_fn_paras()
capture mata: mata drop _tt_csv_hide_breaks()
capture mata: mata drop _tt_csv_show_breaks()

* matastrict is a session setting: save the caller's value here and
* restore it after the block, so loading this file never leaks it.
local _tt_ms0 = c(matastrict)
mata:
mata set matastrict on

// Split footnote text into paragraphs on the literal token " \ " (space,
// backslash, space). Text without the token is returned unchanged when
// non-blank; otherwise each piece is trimmed and empty pieces are dropped.
string colvector _tt_csv_fn_paras(string scalar s)
{
    string colvector out
    string scalar rest, piece
    real scalar pos

    if (strtrim(s) == "") return(J(0, 1, ""))
    if (!strpos(s, " " + char(92) + " ")) return(s)
    out = J(0, 1, "")
    rest = s
    while ((pos = strpos(rest, " " + char(92) + " ")) > 0) {
        piece = strtrim(substr(rest, 1, pos - 1))
        if (piece != "") out = out \ piece
        rest = substr(rest, pos + 3, .)
    }
    piece = strtrim(rest)
    if (piece != "") out = out \ piece
    return(out)
}

void _tt_csv_has_title_fn()
{
    string colvector paras
    real scalar j

    st_local("_tt_has_title", strofreal(st_local("title") != ""))
    paras = _tt_csv_fn_paras(st_local("footnote"))
    for (j = 1; j <= rows(paras); j++) st_local("_tt_fn_p" + strofreal(j), paras[j])
    st_local("_tt_fn_n", strofreal(rows(paras)))
}

string scalar _tt_csv_ensure_ext(string scalar p)
{
    string scalar base
    real scalar sl, bs, sep

    sl = strrpos(p, "/")
    bs = strrpos(p, char(92))
    sep = (sl > bs ? sl : bs)
    base = (sep > 0 ? substr(p, sep + 1, .) : p)
    if (strpos(base, ".") == 0) return(p + ".csv")
    return(p)
}

// Footnote paragraphs into locals _tt_fn_n and _tt_fn_p1, _tt_fn_p2, ...;
// the caller writes them with -replace-, which widens the column as needed.
void _tt_csv_fn_rows(string scalar foot)
{
    string colvector paras
    real scalar j

    paras = _tt_csv_fn_paras(foot)
    for (j = 1; j <= rows(paras); j++) st_local("_tt_fn_p" + strofreal(j), paras[j])
    st_local("_tt_fn_n", strofreal(rows(paras)))
}

// Replace every CR and LF in the string variables of varlist by
// "," + mark + "R" / "L", where mark is a string found in no cell. The comma
// makes export delimited quote the field. Posts _tt_csv_hasbrk (1 when a
// cell held a line break) and _tt_csv_mark.
void _tt_csv_hide_breaks(string scalar varlist)
{
    string rowvector vars
    string colvector x
    string scalar mark, cr, lf
    real rowvector idx, brk
    real scalar j, n, taken

    vars = tokens(varlist)
    cr = char(13)
    lf = char(10)
    idx = J(1, cols(vars), .)
    brk = J(1, cols(vars), 0)
    for (j = 1; j <= cols(vars); j++) {
        idx[j] = st_varindex(vars[j])
        if (!st_isstrvar(idx[j])) continue
        x = st_sdata(., idx[j])
        brk[j] = (sum((strpos(x, cr) :> 0) :| (strpos(x, lf) :> 0)) > 0)
    }
    st_local("_tt_csv_hasbrk", strofreal(sum(brk) > 0))
    st_local("_tt_csv_mark", "")
    if (sum(brk) == 0) return

    n = 0
    do {
        mark = char(31) + "tt" + strofreal(n) + char(31)
        taken = 0
        for (j = 1; j <= cols(vars) & !taken; j++) {
            if (!st_isstrvar(idx[j])) continue
            taken = (sum(strpos(st_sdata(., idx[j]), mark) :> 0) > 0)
        }
        n++
    } while (taken)
    st_local("_tt_csv_mark", mark)

    for (j = 1; j <= cols(vars); j++) {
        if (!brk[j]) continue
        // the tokens are longer than the bytes they replace
        stata("quietly recast strL " + vars[j])
        x = st_sdata(., idx[j])
        x = subinstr(x, cr, "," + mark + "R")
        x = subinstr(x, lf, "," + mark + "L")
        st_sstore(., idx[j], x)
    }
}

// Turn the tokens back into CR and LF bytes in the exported file.
void _tt_csv_show_breaks(string scalar path, string scalar mark)
{
    string scalar s
    real scalar fh, n

    fh = fopen(path, "r")
    fseek(fh, 0, 1)
    n = ftell(fh)
    fseek(fh, 0, -1)
    s = (n > 0 ? fread(fh, n) : "")
    fclose(fh)
    s = subinstr(s, "," + mark + "R", char(13))
    s = subinstr(s, "," + mark + "L", char(10))
    unlink(path)
    fh = fopen(path, "w")
    fwrite(fh, s)
    fclose(fh)
}

end
mata: mata set matastrict `_tt_ms0'
