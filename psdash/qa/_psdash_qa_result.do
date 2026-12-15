*! _psdash_qa_result.do  2026/12/14
*! Require one reconciled success receipt from a suite that exited normally
*! Author: Timothy P Copeland, Karolinska Institutet
* qa-hygiene: no-package-code (standalone log parser and fixtures)
version 16.0
args path suite
confirm file "`path'"
* Read the log as data. Rejoin wrapped RESULT lines without expanding any
* user macros from the suite's output.
capture mata: mata drop _psdash_qa_read()
mata:
void _psdash_qa_read()
{
    string colvector lines
    real vector hits
    real scalar i
    string scalar line

    lines = cat(st_local("path"))
    hits = selectindex(substr(strtrim(lines), 1, 7) :== "RESULT:")
    line = ""
    if (length(hits) == 1) {
        i = hits[1]
        line = lines[i]
        while (++i <= rows(lines)) {
            if (substr(lines[i], 1, 2) != "> ") break
            line = line + substr(lines[i], 3, .)
        }
    }
    st_local("receipt", line)
}
_psdash_qa_read()
end
mata: mata drop _psdash_qa_read()
local pattern "^RESULT: `suite' tests=([0-9]+) pass=([0-9]+) fail=0( skip=([0-9]+))?$"
if !regexm(`"`macval(receipt)'"', "`pattern'") exit 9
local tests = real(regexs(1))
local passed = real(regexs(2))
local skipped = cond(regexs(4) == "", 0, real(regexs(4)))
* Larger integers cannot be distinguished reliably by binary64.
if max(`tests', `passed', `skipped') >= 2^53 exit 9
if missing(`tests', `passed', `skipped') | `passed' == 0 | `tests' != `passed' + `skipped' exit 9
