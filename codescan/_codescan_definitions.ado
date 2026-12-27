*! _codescan_definitions Version 1.0.1  2026/12/27
*! Private definition helpers for codescan
*! Author: Timothy P Copeland, Karolinska Institutet

capture program drop _codescan_parse_define
program define _codescan_parse_define, rclass
    version 16.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    capture noisily {

    syntax , DEFine(string asis)

    local define = subinstr(`"`macval(define)'"', char(3), ",", .)
    local define = subinstr(`"`macval(define)'"', char(2), ")", .)
    local define = subinstr(`"`macval(define)'"', char(4), "(", .)
    local define = subinstr(`"`macval(define)'"', char(1), `"""', .)
    local n_conditions = 0
    local all_names ""

    * tokenize respects quotes: "I2[0-5]|I6[0-9]" stays as one token
    * Format: name "pattern" [~ "excl" ...] | name "pattern" | ...
    * tokenize splits on spaces only, so an unquoted separator written without
    * them -- dm2 "E11"|htn "I10", dm2 "E11"~"E116" -- glued onto its
    * neighbour and was rejected as a bad name. Space out every unquoted | and
    * ~ that touches a quote, a space, or either end; a | or ~ inside a quoted
    * pattern, or between two characters of an unquoted pattern, is untouched.
    mata: st_local("define", _codescan_define_seps(st_local("define")))
    tokenize `"`define'"'

    local i = 1
    while `"``i''"' != "" {
        * Skip | delimiter tokens
        if `"``i''"' == "|" {
            local ++i
            continue
        }

        * Expect: name pattern [~ excl ...]
        local ++n_conditions
        local def_name_`n_conditions' `"``i''"'
        local ++i
        if `"``i''"' == "" | `"``i''"' == "|" {
            display as error "define(): condition `def_name_`n_conditions'' has no pattern"
            display as error "  Expected format: define(name {c 34}pattern{c 34} | name2 {c 34}pattern2{c 34})"
            exit 198
        }
        local def_pattern_`n_conditions' `"``i''"'
        local ++i

        * Parse optional exclusion patterns (~ "pattern" ~ "pattern" ...)
        local def_excl_`n_conditions' ""
        while `"``i''"' == "~" {
            local ++i
            if `"``i''"' == "" | `"``i''"' == "|" | `"``i''"' == "~" {
                display as error "define(): ~ must be followed by an exclusion pattern"
                exit 198
            }
            if `"`def_excl_`n_conditions''"' == "" {
                local def_excl_`n_conditions' `"``i''"'
            }
            else {
                local def_excl_`n_conditions' `"`def_excl_`n_conditions''|``i''"'
            }
            local ++i
        }

        local def_weight_`n_conditions' = 0
        local all_names "`all_names' `def_name_`n_conditions''"
    }
    local all_names = trim("`all_names'")

    if `n_conditions' == 0 {
        display as error "define() is empty"
        exit 198
    }

    }
    local rc = _rc
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
    return scalar n_conditions = `n_conditions'
    return local all_names "`all_names'"
    forvalues i = 1/`n_conditions' {
        return local def_name_`i' "`def_name_`i''"
        return local def_pattern_`i' `"`def_pattern_`i''"'
        return local def_excl_`i' `"`def_excl_`i''"'
        return local def_weight_`i' "`def_weight_`i''"
    }
end

capture program drop _codescan_apply_generate
program define _codescan_apply_generate, rclass
    version 16.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    capture noisily {

    syntax , PREFix(string) NAME(string asis) SUFFIXLen(integer)

    if strlen("`prefix'") + strlen("`name'") + `suffixlen' > 32 {
        display as error "generate(): prefix + longest condition name + suffix exceeds 32 characters"
        exit 198
    }
    local name "`prefix'`name'"

    }
    local rc = _rc
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
    return local name "`name'"
end

capture program drop _codescan_validate_def_regex
program define _codescan_validate_def_regex
    version 16.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    capture noisily {

    syntax , NAME(string asis) PATtern(string asis) [EXCLusion(string asis)]

    local pattern = subinstr(`"`macval(pattern)'"', char(3), ",", .)
    local pattern = subinstr(`"`macval(pattern)'"', char(2), ")", .)
    local pattern = subinstr(`"`macval(pattern)'"', char(4), "(", .)
    local pattern = subinstr(`"`macval(pattern)'"', char(1), `"""', .)
    local exclusion = subinstr(`"`macval(exclusion)'"', char(3), ",", .)
    local exclusion = subinstr(`"`macval(exclusion)'"', char(2), ")", .)
    local exclusion = subinstr(`"`macval(exclusion)'"', char(4), "(", .)
    local exclusion = subinstr(`"`macval(exclusion)'"', char(1), `"""', .)
    * M2: read the arguments through st_local rather than interpolating them
    * into the mata: line. The char(1) round-trip above restores literal double
    * quotes, and a restored quote inside a `"..."'-delimited argument ends the
    * argument early -- the caller got a Mata syntax error instead of this
    * validator's message. st_local passes the local's contents verbatim, so a
    * quote in a codefile pattern is validated like any other character. The
    * scan engine already reads its parameters the same way.
    mata: _codescan_validate_regex(st_local("pattern"), st_local("name"), "pattern")
    if `"`exclusion'"' != "" {
        mata: _codescan_validate_regex(st_local("exclusion"), st_local("name"), "exclusion")
    }

    }
    local rc = _rc
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
end

capture program drop _codescan_apply_level
program define _codescan_apply_level, rclass
    version 16.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    capture noisily {

    syntax , PATtern(string asis) LEVel(integer)

    local pattern = subinstr(`"`macval(pattern)'"', char(3), ",", .)
    local pattern = subinstr(`"`macval(pattern)'"', char(2), ")", .)
    local pattern = subinstr(`"`macval(pattern)'"', char(4), "(", .)
    local pattern = subinstr(`"`macval(pattern)'"', char(1), `"""', .)
    * Truncate each pipe-separated prefix to level() characters
    local _lv_remaining `"`pattern'"'
    local _lv_result ""
    while `"`_lv_remaining'"' != "" {
        local _lv_pos = strpos(`"`_lv_remaining'"', "|")
        if `_lv_pos' > 0 {
            local _lv_tok = substr(`"`_lv_remaining'"', 1, `_lv_pos' - 1)
            local _lv_remaining = substr(`"`_lv_remaining'"', `_lv_pos' + 1, .)
        }
        else {
            local _lv_tok `"`_lv_remaining'"'
            local _lv_remaining ""
        }
        local _lv_tok = strtrim(`"`_lv_tok'"')
        if `"`_lv_tok'"' != "" {
            local _lv_tok = usubstr(`"`_lv_tok'"', 1, `level')
            if `"`_lv_result'"' == "" {
                local _lv_result `"`_lv_tok'"'
            }
            else {
                local _lv_result `"`_lv_result'|`_lv_tok'"'
            }
        }
    }
    local pattern `"`_lv_result'"'

    }
    local rc = _rc
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
    return local pattern `"`pattern'"'
end

capture program drop _codescan_validate_def_prefix
program define _codescan_validate_def_prefix
    version 16.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    capture noisily {

    syntax , NAME(string asis) PATtern(string asis) [EXCLusion(string asis)]

    foreach _kind in pattern exclusion {
        local _value `"``_kind''"'
        local _value = subinstr(`"`macval(_value)'"', char(3), ",", .)
        local _value = subinstr(`"`macval(_value)'"', char(2), ")", .)
        local _value = subinstr(`"`macval(_value)'"', char(4), "(", .)
        local _value = subinstr(`"`macval(_value)'"', char(1), `"""', .)
        if `"`_value'"' == "" & "`_kind'" == "exclusion" continue

        local _remaining `"`_value'"'
        while `"`_remaining'"' != "" {
            local _pipe = strpos(`"`_remaining'"', "|")
            if `_pipe' > 0 {
                local _token = strtrim(substr(`"`_remaining'"', 1, `_pipe' - 1))
                local _remaining = substr(`"`_remaining'"', `_pipe' + 1, .)
            }
            else {
                local _token = strtrim(`"`_remaining'"')
                local _remaining ""
            }
            if `"`_token'"' == "" | (`_pipe' > 0 & `"`_remaining'"' == "") {
                display as error "`_kind' for `name': empty prefix alternative in pattern: `_value'"
                exit 198
            }
        }
    }

    }
    local rc = _rc
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
end

* Drop first so a reload of this bundled file (loader re-runs it on partial-load)
* does not crash with "_codescan_validate_regex() already exists" (r3000).
capture mata: mata drop _codescan_validate_regex()
capture mata: mata drop _codescan_regex_literal_dot()
capture mata: mata drop _codescan_regex_litdot_alt()
capture mata: mata drop _codescan_regex_litdot_br()
capture mata: mata drop _codescan_regex_quant_opt()
capture mata: mata drop _codescan_define_seps()
capture mata: mata drop _codescan_ws_edge()
capture mata: mata drop _codescan_parse_labels()
capture mata: mata drop _codescan_smcl_literal()
mata:
// Escape SMCL braces so free text displays literally. Label text reaches the
// console, the detail table and graph value labels, all of which interpret
// SMCL ({bf:...}, {c ...}, {&alpha}). Each { becomes {c -(} and each } becomes
// {c )-} in one byte-wise pass, so the braces of an inserted escape are never
// re-escaped. { and } are ASCII, so no UTF-8 continuation byte can match.
// Callers truncate first and escape last, so truncation counts the characters
// the reader sees, not markup bytes.
string scalar _codescan_smcl_literal(string scalar s)
{
    real scalar   i, n
    string scalar ch, out

    n   = strlen(s)
    out = ""
    for (i = 1; i <= n; i++) {
        ch = substr(s, i, 1)
        if (ch == "{")      out = out + "{c -(}"
        else if (ch == "}") out = out + "{c )-}"
        else                out = out + ch
    }
    return(out)
}

// Regex whitespace is significant, so codescan never trims a regex pattern.
// Flag the edge whitespace that is probably a typo: "begins" when the first
// character is a space or tab NOT quantified by the next character (" *I21"
// is a deliberate "optional spaces" and is not flagged), "ends" when the last
// character is a space or tab. Returns "" when neither applies.
string scalar _codescan_ws_edge(string scalar pat)
{
    string scalar c1, c2, cn
    if (pat == "") return("")
    c1 = substr(pat, 1, 1)
    c2 = substr(pat, 2, 1)
    cn = substr(pat, strlen(pat), 1)
    if ((c1 == " " | c1 == char(9)) & !(c2 == "*" | c2 == "+" | c2 == "?" | c2 == "{")) {
        return("begins")
    }
    if (cn == " " | cn == char(9)) return("ends")
    return("")
}

// Space out the define() separators | and ~ that sit outside quotes and touch
// a quote, a space, or either end of the string, so tokenize sees them as
// tokens of their own. Quote state follows Stata: "..." toggles, and a
// compound `"..."' nests. Only ASCII delimiters are inspected, so UTF-8
// continuation bytes pass through untouched. A | or ~ between two ordinary
// characters (an unquoted pattern such as E11|E12) is left as it was.
string scalar _codescan_define_seps(string scalar s)
{
    real scalar   i, n, dq, cq, edge
    string scalar ch, nx, prv, out

    n   = strlen(s)
    dq  = 0
    cq  = 0
    out = ""
    for (i = 1; i <= n; i++) {
        ch = substr(s, i, 1)
        nx = (i < n ? substr(s, i + 1, 1) : "")
        if (!dq & ch == char(96) & nx == char(34)) {
            cq++
            out = out + ch + nx
            i++
            continue
        }
        if (cq & ch == char(34) & nx == char(39)) {
            cq--
            out = out + ch + nx
            i++
            continue
        }
        if (!cq & ch == char(34)) {
            dq = !dq
            out = out + ch
            continue
        }
        if (!cq & !dq & (ch == "|" | ch == "~")) {
            prv  = (i > 1 ? substr(s, i - 1, 1) : "")
            edge = (prv == "" | prv == " " | prv == char(34) | prv == char(39) |
                    nx == "" | nx == " " | nx == char(34) | nx == char(96))
            if (edge) {
                out = out + " " + ch + " "
                continue
            }
        }
        out = out + ch
    }
    return(out)
}

// Split label() into name/text entries without ever handing the text to the
// Stata macro processor. label() text is free text: a backtick or a $ in it
// must reach the variable label, the console, the graph and the export as
// typed. The previous Stata-level loop re-expanded the option while scanning
// it, so compound-quoted text died with "too few quotes" (r(132)) and a
// backtick or $ in the text was expanded or broke the parse.
// Entries are separated by a backslash outside quotes; quote state follows
// _codescan_define_seps ("..." toggles, `"..."' nests). Each entry is a
// condition name, then the text, optionally wrapped in "..." or `"..."'.
// Entries are appended to lab_name_#/lab_label_# after the n_labels already
// present (codefile labels). Returns 0, or 198 after printing the error.
real scalar _codescan_parse_labels(string scalar s)
{
    real scalar   i, n, dq, cq, start, k, p, sp, tb
    string scalar ch, nx, seg, nm, txt
    string colvector segs

    n     = strlen(s)
    dq    = 0
    cq    = 0
    start = 1
    segs  = J(0, 1, "")
    for (i = 1; i <= n; i++) {
        ch = substr(s, i, 1)
        nx = (i < n ? substr(s, i + 1, 1) : "")
        if (!dq & ch == char(96) & nx == char(34)) {
            cq++
            i++
            continue
        }
        if (cq & ch == char(34) & nx == char(39)) {
            cq--
            i++
            continue
        }
        if (!cq & ch == char(34)) {
            dq = !dq
            continue
        }
        if (!cq & !dq & ch == char(92)) {
            segs = segs \ substr(s, start, i - start)
            start = i + 1
        }
    }
    segs = segs \ substr(s, start, .)

    k = strtoreal(st_local("n_labels"))
    if (missing(k)) k = 0
    for (i = 1; i <= rows(segs); i++) {
        seg = strtrim(segs[i])
        if (seg == "") continue
        sp = strpos(seg, " ")
        tb = strpos(seg, char(9))
        p  = (sp & tb ? min((sp, tb)) : max((sp, tb)))
        if (p) {
            nm  = substr(seg, 1, p - 1)
            txt = strtrim(substr(seg, p + 1, .))
        }
        else {
            nm  = seg
            txt = ""
        }
        if (strlen(txt) >= 4 & substr(txt, 1, 2) == char(96) + char(34) &
            substr(txt, -2, 2) == char(34) + char(39)) {
            txt = substr(txt, 3, strlen(txt) - 4)
        }
        else if (strlen(txt) >= 2 & substr(txt, 1, 1) == char(34) &
            substr(txt, -1, 1) == char(34)) {
            txt = substr(txt, 2, strlen(txt) - 2)
        }
        if (nm == "" | txt == "") {
            errprintf("label(): each entry needs a name and label text\n")
            return(198)
        }
        if (!st_isname(nm)) {
            errprintf("label(): %s is not a valid condition name\n", nm)
            return(198)
        }
        // Once its outer quotes are off, a well-formed entry's text holds no
        // double quote. One that still does was mis-parsed, e.g.
        // label(dm2 "Diabetes" | htn "Hypertension") with define()'s | as
        // separator, or label(dm2 `"He said "yes""'). Refuse rather than
        // emit the debris as a label.
        if (strpos(txt, char(34))) {
            errprintf("label(): the label text for %s contains a double quote\n", nm)
            errprintf("label text may not contain quotes; entries are separated by \\ (backslash), not |\n")
            return(198)
        }
        k++
        st_local("lab_name_" + strofreal(k), nm)
        st_local("lab_label_" + strofreal(k), txt)
    }
    st_local("n_labels", strofreal(k))
    return(0)
}

// Does a regex REQUIRE a literal period somewhere? nodots strips every period
// from the data before matching, so a pattern where every matching path must
// consume an escaped "\." or the one-character class "[.]" can never match,
// and silently identifies nothing (or as an exclusion silently excludes
// nothing). Optional literal periods ("\.?", "\.*", "\.{0,1}", "[.]?"),
// alternations with a dot-free branch ("E11\.0|E110"), negative lookarounds
// ("(?!\.)"), the any-character metacharacter ".", and wider/negated classes
// ("[^.]", "[.0-9]") CAN still match undotted data and remain accepted.
real scalar _codescan_regex_quant_opt(string scalar pat, real scalar pos, real scalar n)
{
    real scalar   is_opt, had_q, j, m
    string scalar ch, num

    is_opt = 0
    had_q  = 0
    if (pos > n) return(0)
    ch = substr(pat, pos, 1)
    if (ch == "?" | ch == "*") {
        is_opt = 1
        had_q  = 1
        pos = pos + 1
    }
    else if (ch == "+") {
        had_q = 1
        pos = pos + 1
    }
    else if (ch == "{") {
        j = pos + 1
        num = ""
        while (j <= n & substr(pat, j, 1) >= "0" & substr(pat, j, 1) <= "9") {
            num = num + substr(pat, j, 1)
            j = j + 1
        }
        if (num != "" & j <= n) {
            if (substr(pat, j, 1) == "}") {
                m = strtoreal(num)
                if (m == 0) is_opt = 1
                had_q = 1
                pos = j + 1
            }
            else if (substr(pat, j, 1) == ",") {
                j = j + 1
                while (j <= n & substr(pat, j, 1) >= "0" & substr(pat, j, 1) <= "9") {
                    j = j + 1
                }
                if (j <= n & substr(pat, j, 1) == "}") {
                    m = strtoreal(num)
                    if (m == 0) is_opt = 1
                    had_q = 1
                    pos = j + 1
                }
            }
        }
    }
    if (had_q & pos <= n) {
        ch = substr(pat, pos, 1)
        if (ch == "?" | ch == "+") pos = pos + 1
    }
    return(is_opt)
}

real scalar _codescan_regex_litdot_br(string scalar pat, real scalar pos,
                                      real scalar n, real scalar in_group)
{
    real scalar   req, atom_req, is_opt, neg, first, posix, esc
    real scalar   is_neg, is_flag_only, inner_req
    string scalar ch, c2, cls, nx, nx2

    req = 0
    while (pos <= n) {
        ch = substr(pat, pos, 1)
        if (ch == "|") break
        if (in_group & ch == ")") break
        atom_req = 0
        if (ch == "\") {
            pos = pos + 1
            if (pos <= n) {
                if (substr(pat, pos, 1) == ".") atom_req = 1
                pos = pos + 1
            }
        }
        else if (ch == "[") {
            pos = pos + 1
            neg = 0
            if (pos <= n & substr(pat, pos, 1) == "^") {
                neg = 1
                pos = pos + 1
            }
            cls   = ""
            first = 1
            posix = 0
            esc   = 0
            while (pos <= n) {
                c2 = substr(pat, pos, 1)
                if (esc) {
                    cls = cls + "\" + c2
                    esc = 0
                    first = 0
                    pos = pos + 1
                    continue
                }
                if (c2 == "\") {
                    esc = 1
                    first = 0
                    pos = pos + 1
                    continue
                }
                if (posix) {
                    if (c2 == ":" & pos < n & substr(pat, pos + 1, 1) == "]") {
                        cls = cls + ":]"
                        posix = 0
                        first = 0
                        pos = pos + 2
                        continue
                    }
                    cls = cls + c2
                    pos = pos + 1
                    continue
                }
                if (c2 == "[" & pos < n & substr(pat, pos + 1, 1) == ":") {
                    cls = cls + "[:"
                    posix = 1
                    first = 0
                    pos = pos + 2
                    continue
                }
                if (c2 == "]" & !first) {
                    pos = pos + 1
                    break
                }
                cls = cls + c2
                first = 0
                pos = pos + 1
            }
            if (!neg & (cls == "." | cls == "\.")) atom_req = 1
        }
        else if (ch == "(") {
            pos = pos + 1
            is_neg = 0
            is_flag_only = 0
            if (pos <= n & substr(pat, pos, 1) == "?") {
                pos = pos + 1
                if (pos <= n) {
                    nx = substr(pat, pos, 1)
                    if (nx == ":" | nx == ">" | nx == "=") {
                        pos = pos + 1
                    }
                    else if (nx == "!") {
                        is_neg = 1
                        pos = pos + 1
                    }
                    else if (nx == "<") {
                        pos = pos + 1
                        if (pos <= n) {
                            nx2 = substr(pat, pos, 1)
                            if (nx2 == "!") {
                                is_neg = 1
                                pos = pos + 1
                            }
                            else if (nx2 == "=") {
                                pos = pos + 1
                            }
                        }
                    }
                    else {
                        while (pos <= n & substr(pat, pos, 1) != ":" &
                               substr(pat, pos, 1) != ")") {
                            pos = pos + 1
                        }
                        if (pos <= n & substr(pat, pos, 1) == ":") {
                            pos = pos + 1
                        }
                        else {
                            is_flag_only = 1
                        }
                    }
                }
            }
            if (is_flag_only) {
                if (pos <= n & substr(pat, pos, 1) == ")") pos = pos + 1
                atom_req = 0
            }
            else {
                inner_req = _codescan_regex_litdot_alt(pat, pos, n, 1)
                if (pos <= n & substr(pat, pos, 1) == ")") pos = pos + 1
                atom_req = (is_neg ? 0 : inner_req)
            }
        }
        else {
            pos = pos + 1
        }
        is_opt = _codescan_regex_quant_opt(pat, pos, n)
        if (atom_req & !is_opt) req = 1
    }
    return(req)
}

real scalar _codescan_regex_litdot_alt(string scalar pat, real scalar pos,
                                       real scalar n, real scalar in_group)
{
    real scalar all_req, has_branch, br_req

    all_req    = 1
    has_branch = 0
    while (1) {
        has_branch = 1
        br_req = _codescan_regex_litdot_br(pat, pos, n, in_group)
        all_req = (all_req & br_req)
        if (pos <= n & substr(pat, pos, 1) == "|") {
            pos = pos + 1
        }
        else {
            break
        }
    }
    return(has_branch ? all_req : 0)
}

real scalar _codescan_regex_literal_dot(string scalar pat)
{
    real scalar pos, n

    n = strlen(pat)
    if (n == 0) return(0)
    pos = 1
    return(_codescan_regex_litdot_alt(pat, pos, n, 0))
}


void _codescan_validate_regex(string scalar pat, string scalar cname, string scalar ptype)
{
    real scalar i, n, depth_paren, in_br, br_start, posix, escaped
    string scalar ch
    real scalar j, sp, db, db_start, db_posix, esc
    real colvector cur_nonempty, has_alt
    string scalar c2
    real scalar k

    n = strlen(pat)
    depth_paren = 0
    in_br = 0
    br_start = 0
    posix = 0
    escaped = 0

    for (i = 1; i <= n; i++) {
        ch = substr(pat, i, 1)
        if (escaped) {
            escaped = 0
            if (in_br) br_start = 0
            continue
        }
        if (ch == "\") {
            escaped = 1
            if (in_br) br_start = 0
            continue
        }
        if (!in_br) {
            if (ch == "(") depth_paren = depth_paren + 1
            else if (ch == ")") {
                depth_paren = depth_paren - 1
                if (depth_paren < 0) {
                    errprintf("{err}" + ptype + " for %s: unmatched ')' in pattern: %s\n", cname, pat)
                    exit(198)
                }
            }
            else if (ch == "[") {
                in_br = 1
                br_start = 1
                posix = 0
            }
        }
        else {
            if (br_start == 1 & ch == "^") {
                br_start = 2
                continue
            }
            if (posix) {
                if (ch == ":" & i < n & substr(pat, i + 1, 1) == "]") {
                    i = i + 1
                    posix = 0
                    br_start = 0
                }
                continue
            }
            if (ch == "[" & i < n & substr(pat, i + 1, 1) == ":") {
                i = i + 1
                posix = 1
                br_start = 0
                continue
            }
            if (ch == "]" & br_start == 0) {
                in_br = 0
                continue
            }
            br_start = 0
        }
    }
    if (depth_paren != 0) {
        errprintf("{err}" + ptype + " for %s: unmatched '(' in pattern: %s\n", cname, pat)
        exit(198)
    }
    if (in_br != 0) {
        // An unclosed '[' silently matches nothing under the matching engine —
        // a false-zero cohort, not a cosmetic issue. Treat it as an error.
        errprintf("{err}" + ptype + " for %s: unclosed '[' in pattern: %s\n", cname, pat)
        exit(198)
    }

    // ── Empty-alternation-branch check (match-everything false-cohort guard) ──
    // An empty branch in an alternation — "E11|", "|E11", "E11||E12", "(E11|)" —
    // anchors as ^(...|...) with an empty operand. The empty branch matches the
    // start of EVERY code, so ustrregexm() returns 1 (valid, not -1) for every
    // value: a silent match-everything cohort for a pattern, or a match-
    // everything drop for an exclusion. The compile-probe below cannot catch it
    // (ICU accepts empty alternations), so detect it structurally here. Parens
    // are already known balanced at this point, so the frame stack (one slot per
    // open group plus the top level) cannot underflow. '|' inside '[...]' or an
    // escaped '\|' is a literal and is never treated as an alternation.
    cur_nonempty = J(n + 1, 1, 0)
    has_alt      = J(n + 1, 1, 0)
    sp = 1
    db = 0
    db_start = 0
    db_posix = 0
    esc = 0
    for (j = 1; j <= n; j++) {
        c2 = substr(pat, j, 1)
        if (esc) {
            esc = 0
            if (db) db_start = 0
            cur_nonempty[sp] = 1
            continue
        }
        if (c2 == "\") {
            esc = 1
            if (db) db_start = 0
            cur_nonempty[sp] = 1
            continue
        }
        if (db > 0) {
            cur_nonempty[sp] = 1
            if (db_start == 1 & c2 == "^") {
                db_start = 2
                continue
            }
            if (db_posix) {
                if (c2 == ":" & j < n & substr(pat, j + 1, 1) == "]") {
                    j = j + 1
                    db_posix = 0
                    db_start = 0
                }
                continue
            }
            if (c2 == "[" & j < n & substr(pat, j + 1, 1) == ":") {
                j = j + 1
                db_posix = 1
                db_start = 0
                continue
            }
            if (c2 == "]" & db_start == 0) {
                db = 0
                continue
            }
            db_start = 0
            continue
        }
        if (c2 == "[") {
            db = 1
            db_start = 1
            db_posix = 0
            cur_nonempty[sp] = 1
            continue
        }
        if (c2 == "(") {
            cur_nonempty[sp] = 1
            sp = sp + 1
            cur_nonempty[sp] = 0
            has_alt[sp] = 0
            continue
        }
        if (c2 == ")") {
            if (has_alt[sp] & !cur_nonempty[sp]) {
                errprintf("{err}" + ptype + " for %s: empty alternation branch (matches every code) in pattern: %s\n", cname, pat)
                exit(198)
            }
            if (sp > 1) sp = sp - 1
            continue
        }
        if (c2 == "|") {
            if (!cur_nonempty[sp]) {
                errprintf("{err}" + ptype + " for %s: empty alternation branch (matches every code) in pattern: %s\n", cname, pat)
                exit(198)
            }
            has_alt[sp] = 1
            cur_nonempty[sp] = 0
            continue
        }
        cur_nonempty[sp] = 1
    }
    if (has_alt[sp] & !cur_nonempty[sp]) {
        errprintf("{err}" + ptype + " for %s: empty alternation branch (matches every code) in pattern: %s\n", cname, pat)
        exit(198)
    }

    // Runtime compile-probe (catch-all). The structural checks above only
    // balance delimiters and reject empty alternations; malformed quantifiers
    // ({2,1}, leading *) and bad groups still slip through and make regexm()
    // silently return 0 (a false-zero cohort). ustrregexm() returns -1 (not a
    // Stata error) on a structurally invalid ICU pattern, so probe the
    // *anchored* form the scanner actually uses ("^(?:...)" — see
    // _codescan_mata_scan) and reject -1.
    if (ustrregexm("__codescan_probe__", "^(?:" + pat + ")") == -1) {
        errprintf("{err}" + ptype + " for %s: invalid regex pattern: %s\n", cname, pat)
        exit(198)
    }

    // ── Empty-match guard (match-everything false-cohort catch-all) ──────────
    // The structural checks above reject empty alternation branches, but many
    // other patterns can also match the empty string: "()", "(())", "A*", "A?",
    // "A{0}", nested empty groups. ICU compiles every one of them, so neither
    // the structural pass nor the compile probe rejects them. Anchored as
    // "^(?:pat)" — the form _codescan_mata_scan actually applies — an
    // empty-capable pattern matches the start of EVERY nonempty code: as an
    // inclusion it silently yields a cohort of everyone, as an exclusion it
    // silently removes every match. Both are analytic-validity failures that
    // return rc=0. Probe the anchored form against "" and reject a match.
    if (ustrregexm("", "^(?:" + pat + ")") == 1) {
        errprintf("{err}" + ptype + " for %s: pattern can match an empty string (matches every code): %s\n", cname, pat)
        // Mata string literals have no backslash escape for a double quote, so
        // this message is written without embedded quotes on purpose.
        errprintf("{err}  to match any non-empty code use the pattern . instead (not .* or empty groups)\n")
        exit(198)
    }

    // ── Zero-length-match guard (zero-width assertions) ──────────────────────
    // The probe above asks whether the pattern matches an EMPTY subject. A
    // zero-width assertion needing surrounding context answers no and is still
    // match-everything: "^(\b)" finds no boundary in "" (score 0, passes) but
    // matches a zero-length string at the start of every real code, so
    // define(x "\b") returned a 100% cohort at rc=0 in 3.0.0 — the exact defect
    // C2 exists to prevent, reached on an axis an empty subject cannot expose.
    //
    // A zero-length match is never meaningful here: this scanner matches codes,
    // so a hit that consumes no characters has identified nothing — the pattern
    // matched the position before the code, not the code itself. (matched_code()
    // would still record the whole cell, so the match is vacuous, not empty.)
    // Probe the anchored form against one code per leading
    // character and reject any zero-length hit. Per-leading-char (not one probe
    // string) is what catches an assertion keyed to a specific character, e.g.
    // "(?=E)".
    //
    // The probe alphabet spans printable ASCII (32-126) rather than just
    // [A-Za-z0-9._-]. 3.0.1 used the narrow alphabet and was breached the same
    // way 3.0.0 was: "(?=/)" is keyed to a character the alphabet omitted, so it
    // scored 0 on every probe and returned a 100% cohort at rc=0 on codes
    // beginning "/". Printable ASCII covers every character real code systems
    // use (ICD "." and "+", NDC "-", Read "%", padded codes with spaces).
    // char() builds each subject, so the double-quote probe costs nothing to
    // express — Mata string literals have no backslash escape for a quote.
    //
    // This remains a domain guard, not a proof: an assertion keyed to a
    // non-ASCII character (e.g. "(?=å)") on non-ASCII codes still slips,
    // which is why the help file claims rejection of patterns that can match
    // empty at the start of a code rather than completeness. Exact coverage
    // needs the data's own leading characters, which are not available at
    // option-validation time — and validating before any work is a C5 contract.
    // Legitimate patterns are untouched: "\bE11" consumes E11 on every probe it
    // matches, so it never trips this.
    for (k = 32; k <= 126; k++) {
        if (ustrregexm(char(k) + "00", "^(?:" + pat + ")") == 1) {
            if (ustrregexs(0) == "") {
                errprintf("{err}" + ptype + " for %s: pattern matches without consuming any characters (zero-width): %s\n", cname, pat)
                // No backslash in this literal on purpose: Mata printf-style
                // escapes make a literal backslash in a message a silent hazard.
                errprintf("{err}  a zero-width assertion (word boundary, lookahead) matches a position, not a code, so it identifies nothing\n")
                errprintf("{err}  write the required leading characters literally (E for codes starting E), or . to match any non-empty code\n")
                exit(198)
            }
        }
    }
}
end
