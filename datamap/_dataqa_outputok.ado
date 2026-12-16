*! _dataqa_outputok Version 2.1.4  2026/12/16
*! Reject output paths that would overwrite a working ledger
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: nclass

// Report and export must leave all working ledgers intact, including
// the active worker's shard when using selects a different source.
program define _dataqa_outputok, nclass
    version 16.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    capture noisily {
        syntax , OUTPUT(string) WHO(string) [FILE(string)]
        local cmd "dataqa `who'"
        if inlist("`who'", "datamap", "datamvp", "dataprobe") local cmd "`who'"
        _dataqa_canon `"`output'"'
        local dest `"`r(path)'"'
        // The writers work in temporary frames. Check the caller's
        // backing file before switching frames, even with replace.
        mata: st_local("caller", st_global("c(filename)"))
        if `"`macval(caller)'"' != "" {
            _dataqa_canon `"`macval(caller)'"'
            mata: st_local("alias", strofreal(_dataqa_samefile(st_local("caller"), st_local("dest"))))
            if `alias' | `"`macval(dest)'"' == `"`r(path)'"' {
                display as error "`cmd': output would overwrite the dataset in memory"
                exit 602
            }
        }
        // A merge updates its ledger by design, unlike a report or export.
        if "`who'" != "merge" {
            _datamap_dqdefaults
            local ledger `"`r(ledger)'"'
            local baseledger `"`r(baseledger)'"'
            local worker "`r(worker)'"
            local sharddir `"`r(sharddir)'"'
            if "`worker'" != "" & `"`ledger'"' != "" {
                _dataqa_shardpath `"`ledger'"', worker(`worker') sharddir(`"`sharddir'"')
                local shard `"`r(file)'"'
            }
            foreach v in file ledger baseledger shard {
                if `"``v''"' == "" continue
                mata: st_local("_ext", pathsuffix(st_local("`v'")))
                if `"`_ext'"' == "" local `v' `"``v''.dta"'
                _dataqa_canon `"``v''"'
                local source `"`r(path)'"'
                // The sibling flow file holds exact counts for every run.
                _dataqa_shardpath `"`source'"', worker(x)
                local flow `"`r(flowfile)'"'
                mata: st_local("alias", strofreal(_dataqa_samefile(st_local("source"), st_local("dest"))))
                if !`alias' mata: st_local("alias", strofreal(_dataqa_samefile(st_local("flow"), st_local("dest"))))
                if `alias' | `"`source'"' == `"`dest'"' | `"`flow'"' == `"`dest'"' {
                    display as error "`cmd': output would overwrite a working ledger, shard, or flow file"
                    exit 602
                }
            }
        }
    }
    local rc = _rc
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
end

// Resolve a file name for comparison: relative to c(pwd), "." segments
// removed and "dir/.." folded.  On Windows "\" is a separator (elsewhere
// it is a character of the name).  On Windows and macOS, whose file systems
// ignore case by default, the result is lower-cased. Resolve existing
// directories before folding path segments. Links to the file itself
// and mapped drives can still have distinct paths. Returns r(path).
capture program drop _dataqa_canon
program define _dataqa_canon, rclass
    version 16.0
    gettoken p : 0
    local win = (c(os) == "Windows")
    local pwd `"`c(pwd)'"'
    if `win' {
        local p = subinstr(`"`macval(p)'"', char(92), "/", .)
        local pwd = subinstr(`"`macval(pwd)'"', char(92), "/", .)
    }
    else if `"`macval(p)'"' == "~" | substr(`"`macval(p)'"', 1, 2) == "~/" {
        local home : env HOME
        local p = `"`home'"' + substr(`"`macval(p)'"', 2, .)
    }
    mata: st_local("p", _dataqa_parent(st_local("p")))
    local isabs = (substr(`"`macval(p)'"', 1, 1) == "/") | regexm(`"`macval(p)'"', "^[A-Za-z]:/")
    if !`isabs' local p `"`macval(pwd)'/`macval(p)'"'
    local pre ""
    if regexm(`"`macval(p)'"', "^[A-Za-z]:/") {
        local pre = substr(`"`macval(p)'"', 1, 3)
        local p = substr(`"`macval(p)'"', 4, .)
    }
    else if `win' & substr(`"`macval(p)'"', 1, 2) == "//" {
        local pre "//"
        local p = substr(`"`macval(p)'"', 3, .)
    }
    else if substr(`"`macval(p)'"', 1, 1) == "/" {
        // on Windows a leading / is the root of the current drive
        local pre "/"
        if `win' & regexm(`"`macval(pwd)'"', "^[A-Za-z]:") local pre = substr(`"`macval(pwd)'"', 1, 2) + "/"
        local p = substr(`"`macval(p)'"', 2, .)
    }
    local n = 0
    while `"`macval(p)'"' != "" {
        local k = strpos(`"`macval(p)'"', "/")
        if `k' == 0 {
            local seg `"`macval(p)'"'
            local p ""
        }
        else {
            local seg = substr(`"`macval(p)'"', 1, `k' - 1)
            local p = substr(`"`macval(p)'"', `k' + 1, .)
        }
        if `"`macval(seg)'"' == "" | `"`macval(seg)'"' == "." continue
        if `"`macval(seg)'"' == ".." {
            if `n' > 0 local --n
            continue
        }
        local ++n
        local s`n' `"`macval(seg)'"'
    }
    local out `"`pre'"'
    forvalues i = 1/`n' {
        if `i' > 1 local out `"`macval(out)'/"'
        local out `"`macval(out)'`macval(s`i')'"'
    }
    if `win' | c(os) == "MacOSX" local out = ustrlower(`"`macval(out)'"')
    return local path `"`macval(out)'"'
end

// Resolve a directory link even when the file has not been created yet.
// A trailing slash makes _chdir() honor a final ".." directory segment.
capture mata: mata drop _dataqa_parent()
capture mata: mata drop _dataqa_samefile()
mata:
// Stata 17 mis-evaluates issamefile() nested inside st_local().
// Materialize its scalar before converting it for the caller.
real scalar _dataqa_samefile(string scalar a, string scalar b)
{
    real scalar same
    same = issamefile(a, b)
    return(same)
}
string scalar _dataqa_parent(string scalar p)
{
    string scalar here, parent, leaf, dir
    pathsplit(p, parent, leaf)
    if (parent == "") return(p)
    here = pwd()
    if (_chdir(parent + "/") != 0) return(p)
    dir = pwd()
    chdir(here)
    return(dir + leaf)
}
end
