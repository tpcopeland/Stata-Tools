*! tabcell Version 1.2.6  2026/12/27
*! One formatter for publication cells: estimate (CI), p, n, n (%), e/n (%), median (IQR), rate (CI)
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: rclass

/*
SYNTAX
    tabcell est [coef] [, eform scale(#) format(%fmt) sep(str) level(#) missing(str)]
        sources (exactly one):
          coef             a coefficient of the active e(): _b[coef], _se[coef];
                           t interval when e(df_r) exists, else normal
          lincom           the last lincom: r(estimate), r(se), r(lb), r(ub)
          nlcom            the last nlcom: r(b), r(V) (coef names the column)
          matrix(M row)    a row of a matrix, e.g. matrix(r(table)' mpg); its
                           columns b, ll, ul, or cols(# # #)
          b() ll() ul()    explicit numbers; or b() se() for a normal interval
    tabcell p ,   p(#) [pdp(#) highpdp(#) pstyle(table|footnote|Pfootnote) missing(str)]
    tabcell n ,   n(#) [mincell(#) nformat() missing(str)]
    tabcell np ,  n(#) d(#) [ci(exact) level(#) sep(str) nocount mincell(#) nformat() pformat() missing(str)]
    tabcell enp , e(#) n(#) [mincell(#) nformat() pformat() missing(str)]
    tabcell iqr , median(#) q1(#) q3(#) [format() sep() missing(str)]
    tabcell rate, e(#) pt(#) per(#) [ci(exact|poisson) level(#) format() sep() mincell(#) missing(str)]

    digits(#) selects fixed decimals wherever format() applies (est, iqr, rate).

    generate(newvar) [if] [in]: the numeric options are expressions in the
    data and a string variable is filled in one vectorised pass. Data are
    never written unless generate() is given.

    local(name) / global(name) (scalar forms): also store the cell text in a
    local of the caller (c_local) or a global; on error the macro is cleared,
    so a captured failure never leaves a stale cell behind.

    ci(exact) (np): the exact binomial (Clopper-Pearson) interval for the
    percentage, n (pct; lo, hi), with lo = invibeta(n, d-n+1, a/2) and
    hi = invibetatail(n+1, d-n, a/2); lo = 0 when n = 0 and hi = 1 when n = d,
    as in [R] ci, Methods and formulas, and Thulin (2014, eq. 4).
    nocount (np): the percentage alone, pct, or pct (lo, hi) with ci(exact);
    a masked count prints the withheld-value text, never its percentage.

    rate: the incidence rate e/pt*per with ratetab's limits ([R] ci, Methods
    and formulas, Poisson mean; [ST] strate; rate-intervals.notes.md):
      ci(exact)   (default) invpoissontail(e, a/2)/pt*per (0 when e = 0),
                  invpoisson(e, a/2)/pt*per
      ci(poisson) rate*exp(-/+ z/sqrt(e)), the log-rate Wald limits of
                  strate; at e = 0 the exact limits (0, -ln(a/2)/pt*per)
    mincell(#) withholds a rate with 1 to #-1 events: the cell prints
    "–" (en dash), as ratetab and stratetab print a withheld rate.

A missing or non-finite value is refused (rc 459) unless missing("text")
is given; a failed fit can never print as ". (., .)".
*/

capture program drop tabcell
program define tabcell, rclass
    version 17.0
    * Preserve the caller's r() when the command refuses the request.
    tempname _caller_r
    _return hold `_caller_r'
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    tempname _cframe _M _sb _sll _sul _sse _sq _s1 _s2 _s3
    local _frame_made 0
    local _set_local ""
    local _set_global ""
    capture noisily {
        **# local()/global() names first, from a copy of the command line,
        * so a call that fails anywhere later (a bad form word, an unknown
        * option, a failed syntax) still clears the macros it named. A name
        * that fails these same rules is not recorded and clears nothing.
        local _cl0 : copy local 0
        _parse comma _cl_lhs _cl_rhs : _cl0
        local 0 : copy local _cl_rhs
        capture syntax [, LOCal(name) GLOBal(name) *]
        if !_rc {
            if "`local'" != "" & ustrlen("`local'") <= 31 local _set_local "`local'"
            if "`global'" != "" & substr("`global'", 1, 1) != "_" local _set_global "`global'"
        }
        local local ""
        local global ""
        local options ""
        local 0 : copy local _cl0
        * Auto-load shared helper programs (_tabcell_render uses _tabtools_fmt_pct).
        * The caller's r() (lincom, nlcom, matrix(r(...))) is the source read
        * below, and the readiness check and findfile both replace r(), so it is
        * held across the loader and restored before the source is captured.
        capture _tabtools_helpers_ready
        if !_rc capture mata: assert(findexternal("_tt_sep_parse()") != NULL)
        if !_rc capture mata: assert(_tt_bundle_build() == "1.2.6")
        if _rc {
            capture findfile _tabtools_common.ado
            if _rc == 0 {
                run "`r(fn)'"
                capture _tabtools_helpers_ready
                if !_rc capture mata: assert(_tt_bundle_build() == "1.2.6")
                if _rc {
                    display as error "_tabtools_common.ado failed to load fully; reinstall tabtools"
                    exit 111
                }
            }
            else {
                display as error "_tabtools_common.ado not found; reinstall tabtools"
                exit 111
            }
        }
        _return restore `_caller_r', hold
        gettoken form 0 : 0, parse(" ,")
        local form = lower(strtrim(`"`form'"'))
        if !inlist(`"`form'"', "est", "p", "n", "np", "enp", "iqr", "rate") {
            display as error `"tabcell: the first word must be est, p, n, np, enp, iqr, or rate"'
            exit 198
        }
        syntax [anything(name=coef)] [if] [in] [, ///
            Format(string) CFormat(string) SEP(string) Level(string) EFORM ///
            MISSing(string asis) GENerate(name) ///
            B(string asis) LL(string asis) UL(string asis) SE(string asis) ///
            LINcom NLcom MATrix(string) COLs(numlist min=3 max=3 integer >0) ///
            P(string asis) PDP(string) HIGHPDP(string) PSTYle(string) ///
            N(string asis) D(string asis) E(string asis) MEDian(string asis) ///
            Q1(string asis) Q3(string asis) ///
            MINcell(string) NFormat(string) PFormat(string) SCALE(string) ///
            LOCal(name) GLOBal(name) CI(string) PT(string asis) PER(string) NOCount ///
            DIGits(string)]
        * The numeric options are expressions, read asis: a plain string
        * option drops the quotes of a blank-delimited piece, so
        * n(colnumb(M, "ul")) reached the code as colnumb(M, ul ).
        * sep() is data (help tabtools##sep): read and written in Mata only,
        * never re-expanded; _sep_opt hands it to _tabcell_render unchanged
        mata: st_local("_sep_given", strofreal(st_local("sep") != ""))
        foreach _o in b ll ul se p n d e median q1 q3 pt {
            mata: st_local("`_o'", strtrim(st_local("`_o'")))
        }
        * level(), digits(), pdp(), highpdp() and mincell() are read as text,
        * so a given option is told from an absent one by its presence, never
        * by a magic default value: level(-1) and digits(-1) reach the range
        * checks, and pdp(3) on a form that takes no p-value is refused.
        foreach _o in level digits pdp highpdp mincell {
            local `_o' = strtrim(`"``_o''"')
            local _`_o'_given = (`"``_o''"' != "")
        }
        foreach _o in digits pdp highpdp mincell {
            if `_`_o'_given' {
                capture confirm integer number ``_o''
                if _rc {
                    display as error `"`_o'(): "``_o''" is not an integer"'
                    exit 198
                }
            }
        }
        if !`_pdp_given' local pdp 3
        if !`_highpdp_given' local highpdp 2
        if !`_mincell_given' local mincell 0

        **# local()/global(): validate the names before anything else, so the
        * cleanup zone clears only a macro the caller could have named.
        if "`local'" != "" {
            if ustrlen("`local'") > 31 {
                display as error "local(): `local' is longer than 31 characters"
                exit 198
            }
            local _set_local "`local'"
        }
        if "`global'" != "" {
            if substr("`global'", 1, 1) == "_" {
                display as error "global(): a global macro name may not begin with an underscore"
                exit 198
            }
            local _set_global "`global'"
        }

        **# Source capture first: r() and e() belong to the caller until the
        * first rclass call below.
        local _src ""
        local _nsrc = (`"`coef'"' != "" & "`nlcom'" == "") + ("`lincom'" != "") + ///
            ("`nlcom'" != "") + (`"`matrix'"' != "") + (`"`b'"' != "")
        if "`form'" == "est" & `_nsrc' != 1 {
            display as error "tabcell est: give exactly one source: a coefficient name, lincom, nlcom, matrix(), or b()"
            exit 198
        }
        if "`form'" != "est" & (`"`coef'"' != "" | "`lincom'`nlcom'" != "" | `"`matrix'"' != "") {
            display as error "tabcell `form': coefficient, lincom, nlcom and matrix() belong to tabcell est"
            exit 198
        }
        if !`_level_given' local level = c(level)
        else {
            capture confirm number `level'
            if _rc {
                display as error `"level(): "`level'" is not a number"'
                exit 198
            }
            if `level' < 10 | `level' > 99.99 {
                display as error "level() must be between 10 and 99.99"
                exit 198
            }
        }
        local _gen = ("`generate'" != "")
        if `_gen' & "`local'`global'" != "" {
            display as error "local() and global() store one cell; with generate() the cells are a variable"
            exit 198
        }
        local ci = strtrim(lower(`"`ci'"'))
        * rate: the exact Poisson limits unless ci(poisson) is asked for
        if "`form'" == "rate" & `"`ci'"' == "" local ci "exact"
        if `"`ci'"' != "" {
            if !inlist("`form'", "np", "rate") {
                display as error "ci() belongs to tabcell np and tabcell rate"
                exit 198
            }
            if "`form'" == "np" & `"`ci'"' != "exact" {
                display as error `"ci(): "`ci'" is not supported; the interval is ci(exact) (Clopper-Pearson)"'
                exit 198
            }
            if "`form'" == "rate" & !inlist(`"`ci'"', "exact", "poisson") {
                display as error `"ci(): "`ci'" is not supported; give ci(exact) or ci(poisson)"'
                exit 198
            }
            if !`_level_given' local level = c(level)
        }
        if `_gen' & "`form'" == "est" & `"`b'"' == "" {
            display as error "tabcell est, generate() takes its numbers from b() with ll()/ul() or se()"
            exit 198
        }

        if "`form'" == "est" & `"`b'"' == "" {
            if `"`ll'`ul'`se'"' != "" {
                display as error "ll(), ul() and se() go with b()"
                exit 198
            }
            if "`lincom'" != "" {
                local _src "lincom"
                capture confirm scalar r(estimate)
                local _rc1 = _rc
                capture confirm scalar r(se)
                if `_rc1' | _rc {
                    display as error "tabcell est, lincom: no lincom results in r(); run lincom immediately before tabcell"
                    exit 301
                }
                * r() left by an earlier tabcell (it now carries r(se) and
                * r(p)) is not lincom's: its estimate may be scaled or
                * exponentiated. lincom posts no r(form).
                if `"`r(form)'"' != "" {
                    display as error "tabcell est, lincom: r() holds tabcell's own results, not lincom's; run lincom immediately before tabcell"
                    exit 301
                }
                * keep every scalar lincom left (estimate, se, lb, ub, level,
                * df, t or z, p): tabcell is rclass and clears r() on return
                local _lc_names : r(scalars)
                foreach _nm of local _lc_names {
                    tempname _lc_`_nm'
                    scalar `_lc_`_nm'' = r(`_nm')
                }
                scalar `_sb' = r(estimate)
                scalar `_sse' = r(se)
                local _rlevel = r(level)
                local _rdf = r(df)
                if !(`_sse' > 0) | missing(`_sse') {
                    scalar `_sb' = .
                    scalar `_sse' = .
                    scalar `_sll' = .
                    scalar `_sul' = .
                }
                * lincom, eform (or, irr, hr, ...) stores exp(b), the delta-method
                * se exp(b)*se_b and exponentiated limits: the interval is then
                * geometric, not arithmetic, about the estimate
                local _lexp 0
                if !missing(`_sb') & !missing(r(lb)) & !missing(r(ub)) & `_sb' > 0 & r(ub) > r(lb) {
                    local _lspan = r(ub) - r(lb)
                    if abs((r(lb) + r(ub)) / 2 - `_sb') / `_lspan' > 1e-8 & ///
                        abs(sqrt(r(lb) * r(ub)) - `_sb') / `_lspan' < 1e-8 local _lexp 1
                }
                if `_lexp' & "`eform'" != "" {
                    display as error "tabcell est, lincom: the last lincom is already exponentiated (eform, or, irr, ...); drop eform"
                    exit 198
                }
                if !`_level_given' {
                    local level = cond(missing(`_rlevel'), c(level), `_rlevel')
                }
                if missing(`_sse') {
                    * omitted / base / constrained term: leave _sb/_sll/_sul missing
                }
                else if !missing(`_rlevel') & abs(`level' - `_rlevel') < 1e-8 & ///
                    !missing(r(lb)) & !missing(r(ub)) {
                    scalar `_sll' = r(lb)
                    scalar `_sul' = r(ub)
                }
                else {
                    if !missing(`_rdf') scalar `_sq' = invttail(`_rdf', (1 - `level' / 100) / 2)
                    else scalar `_sq' = invnormal(1 - (1 - `level' / 100) / 2)
                    if `_lexp' {
                        * back to the coefficient scale: b = ln(est), se_b = se/est
                        scalar `_sll' = exp(ln(`_sb') - `_sq' * `_sse' / `_sb')
                        scalar `_sul' = exp(ln(`_sb') + `_sq' * `_sse' / `_sb')
                    }
                    else {
                        scalar `_sll' = `_sb' - `_sq' * `_sse'
                        scalar `_sul' = `_sb' + `_sq' * `_sse'
                    }
                }
            }
            else if "`nlcom'" != "" {
                local _src "nlcom"
                capture confirm matrix r(b)
                local _rc1 = _rc
                capture confirm matrix r(V)
                if `_rc1' | _rc {
                    display as error "tabcell est, nlcom: no nlcom results in r(); run nlcom immediately before tabcell"
                    exit 301
                }
                matrix `_M' = r(b)
                local _rdf = cond(!missing(r(df_r)), r(df_r), r(df))
                local _j = 1
                if `"`coef'"' != "" {
                    local _j = colnumb(`_M', `"`coef'"')
                    if missing(`_j') {
                        display as error `"tabcell est, nlcom: "`coef'" is not an nlcom result"'
                        exit 111
                    }
                }
                scalar `_sb' = el(`_M', 1, `_j')
                matrix `_M' = r(V)
                scalar `_sse' = el(`_M', `_j', `_j')
                scalar `_sse' = cond(`_sse' > 0 & !missing(`_sse'), sqrt(`_sse'), .)
                if !`_level_given' local level = c(level)
                if !missing(`_rdf') scalar `_sq' = invttail(`_rdf', (1 - `level' / 100) / 2)
                else scalar `_sq' = invnormal(1 - (1 - `level' / 100) / 2)
                scalar `_sll' = `_sb' - `_sq' * `_sse'
                scalar `_sul' = `_sb' + `_sq' * `_sse'
            }
            else if `"`matrix'"' != "" {
                local _src "matrix"
                local _mspec = strtrim(`"`matrix'"')
                local _nw : word count `_mspec'
                if `_nw' < 2 {
                    display as error "matrix() takes a matrix and a row: matrix(name row)"
                    exit 198
                }
                local _row : word `_nw' of `_mspec'
                local _mexp = strtrim(substr(`"`_mspec'"', 1, strrpos(`"`_mspec'"', `"`_row'"') - 1))
                capture matrix `_M' = `_mexp'
                if _rc {
                    display as error `"matrix(): "`_mexp'" is not a matrix expression"'
                    exit 111
                }
                if regexm(`"`_row'"', "^[0-9]+$") local _i = real(`"`_row'"')
                else {
                    * rownumb() takes the first match, even across equations.
                    * Resolve the exact name or equation:name against the stripe.
                    * The appended 0 keeps selectindex() a column: for a single
                    * false value it returns 1 x 0, which invtokens() refuses.
                    if strpos(`"`_row'"', ":") {
                        mata: st_local("_i", invtokens(strofreal(selectindex( ///
                            ((st_matrixrowstripe("`_M'")[,1] :+ ":" :+ ///
                            st_matrixrowstripe("`_M'")[,2]) :== st_local("_row")) \ 0)')))
                    }
                    else {
                        mata: st_local("_i", invtokens(strofreal(selectindex( ///
                            (st_matrixrowstripe("`_M'")[,2] :== st_local("_row")) \ 0)')))
                    }
                    if `: word count `_i'' > 1 {
                        display as error `"matrix(): row "`_row'" is ambiguous; give equation:name or a row number"'
                        exit 111
                    }
                    if "`_i'" == "" local _i .
                }
                if missing(`_i') | `_i' < 1 | `_i' > rowsof(`_M') {
                    display as error `"matrix(): row "`_row'" not found"'
                    exit 111
                }
                if "`cols'" != "" {
                    local _cb : word 1 of `cols'
                    local _cl : word 2 of `cols'
                    local _cu : word 3 of `cols'
                }
                else {
                    foreach _stat in b ll ul {
                        mata: st_local("_pos", invtokens(strofreal(selectindex( ///
                            (st_matrixcolstripe("`_M'")[,2] :== st_local("_stat")) \ 0)')))
                        if `: word count `_pos'' != 1 {
                            display as error "matrix(): column `_stat' is missing or ambiguous; give cols(# # #)"
                            exit 111
                        }
                        local _c`=substr("`_stat'", 1, 1)' `_pos'
                    }
                }
                foreach _c in `_cb' `_cl' `_cu' {
                    if `_c' > colsof(`_M') {
                        display as error "cols(): column `_c' is beyond the matrix"
                        exit 198
                    }
                }
                scalar `_sb' = el(`_M', `_i', `_cb')
                scalar `_sll' = el(`_M', `_i', `_cl')
                scalar `_sul' = el(`_M', `_i', `_cu')
                if `_level_given' {
                    display as error "level() cannot be applied to matrix(): the limits are read as stored"
                    exit 198
                }
            }
            else {
                local _src "e()"
                if `"`e(cmd)'"' == "" {
                    display as error "tabcell est: no estimation results; fit a model or give lincom, nlcom, matrix() or b()"
                    exit 301
                }
                * Stata resolves unqualified names in the first equation.
                * Ask its coefficient parser about each equation so aliases
                * such as c.x and interaction notation get the same check.
                local coef = ustrregexra(`"`coef'"', "^_?:", "")
                if !strpos(`"`coef'"', ":") {
                    local _eqs : coleq e(b)
                    local _eqs : list uniq _eqs
                    if `: word count `_eqs'' > 1 {
                        local _match
                        foreach _eq of local _eqs {
                            capture scalar `_sb' = _b[`_eq':`coef']
                            if _rc continue
                            if `"`_match'"' != "" {
                                display as error `"tabcell est: coefficient "`coef'" is ambiguous; give equation:name"'
                                exit 111
                            }
                            local _match "`_eq'"
                        }
                        if `"`_match'"' != "" local coef "`_match':`coef'"
                    }
                }
                capture scalar `_sb' = _b[`coef']
                if _rc {
                    display as error `"tabcell est: coefficient "`coef'" not found in e(b)"'
                    exit 111
                }
                scalar `_sse' = _se[`coef']
                * An omitted or base term has se 0: not an estimate.
                if !(`_sse' > 0) | missing(`_sse') {
                    scalar `_sb' = .
                    scalar `_sse' = .
                }
                if !`_level_given' local level = c(level)
                if !missing(e(df_r)) scalar `_sq' = invttail(e(df_r), (1 - `level' / 100) / 2)
                else scalar `_sq' = invnormal(1 - (1 - `level' / 100) / 2)
                scalar `_sll' = `_sb' - `_sq' * `_sse'
                scalar `_sul' = `_sb' + `_sq' * `_sse'
            }
        }
        else if "`form'" == "est" {
            local _src "numbers"
            if `"`se'"' != "" & `"`ll'`ul'"' != "" {
                display as error "give ll() and ul(), or se(), not both"
                exit 198
            }
            if `"`se'"' == "" & (`"`ll'"' == "" | `"`ul'"' == "") {
                display as error "b() needs ll() and ul(), or se()"
                exit 198
            }
            if `"`se'"' != "" & !`_level_given' local level = c(level)
            if `_level_given' & `"`se'"' == "" {
                display as error "level() applies only to b() se(); ll() and ul() are printed as given"
                exit 198
            }
        }

        **# Option ownership per form
        if `"`format'"' != "" & `"`cformat'"' != "" {
            display as error "format() and cformat() are synonyms; give one"
            exit 198
        }
        if `"`cformat'"' != "" local format `"`cformat'"'
        * Use the renderer’s fixed width so 9 and 10 decimals validate too.
        if `_digits_given' {
            if `"`format'"' != "" {
                display as error "digits() and format() may not be combined"
                exit 198
            }
            if `digits' < 0 | `digits' > 10 {
                display as error "digits() must be between 0 and 10"
                exit 198
            }
            if !inlist("`form'", "est", "iqr", "rate") {
                display as error "tabcell `form' does not take: digits()"
                exit 198
            }
            local format "%26.`digits'f"
        }
        local _not_est ""
        if "`form'" != "est" {
            if "`eform'" != "" local _not_est "`_not_est' eform"
            if `_level_given' & `"`ci'"' == "" local _not_est "`_not_est' level()"
            if `"`b'`ll'`ul'`se'"' != "" local _not_est "`_not_est' b()/ll()/ul()/se()"
        }
        if !inlist("`form'", "est", "iqr", "rate") {
            if `"`format'"' != "" local _not_est "`_not_est' format()"
            if `_sep_given' & `"`ci'"' == "" local _not_est "`_not_est' sep()"
        }
        * cols() picks the columns of matrix(): refused with any other source
        if `"`cols'"' != "" & "`_src'" != "matrix" {
            if "`form'" == "est" {
                display as error "cols() goes with matrix(): it numbers the matrix columns of the estimate and limits"
                exit 198
            }
            local _not_est "`_not_est' cols()"
        }
        if "`form'" != "p" & (`_pdp_given' | `_highpdp_given' | `"`p'`pstyle'"' != "") local _not_est "`_not_est' p()/pdp()/highpdp()/pstyle()"
        if !inlist("`form'", "n", "np", "enp", "rate") & `_mincell_given' local _not_est "`_not_est' mincell()"
        if !inlist("`form'", "n", "np", "enp") & `"`nformat'"' != "" local _not_est "`_not_est' nformat()"
        if !inlist("`form'", "np", "enp") & `"`pformat'"' != "" local _not_est "`_not_est' pformat()"
        if !inlist("`form'", "n", "np", "enp") & `"`n'"' != "" local _not_est "`_not_est' n()"
        if "`form'" != "est" & `"`scale'"' != "" local _not_est "`_not_est' scale()"
        if "`form'" != "np" & `"`d'"' != "" local _not_est "`_not_est' d()"
        if !inlist("`form'", "enp", "rate") & `"`e'"' != "" local _not_est "`_not_est' e()"
        if "`form'" != "rate" & `"`pt'`per'"' != "" local _not_est "`_not_est' pt()/per()"
        if "`form'" != "np" & "`nocount'" != "" local _not_est "`_not_est' nocount"
        if "`form'" != "iqr" & `"`median'`q1'`q3'"' != "" local _not_est "`_not_est' median()/q1()/q3()"
        if `"`_not_est'"' != "" {
            display as error "tabcell `form' does not take:`_not_est'"
            exit 198
        }
        if `mincell' < 0 {
            display as error "mincell() must be a nonnegative integer"
            exit 198
        }
        if "`form'" == "p" & `"`p'"' == "" {
            display as error "tabcell p requires p()"
            exit 198
        }
        * pstyle(footnote): p = 0.012, p < 0.001, p > 0.99 (prose);
        * pstyle(Pfootnote): the same with a capital P (P = 0.012); the
        * default, table, is the bare regtab text
        local pstyle = strtrim(lower(`"`pstyle'"'))
        if !inlist(`"`pstyle'"', "", "table", "footnote", "pfootnote") {
            display as error "pstyle() must be table, footnote, or Pfootnote"
            exit 198
        }
        if "`pstyle'" == "" local pstyle "table"
        if "`form'" == "n" & `"`n'"' == "" {
            display as error "tabcell n requires n()"
            exit 198
        }
        * scale(#): multiplies the estimate and both limits (after eform),
        * e.g. scale(1000) for a rate per 1,000; tabcell est only
        local _scale 1
        if `"`scale'"' != "" {
            capture confirm number `scale'
            if _rc {
                display as error `"scale(): "`scale'" is not a number"'
                exit 198
            }
            if !(`scale' > 0) | missing(`scale') {
                display as error "scale() must be a positive number"
                exit 198
            }
            local _scale = `scale'
        }
        if "`form'" == "np" & (`"`n'"' == "" | `"`d'"' == "") {
            display as error "tabcell np requires n() and d()"
            exit 198
        }
        if "`form'" == "enp" & (`"`e'"' == "" | `"`n'"' == "") {
            display as error "tabcell enp requires e() and n()"
            exit 198
        }
        if "`form'" == "iqr" & (`"`median'"' == "" | `"`q1'"' == "" | `"`q3'"' == "") {
            display as error "tabcell iqr requires median(), q1() and q3()"
            exit 198
        }
        * rate: per() is a positive number, never an expression in the data;
        * required, so a rate never prints without the unit it is per
        local _per 1
        if "`form'" == "rate" {
            if `"`e'"' == "" | `"`pt'"' == "" | `"`per'"' == "" {
                display as error "tabcell rate requires e(), pt() and per()"
                exit 198
            }
            capture confirm number `per'
            if _rc {
                display as error `"per(): "`per'" is not a number"'
                exit 198
            }
            if !(`per' > 0) | missing(`per') {
                display as error "per() must be a positive number"
                exit 198
            }
            * the number as typed, never re-rounded through a local
            local _per : copy local per
        }
        if !`_gen' & `"`if'`in'"' != "" {
            display as error "if and in require generate()"
            exit 198
        }

        **# Formats
        * rate: one decimal by default, as ratetab prints its rates
        if `"`format'"' == "" local format = cond("`form'" == "rate", "%9.1f", "%9.2f")
        if `"`nformat'"' == "" local nformat "%12.0fc"
        if `"`pformat'"' == "" local pformat "%4.1f"
        foreach _f in format nformat pformat {
            local _fv `"``_f''"'
            capture confirm numeric format `_fv'
            if _rc | regexm(`"`_fv'"', "^%-?t") {
                display as error `"`_f'(): "`_fv'" is not a numeric display format"'
                exit 198
            }
        }
        mata: st_local("sep", st_local("sep") == "" ? ", " : st_local("sep"))
        mata: st_local("_sep_opt", "sep(" + (strpos(st_local("sep"), char(34)) ? char(96) + char(34) + st_local("sep") + char(34) + char(39) : char(34) + st_local("sep") + char(34)) + ")")
        * A decimal-comma format (%9,2f) for the limits with a comma in sep():
        * printed as before, with a warning (regtab and effecttab refuse it)
        local _lim_opt = cond("`form'" == "np", "pformat", "format")
        local _lim_fmt `"``_lim_opt''"'
        mata: st_local("_sep_comma", strofreal(strpos(st_local("sep"), ",") > 0))
        if `_sep_comma' & (inlist("`form'", "est", "iqr", "rate") | ("`form'" == "np" & "`ci'" != "")) {
            if ustrregexm(`"`_lim_fmt'"', "^%-?0?[0-9]*,") {
                display as text "(tabcell: `_lim_opt'(`_lim_fmt') writes a decimal comma and the interval separator holds a comma: the two limits are hard to tell apart (help tabtools##sep))"
            }
        }

        **# missing(): present (even as "") or absent
        local _hasmiss = (`"`macval(missing)'"' != "")
        if `_hasmiss' {
            * one layer of simple or compound quotes is removed; unquoted
            * text is taken whole
            * The text is data: copied, never re-expanded. A one-line
            * "if ... local missing `"`macval(_m1)'"'" re-expanded it, so a
            * $name in missing() printed the global's value.
            gettoken _m1 _m2 : missing, qed(_mq)
            if `_mq' & strtrim(`"`macval(_m2)'"') == "" {
                local missing : copy local _m1
            }
            else {
                mata: st_local("missing", strtrim(st_local("missing")))
            }
        }

        **# The numbers, as named expressions
        if "`form'" == "est" local _exps `"`b' \ `ll' \ `ul'"'
        if "`form'" == "p" local _exps `"`p'"'
        if "`form'" == "n" local _exps `"`n'"'
        if "`form'" == "np" local _exps `"`n' \ `d'"'
        if "`form'" == "enp" local _exps `"`e' \ `n'"'
        if "`form'" == "iqr" local _exps `"`median' \ `q1' \ `q3'"'
        if "`form'" == "rate" local _exps `"`e' \ `pt'"'
        local _names "v1 v2 v3"

        if `_gen' {
            confirm new variable `generate'
            marksample touse, novarlist
            quietly count if `touse'
            if r(N) == 0 {
                display as error "tabcell, generate(): no observations"
                exit 2000
            }
            local _vlist ""
            if "`form'" == "est" & `"`se'"' != "" {
                tempvar v1 v2 v3 vse
                quietly gen double `v1' = (`b') if `touse'
                quietly gen double `vse' = (`se') if `touse'
                quietly replace `vse' = . if !(`vse' > 0)
                scalar `_sq' = invnormal(1 - (1 - `level' / 100) / 2)
                quietly gen double `v2' = `v1' - `_sq' * `vse' if `touse'
                quietly gen double `v3' = `v1' + `_sq' * `vse' if `touse'
                local _vlist "`v1' `v2' `v3'"
            }
            else {
                local _k = 0
                local _rest `"`_exps'"'
                while `"`_rest'"' != "" {
                    gettoken _x _rest : _rest, parse("\") quotes
                    if `"`_x'"' == "\" continue
                    local ++_k
                    tempvar v`_k'
                    capture quietly gen double `v`_k'' = (`_x') if `touse'
                    if _rc {
                        display as error `"tabcell: "`_x'" is not a numeric expression in the data"'
                        exit 198
                    }
                    local _vlist "`_vlist' `v`_k''"
                }
            }
            if "`eform'" != "" {
                foreach _v of local _vlist {
                    quietly replace `_v' = exp(`_v') if `touse'
                }
            }
            if `"`scale'"' != "" {
                foreach _v of local _vlist {
                    quietly replace `_v' = `_v' * `_scale' if `touse'
                }
            }
            tempvar _out
            _tabcell_render `form' `_vlist', touse(`touse') generate(`_out') ///
                fmt(`format') `macval(_sep_opt)' missing(`"`macval(missing)'"') ///
                hasmissing(`_hasmiss') pdp(`pdp') highpdp(`highpdp') pstyle(`pstyle') ///
                nformat(`nformat') pformat(`pformat') mincell(`mincell') ///
                ci(`ci') level(`level') per(`_per') `nocount'
            local _N = r(N)
            local _N_missing = r(N_missing)
            rename `_out' `generate'  // stata-dev-ignore: unchecked-commit — tabcell refuses an empty sample (exit 2000) at its marksample count, and _tabcell_render refuses non-estimable cells (exit 459) unless missing() is given
            quietly compress `generate'
            return local varname "`generate'"
            return scalar N = `_N'
            return scalar N_missing = `_N_missing'
            return local form "`form'"
        }
        else {
            **# Scalar path: post the numbers to a one-row frame and render there
            if "`form'" == "est" & "`_src'" == "numbers" {
                foreach _o in b ll ul se {
                    if `"``_o''"' == "" continue
                    _tabcell_barevar _bv : ``_o''
                    if "`_bv'" != "" {
                        display as error `"`_o'() names a variable (`_bv'), which would be read at its first observation; use generate() to format a variable"'
                        exit 198
                    }
                    capture scalar `_s1' = (``_o'')
                    if _rc {
                        display as error `"`_o'(): "``_o''" is not a number"'
                        exit 198
                    }
                }
                scalar `_sb' = (`b')
                if `"`se'"' != "" {
                    scalar `_sse' = (`se')
                    if !(`_sse' > 0) scalar `_sse' = .
                    scalar `_sq' = invnormal(1 - (1 - `level' / 100) / 2)
                    scalar `_sll' = `_sb' - `_sq' * `_sse'
                    scalar `_sul' = `_sb' + `_sq' * `_sse'
                }
                else {
                    scalar `_sll' = (`ll')
                    scalar `_sul' = (`ul')
                }
            }
            if "`form'" == "est" {
                scalar `_s1' = `_sb'
                scalar `_s2' = `_sll'
                scalar `_s3' = `_sul'
                local _k = 3
            }
            else {
                local _k = 0
                local _rest `"`_exps'"'
                while `"`_rest'"' != "" {
                    gettoken _x _rest : _rest, parse("\") quotes
                    if `"`_x'"' == "\" continue
                    local ++_k
                    _tabcell_barevar _bv : `_x'
                    if "`_bv'" != "" {
                        display as error `"tabcell: "`_x'" names a variable (`_bv'), which would be read at its first observation; use generate() to format a variable"'
                        exit 198
                    }
                    capture scalar `_s`_k'' = (`_x')
                    if _rc {
                        display as error `"tabcell: "`_x'" is not a number"'
                        exit 198
                    }
                }
            }
            if "`eform'" != "" {
                forvalues _j = 1/`_k' {
                    scalar `_s`_j'' = exp(`_s`_j'')
                }
            }
            if `"`scale'"' != "" {
                forvalues _j = 1/`_k' {
                    scalar `_s`_j'' = `_s`_j'' * `_scale'
                }
            }
            frame create `_cframe'
            local _frame_made 1
            frame `_cframe' {
                quietly set obs 1
                local _vlist ""
                forvalues _j = 1/`_k' {
                    quietly gen double v`_j' = `_s`_j''
                    local _vlist "`_vlist' v`_j'"
                }
                quietly gen byte touse = 1
                _tabcell_render `form' `_vlist', touse(touse) generate(cell) ///
                    fmt(`format') `macval(_sep_opt)' missing(`"`macval(missing)'"') ///
                    hasmissing(`_hasmiss') pdp(`pdp') highpdp(`highpdp') pstyle(`pstyle') ///
                    nformat(`nformat') pformat(`pformat') mincell(`mincell') ///
                    ci(`ci') level(`level') per(`_per') `nocount' ///
                    cilimits(`=cond("`ci'" != "", "cilb ciub ciest", "")')
                local _isbad = r(N_missing)
                mata: st_local("_cell", st_sdata(1, "cell"))
                if "`ci'" != "" {
                    scalar `_s1' = cilb[1]
                    scalar `_s2' = ciub[1]
                    scalar `_s3' = ciest[1]
                }
            }
            display as result `"`macval(_cell)'"'
            return local cell `"`macval(_cell)'"'
            return local form "`form'"
            return scalar missing = `_isbad'
            if "`ci'" != "" & "`form'" == "np" {
                * the percentage and limits as printed (missing when the
                * cell prints none: a 0 denominator, a masked or missing cell)
                return scalar pct = `_s3'
                return scalar lb = `_s1'
                return scalar ub = `_s2'
                return scalar level = `level'
                return local citype "exact"
            }
            if "`form'" == "rate" {
                * the rate and limits per per() as printed (missing when the
                * cell prints none: masked, missing, or no person-time)
                return scalar rate = `_s3'
                return scalar lb = `_s1'
                return scalar ub = `_s2'
                return scalar level = `level'
                return scalar per = `_per'
                return local citype "`ci'"
            }
            * copied, never re-expanded (a one-line if re-expands its command)
            if "`local'" != "" {
                c_local `local' : copy local _cell
            }
            if "`global'" != "" {
                global `global' : copy local _cell
            }
            if "`form'" == "est" {
                return local source "`_src'"
                * A missing cell has no displayed estimate or limits. Keep
                * lincom's original results separately below.
                return scalar estimate = cond(`_isbad', ., `_s1')
                return scalar lb = cond(`_isbad', ., `_s2')
                return scalar ub = cond(`_isbad', ., `_s3')
                if "`_src'" != "matrix" & !("`_src'" == "numbers" & `"`se'"' == "") {
                    return scalar level = `level'
                }
                if `"`scale'"' != "" return scalar scale = `_scale'
                if "`_src'" == "lincom" {
                    * lincom's own results, kept: names tabcell does not use
                    * (p, se, df, t or z) as lincom stored them; estimate, lb,
                    * ub and level, which tabcell reports as printed, under
                    * lincom_*
                    foreach _nm of local _lc_names {
                        if inlist("`_nm'", "estimate", "lb", "ub", "level", "missing", "scale") {
                            return scalar lincom_`_nm' = `_lc_`_nm''
                        }
                        else return scalar `_nm' = `_lc_`_nm''
                    }
                }
            }
        }
    }
    local rc = _rc
    if `_frame_made' capture frame drop `_cframe'
    * a failed call clears the requested macro: never a stale cell
    if `rc' & "`_set_local'" != "" c_local `_set_local'
    if `rc' & "`_set_global'" != "" global `_set_global'
    set varabbrev `_orig_varabbrev'
    if `rc' {
        _return restore `_caller_r'
        return add
    }
    if `rc' exit `rc'
end

* _tabcell_barevar lmacname : exp
* Puts in the caller's local lmacname the first variable that exp reads at
* an implied observation (a bare name: x, x+1, ln(x)), or "" if none. A
* scalar expression reads such a variable at observation 1 without error, so
* the scalar forms refuse it. Not data references, and so skipped: string
* literals, explicit references (x[2], _b[x], [eq]_b[x]), names in r(), e(),
* s(), c(), scalar() and the matrix functions, names called as functions,
* and numbers. Sets no r(), e() or s(): the caller's r() may still be read.
capture program drop _tabcell_barevar
program define _tabcell_barevar, nclass
    version 17.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    capture noisily {
        gettoken _lm 0 : 0
        gettoken _colon 0 : 0, parse(":")
        c_local `_lm' ""
        local _s : copy local 0
        * string literals
        mata: st_local("_s", ustrregexra(st_local("_s"), char(34) + "[^" + char(34) + "]*" + char(34), " 0 "))
        * Coefficient brackets contain names. Ordinary data and matrix
        * subscripts contain expressions, so keep their contents for the scan.
        mata: st_local("_s", ustrregexra(st_local("_s"), "(?:\[[^\[\]]*\]\s*)?\b_(?:b|se)\s*\[[^\[\]]*\]", " 0 "))
        * A matrix name is safe, but el() indices can read data.
        mata: st_local("_s", ustrregexra(st_local("_s"), "\b(?:el|rownumb|colnumb)\s*\(\s*\w+\s*,", " ( "))
        * numbers, then the system and extended missing values
        mata: st_local("_s", ustrregexra(st_local("_s"), "(?<!\w)[0-9]*\.?[0-9]+(?:[eE][+-]?[0-9]+)?", " "))
        mata: st_local("_s", ustrregexra(st_local("_s"), "(?<!\w)\.[a-z]?(?!\w)", " "))
        * Stored results and named scalar or matrix arguments
        local _prev ""
        local _guard 0
        while `"`macval(_s)'"' != `"`macval(_prev)'"' & `_guard' < 500 {
            local _prev : copy local _s
            mata: st_local("_s", ustrregexra(st_local("_s"), "\b(?:r|e|s|c|scalar|rowsof|colsof|matrix|issymmetric|diag0cnt|trace|det|matmissing|mreldif)\s*\([^()]*\)", " 0 "))
            local ++_guard
        }
        * Strip function and subscripted names, including Unicode identifiers.
        mata: st_local("_s", ustrregexra(st_local("_s"), "\w+\s*[(\[]", " "))
        mata: st_local("_s", ustrregexra(st_local("_s"), "\W+", " "))
        foreach _w of local _s {
            if "`_w'" == "_n" {
                c_local `_lm' "_n"
                continue, break
            }
            capture confirm variable `_w', exact
            if !_rc {
                c_local `_lm' "`_w'"
                continue, break
            }
        }
    }
    local rc = _rc
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
end

* Folded from _tabcell_render.ado (formerly a separately autoloaded helper; see tabtools 1.2.1 changelog)
* _tabcell_render Version 1.2.0  2026/11/19
* Vectorised cell renderer behind tabcell (scalar and generate() forms)
* Author: Timothy P Copeland, Karolinska Institutet
* Program class: rclass

/*
One code path renders every tabcell cell. tabcell's scalar forms post their
numbers into a one-row frame and call this program there, so r(cell) and a
generate() column can never disagree about formatting, masking or refusal.

    _tabcell_render <form> <var1> [<var2> <var3>] , touse(var) generate(newvar)
        [fmt(%fmt) sep(str) missing(str) hasmissing(0|1) pdp(#) highpdp(#)
         nformat(%fmt) pformat(%fmt) mincell(#) ci(exact|poisson) level(#)
         per(#) nocount cilimits(lbvar ubvar estvar)]

  fmt() and nformat() of fixed type (f, fc) narrower than 26 are widened
  to 26 before use, so no number that string() can write in full prints
  in e-notation or without its thousands separators.

  form est : var1 = estimate, var2 = lower, var3 = upper (already on the
             reported scale)
  form p   : var1 = p-value
  form n   : var1 = count
  form np  : var1 = count, var2 = denominator; with ci(exact) the cell is
             n (pct; lo<sep>hi), the exact binomial (Clopper-Pearson)
             interval for the percentage at level(#), and cilimits() names
             three new double variables that receive the printed lower
             limit, upper limit and percentage (missing where the cell
             prints none). nocount drops the count: pct, or pct (lo<sep>hi)
             with ci(exact); a zero denominator is then non-computable, and
             a masked count prints the en dash, never its percentage
  form enp : var1 = events, var2 = total
  form iqr : var1 = median, var2 = Q1, var3 = Q3
  form rate: var1 = events, var2 = person-time; rate (lo<sep>hi) per
             per(#) with ci(exact) (exact Poisson) or ci(poisson) (log-rate
             Wald, strate), the exact limits at zero events; cilimits()
             receives lb, ub and the rate. No person-time with no events is
             non-computable; events without person-time are an error. A
             rate with 1 to mincell-1 events prints the en dash.

Returns r(N) rendered rows, r(N_missing) rows given the missing() text.
*/

capture program drop _tabcell_render
program define _tabcell_render, rclass
    version 17.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    capture noisily {
        gettoken form 0 : 0
        syntax varlist(numeric min=1 max=3), TOUSE(varname) GENerate(name) ///
            [FMT(string) SEP(string) MISSING(string) HASMISSING(integer 0) ///
            PDP(integer 3) HIGHPDP(integer 2) PSTYLE(string) NFORMAT(string) PFORMAT(string) ///
            MINCELL(integer 0) CI(string) LEVEL(real 95) CILIMITS(string) ///
            PER(real 1) NOCOUNT]
        * A fixed format (f, fc) narrower than 26 is widened to 26, the most
        * string() writes: the cells are trimmed, so the width only decides
        * whether a long number overflows into e-notation (%9.2f printed
        * 1234567.25 as 1.23e+06) or loses its thousands separators (%12.0fc
        * printed 1234567890 bare). Zero-padded formats (%09.2f) keep their
        * width; g and e formats are left alone, their width sets the digits.
        foreach _f in fmt nformat {
            if ustrregexm(`"``_f''"', "^%(-?)([1-9][0-9]*)([.,][0-9]+fc?)$") {
                if real(ustrregexs(2)) < 26 local `_f' = "%" + ustrregexs(1) + "26" + ustrregexs(3)
            }
        }
        * _ci: the exact binomial interval of form np
        local _ci = ("`ci'" == "exact" & "`form'" == "np")
        if "`form'" == "rate" & !inlist("`ci'", "exact", "poisson") {
            display as error "_tabcell_render: form rate needs ci(exact) or ci(poisson)"
            exit 198
        }
        if "`ci'" != "" & !inlist("`form'", "np", "rate") {
            display as error "_tabcell_render: ci() belongs to forms np and rate"
            exit 198
        }
        if "`form'" == "np" & !inlist("`ci'", "", "exact") {
            display as error "_tabcell_render: ci(`ci') is not supported for form np"
            exit 198
        }
        if "`nocount'" != "" & "`form'" != "np" {
            display as error "_tabcell_render: nocount belongs to form np"
            exit 198
        }
        if !(`per' > 0) | missing(`per') {
            display as error "_tabcell_render: per() must be positive"
            exit 198
        }
        * the text of a withheld value that is not a count (a rate, a share):
        * the en dash ratetab and stratetab print for a withheld rate
        local _dash = uchar(8211)
        if `"`cilimits'"' != "" & (!(`_ci' | "`form'" == "rate") | `: word count `cilimits'' != 3) {
            display as error "_tabcell_render: cilimits() takes three new names and needs ci()"
            exit 198
        }
        local v1 : word 1 of `varlist'
        local v2 : word 2 of `varlist'
        local v3 : word 3 of `varlist'
        tempvar bad
        quietly {
            if "`form'" == "est" | "`form'" == "iqr" {
                gen byte `bad' = missing(`v1') | missing(`v2') | missing(`v3') if `touse'
            }
            else if "`form'" == "p" | "`form'" == "n" {
                gen byte `bad' = missing(`v1') if `touse'
            }
            else {
                gen byte `bad' = missing(`v1') | missing(`v2') if `touse'
            }
            * nothing to compute: a share of a zero denominator (nocount), a
            * rate with neither events nor person-time. A count over a zero
            * total stays an error below.
            local n_zero 0
            if "`nocount'" != "" | "`form'" == "rate" {
                count if `touse' & `bad' == 0 & `v1' == 0 & `v2' == 0
                local n_zero = r(N)
                replace `bad' = 1 if `touse' & `v1' == 0 & `v2' == 0
            }
            count if `bad' == 1 & `touse'
            local n_bad = r(N)
        }
        if `n_bad' & !`hasmissing' {
            if `n_zero' {
                local _what = cond("`form'" == "rate", "no events and no person-time", "a zero denominator")
                noisily display as error "tabcell: `n_zero' cell(s) have `_what': nothing to compute"
            }
            if `n_bad' > `n_zero' noisily display as error "tabcell: `=`n_bad' - `n_zero'' cell(s) have a missing or non-finite value"
            noisily display as error "a failed or non-estimable result is never printed as a number; specify missing(" ///
                `"""' "text" `"""' ") to print text instead"
            exit 459
        }
        * Content checks on the finite rows: a reversed interval, a p-value
        * outside [0, 1], a negative count or more events than the total.
        quietly {
            if "`form'" == "est" | "`form'" == "iqr" {
                count if `touse' & !`bad' & `v2' > `v3'
                if r(N) {
                    noisily display as error "tabcell: the lower limit exceeds the upper limit in `r(N)' cell(s)"
                    exit 198
                }
            }
            if "`form'" == "iqr" {
                count if `touse' & !`bad' & (`v1' < `v2' | `v1' > `v3')
                if r(N) {
                    noisily display as error "tabcell iqr: the median lies outside (Q1, Q3) in `r(N)' cell(s)"
                    exit 198
                }
            }
            if "`form'" == "p" {
                count if `touse' & !`bad' & (`v1' < 0 | `v1' > 1)
                if r(N) {
                    noisily display as error "tabcell p: `r(N)' p-value(s) lie outside [0, 1]"
                    exit 198
                }
            }
            if "`form'" == "n" {
                count if `touse' & !`bad' & `v1' < 0
                if r(N) {
                    noisily display as error "tabcell n: counts must be nonnegative"
                    exit 198
                }
            }
            if "`form'" == "np" | "`form'" == "enp" {
                count if `touse' & !`bad' & (`v1' < 0 | `v2' < 0)
                if r(N) {
                    noisily display as error "tabcell `form': counts must be nonnegative"
                    exit 198
                }
                count if `touse' & !`bad' & `v1' > `v2'
                if r(N) {
                    noisily display as error "tabcell `form': the count exceeds its total in `r(N)' cell(s)"
                    exit 198
                }
            }
            if "`form'" == "rate" {
                count if `touse' & !`bad' & (`v1' < 0 | `v2' < 0)
                if r(N) {
                    noisily display as error "tabcell rate: events and person-time must be nonnegative"
                    exit 198
                }
                count if `touse' & !`bad' & `v1' > 0 & `v2' == 0
                if r(N) {
                    noisily display as error "tabcell rate: `r(N)' cell(s) have events without person-time"
                    exit 198
                }
                if "`ci'" == "exact" {
                    count if `touse' & !`bad' & `v1' != floor(`v1')
                    if r(N) {
                        noisily display as error "tabcell rate, ci(exact): the exact Poisson interval needs whole-number events; `r(N)' cell(s) are not integers"
                        exit 459
                    }
                }
            }
            if `_ci' {
                * the binomial interval is defined for whole counts only
                count if `touse' & !`bad' & (`v1' != floor(`v1') | `v2' != floor(`v2'))
                if r(N) {
                    noisily display as error "tabcell np, ci(exact): the exact binomial interval needs whole-number counts; `r(N)' cell(s) are not integers"
                    exit 459
                }
            }
        }

        quietly gen strL `generate' = ""
        * sep() enters the cells only as the value of this variable, stored
        * from Mata: never part of a command line or an expression, so it is
        * printed byte for byte (help tabtools##sep)
        tempvar _sepv
        quietly gen strL `_sepv' = ""
        mata: st_sstore(., st_local("_sepv"), J(st_nobs(), 1, st_local("sep") == "" ? ", " : st_local("sep")))
        quietly {
            if inlist("`form'", "np", "enp") {
                * The percentage of forms np and enp follows the package rule
                * in _tabtools_fmt_pct: a share that is neither none nor all
                * never prints as 0 or 100. _pdc holds the decimals wherever
                * the rule escalated, so interval limits print to match.
                tempvar _pv _ptx _pdc
                gen double `_pv' = 100 * `v1' / `v2' if `touse' & !`bad' & `v2' > 0
                _tabtools_fmt_pct `_pv' if `touse' & !`bad' & `v2' > 0, ///
                    format(`pformat') generate(`_ptx') decimals(`_pdc')
                replace `_ptx' = strtrim(`_ptx')
            }
            if "`form'" == "est" | "`form'" == "iqr" {
                replace `generate' = strtrim(ustrregexra(string(`v1', "`fmt'"), "-(?=[0.,]+\z)", "")) + " (" + ///
                    strtrim(ustrregexra(string(`v2', "`fmt'"), "-(?=[0.,]+\z)", "")) + `_sepv' + ///
                    strtrim(ustrregexra(string(`v3', "`fmt'"), "-(?=[0.,]+\z)", "")) + ")" if `touse' & !`bad'
            }
            else if "`form'" == "p" {
                tempvar ptxt
                _tabtools_fmt_p `v1' if `touse' & !`bad', generate(`ptxt') ///
                    pdp(`pdp') highpdp(`highpdp')
                replace `generate' = `ptxt' if `touse' & !`bad'
                if inlist("`pstyle'", "footnote", "pfootnote") {
                    * prose form: "p = 0.012", "p < 0.001", "p > 0.99";
                    * pfootnote writes the letter as a capital: "P = 0.012"
                    local _pl = cond("`pstyle'" == "pfootnote", "P", "p")
                    * stata-dev-ignore: unchecked-commit — generate() is the caller's tempvar; empty samples and bad rows are refused above unless missing() was given
                    replace `generate' = cond(inlist(substr(`ptxt', 1, 1), "<", ">"), ///
                        "`_pl' " + substr(`ptxt', 1, 1) + " " + substr(`ptxt', 2, .), ///
                        "`_pl' = " + `ptxt') if `touse' & !`bad'
                }
            }
            else if "`form'" == "n" {
                replace `generate' = strtrim(ustrregexra(string(`v1', "`nformat'"), "-(?=[0.,]+\z)", "")) if `touse' & !`bad'
                if `mincell' > 0 {
                    replace `generate' = "<`mincell'" if `touse' & !`bad' & ///
                        `v1' >= 1 & `v1' < `mincell'
                }
            }
            else if "`form'" == "np" & !`_ci' & "`nocount'" != "" {
                * pct alone (the zero denominator is a bad row above)
                replace `generate' = `_ptx' if `touse' & !`bad'
                if `mincell' > 0 {
                    replace `generate' = "`_dash'" if `touse' & !`bad' & ///
                        `v1' >= 1 & `v1' < `mincell'
                }
            }
            else if "`form'" == "np" & !`_ci' {
                * n (%): the percentage is omitted when the denominator is 0
                replace `generate' = strtrim(ustrregexra(string(`v1', "`nformat'"), "-(?=[0.,]+\z)", "")) + ///
                    cond(`v2' > 0, " (" + `_ptx' + ")", "") ///
                    if `touse' & !`bad'
                if `mincell' > 0 {
                    replace `generate' = "<`mincell'" if `touse' & !`bad' & ///
                        `v1' >= 1 & `v1' < `mincell'
                }
            }
            else if "`form'" == "np" {
                * n (pct; lo, hi): exact (Clopper-Pearson) limits as beta
                * quantiles (Thulin 2014, eq. 4; [R] ci, Methods and
                * formulas): lo = B(a/2; n, d-n+1), hi = B(1-a/2; n+1, d-n),
                * with the tail skipped at n = 0 (lo = 0) and n = d (hi = 1)
                tempvar _lo _hi _show
                local _a = (1 - `level' / 100) / 2
                gen byte `_show' = `touse' & !`bad' & `v2' > 0
                if `mincell' > 0 replace `_show' = 0 if `v1' >= 1 & `v1' < `mincell'
                gen double `_lo' = cond(`v1' == 0, 0, invibeta(`v1', `v2' - `v1' + 1, `_a')) if `_show'
                gen double `_hi' = cond(`v1' == `v2', 1, invibetatail(`v1' + 1, `v2' - `v1', `_a')) if `_show'
                count if `_show' & (missing(`_lo') | missing(`_hi'))
                if r(N) {
                    noisily display as error "tabcell np, ci(exact): the interval could not be computed in `r(N)' cell(s)"
                    exit 459
                }
                * the limits print at the estimate's decimals where the
                * percentage rule escalated, at pformat() elsewhere
                tempvar _lotx _hitx
                local _psep = cond(regexm(`"`pformat'"', "^%-?0?[0-9]+,"), ",", ".")
                gen strL `_lotx' = strtrim(ustrregexra(string(100 * `_lo', "`pformat'"), "-(?=[0.,]+\z)", "")) if `_show'
                gen strL `_hitx' = strtrim(ustrregexra(string(100 * `_hi', "`pformat'"), "-(?=[0.,]+\z)", "")) if `_show'
                replace `_lotx' = strtrim(ustrregexra(string(100 * `_lo', "%21`_psep'" + string(`_pdc') + "f"), "-(?=[0.,]+\z)", "")) ///
                    if `_show' & !missing(`_pdc')
                replace `_hitx' = strtrim(ustrregexra(string(100 * `_hi', "%21`_psep'" + string(`_pdc') + "f"), "-(?=[0.,]+\z)", "")) ///
                    if `_show' & !missing(`_pdc')
                if "`nocount'" != "" {
                    * pct (lo, hi): the percentage and its interval alone
                    replace `generate' = `_ptx' + ///
                        " (" + `_lotx' + `_sepv' + `_hitx' + ")" ///
                        if `touse' & !`bad'
                }
                else {
                    replace `generate' = strtrim(ustrregexra(string(`v1', "`nformat'"), "-(?=[0.,]+\z)", "")) + ///
                        cond(`v2' > 0, " (" + `_ptx' + ///
                        "; " + `_lotx' + `_sepv' + `_hitx' + ")", "") ///
                        if `touse' & !`bad'
                }
                if `mincell' > 0 {
                    * nocount: the percentage and its limits would give the
                    * masked count back (pct x d), so the whole cell goes
                    local _mtxt = cond("`nocount'" != "", "`_dash'", "<`mincell'")
                    replace `generate' = "`_mtxt'" if `touse' & !`bad' & ///
                        `v1' >= 1 & `v1' < `mincell'
                }
                if `"`cilimits'"' != "" {
                    local _cl1 : word 1 of `cilimits'
                    local _cl2 : word 2 of `cilimits'
                    local _cl3 : word 3 of `cilimits'
                    gen double `_cl1' = 100 * `_lo' if `_show'
                    gen double `_cl2' = 100 * `_hi' if `_show'
                    gen double `_cl3' = 100 * `v1' / `v2' if `_show'
                }
            }
            else if "`form'" == "rate" {
                * rate (lo, hi) per per(): ratetab's limits. Exact: the
                * Poisson limits for the count ([R] ci, Poisson mean), the
                * lower skipped (0) at zero events. poisson: strate's
                * rate*exp(-/+ z/sqrt(e)); at zero events the exact limits.
                tempvar _rt _lo _hi _show
                local _a = (1 - `level' / 100) / 2
                local _z = invnormal(1 - `_a')
                gen byte `_show' = `touse' & !`bad'
                if `mincell' > 0 replace `_show' = 0 if `v1' >= 1 & `v1' < `mincell'
                gen double `_rt' = `v1' / `v2' * `per' if `_show'
                if "`ci'" == "exact" {
                    gen double `_lo' = cond(`v1' == 0, 0, invpoissontail(`v1', `_a') / `v2' * `per') if `_show'
                    gen double `_hi' = invpoisson(`v1', `_a') / `v2' * `per' if `_show'
                }
                else {
                    gen double `_lo' = cond(`v1' == 0, 0, `_rt' * exp(-`_z' / sqrt(`v1'))) if `_show'
                    gen double `_hi' = cond(`v1' == 0, -ln(`_a') / `v2' * `per', ///
                        `_rt' * exp(`_z' / sqrt(`v1'))) if `_show'
                }
                count if `_show' & (missing(`_rt') | missing(`_lo') | missing(`_hi'))
                if r(N) {
                    noisily display as error "tabcell rate: the rate or its interval could not be computed in `r(N)' cell(s)"
                    exit 459
                }
                replace `generate' = strtrim(ustrregexra(string(`_rt', "`fmt'"), "-(?=[0.,]+\z)", "")) + " (" + ///
                    strtrim(ustrregexra(string(`_lo', "`fmt'"), "-(?=[0.,]+\z)", "")) + `_sepv' + ///
                    strtrim(ustrregexra(string(`_hi', "`fmt'"), "-(?=[0.,]+\z)", "")) + ")" if `_show'
                if `mincell' > 0 {
                    * events, person-time and the rate give each other back:
                    * the withheld rate prints no number at all
                    replace `generate' = "`_dash'" if `touse' & !`bad' & ///
                        `v1' >= 1 & `v1' < `mincell'
                }
                if `"`cilimits'"' != "" {
                    local _cl1 : word 1 of `cilimits'
                    local _cl2 : word 2 of `cilimits'
                    local _cl3 : word 3 of `cilimits'
                    gen double `_cl1' = `_lo' if `_show'
                    gen double `_cl2' = `_hi' if `_show'
                    gen double `_cl3' = `_rt' if `_show'
                }
            }
            else if "`form'" == "enp" {
                replace `generate' = strtrim(ustrregexra(string(`v1', "`nformat'"), "-(?=[0.,]+\z)", "")) + "/" + ///
                    strtrim(ustrregexra(string(`v2', "`nformat'"), "-(?=[0.,]+\z)", "")) + ///
                    cond(`v2' > 0, " (" + `_ptx' + ")", "") ///
                    if `touse' & !`bad'
                if `mincell' > 0 {
                    * a masked event count loses its percentage; a masked total
                    * masks the whole cell, since e/n would reveal it
                    replace `generate' = "<`mincell'/" + strtrim(ustrregexra(string(`v2', "`nformat'"), "-(?=[0.,]+\z)", "")) ///
                        if `touse' & !`bad' & `v1' >= 1 & `v1' < `mincell'
                    replace `generate' = "<`mincell'" if `touse' & !`bad' & ///
                        `v2' >= 1 & `v2' < `mincell'
                }
            }
            if `hasmissing' {
                replace `generate' = `"`macval(missing)'"' if `touse' & `bad' == 1
            }
            count if `touse'
            local n_all = r(N)
        }
        return scalar N = `n_all' - `n_bad'
        return scalar N_missing = `n_bad'
    }
    local rc = _rc
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
end

* Folded from _tabtools_fmt_p.ado (formerly a separately autoloaded helper; see tabtools 1.2.1 changelog)
* _tabtools_fmt_p Version 1.2.0  2026/11/19
* regtab's p-value display rule, vectorised, for tabcell and its callers
* Author: Timothy P Copeland, Karolinska Institutet
* Program class: nclass

/*
The rule is copied line for line from regtab.ado (the block after
"Format p-values using pdp/highpdp"), which is the package authority for
p-value text:

    p < 10^-pdp or p == 0      "<0.001"            (pdp = 3)
    10^-pdp <= p < 0.10        %(pdp+2).(pdp)f     ("0.050")
    p >= 0.10                  %(highpdp+2).(highpdp)f
    1 - 10^-highpdp < p < 1    ">0.99"             (highpdp = 2)
    a leading "." gains a "0"

Do not edit one copy without the other; qa/test_tabcell_v230.do pins the
two against each other over a grid of p-values.

Usage: _tabtools_fmt_p pvar [if] [in], generate(newstrvar) [pdp(#) highpdp(#)]
Rows outside the sample, and missing p, are left "".
*/

capture program drop _tabtools_fmt_p
program define _tabtools_fmt_p, nclass
    version 17.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    capture noisily {
        syntax varname(numeric) [if] [in], GENerate(name) ///
            [PDP(integer 3) HIGHPDP(integer 2)]
        if `pdp' < 1 | `pdp' > 10 {
            display as error "pdp() must be between 1 and 10"
            exit 198
        }
        if `highpdp' < 1 | `highpdp' > 10 {
            display as error "highpdp() must be between 1 and 10"
            exit 198
        }
        marksample touse, novarlist
        confirm new variable `generate'
        local z `varlist'
        local _pmin = 10^(-`pdp')
        local _pmax = 1 - 10^(-`highpdp')
        local _pfmt_lo = "%`=`pdp'+2'.`pdp'f"
        local _pfmt_hi = "%`=`highpdp'+2'.`highpdp'f"
        quietly {
            gen str20 `generate' = ""
            replace `generate' = "<" + ustrregexra(string(`_pmin', "`_pfmt_lo'"), "-(?=[0.,]+\z)", "") if `z' < `_pmin' & !missing(`z') & `touse'
            replace `generate' = ustrregexra(string(`z', "`_pfmt_lo'"), "-(?=[0.,]+\z)", "") if `z' >= `_pmin' & `z' < 0.10 & !missing(`z') & `touse'
            replace `generate' = ustrregexra(string(`z', "`_pfmt_hi'"), "-(?=[0.,]+\z)", "") if `z' >= 0.10 & !missing(`z') & `touse'
            replace `generate' = ">" + ustrregexra(string(`_pmax', "`_pfmt_hi'"), "-(?=[0.,]+\z)", "") if `z' > `_pmax' & `z' < 1 & !missing(`z') & `touse'
            replace `generate' = "<" + ustrregexra(string(`_pmin', "`_pfmt_lo'"), "-(?=[0.,]+\z)", "") if `z' == 0 & !missing(`z') & `touse'
            replace `generate' = "0" + `generate' if substr(`generate', 1, 1) == "." & `touse'
        }
    }
    local rc = _rc
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
end
