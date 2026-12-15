* _kmplot_qa_common.do
* Shared bootstrap and assertions for kmplot QA
* Author: Timothy P Copeland, Karolinska Institutet

version 16.0

capture program drop _kmplot_qa_bootstrap
program define _kmplot_qa_bootstrap
    version 16.0

    local qa_dir "`c(pwd)'"
    local pkg_dir = regexr("`qa_dir'", "/qa$", "")
    if "`pkg_dir'" == "`qa_dir'" {
        local pkg_dir "`qa_dir'/.."
    }

    * One private sandbox per Stata session, shared by suites after clear all.
    * A tempfile stem is unique across concurrent workers using the same tmpdir.
    if "$KMQA_PACKAGE" != "`pkg_dir'" | "$KMQA_PLUS" != "`c(sysdir_plus)'" | ///
        "$KMQA_PERSONAL" != "`c(sysdir_personal)'" {
        * Remember an installed reference before redirecting the ado trees.
        capture findfile stcompet.ado
        if _rc global KMQA_STCOMPET ""
        else global KMQA_STCOMPET = substr("`r(fn)'", 1, strlen("`r(fn)'") - strlen("stcompet.ado") - 1)

        tempfile sandbox
        mkdir "`sandbox'_kmplot_qa_plus"
        mkdir "`sandbox'_kmplot_qa_personal"
        sysdir set PLUS "`sandbox'_kmplot_qa_plus"
        sysdir set PERSONAL "`sandbox'_kmplot_qa_personal"
        global KMQA_PACKAGE "`pkg_dir'"
        global KMQA_PLUS "`c(sysdir_plus)'"
        global KMQA_PERSONAL "`c(sysdir_personal)'"
    }
    * A development tree earlier on adopath can mask a missing package file.
    quietly adopath ++ PLUS
    * A prior net set ado can override sysdir PLUS and write outside it.
    quietly net set ado PLUS
    * Refresh the package when rerunning a suite interactively after edits.
    quietly ado dir
    capture ado uninstall kmplot
    quietly net install kmplot, from("`pkg_dir'") replace
    discard
    foreach f in kmplot.ado kmplot.sthlp _kmplot_times.ado _kmplot_cif.ado _kmplot_risktable.ado {
        quietly findfile `f'
        local subdir = substr("`f'", 1, 1)
        if "`r(fn)'" != "`c(sysdir_plus)'`subdir'/`f'" {
            display as error "`f' resolved outside the QA install at `r(fn)'"
            exit 459
        }
    }
    which kmplot
end

capture program drop _kmplot_assert_file_contains
program define _kmplot_assert_file_contains
    version 16.0
    syntax using/, PATTERN(string)

    tempname fh
    local found 0
    file open `fh' using `"`using'"', read text
    file read `fh' line
    while r(eof) == 0 {
        if strpos(`"`macval(line)'"', `"`macval(pattern)'"') > 0 {
            local found 1
        }
        file read `fh' line
    }
    file close `fh'
    assert `found' == 1
end

capture program drop _kmplot_assert_file_not_contains
program define _kmplot_assert_file_not_contains
    version 16.0
    syntax using/, PATTERN(string)

    tempname fh
    local found 0
    file open `fh' using `"`using'"', read text
    file read `fh' line
    while r(eof) == 0 {
        if strpos(`"`macval(line)'"', `"`macval(pattern)'"') > 0 {
            local found 1
        }
        file read `fh' line
    }
    file close `fh'
    assert `found' == 0
end

capture program drop _kmplot_assert_file_line_count
program define _kmplot_assert_file_line_count
    version 16.0
    syntax using/, PATTERN(string) EXPECTED(integer)

    tempname fh
    local hits 0
    file open `fh' using `"`using'"', read text
    file read `fh' line
    while r(eof) == 0 {
        if strpos(`"`macval(line)'"', `"`macval(pattern)'"') > 0 {
            local ++hits
        }
        file read `fh' line
    }
    file close `fh'
    assert `hits' == `expected'
end
