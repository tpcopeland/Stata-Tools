*! _tabtools_xlsx_write Version 1.2.6  2026/12/27
*! Write the current dataset to an Excel sheet through Mata xl()
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: rclass

program define _tabtools_xlsx_write, rclass
    version 17.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    capture noisily {
        syntax using/ , SHEET(string) [BOOK(name) PREFLIGHT ///
            ADDROWS(integer 0) ADDCOLS(integer 0)]

        * preflight: run only the deterministic checks below (sheet limits,
        * destination directory, an existing file that is not a readable
        * workbook) and touch nothing, so a caller with several outputs can
        * refuse before replacing any of them. addrows()/addcols() count the
        * rows/columns the caller will add to the current dataset before the
        * real write (puttab's spacer column and blank title row).
        if "`preflight'" == "" & (`addrows' != 0 | `addcols' != 0) {
            noisily display as error "addrows() and addcols() require preflight"
            exit 198
        }

        if "`book'" == "" tempname book

        quietly ds
        local _vars `r(varlist)'
        if "`_vars'" == "" {
            noisily display as error "No variables available for Excel export"
            exit 111
        }
        quietly count
        if r(N) == 0 {
            noisily display as error "No observations available for Excel export"
            exit 2000
        }

        * Excel's sheet limits, checked before anything touches the file. xl()
        * opened (or created) the workbook and cleared an existing sheet
        * before put_string() failed on an oversize table, so the earlier
        * table was gone and nothing replaced it, or a new path was left as
        * an empty workbook, under a generic r(16116)/r(16122). The session
        * workbook is erased by xlsxstart below, so the check precedes it.
        local _tt_xlsx_over 0
        mata: _tt_xlsx_limits(st_local("_vars"), `addrows', `addcols')
        if `_tt_xlsx_over' exit 198

        if "`preflight'" != "" {
            * The directory must exist (xl() fails late with r(16106)
            * otherwise). A leading ~ is left to the write itself.
            local _tt_dir = ustrregexra(`"`using'"', "[^/\\\\]*$", "")
            if `"`_tt_dir'"' != "" & substr(`"`_tt_dir'"', 1, 1) != "~" {
                mata: st_local("_tt_dir_ok", strofreal(direxists(st_local("_tt_dir"))))
                if !`_tt_dir_ok' {
                    noisily display as error `"cannot write `using': its directory does not exist; nothing was written"'
                    exit 603
                }
            }
            * An existing file must load as a workbook, unless it is the
            * session workbook about to be started over (xlsxstart erases
            * it before the write). That is the condition xlsxstart applies:
            * the path IS the session workbook (normalised) and this session
            * has not written it yet. Any other path is checked.
            local _tt_restart 0
            if "$TABTOOLS_set_workbook_fresh" == "1" & `"$TABTOOLS_set_workbook"' != "" {
                _tabtools_set_sinks normalize, path(`"$TABTOOLS_set_workbook"')
                local _tt_sess_abs `"`_ss_abs'"'
                _tabtools_set_sinks normalize, path(`"`using'"')
                if `"`_ss_abs'"' == `"`_tt_sess_abs'"' & !`_ss_written' local _tt_restart 1
            }
            capture confirm file `"`using'"'
            if !_rc & !`_tt_restart' {
                mata: st_local("_tt_load_rc", strofreal(_tt_xlsx_loadable(st_local("using"))))
                if `_tt_load_rc' {
                    noisily display as error `"file `using' exists but could not be loaded as an Excel workbook; nothing was written"'
                    exit `_tt_load_rc'
                }
            }
            return scalar n_rows = _N + `addrows'
            return scalar n_cols = `: word count `_vars'' + `addcols'
        }
        else {
            * Validate sheet name before erasing any session workbook or
            * touching Mata state.
            mata: st_local("_tt_sh_bad", strofreal(_tt_xlsx_bad_sheet(st_local("sheet"))))
            if `_tt_sh_bad' {
                noisily display as error "sheet() must be 1 to 31 characters and contain none of \\ / ? * [ ] :"
                exit 198
            }

            * A fresh export never inherits cell-style rules queued by an earlier
            * export that stopped before _tabtools_xlsx_compact_styles ran.
            mata: (void) rmexternal("_tt_xp_rules")
            mata: (void) rmexternal("_tt_xp_meta")
            capture mata: mata drop `book'

            * tabtools set workbook: the first write to the session workbook,
            * from any command and however the path was given, starts it over.
            _tabtools_set_sinks xlsxstart, path(`"`using'"')

            local _tt_sheet_used `"`macval(sheet)'"'
            mata: `book' = xl()
            mata: _tt_xlsx_write_mata(`book', st_local("using"), st_local("sheet"), st_local("_vars"))
            _tabtools_set_sinks xlsxdone, path(`"`using'"')

            return scalar n_rows = _N
            return scalar n_cols = `: word count `_vars''
            return local book "`book'"
            * Excel matches an existing sheet case-insensitively; report the
            * spelling actually written so callers can style and echo it.
            return local sheet `"`macval(_tt_sheet_used)'"'
            return local xlsx `"`using'"'
        }
    }
    local rc = _rc
    set varabbrev `_orig_varabbrev'
    if `rc' {
        * stata-dev-ignore: capture-rc — error-path cleanup after local rc = _rc; a failed close must not mask the export error, which exit rc raises below
        capture mata: `book'.close_book()
        capture mata: mata drop `book'
        if inlist(`rc', 603, 608, 610, 16106) & "`preflight'" == "" {
            capture program list _tabtools_export_hint
            if !_rc {
                capture noisily _tabtools_export_hint `"`using'"'
                local _hint_rc = _rc
            }
        }
        exit `rc'
    }
end

version 17.0
capture mata: mata drop _tt_xlsx_bad_sheet()
capture mata: mata drop _tt_xlsx_write_mata()
capture mata: mata drop _tt_cur_strmat()
capture mata: mata drop _tt_xlsx_limits()
capture mata: mata drop _tt_xlsx_loadable()

* matastrict is a session setting: save the caller's value here and
* restore it after the block, so loading this file never leaks it.
local _tt_ms0 = c(matastrict)
mata:
mata set matastrict on

real scalar _tt_xlsx_bad_sheet(string scalar s)
{
    if (ustrlen(s) < 1 | ustrlen(s) > 31) return(1)
    if (ustrregexm(s, "[\x5c/?*\[\]:]")) return(1)
    return(0)
}

void _tt_xlsx_write_mata(
    class xl scalar b,
    string scalar filepath,
    string scalar sheet,
    string scalar varlist)
{
    string rowvector sheets
    string matrix table
    real scalar i, found

    if (!fileexists(filepath)) {
        b.create_book(filepath, sheet, "xlsx")
    }
    else {
        b.load_book(filepath)
        sheets = b.get_sheets()
        found = 0
        for (i = 1; i <= length(sheets); i++) {
            if (strlower(sheets[i]) == strlower(sheet)) {
                sheet = sheets[i]
                found = 1
                break
            }
        }
        if (found) {
            b.clear_sheet(sheet)
        }
        else {
            b.add_sheet(sheet)
        }
        b.set_sheet(sheet)
    }
    st_local("_tt_sheet_used", sheet)

    b.set_mode("open")
    table = _tt_cur_strmat(varlist)
    b.put_string(1, 1, table)
}

// Refuse a table that exceeds an Excel worksheet: 1,048,576 rows, 16,384
// columns, 32,767 characters per cell. xl() counts characters (ustrlen), not
// bytes. Prints the reason and posts _tt_xlsx_over = 1; nothing is written.
// addrows/addcols: rows and columns a caller adds before the real write.
void _tt_xlsx_limits(string scalar varlist, real scalar addrows, real scalar addcols)
{
    string rowvector vars
    real colvector len
    real scalar j, N, K, at

    vars = tokens(varlist)
    N = st_nobs() + addrows
    K = cols(vars) + addcols
    if (N > 1048576) {
        errprintf("table has %s rows; an Excel worksheet holds at most 1,048,576; nothing was written\n",
            strtrim(strofreal(N, "%20.0fc")))
        st_local("_tt_xlsx_over", "1")
        return
    }
    if (K > 16384) {
        errprintf("table has %s columns; an Excel worksheet holds at most 16,384; nothing was written\n",
            strtrim(strofreal(K, "%20.0fc")))
        st_local("_tt_xlsx_over", "1")
        return
    }
    for (j = 1; j <= cols(vars); j++) {
        // str# holds at most 2,045 bytes; only strL can exceed the limit
        if (st_vartype(vars[j]) != "strL") continue
        len = ustrlen(st_sdata(., vars[j]))
        if (max(len) > 32767) {
            // the first offending row
            at = select(1::rows(len), len :> 32767)[1]
            errprintf("cell at row %s, column %s (%s) holds %s characters; an Excel cell holds at most 32,767; nothing was written\n",
                strofreal(at), strofreal(j), vars[j], strtrim(strofreal(len[at], "%20.0fc")))
            st_local("_tt_xlsx_over", "1")
            return
        }
    }
}

// 0 when filepath loads as a workbook, else xl()'s error code; the file is
// only read.
real scalar _tt_xlsx_loadable(string scalar filepath)
{
    class xl scalar b
    real scalar rc

    b = xl()
    b.set_error_mode("off")
    b.load_book(filepath)
    rc = b.get_last_error()
    b.close_book()
    return(rc)
}

string matrix _tt_cur_strmat(string scalar varlist)
{
    string rowvector vars
    string matrix out
    string colvector scol
    real colvector ncol
    string scalar fmt
    real scalar i, j, N, K, isdate

    vars = tokens(varlist)
    N = st_nobs()
    K = cols(vars)
    out = J(N, K, "")

    for (j = 1; j <= K; j++) {
        if (st_isstrvar(vars[j])) {
            out[, j] = st_sdata(., vars[j])
        }
        else {
            ncol = st_data(., vars[j])
            scol = J(N, 1, "")
            fmt = st_varformat(vars[j])
            // negative-zero cleanup ("-0.00" -> "0.00") is for numbers only:
            // on a date/time display it strips a separator ("12-00" -> "1200")
            isdate = regexm(fmt, "^%-?[td]")
            for (i = 1; i <= N; i++) {
                if (ncol[i] < .) {
                    scol[i] = strtrim(strofreal(ncol[i], fmt))
                    if (!isdate) scol[i] = ustrregexra(scol[i], "^-(?=[0.,]+\z)", "")
                }
            }
            out[, j] = scol
        }
    }

    return(out)
}

end
mata: mata set matastrict `_tt_ms0'
