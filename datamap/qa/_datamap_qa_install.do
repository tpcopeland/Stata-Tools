*! _datamap_qa_install.do  2026/12/15
*! Share the lane's installed package or install privately for a direct run
*! Author: Timothy P Copeland, Karolinska Institutet
version 16.0
args lane_plus scratch
local plus : sysdir PLUS
local personal : sysdir PERSONAL
if "`lane_plus'" != "" {
    if "`lane_plus'" != "`plus'" error 9
}
else {
    local taken 1
    while `taken' {
        tempfile base
        mata: st_local("taken", strofreal(direxists(st_local("base") + "_plus") | direxists(st_local("base") + "_personal")))
    }
    mkdir "`base'_plus"
    mkdir "`base'_personal"
    sysdir set PLUS "`base'_plus"
    sysdir set PERSONAL "`base'_personal"
    capture ado uninstall datamap
    capture noisily net install datamap, from("`c(pwd)'/..") replace
    local rc = _rc
    if `rc' {
        sysdir set PLUS "`plus'"
        sysdir set PERSONAL "`personal'"
        exit `rc'
    }
    c_local qa_owned "`base'"
    c_local qa_old_plus "`plus'"
    c_local qa_old_personal "`personal'"
}
discard
macro drop DATAMAP_DQ
if "`scratch'" != "" {
    * Never overwrite or clean a caller's files in the system temp root.
    local taken 1
    while `taken' {
        tempfile tmp
        mata: st_local("taken", strofreal(direxists(st_local("tmp") + "_qa")))
    }
    mkdir "`tmp'_qa"
    c_local qa_tmp "`tmp'_qa"
}
