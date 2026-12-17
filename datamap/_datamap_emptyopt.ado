*! _datamap_emptyopt Version 2.1.5  2026/12/17
*! Refuse an option typed with empty parentheses where omission would drop a check
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: nclass

// 2.1.5 (R-DM-1).  -syntax- leaves a string or varlist option typed with
// nothing in its parentheses as empty as one not typed, so an unset macro
// in isid(`v') or ids(`v') silently dropped the check the call asked for.
// This scans the option text as typed and stops with r(198) when one of
// the named options holds nothing but blanks or quotes.
//
//   _datamap_emptyopt "<context>" "<name:minabbrev ...>" , <option text>
//
// <context> prefixes the message (such as "reconcile()"; "" for none).
// Each name:# is an option and the fewest letters that abbreviate it.
// Only text after the first top-level comma is read; text inside quotes,
// compound quotes, and another option's parentheses is skipped.
program define _datamap_emptyopt, nclass
    version 16.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    capture noisily {
        gettoken _ctx 0 : 0
        gettoken _names 0 : 0
        mata: st_local("_eo", _datamap_emptyopt_scan(st_local("0")))
        foreach _e of local _eo {
            foreach _nd of local _names {
                gettoken _n _l : _nd, parse(":")
                local _l = substr("`_l'", 2, .)
                if strlen("`_e'") >= `_l' & strpos("`_n'", "`_e'") == 1 {
                    if `"`_ctx'"' != "" display as error `"`_ctx': `_n'() is empty; give a value or leave the option out"'
                    else display as error "`_n'() is empty; give a value or leave the option out"
                    exit 198
                }
            }
        }
    }
    local rc = _rc
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
end

capture mata: mata drop _datamap_emptyopt_scan()
mata:
// The lower-cased names of the options in s, after its first top-level
// comma, whose parentheses hold only blanks, tabs, and quote characters.
string scalar _datamap_emptyopt_scan(string scalar s)
{
	real scalar i, j, n, depth, inq, cq, seen, st
	string scalar ch, nx, top, nm, body, empty
	n = strlen(s)
	st = depth = inq = cq = seen = 0
	nm = empty = top = ""
	for (i = 1; i <= n; i++) {
		ch = substr(s, i, 1)
		nx = (i < n ? substr(s, i + 1, 1) : "")
		if (ch == char(96) & nx == char(34)) {
			cq++
			i++
			if (seen) top = top + "  "
			continue
		}
		if (cq > 0 & ch == char(34) & nx == char(39)) {
			cq--
			i++
			if (seen) top = top + "  "
			continue
		}
		if (cq == 0 & ch == char(34)) {
			inq = !inq
			if (seen) top = top + " "
			continue
		}
		if (cq > 0 | inq) {
			if (seen) top = top + " "
			continue
		}
		if (ch == "(") {
			depth++
			if (depth == 1) {
				st = i
				nm = ""
				if (seen & regexm(strlower(top), "([a-z0-9_]+)[ ]*$")) nm = regexs(1)
			}
		}
		else if (ch == ")" & depth > 0) {
			depth--
			if (depth == 0 & nm != "") {
				body = substr(s, st + 1, i - st - 1)
				for (j = 1; j <= 5; j++) body = subinstr(body, char((32, 9, 34, 39, 96)[j]), "")
				if (body == "") empty = empty + " " + nm
			}
		}
		else if (ch == "," & depth == 0 & !seen) {
			seen = 1
			top = ","
			continue
		}
		if (seen) top = top + (depth > 0 | ch == "(" | ch == ")" ? " " : ch)
	}
	return(strtrim(empty))
}
end
