* test_statashiny.do -- regression and smoke tests for statashiny
*
* Run from the repository folder (or a copy of it), so the source ado-file
* is found before any installed copy:
*     cd <repo>
*     do test_statashiny.do
* Every HTML file the tests write goes to a scratch folder under c(tmpdir).
* The do-file ends with an error if any check fails.

version 16
set varabbrev off
clear all
adopath ++ "`c(pwd)'"
which statashiny

local srcdir "`c(pwd)'"
local work "`c(tmpdir)'/statashiny_test_`=clock("$S_DATE $S_TIME", "DMYhms")'"
capture mkdir "`work'"
quietly cd "`work'"

global T_pass = 0
global T_fail = 0
capture program drop _t_check
program define _t_check
    args ok what
    if `ok' {
        global T_pass = $T_pass + 1
        di as txt "  PASS  `what'"
    }
    else {
        global T_fail = $T_fail + 1
        di as error "  FAIL  `what'"
    }
end

* count occurrences of text in a file (Mata, so quotes and $ in the
* searched text are not expanded)
capture mata: mata drop _t_slurp() _t_count() _t_same()
mata:
string scalar _t_slurp(string scalar path)
{
    real scalar fh, n
    string scalar s
    fh = fopen(path, "r")
    fseek(fh, 0, 1)
    n = ftell(fh)
    fseek(fh, 0, -1)
    s = (n > 0 ? fread(fh, n) : "")
    fclose(fh)
    return(s)
}
real scalar _t_count(string scalar path, string scalar needle)
{
    string scalar s
    if (!fileexists(path)) return(-1)
    s = _t_slurp(path)
    return((strlen(s) - strlen(subinstr(s, needle, ""))) / strlen(needle))
}
// 1 when both files exist and are byte-identical
real scalar _t_same(string scalar a, string scalar b)
{
    if (!fileexists(a) | !fileexists(b)) return(0)
    return(_t_slurp(a) == _t_slurp(b))
}
end

* ---------------------------------------------------------------------------
* 1. Regression (1.5.5): output(table) without vars() uses every variable
*    in memory.  Before, -build- stopped with r(111) and -toggles- with
*    "varlist required" (r(100)).
* ---------------------------------------------------------------------------
di as txt _n "1. output(table) without vars()"
sysuse auto, clear
local K = c(k)

statashiny, title("No vars") replace
capture noisily statashiny t1, output(table) label("Auto")
_t_check "(_rc == 0)" "register a table without vars()"
capture noisily statashiny, build export("novars.html")
_t_check "(_rc == 0)" "build a table registered without vars() (was r(111))"
mata: st_numscalar("r_n", _t_count("novars.html", "{ title: "))
_t_check "(r_n == `K')" "table has one column per variable in memory (`K')"
mata: st_numscalar("r_n", _t_count("novars.html", "{ title: '" + st_varlabel("make") + "' }"))
_t_check "(r_n == 1)" "first column carries the variable label of make"
mata: st_numscalar("r_n", _t_count("novars.html", "'AMC Concord'"))
_t_check "(r_n == 1)" "string values of make are written"

statashiny, title("No vars, toggles") replace
capture noisily statashiny t2, output(table) label("Auto") toggles
_t_check "(_rc == 0)" "toggles without vars() (was r(100) varlist required)"
capture noisily statashiny, build export("novars_toggles.html")
_t_check "(_rc == 0)" "build with toggles and no vars()"
mata: st_numscalar("r_n", _t_count("novars_toggles.html", "id=" + char(34) + "toggle_t2_"))
_t_check "(r_n == `K')" "one toggle checkbox per variable (`K')"

* same result as naming every variable
statashiny, title("No vars") replace
statashiny t1, output(table) label("Auto") vars(_all)
statashiny, build export("allvars.html")
mata: st_numscalar("r_n", _t_same("novars.html", "allvars.html"))
_t_check "(r_n == 1)" "no vars() writes the same page as vars(_all)"

* the legacy subcommands take the same default
statashiny, title("No vars") replace
statashiny output_table, id(t1) label("Auto")
statashiny data_from_memory, id(t1)
capture noisily statashiny, build export("legacy.html")
_t_check "(_rc == 0)" "legacy data_from_memory without vars()"
mata: st_numscalar("r_n", _t_count("legacy.html", "{ title: "))
_t_check "(r_n == `K')" "legacy path: one column per variable in memory"
mata: st_numscalar("r_n", _t_same("novars.html", "legacy.html"))
_t_check "(r_n == 1)" "legacy path writes the same page"

* vars() given: unchanged
statashiny, title("Some vars") replace
statashiny t3, output(table) label("Auto") vars(make price)
statashiny, build export("somevars.html")
mata: st_numscalar("r_n", _t_count("somevars.html", "{ title: "))
_t_check "(r_n == 2)" "vars(make price) still writes two columns"

* no variables loaded: a clear error at registration that names vars()
clear
statashiny, title("Empty") replace
capture noisily statashiny t4, output(table) label("Nothing")
_t_check "(_rc == 111)" "no data in memory: error r(111) at registration"
local ok = (`"$S_table_list"' == "")
_t_check "`ok'" "no data in memory: nothing registered"

* ---------------------------------------------------------------------------
* 1b. Display formats, plain numbers in the cells, and an earlier page kept
* ---------------------------------------------------------------------------
di as txt _n "1b. display formats and replacing a page"
clear
input str2 id float x double d long n byte g
"a" 19.8 24465 4099 1
"b" 6072.4228515625 24466 15906 2
"c" . . . .
end
format d %td
format n %8.0gc
format x %9.2f
label define g 1 "One" 2 "Two"
label values g g
statashiny, title("Formats") replace
statashiny t5, output(table) label("Formats")
capture noisily statashiny, build export("formats.html")
_t_check "(_rc == 0)" "build a table with formats"
mata: st_numscalar("r_n", _t_count("formats.html", "['a', 19.8, 24465, 4099, 'One', ],['b', 6072.423, 24466, 15906, 'Two', ],['c', null, null, null, null, ]"))
_t_check "(r_n == 1)" "cells hold plain numbers"
mata: st_numscalar("r_n", _t_count("formats.html", "[24465,'25dec2026'],[24466,'26dec2026'],"))
_t_check "(r_n == 1)" "dates are shown in their format"
mata: st_numscalar("r_n", _t_count("formats.html", "[4099,'4,099'],[15906,'15,906'],"))
_t_check "(r_n == 1)" "commas from the display format"
mata: st_numscalar("r_n", _t_count("formats.html", "[6072.423,'6072.42'],"))
_t_check "(r_n == 1)" "decimals from the display format"
copy "formats.html" "formats_before.html", replace
drop d
capture noisily statashiny, build export("formats.html")
_t_check "(_rc == 111)" "a table variable that is gone: r(111)"
mata: st_numscalar("r_n", _t_same("formats.html", "formats_before.html"))
_t_check "(r_n == 1)" "the earlier page is unchanged"
clear
set obs 1201
gen double z = _n/3
statashiny, title("Many") replace
statashiny t6, output(table) label("Many")
statashiny, build export("many.html")
mata: st_numscalar("r_n", _t_count("many.html", "[0.3333333333333333148,'.33333333'],"))
_t_check "(r_n == 1)" "many distinct values: first pair"
mata: st_numscalar("r_n", _t_count("many.html", "'400'],])") + _t_count("many.html", "'400.33333'],])"))
_t_check "(r_n == 1)" "many distinct values: list is closed"

* ---------------------------------------------------------------------------
* 2. Smoke test: every example block in statashiny.sthlp runs and builds.
*    The blocks between {cmd} and {txt}{hline} are copied into do-files
*    verbatim, with a trailing -open- dropped so no browser starts.
* ---------------------------------------------------------------------------
di as txt _n "2. help-file examples"
capture mata: mata drop _t_examples()
mata:
real scalar _t_examples(string scalar help, string scalar outstem)
{
    real scalar fh, inblk, n, oh
    string scalar line
    fh = fopen(help, "r")
    inblk = 0
    n = 0
    oh = .
    while ((line = fget(fh)) != J(0, 0, "")) {
        if (line == "{cmd}") {
            n++
            if (fileexists(outstem + strofreal(n) + ".do")) unlink(outstem + strofreal(n) + ".do")
            oh = fopen(outstem + strofreal(n) + ".do", "w")
            inblk = 1
            continue
        }
        if (inblk & line == "{txt}{hline}") {
            fclose(oh)
            inblk = 0
            continue
        }
        if (inblk) {
            line = ustrregexra(line, "[ ]+open[ ]*$", "")
            fput(oh, line)
        }
    }
    fclose(fh)
    return(n)
}
end
mata: st_numscalar("r_nex", _t_examples(st_local("srcdir") + "/statashiny.sthlp", st_local("work") + "/helpex"))
_t_check "(r_nex == 7)" "found the 7 example blocks in the help file"
forvalues j = 1/`=r_nex' {
    capture erase "statashiny_dashboard.html"
    capture erase "mytable.html"
    capture noisily do "`work'/helpex`j'.do"
    local rc = _rc
    capture confirm file "statashiny_dashboard.html"
    local f1 = (_rc == 0)
    capture confirm file "mytable.html"
    local f2 = (_rc == 0)
    _t_check "(`rc' == 0 & (`f1' | `f2'))" "help example block `j' runs and writes its page"
}

* ---------------------------------------------------------------------------
quietly cd "`srcdir'"
di as txt _n "statashiny tests: $T_pass passed, $T_fail failed"
if $T_fail > 0 {
    di as error "statashiny tests FAILED"
    exit 9
}
