*! _datamap_qa_cleanup.do  2026/12/15
*! Remove the package only from the private installation created by this run
*! Author: Timothy P Copeland, Karolinska Institutet
version 16.0
args base
local plus : sysdir PLUS
local personal : sysdir PERSONAL
if "`base'" == "" | "`plus'" != "`base'_plus/" | "`personal'" != "`base'_personal/" error 9
capture quietly ado uninstall datamap
capture erase "`plus'stata.trk"
capture erase "`plus'backup.trk"
foreach sub in d _ {
    capture rmdir "`plus'`sub'"
}
capture rmdir "`base'_personal"
capture rmdir "`base'_plus"
discard
