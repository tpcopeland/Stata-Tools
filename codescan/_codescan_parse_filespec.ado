*! _codescan_parse_filespec Version 1.0.1  2026/12/27
*! Parse a "filename [, replace]" option spec and enforce overwrite authorization
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: rclass

/*
DESCRIPTION:
    Shared parser for every codescan option that names an output file:
    export(), save(), saving(), and codescan_describe's save().

    Splits the spec into a filename and an optional `replace' suboption,
    validates the path, and — with checkexists — refuses to proceed when the
    target already exists and replace was not given.

    The existence check runs at option-validation time, before any data
    mutation or file handle, so a refusal leaves both the caller's data and the
    existing file untouched.

OPTIONS:
    checkexists - refuse an existing target unless replace was given
    checkdir    - refuse a target whose directory does not exist (r(603))
    defext(.x)  - append .x when the base name has no extension

RETURNS:
    r(filename) - the unquoted filename
    r(replace)  - 1 if the replace suboption was given, 0 otherwise
*/

program define _codescan_parse_filespec, rclass
    version 16.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    capture noisily {

    * SPEC is deliberately plain `string', not `asis'. The caller's option must
    * be `asis' so the ", replace" suboption survives parsing, which means the
    * value reaching here can itself contain quotes. An `asis' option preserves
    * the compound quotes that wrap the value on this hop, delivering
    *     `""/tmp/x.csv", replace"'
    * — a double wrapper that both defeats the quote strip below (leaving a
    * char(34) that _codescan_validate_path rejects as unsafe) and hides the
    * suboption comma inside an apparent quoted region. Plain `string' consumes
    * exactly the transport layer and hands over the caller's own text.
    syntax , SPEC(string) CONTEXT(string) [CHECKEXISTS CHECKDIR DEFExt(string)]

    local _replace = 0

    * Split the filename from its suboptions at the first comma outside quotes,
    * so a quoted filename may itself contain a comma. Use macval() throughout
    * so a literal $ or backtick in the path reaches _codescan_validate_path
    * unexpanded instead of being macro-expanded away first.
    local _len = length(`"`macval(spec)'"')
    local _comma_pos = 0
    local _in_quotes = 0
    forvalues _c = 1/`_len' {
        if substr(`"`macval(spec)'"', `_c', 1) == char(34) {
            local _in_quotes = !`_in_quotes'
        }
        else if substr(`"`macval(spec)'"', `_c', 1) == char(44) & !`_in_quotes' {
            local _comma_pos = `_c'
            continue, break
        }
    }
    if `_comma_pos' > 0 {
        local _fn  = strtrim(substr(`"`macval(spec)'"', 1, `_comma_pos' - 1))
        local _sub = strtrim(substr(`"`macval(spec)'"', `_comma_pos' + 1, .))
        if lower(`"`macval(_sub)'"') == "replace" {
            local _replace = 1
        }
        else if `"`macval(_sub)'"' != "" {
            display as error `"`context': unknown suboption `macval(_sub)' (only replace is allowed)"'
            exit 198
        }
    }
    else {
        local _fn = strtrim(`"`macval(spec)'"')
    }

    * Strip surrounding quotes: "path" (regular) and `"path"' (compound, which a
    * `string asis' option can deliver). Require matching delimiters on both
    * ends so a leading backtick or stray quote is not stripped silently.
    if strlen(`"`macval(_fn)'"') >= 4 & ///
        substr(`"`macval(_fn)'"', 1, 2) == char(96) + char(34) & ///
        substr(`"`macval(_fn)'"', -2, 2) == char(34) + char(39) {
        local _fn = substr(`"`macval(_fn)'"', 3, length(`"`macval(_fn)'"') - 4)
    }
    else if strlen(`"`macval(_fn)'"') >= 2 & ///
        substr(`"`macval(_fn)'"', 1, 1) == `"""' & ///
        substr(`"`macval(_fn)'"', -1, 1) == `"""' {
        local _fn = substr(`"`macval(_fn)'"', 2, length(`"`macval(_fn)'"') - 2)
    }
    if `"`macval(_fn)'"' == "" {
        display as error "`context' requires a filename"
        exit 198
    }

    * defext(): the extension the caller's writer appends when the filename
    * carries none. Stata's `save' does exactly that, so for saving() the name
    * the user types is not always the name written — and authorizing the typed
    * name let an extension-less saving() slip the guard below entirely. The
    * command then ran to completion, export()/graph committed their files, and
    * only `save' raised r(602) on <name>.dta, so a "refusal" left artifacts on
    * disk. Normalize here, before validation and the existence check, and hand
    * the normalized name back so the caller writes what was authorized.
    * A dot anywhere in the base name means the writer appends nothing, matching
    * Stata; the base name only, so a dot in a directory does not count.
    if `"`defext'"' != "" {
        local _fn_base = substr(`"`macval(_fn)'"', ///
            max(strrpos(`"`macval(_fn)'"', "/"), strrpos(`"`macval(_fn)'"', "\")) + 1, .)
        if strpos(`"`macval(_fn_base)'"', ".") == 0 {
            local _fn `"`macval(_fn)'`defext'"'
        }
    }

    _codescan_validate_path, path(`"`macval(_fn)'"') context(`context')

    * checkdir: refuse a target whose directory does not exist now, before
    * any work or output, rather than with r(603) from the final write.
    if "`checkdir'" != "" {
        local _fn_dir = substr(`"`macval(_fn)'"', 1, ///
            max(strrpos(`"`macval(_fn)'"', "/"), strrpos(`"`macval(_fn)'"', "\")))
        if `"`macval(_fn_dir)'"' != "" {
            mata: st_local("_dir_ok", strofreal(direxists(st_local("_fn_dir"))))
            if !`_dir_ok' {
                display as error `"`context': directory does not exist: `macval(_fn_dir)'"'
                exit 603
            }
        }
    }

    * Overwrite authorization. Without this, a typo or a repeated run silently
    * destroys an existing dictionary, audit table, or workbook.
    if "`checkexists'" != "" & !`_replace' {
        capture confirm file `"`macval(_fn)'"'
        if _rc == 0 {
            display as error `"`context': file already exists: `macval(_fn)'"'
            * context is the option as written, "save()"; drop its "()"
            * so the hint reads save(file, replace), not save()(file, ...).
            local _ctx_nm = subinstr("`context'", "()", "", .)
            display as error `"  specify `_ctx_nm'(`macval(_fn)', replace) to overwrite it"'
            exit 602
        }
    }

    }
    local rc = _rc
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
    return local filename `"`macval(_fn)'"'
    return scalar replace = `_replace'
end
