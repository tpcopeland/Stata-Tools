* _qba_qa_common.do -- shared QA bootstrap and assertion helpers for qba
* Usage: do _qba_qa_common.do from qba/qa, or do qa/_qba_qa_common.do from qba/

version 16.0

capture program drop _qba_qa_root
program define _qba_qa_root, rclass
    version 16.0

    local cwd "`c(pwd)'"
    local pkg_dir "`cwd'/.."
    capture confirm file "`pkg_dir'/qba.pkg"
    if _rc {
        local pkg_dir "`cwd'"
        capture confirm file "`pkg_dir'/qba.pkg"
        if _rc {
            display as error "could not locate qba package root from `c(pwd)'"
            exit 601
        }
    }

    local qa_dir "`pkg_dir'/qa"
    capture confirm file "`qa_dir'/run_all.do"
    if _rc {
        display as error "could not locate qba QA directory from `pkg_dir'"
        exit 601
    }

    return local pkg_dir `"`pkg_dir'"'
    return local qa_dir `"`qa_dir'"'
end

capture program drop _qba_qa_isolate
program define _qba_qa_isolate, rclass
    version 16.0

    local orig_plus "`c(sysdir_plus)'"
    local orig_personal "`c(sysdir_personal)'"
    local home : environment HOME
    if substr("`orig_plus'", 1, 2) == "~/" {
        local orig_plus_tail = substr("`orig_plus'", 3, .)
        local orig_plus "`home'/`orig_plus_tail'"
    }
    if substr("`orig_personal'", 1, 2) == "~/" {
        local orig_personal_tail = substr("`orig_personal'", 3, .)
        local orig_personal "`home'/`orig_personal_tail'"
    }
    tempfile qba_isolate
    local attempt = 0
    while 1 {
        if `attempt' == 0 {
            local suffix ""
        }
        else {
            local suffix "_`attempt'"
        }
        local plusdir "`qba_isolate'_plus`suffix'"
        local personaldir "`qba_isolate'_personal`suffix'"
        capture mkdir "`plusdir'"
        local rc_plus = _rc
        if !`rc_plus' {
            capture mkdir "`personaldir'"
            local rc_personal = _rc
            if !`rc_personal' {
                continue, break
            }
            capture shell rm -rf "`plusdir'"
        }
        local ++attempt
        if `attempt' > 100 {
            display as error "could not create unique qba QA isolation directories"
            exit 693
        }
    }

    sysdir set PLUS "`plusdir'"
    sysdir set PERSONAL "`personaldir'"

    return local orig_plus `"`orig_plus'"'
    return local orig_personal `"`orig_personal'"'
    return local plusdir `"`plusdir'"'
    return local personaldir `"`personaldir'"'
end

capture program drop _qba_qa_restore_isolation
program define _qba_qa_restore_isolation
    version 16.0
    syntax , ORIGPLUS(string) ORIGPERSONAL(string) ///
        [PLUSDIR(string) PERSONALDIR(string) UNINSTALL]

    * Removing the private installation tree also removes its tracker; an
    * ado uninstall here could target a directory restored by a prior cleanup.
    capture sysdir set PLUS "`origplus'"
    capture sysdir set PERSONAL "`origpersonal'"
    net set ado PLUS
    if `"`plusdir'"' != "" | `"`personaldir'"' != "" {
        capture shell rm -rf "`plusdir'" "`personaldir'"
    }
end

* Point net at the current private PLUS even if the session used net set ado
* SITE or a custom path. This session setting remains PLUS after QA.
capture program drop _qba_qa_install
program define _qba_qa_install
    version 16.0
    syntax , FROM(string)
    net set ado PLUS
    quietly net install qba, from("`from'") replace
end

capture program drop _qba_qa_bootstrap
program define _qba_qa_bootstrap, rclass
    version 16.0
    syntax [, ISOLated]

    _qba_qa_root
    local qa_dir `"`r(qa_dir)'"'
    local pkg_dir `"`r(pkg_dir)'"'
    _qba_qa_isolate
    local orig_plus `"`r(orig_plus)'"'
    local orig_personal `"`r(orig_personal)'"'
    local plusdir `"`r(plusdir)'"'
    local personaldir `"`r(personaldir)'"'
    local restore `"_qba_qa_restore_isolation, origplus("`orig_plus'") origpersonal("`orig_personal'") plusdir("`plusdir'") personaldir("`personaldir'")"'

    capture noisily _qba_qa_install, from("`pkg_dir'")
    local rc = _rc
    if `rc' {
        `restore'
        display as error "Could not install qba from `pkg_dir' (error `rc')"
        exit `rc'
    }
    return local qa_dir `"`qa_dir'"'
    return local pkg_dir `"`pkg_dir'"'
    return local orig_plus `"`orig_plus'"'
    return local orig_personal `"`orig_personal'"'
    return local plusdir `"`plusdir'"'
    return local personaldir `"`personaldir'"'
    return local restore `"`restore'"'
end

* Only a single matching, nonempty and fully passed result is a success.
* Read the fresh text log directly, ignoring echoed display commands.
capture program drop _qba_qa_check_result
program define _qba_qa_check_result
    version 16.0
    syntax using/ , SUITE(string)

    local pattern "(?m)^RESULT: `suite' tests=([1-9][0-9]*) pass=([1-9][0-9]*) fail=0( skip=0)?$"
    if !ustrregexm(fileread("`using'"), "`pattern'") exit 9
    if ustrregexs(1) != ustrregexs(2) exit 9
    * Reject contradictory statuses and duplicate reports, even if indented.
    local conflict "(?ms)^[ \t]*(FAIL(ED)?|SKIP(PED)?):|^[ \t]*RESULT:.*?^[ \t]*RESULT:"
    if ustrregexm(fileread("`using'"), "`conflict'") exit 9
end

capture program drop _qba_qa_assert_close
program define _qba_qa_assert_close
    version 16.0
    args actual expected tolerance
    if "`tolerance'" == "" local tolerance = 0.0001

    if missing(`tolerance') | (`tolerance') < 0 exit 9
    if missing(`actual') | missing(`expected') {
        assert missing(`actual') & missing(`expected')
        exit
    }

    * Compare as doubles before converting any values to text.
    if abs((`actual') - (`expected')) > (`tolerance') {
        display as error "Expected: `expected', Got: `actual' (diff: " ///
            %21.17g abs((`actual') - (`expected')) ")"
        exit 9
    }
end

capture program drop _assert_close
program define _assert_close
    version 16.0
    args actual expected tolerance
    _qba_qa_assert_close `actual' `expected' `tolerance'
end

capture program drop _qba_qa_assert_file_contains
program define _qba_qa_assert_file_contains
    version 16.0
    syntax using/ , Pattern(string)

    tempname fh
    local found = 0
    file open `fh' using "`using'", read text
    file read `fh' line
    while r(eof) == 0 {
        if strpos(`"`macval(line)'"', `"`pattern'"') local found = 1
        file read `fh' line
    }
    file close `fh'
    assert `found' == 1
end

capture program drop _qba_qa_assert_file_not_contains
program define _qba_qa_assert_file_not_contains
    version 16.0
    syntax using/ , Pattern(string)

    tempname fh
    local found = 0
    file open `fh' using "`using'", read text
    file read `fh' line
    while r(eof) == 0 {
        if strpos(`"`macval(line)'"', `"`pattern'"') local found = 1
        file read `fh' line
    }
    file close `fh'
    assert `found' == 0
end

capture program drop _qba_qa_assert_file_equals
program define _qba_qa_assert_file_equals
    version 16.0
    syntax using/ , Text(string)

    * A text sentinel may end in LF or CRLF. Reject any appended data.
    confirm file "`using'"
    assert inlist(fileread("`using'"), `"`macval(text)'"', ///
        `"`macval(text)'"' + char(10), `"`macval(text)'"' + char(13) + char(10))
end

capture program drop _assert_text_file_contains
program define _assert_text_file_contains
    version 16.0
    args path pattern
    _qba_qa_assert_file_contains using "`path'", pattern(`"`pattern'"')
end

capture program drop _assert_text_file_not_contains
program define _assert_text_file_not_contains
    version 16.0
    args path pattern
    _qba_qa_assert_file_not_contains using "`path'", pattern(`"`pattern'"')
end

capture program drop _assert_file_contains
program define _assert_file_contains
    version 16.0
    args path pattern
    _qba_qa_assert_file_contains using "`path'", pattern(`"`pattern'"')
end

* Read the package's own version and release-date metadata.
*
* Version assertions must compare the shipped files against EACH OTHER, never
* against a literal: a hardcoded "1.0.1" in qa/ passes only until the next bump
* and then fails for the wrong reason. That drift has already been found twice
* in this package's QA. Callers get every spelling of the date the package
* uses, so a cross-file sync check needs no literals at all.
capture program drop _qba_qa_pkg_meta
program define _qba_qa_pkg_meta, rclass
    version 16.0
    syntax , PKGdir(string)

    tempname fh
    local line ""
    file open `fh' using "`pkgdir'/qba.ado", read text
    file read `fh' line
    file close `fh'
    if !regexm(`"`line'"', "Version ([0-9]+\.[0-9]+\.[0-9]+)  ([0-9]+)/([0-9]+)/([0-9]+)") {
        display as error "could not parse Version/date from the qba.ado header"
        exit 9
    }
    local ver = regexs(1)
    local yy = regexs(2)
    local mm = regexs(3)
    local dd = regexs(4)

    local pkgdate ""
    file open `fh' using "`pkgdir'/qba.pkg", read text
    file read `fh' line
    while r(eof) == 0 {
        if regexm(`"`line'"', "Distribution-Date: ([0-9]+)") {
            local pkgdate = regexs(1)
        }
        file read `fh' line
    }
    file close `fh'
    if "`pkgdate'" == "" {
        display as error "could not parse Distribution-Date from qba.pkg"
        exit 9
    }

    local monnames "jan feb mar apr may jun jul aug sep oct nov dec"
    local mnum = real("`mm'")
    local mon : word `mnum' of `monnames'

    return local version  "`ver'"
    return local ado_date "`yy'/`mm'/`dd'"
    return local pkg_date "`pkgdate'"
    return local iso_date "`yy'-`mm'-`dd'"
    return local sthlp_date "`dd'`mon'`yy'"
end
