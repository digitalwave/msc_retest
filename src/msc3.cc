#include <list>
#include <iostream>
#include <iomanip>
#include <fstream>
#include <iterator>
#include <unistd.h>
#include <ctype.h>
#include <limits.h>
#include "regex.h"

void showhelp(const char * name) {
    std::cout << "Use: " << name << " [OPTIONS] patternfile subjectfile" << std::endl;
    std::cout << std::endl;
    std::cout << "You can pass subject through stdin, just give the '-' as subjectfile or leave it" << std::endl;
    std::cout << std::endl;
    std::cout << "OPTIONS:" << std::endl;
    std::cout << "\t-h\tThis help" << std::endl;
    std::cout << "\t-n N\titerate pcre_regex as Nth times. Default value is 1." << std::endl;
    std::cout << "\t-t T\tExpects a float value; if the (last) pcre_exec time is greater than this," << std::endl;
    std::cout << "\t    \tthe exit status of program will non-zero." << std::endl;
    std::cout << "\t-m M\tSet value M for the match limit (SecPcreMatchLimit). Default value is 1000," << std::endl;
    std::cout << "\t    \t0 means the directive is not set (default of the PCRE library)." << std::endl;
    std::cout << "\t-q\tDon't show match details and timing." << std::endl;
#ifdef WITH_OLD_PCRE
    std::cout << "\t-1  \tuse OLD PCRE engine." << std::endl;
#endif
    std::cout << "\t-e  \tUse DOLLAR_ENDONLY instead of MULTILINE, like a libmodsecurity3" << std::endl;
    std::cout << "\t    \twhich was built with --enable-regex-dollar-endonly." << std::endl;
    std::cout << "\t-d  \tShow detailed information." << std::endl;
    std::cout << std::endl;
}

int main(int argc, char ** argv) {
    RegexBase *re;
    char rcerror[100] = "";
    char * patternfile = NULL, * subjectfile = NULL;
    int c;   // getopt() returns int; `char` is unsigned on several platforms
    int icnt = 1, rc = 0;
    float time_limit = 0.0;
    int debuglevel = 0;  // may be later we can use different level...
    char stdinname[] = "-";
    int use_old_pcre = 0;
    int match_limit = 1000;
    int quiet = 0;
    bool multiline = true;   // default of libmodsecurity3
    int exit_status = EXIT_SUCCESS;

    struct timespec ts_before, ts_after, ts_diff;
    std::vector<long double> ld_diffs;

    if (argc < 2) {
      showhelp(argv[0]);
      return EXIT_FAILURE;
    }

    while ((c = getopt (argc, argv, "hn:m:t:de1q")) != -1) {
        switch (c) {
            case 'h':
                showhelp(argv[0]);
                return EXIT_SUCCESS;
            case 'm':
                if (parse_int_arg(optarg, 0, INT_MAX, &match_limit) != 0) {
                    std::cerr << "Ohh... Try to pass for '-m' an integer between 0 and " << INT_MAX << std::endl;
                    return EXIT_FAILURE;
                }
                break;
            case 'n':
                if (parse_int_arg(optarg, 1, INT_MAX, &icnt) != 0) {
                    std::cerr << "Ohh... Try to pass for '-n' an integer between 1 and " << INT_MAX << std::endl;
                    return EXIT_FAILURE;
                }
                break;
            case 't':
                if (parse_positive_float_arg(optarg, &time_limit) != 0) {
                    fprintf(stderr, "Ohh... Time limit should be positive value.\n");
                    return EXIT_FAILURE;
                }
                break;
            case 'd':
                debuglevel = 1;
                break;
            case 'e':
                multiline = false;
                break;
#ifdef WITH_OLD_PCRE
            case '1':
                use_old_pcre = 1;
                break;
#else
            case '1':
                fprintf(stderr, "OLD PCRE engine is not available.\n");
                return EXIT_FAILURE;
#endif
            case 'q':
                quiet = 1;
                break;
            case '?':
                if (optopt == 'n' || optopt == 'm' || optopt == 't') {
                    std::cerr << "Option -" << (char)optopt << " requires an argument." << std::endl;
                }
                else if (isprint (optopt)) {
                    std::cerr << "Unknown option `-" << (char)optopt << "'." << std::endl;
                }
                else {
                    std::cerr << "Unknown option character `\\x" << std::hex << optopt << std::dec << "'." << std::endl;
                }
                return EXIT_FAILURE;
            default:
                abort ();
        }
    }

    for (int i = optind; i < argc; i++) {
        if (patternfile == NULL) {
            patternfile = argv[i];
        }
        else {
            if (subjectfile == NULL) {
                subjectfile = argv[i];
            }
        }
    }

    if (subjectfile == NULL) {
        subjectfile = stdinname;
    }

    if (patternfile == NULL) {
        showhelp(argv[0]);
        return EXIT_FAILURE;
    }

#ifdef WITH_OLD_PCRE
    if (use_old_pcre == 1) {
        debugvalue(debuglevel, std::string("PCRE"), std::string("OLD"));
    }
    else {
#endif
        debugvalue(debuglevel, std::string("PCRE"), std::string("NEW"));
#ifdef WITH_OLD_PCRE
    }
#endif

    // read pattern
    std::ifstream pattf(patternfile);
    std::string pattern;
    if (pattf && !is_directory(patternfile)) {
        getline(pattf, pattern);
        // the pattern is one line: it ends at the first CR too (eg. the
        // CRLF line ending), as in pcre4msc2
        size_t crpos = pattern.find('\r');
        if (crpos != std::string::npos) {
            pattern.erase(crpos);
        }
    }
    else {
        std::cerr << "Can't open file: " << patternfile << std::endl;
        return EXIT_FAILURE;
    }

    debugvalue(debuglevel, std::string("PATTERN"), pattern);

    std::string subject;
    // read subject
    //   if filename was given
    if (strcmp(subjectfile, "-") != 0) {
        std::ifstream subjf(subjectfile);
        if (subjf && !is_directory(subjectfile)) {
            subject.assign((std::istreambuf_iterator<char>(subjf)),
                                (std::istreambuf_iterator<char>()));
        }
        else {
            std::cerr << "Can't open file: " << subjectfile << std::endl;
            return EXIT_FAILURE;
        }
    }
    //   or read from stdin
    else {
      // don't skip the whitespace while reading
      std::cin >> std::noskipws;
      // use stream iterators to copy the stream to a string
      std::istream_iterator<char> it(std::cin);
      std::istream_iterator<char> end;
      subject.assign(it, end);
    }

    debugvalue(debuglevel, std::string("SUBJECT"), subject);

    re = nullptr;

#ifdef WITH_OLD_PCRE
    if (use_old_pcre == 1) {
        re = new Regex(pattern, debuglevel, false, multiline);
    }
    else {
#endif
        re = new Regexv2(pattern, debuglevel, false, multiline);
#ifdef WITH_OLD_PCRE
    }
#endif

    std::vector<SMatchCapture> captures;

    ts_diff.tv_sec  = 0;
    ts_diff.tv_nsec = 0;

    for(int i = 0; i < icnt; i++) {

        re->m_retList.clear();

        ts_diff.tv_sec  = 0;
        ts_diff.tv_nsec = 0;

        clock_gettime(CLOCK_MONOTONIC, &ts_before);

        captures.clear();
        RegexResult res = re->searchOneMatch(subject, captures, match_limit);
        rc = captures.size();

        clock_gettime(CLOCK_MONOTONIC, &ts_after);
        timespec_diff(&ts_after, &ts_before, &ts_diff);

        // report the errors after the measurement, the output is not part of it;
        // libmodsecurity3 handles these cases as "no match" and logs the error
        if (res != RegexResult::Ok) {
            if (res == RegexResult::ErrorMatchLimit) {
                std::cerr << "Error: Match limit was reached." << std::endl;
            } else {
                std::cerr << "Error: An error occurred during regex execution." << std::endl;
            }
        }
        // there is no capture: this means no match, or the match limit
        // was reached; pass the right code for the message
        if (rc == 0) {
            rc = -1;
            if (res == RegexResult::ErrorMatchLimit) {
#ifdef WITH_OLD_PCRE
                rc = (use_old_pcre == 1) ? PCRE_ERROR_MATCHLIMIT : PCRE2_ERROR_MATCHLIMIT;
#else
                rc = PCRE2_ERROR_MATCHLIMIT;
#endif
            }
        }
        translate_error(use_old_pcre, rc, rcerror, sizeof(rcerror));
        if (res == RegexResult::ErrorOther) {
            // not a "no match": the engine returned an other error
            snprintf(rcerror, sizeof(rcerror), "REGEX ERROR");
        }
        debugvalue(debuglevel, std::string("RESULT"), std::string(""));
        if (quiet == 0) {
            std::cout << patternfile << " - time elapsed: " << ts_diff.tv_sec << "." << std::fixed << std::setfill('0') << std::setw(9) << ts_diff.tv_nsec << ", match value: " << rcerror << std::endl;
        }
        if (icnt > 1) {
            ld_diffs.push_back(ts_diff.tv_sec + (ts_diff.tv_nsec/1000000000.0));
        }
    }

    if (icnt > 1) {
        show_stat(ld_diffs.data(), (int)ld_diffs.size());
    }

    // show captured substrings if debug was set
    if (debuglevel == 1) {
        debugvalue(debuglevel, "CAPTURES", "");

        for (const SMatchCapture& capture : captures) {
            const std::string capture_substring(subject.substr(capture.m_offset, capture.m_length));
            std::string subpatt = "";
            if (capture.m_offset > 0) {
                subpatt += subject.substr(0, capture.m_offset);
            }
            subpatt += BOLDGREEN + capture_substring + RESET;
            if (capture.m_offset + capture_substring.size() < subject.size()) {
                subpatt += subject.substr(capture.m_offset + capture_substring.size());
            }
            std::cout << subpatt << std::endl;
        }

        debugvalue(debuglevel, "OVECTOR", "");
        std::cout << "[";
        size_t si = 0;
        for(auto const& capture: captures) {
            const std::string capture_substring(subject.substr(capture.m_offset, capture.m_length));
            std::cout << capture.m_offset << ", " << capture.m_offset + capture_substring.size() << ((si++ < captures.size()-1) ? ", " : "");
        }
        std::cout << "]" << std::endl;
    }
    // end debug

    if (time_limit > 0.0) {
        if (((double)ts_diff.tv_sec + ((double)(ts_diff.tv_nsec))/1000000000.0) > time_limit) {
            exit_status = EXIT_FAILURE;
        }
    }

    delete(re);

    return exit_status;
}

