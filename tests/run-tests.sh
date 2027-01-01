#!/bin/sh
#
# Regression tests for pcre4msc2 and pcre4msc3.
#
# Usage: tests/run-tests.sh [directory of the binaries]   (default: src)
#
# Every case compares the tools with the documented behavior of the @rx
# operator in mod_security2 (pcre4msc2) and in libmodsecurity3 (pcre4msc3).

BINDIR="${1:-src}"
MSC2="${BINDIR}/pcre4msc2"
MSC3="${BINDIR}/pcre4msc3"

for b in "${MSC2}" "${MSC3}"; do
    if [ ! -x "${b}" ]; then
        echo "Can't find binary: ${b}" >&2
        exit 2
    fi
done

T=$(mktemp -d) || exit 2
trap 'rm -rf "${T}"' EXIT

PASSED=0
FAILED=0

# expect NAME EXPECTED-SUBSTRING command...
#   the output (stdout + stderr) of the command must contain the substring,
#   and the exit status must be 0 (a crash after the output is a failure)
expect() {
    name="$1"; want="$2"; shift 2
    out=$("$@" 2>&1)
    got=$?
    case "${out}" in
        *"${want}"*)
            if [ "${got}" -eq 0 ]; then
                PASSED=$((PASSED+1))
                return
            fi ;;
    esac
    FAILED=$((FAILED+1))
    echo "FAILED: ${name}"
    echo "    expected: ${want} (exit status 0)"
    echo "    got:      ${out} (exit status ${got})"
}

# expect_error NAME EXPECTED-SUBSTRING command...
#   the command must fail (exit status 1) with the given message
expect_error() {
    name="$1"; want="$2"; shift 2
    out=$("$@" 2>&1)
    got=$?
    case "${out}" in
        *"${want}"*)
            if [ "${got}" -eq 1 ]; then
                PASSED=$((PASSED+1))
                return
            fi ;;
    esac
    FAILED=$((FAILED+1))
    echo "FAILED: ${name}"
    echo "    expected: ${want} (exit status 1)"
    echo "    got:      ${out} (exit status ${got})"
}

# expect_status NAME EXPECTED-STATUS command...
expect_status() {
    name="$1"; want="$2"; shift 2
    "$@" >/dev/null 2>&1
    got=$?
    if [ "${got}" -eq "${want}" ]; then
        PASSED=$((PASSED+1))
    else
        FAILED=$((FAILED+1))
        echo "FAILED: ${name}"
        echo "    expected exit status: ${want}, got: ${got}"
    fi
}

# --- fixtures -------------------------------------------------------------
printf '^$'           > "${T}/p_empty"
printf ''             > "${T}/s_empty"
printf 'b$'           > "${T}/p_dollar"
printf 'b$\r\n'       > "${T}/p_dollar_crlf"
printf 'a\rb'         > "${T}/p_inner_cr"
printf 'a'            > "${T}/s_a"
printf 'ab\ncd'       > "${T}/s_multiline"
printf 'ab\n'         > "${T}/s_newline_end"
printf 'ab'           > "${T}/s_ab"
printf '(a)(b)'       > "${T}/p_capture"
printf 'xxabyy'       > "${T}/s_capture"
printf '(a)|(b)(c)'   > "${T}/p_unset"
printf 'xbc'          > "${T}/s_unset"
printf 'zzz'          > "${T}/p_nomatch"
printf '(a+)+$'       > "${T}/p_redos"
printf 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaab' > "${T}/s_redos"
printf 'a.c'          > "${T}/p_nul"
printf 'a\000c'       > "${T}/s_nul"
printf 'a\\"b'        > "${T}/p_quote"
printf 'a"b'          > "${T}/s_quote"
printf '(a)(a)(a)(a)(a)(a)(a)(a)(a)(a)(a)(a)(a)(a)' > "${T}/p_14groups"
printf '(a)(a)(a)(a)(a)(a)(a)(a)(a)(a)(a)(a)(a)(a)(a)' > "${T}/p_15groups"
printf '(a)(a)(a)(a)(a)(a)(a)(a)(a)(a)(a)(a)(a)(a)(a)(a)(a)' > "${T}/p_17groups"
mkdir "${T}/adir"
printf 'aaaaaaaaaaaaaaaaa' > "${T}/s_17groups"
i=0; : > "${T}/p_100groups"; : > "${T}/s_100groups"
while [ ${i} -lt 100 ]; do
    printf '(a)' >> "${T}/p_100groups"; printf 'a' >> "${T}/s_100groups"; i=$((i+1))
done

# messages of the two engines
M_MATCH1="SUBJECT MATCHED 1 TIME"
NEW_NOMATCH="PCRE2 ERROR NOMATCH"
NEW_LIMIT="PCRE2 ERROR MATCHLIMIT"
NEW_DEPTH="PCRE2 ERROR DEPTHLIMIT"
OLD_NOMATCH="NOT MATCHED"
OLD_LIMIT="MATCH LIMIT"

# --- pcre4msc2, PCRE2 -----------------------------------------------------
# no PCRE2_NOTEMPTY: the empty match is a match
expect "msc2: '^\$' matches the empty subject" "${M_MATCH1}" "${MSC2}" "${T}/p_empty" "${T}/s_empty"
# PCRE2_DOLLAR_ENDONLY, no PCRE2_MULTILINE
expect "msc2: '\$' doesn't match before an inner newline" "${NEW_NOMATCH}" "${MSC2}" "${T}/p_dollar" "${T}/s_multiline"
expect "msc2: '\$' doesn't match before the final newline" "${NEW_NOMATCH}" "${MSC2}" "${T}/p_dollar" "${T}/s_newline_end"
expect "msc2: '\$' matches at the very end" "${M_MATCH1}" "${MSC2}" "${T}/p_dollar" "${T}/s_ab"
# the limits are set without -m / -r too
expect "msc2: default match limit is in effect" "${NEW_LIMIT}" "${MSC2}" "${T}/p_redos" "${T}/s_redos"
# PCRE2 can be built without JIT, then -j is refused
case "$("${MSC2}" -j "${T}/p_capture" "${T}/s_capture" 2>&1)" in
    *"JIT is not available in this PCRE2 library"*)
        expect_status "msc2: -j is refused without JIT" 1 "${MSC2}" -j "${T}/p_capture" "${T}/s_capture" ;;
    *)
        expect "msc2: default match limit is in effect with JIT" "${NEW_LIMIT}" "${MSC2}" -j "${T}/p_redos" "${T}/s_redos" ;;
esac
expect "msc2: match limit recursion" "${NEW_DEPTH}" "${MSC2}" -m 0 -r 5 "${T}/p_redos" "${T}/s_redos"
# more than 15 substrings do not fit into the vector of mod_security2
expect "msc2: 15 substrings fit into the ovector" "SUBJECT MATCHED 15 TIMES" "${MSC2}" "${T}/p_14groups" "${T}/s_17groups"
expect "msc2: 16 substrings do not fit" "OVECTOR OUT OF SPACE" "${MSC2}" "${T}/p_15groups" "${T}/s_17groups"
expect "msc2: too many captures" "OVECTOR OUT OF SPACE" "${MSC2}" "${T}/p_17groups" "${T}/s_17groups"
expect_status "msc2: too many captures with -d" 0 "${MSC2}" -d "${T}/p_17groups" "${T}/s_17groups"
# NUL byte in the subject
expect "msc2: NUL byte in the subject (file)" "${M_MATCH1}" "${MSC2}" "${T}/p_nul" "${T}/s_nul"
expect "msc2: NUL byte in the subject (stdin)" "${M_MATCH1}" sh -c "'${MSC2}' '${T}/p_nul' - < '${T}/s_nul'"
# result messages and captures
expect "msc2: no match has a message" "${NEW_NOMATCH}" "${MSC2}" "${T}/p_nomatch" "${T}/s_capture"
expect "msc2: ovector" "[2, 4, 2, 3, 3, 4]" "${MSC2}" -d "${T}/p_capture" "${T}/s_capture"
expect "msc2: unset group" "[1, 3, -1, -1, 1, 2, 2, 3]" "${MSC2}" -d "${T}/p_unset" "${T}/s_unset"
# Apache config parser removes the backslash before the quote
expect "msc2: escaped quote in the pattern" "${M_MATCH1}" "${MSC2}" "${T}/p_quote" "${T}/s_quote"
expect "msc2: CRLF at the end of the pattern" "${M_MATCH1}" "${MSC2}" "${T}/p_dollar_crlf" "${T}/s_ab"
expect "msc2: the pattern ends at the first CR" "${M_MATCH1}" "${MSC2}" "${T}/p_inner_cr" "${T}/s_a"
# statistics
expect "msc2: statistics with 2 runs" "Median" "${MSC2}" -n 2 "${T}/p_capture" "${T}/s_capture"
expect "msc2: statistics with 3 runs" "Median" "${MSC2}" -n 3 "${T}/p_capture" "${T}/s_capture"
# arguments
expect_status "msc2: -m needs a number" 1 "${MSC2}" -m 12x "${T}/p_capture" "${T}/s_capture"
expect_status "msc2: -r needs a number" 1 "${MSC2}" -r x "${T}/p_capture" "${T}/s_capture"
expect_status "msc2: -n needs a positive number" 1 "${MSC2}" -n 0 "${T}/p_capture" "${T}/s_capture"
expect_status "msc2: -n needs a whole number" 1 "${MSC2}" -n 2x "${T}/p_capture" "${T}/s_capture"
expect_status "msc2: -t needs a positive number" 1 "${MSC2}" -t abc "${T}/p_capture" "${T}/s_capture"
expect_status "msc2: -t needs a whole number" 1 "${MSC2}" -t 5s "${T}/p_capture" "${T}/s_capture"
# a long run without the limits, so this doesn't depend on the resolution of the clock
expect_status "msc2: -t, time limit exceeded" 1 "${MSC2}" -m 0 -r 0 -t 0.000001 "${T}/p_redos" "${T}/s_redos"
expect_status "msc2: -t, time limit not exceeded" 0 "${MSC2}" -t 100 "${T}/p_capture" "${T}/s_capture"
expect_status "msc2: big match limit is accepted" 0 "${MSC2}" -m 500000 "${T}/p_capture" "${T}/s_capture"
expect_status "msc2: missing pattern file" 1 "${MSC2}" "${T}/nonexistent" "${T}/s_capture"
expect_status "msc2: missing subject file" 1 "${MSC2}" "${T}/p_capture" "${T}/nonexistent"
expect_status "msc2: directory as pattern file" 1 "${MSC2}" "${T}/adir" "${T}/s_capture"
expect_status "msc2: directory as subject file" 1 "${MSC2}" "${T}/p_capture" "${T}/adir"

# --- pcre4msc3, PCRE2 -----------------------------------------------------
expect "msc3: '^\$' matches the empty subject" "${M_MATCH1}" "${MSC3}" "${T}/p_empty" "${T}/s_empty"
# PCRE2_MULTILINE is the default of libmodsecurity3
expect "msc3: '\$' matches before an inner newline" "${M_MATCH1}" "${MSC3}" "${T}/p_dollar" "${T}/s_multiline"
expect "msc3: -e turns on DOLLAR_ENDONLY" "${NEW_NOMATCH}" "${MSC3}" -e "${T}/p_dollar" "${T}/s_multiline"
expect "msc3: -e, final newline" "${NEW_NOMATCH}" "${MSC3}" -e "${T}/p_dollar" "${T}/s_newline_end"
expect "msc3: CRLF at the end of the pattern" "${M_MATCH1}" "${MSC3}" "${T}/p_dollar_crlf" "${T}/s_ab"
expect "msc3: the pattern ends at the first CR" "${M_MATCH1}" "${MSC3}" "${T}/p_inner_cr" "${T}/s_a"
expect "msc3: default match limit is in effect" "${NEW_LIMIT}" "${MSC3}" "${T}/p_redos" "${T}/s_redos"
expect "msc3: NUL byte in the subject (file)" "${M_MATCH1}" "${MSC3}" "${T}/p_nul" "${T}/s_nul"
expect "msc3: NUL byte in the subject (stdin)" "${M_MATCH1}" sh -c "'${MSC3}' '${T}/p_nul' - < '${T}/s_nul'"
expect "msc3: no match has a message" "${NEW_NOMATCH}" "${MSC3}" "${T}/p_nomatch" "${T}/s_capture"
expect "msc3: ovector" "[2, 4, 2, 3, 3, 4]" "${MSC3}" -d "${T}/p_capture" "${T}/s_capture"
# there is no collision between the number of captures and the error codes
expect "msc3: 100 groups" "SUBJECT MATCHED 101 TIMES" "${MSC3}" "${T}/p_100groups" "${T}/s_100groups"
expect "msc3: statistics with 2 runs" "Median" "${MSC3}" -n 2 "${T}/p_capture" "${T}/s_capture"
expect "msc3: statistics with 3 runs" "Median" "${MSC3}" -n 3 "${T}/p_capture" "${T}/s_capture"
expect_status "msc3: -m needs a number" 1 "${MSC3}" -m 12x "${T}/p_capture" "${T}/s_capture"
expect_error "msc3: -m needs an argument" "Option -m requires an argument" "${MSC3}" -m
expect_status "msc3: -n needs a positive number" 1 "${MSC3}" -n 0 "${T}/p_capture" "${T}/s_capture"
expect_status "msc3: -n needs a whole number" 1 "${MSC3}" -n 2x "${T}/p_capture" "${T}/s_capture"
expect_status "msc3: -t needs a positive number" 1 "${MSC3}" -t abc "${T}/p_capture" "${T}/s_capture"
expect_status "msc3: -t needs a whole number" 1 "${MSC3}" -t 5s "${T}/p_capture" "${T}/s_capture"
expect_status "msc3: -t, time limit exceeded" 1 "${MSC3}" -m 0 -t 0.000001 "${T}/p_redos" "${T}/s_redos"
expect_status "msc3: -t, time limit not exceeded" 0 "${MSC3}" -t 100 "${T}/p_capture" "${T}/s_capture"
expect_status "msc3: missing pattern file" 1 "${MSC3}" "${T}/nonexistent" "${T}/s_capture"
expect_status "msc3: missing subject file" 1 "${MSC3}" "${T}/p_capture" "${T}/nonexistent"
expect_status "msc3: directory as pattern file" 1 "${MSC3}" "${T}/adir" "${T}/s_capture"
expect_status "msc3: directory as subject file" 1 "${MSC3}" "${T}/p_capture" "${T}/adir"

# --- old PCRE engine, if the tools were built with it -----------------------
# skip them only if the tool says that the engine is missing: any other
# failure of the -1 option must be reported by the tests below
case "$("${MSC2}" -1 "${T}/p_capture" "${T}/s_capture" 2>&1)" in
    *"OLD PCRE engine is not available"*) HAVE_OLD_PCRE=0 ;;
    *) HAVE_OLD_PCRE=1 ;;
esac
if [ "${HAVE_OLD_PCRE}" -eq 1 ]; then
    expect "msc2 -1: '^\$' matches the empty subject" "${M_MATCH1}" "${MSC2}" -1 "${T}/p_empty" "${T}/s_empty"
    expect "msc2 -1: '\$' doesn't match before an inner newline" "${OLD_NOMATCH}" "${MSC2}" -1 "${T}/p_dollar" "${T}/s_multiline"
    expect "msc2 -1: default match limit is in effect" "${OLD_LIMIT}" "${MSC2}" -1 "${T}/p_redos" "${T}/s_redos"
    expect "msc2 -1: too many captures" "OVECTOR OUT OF SPACE" "${MSC2}" -1 "${T}/p_17groups" "${T}/s_17groups"
    expect "msc2 -1: NUL byte in the subject" "${M_MATCH1}" "${MSC2}" -1 "${T}/p_nul" "${T}/s_nul"
    expect "msc2 -1: unset group" "[1, 3, -1, -1, 1, 2, 2, 3]" "${MSC2}" -1 -d "${T}/p_unset" "${T}/s_unset"
    expect "msc3 -1: '\$' matches before an inner newline" "${M_MATCH1}" "${MSC3}" -1 "${T}/p_dollar" "${T}/s_multiline"
    expect "msc3 -1: -e turns on DOLLAR_ENDONLY" "${OLD_NOMATCH}" "${MSC3}" -1 -e "${T}/p_dollar" "${T}/s_multiline"
    expect "msc3 -1: default match limit is in effect" "${OLD_LIMIT}" "${MSC3}" -1 "${T}/p_redos" "${T}/s_redos"
    expect "msc3 -1: no match has a message" "${OLD_NOMATCH}" "${MSC3}" -1 "${T}/p_nomatch" "${T}/s_capture"
else
    echo "Old PCRE engine is not available, skipping its tests."
    expect_status "msc2: -1 is refused without the old engine" 1 "${MSC2}" -1 "${T}/p_capture" "${T}/s_capture"
    expect_status "msc3: -1 is refused without the old engine" 1 "${MSC3}" -1 "${T}/p_capture" "${T}/s_capture"
fi

echo "Tests passed: ${PASSED}, failed: ${FAILED}"
if [ "${FAILED}" -ne 0 ]; then
    exit 1
fi
exit 0
