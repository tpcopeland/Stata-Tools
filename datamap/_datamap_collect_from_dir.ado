*! _datamap_collect_from_dir Version 2.1.1  2026/11/30
*! Shared datamap directory scanner
*! Author: Timothy P Copeland, Karolinska Institutet

program define _datamap_collect_from_dir, nclass
	version 16.0
	local _varabbrev = c(varabbrev)
	set varabbrev off
	tempname fh
	local opened 0
	capture noisily {
	args directory recursive tmpfile
	_datamap_validate_path `"`directory'"', option("directory()")

	quietly file open `fh' using `"`tmpfile'"', write text replace
	local opened 1

	if `"`recursive'"' == "" {
		// every file whose extension is .dta in any letter case: on a
		// case-sensitive file system the globs *.dta and *.DTA skipped
		// X.Dta (2026-11-30)
	local files : dir `"`directory'"' files "*"
	// name order, not file-system order (2.0.0): the dataset numbering and
	// the Linkage block otherwise differ between ext4 and tmpfs
	local files : list sort files
		foreach f of local files {
			mata: st_local("_isdta", strofreal(strlower(substr(st_local("f"), -4, .)) == ".dta"))
			if !`_isdta' continue
			_datamap_dirfile_ok `"`macval(f)'"'
			if `"`directory'"' != "." {
				file write `fh' `"`directory'/`f'"' _n
			}
			else {
				file write `fh' `"`f'"' _n
			}
		}
	}
	else {
		_datamap_recursive_scan `"`directory'"' `fh'
	}

	file close `fh'
	local opened 0
	}
	local rc = _rc
	if `opened' file close `fh'
	set varabbrev `_varabbrev'
	if `rc' exit `rc'
end

capture program drop _datamap_recursive_scan
local _drop_rc = _rc
if !inlist(`_drop_rc', 0, 111) exit `_drop_rc'
program define _datamap_recursive_scan, nclass
	version 16.0
	local _varabbrev = c(varabbrev)
	set varabbrev off
	capture noisily {
	args directory fh depth
	// a symbolic link back to an ancestor made the walk unbounded
	if "`depth'" == "" local depth 0
	if `depth' > 32 {
		display as error `"recursive: directories nested deeper than 32 levels below the start (a symbolic-link loop?) at `directory'"'
		exit 198
	}

	// every file whose extension is .dta in any letter case (2026-11-30:
	// the globs *.dta and *.DTA skipped X.Dta on a case-sensitive system)
	local files : dir `"`directory'"' files "*"
	// name order, not file-system order (2.0.0): the dataset numbering and
	// the Linkage block otherwise differ between ext4 and tmpfs
	local files : list sort files
	foreach f of local files {
		mata: st_local("_isdta", strofreal(strlower(substr(st_local("f"), -4, .)) == ".dta"))
		if !`_isdta' continue
		_datamap_dirfile_ok `"`macval(f)'"'
		if `"`directory'"' != "." {
			file write `fh' `"`directory'/`f'"' _n
		}
		else {
			file write `fh' `"`f'"' _n
		}
	}

	local subdirs : dir `"`directory'"' dirs "*"
	local subdirs : list sort subdirs
	foreach subdir of local subdirs {
		if substr(`"`subdir'"', 1, 1) != "." & `"`subdir'"' != "__pycache__" {
			_datamap_dirfile_ok `"`macval(subdir)'"' directory
			if `"`directory'"' != "." {
				_datamap_recursive_scan `"`directory'/`subdir'"' `fh' `=`depth' + 1'
			}
			else {
				_datamap_recursive_scan `"`subdir'"' `fh' `=`depth' + 1'
			}
		}
	}
	}
	local rc = _rc
	set varabbrev `_varabbrev'
	if `rc' exit `rc'
end

// A file name the scan found is later expanded as a macro, more than once,
// on its way to -use- and into the output: a $ in it was read as a global
// macro (a$b.dta became a.dta, then r(601) named a file that does not
// exist), and a backtick or a double quote cannot round-trip either.  The
// scan stops before anything is written, naming the file.  Other
// characters (<, & ...) are documented, escaped in the output.  A
// subdirectory of a recursive scan follows the same rule (kind directory).
capture program drop _datamap_dirfile_ok
local _drop_rc = _rc
if !inlist(`_drop_rc', 0, 111) exit `_drop_rc'
program define _datamap_dirfile_ok, nclass
	version 16.0
	args f kind
	mata: st_local("_bad", strofreal(strpos(st_local("f"), "$") | ///
		strpos(st_local("f"), char(96)) | strpos(st_local("f"), char(34))))
	if `_bad' & "`kind'" == "directory" {
		display as error `"directory(): cannot scan subdirectory `macval(f)': a directory name holding $, a backtick or a double quote cannot be read as a path here; rename the directory"'
		exit 198
	}
	if `_bad' {
		display as error `"directory(): cannot document `macval(f)': a file name holding $, a backtick or a double quote cannot be read as a path here; rename the file"'
		exit 198
	}
end
