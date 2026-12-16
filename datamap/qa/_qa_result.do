*! _qa_result.do  2026/12/15
*! Include at suite end to send the same result to the log and the lane
*! Author: Timothy P Copeland, Karolinska Institutet
version 16.0
if "`qa_result_seen'" != "" {
    display as error "duplicate suite result"
    exit 9
}
local qa_result_seen 1
* Only remove an empty directory allocated for this suite.
if "`qa_tmp'" != "" capture rmdir "`qa_tmp'"
if "`qa_old_plus'" != "" {
    do _datamap_qa_cleanup.do "`qa_owned'"
    sysdir set PLUS "`qa_old_plus'"
    sysdir set PERSONAL "`qa_old_personal'"
}
display as text "`qa_result'"
if "`2'" != "" c_local qa_receipt "`qa_result'"
