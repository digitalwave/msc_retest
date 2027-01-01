/*
 * regexutils.h
 */

#ifndef _REGEXUTILS_H
#define _REGEXUTILS_H

#include "config.h"

#ifdef WITH_OLD_PCRE
#include <pcre.h>
#endif /* WITH_OLD_PCRE */
#define PCRE2_CODE_UNIT_WIDTH 8
#include <pcre2.h>
#include <string.h>
#include <stdlib.h>
#include <errno.h>
#include <sys/stat.h>
#include <stdio.h>

#ifdef __cplusplus
extern "C" void translate_error(int, int, char *, size_t);
extern "C" int compare_ld (const void *, const void *);
extern "C" long double calc_std_deviation(const long double *, const int, const long double);
extern "C" void show_stat(long double *, int);
#else
void translate_error(int, int, char *, size_t);
void show_stat(long double *, int);
#endif

#include <time.h>
#include <limits.h>

/*
 * Strict parsers for the numeric command line arguments: the whole
 * argument must be a number and it must be in the given range.
 * Return value is 0 on success, -1 otherwise.
 */
static inline int parse_int_arg(const char *arg, long min, long max, int *result) {
    char *end = NULL;
    long val;

    if (arg == NULL || *arg == '\0') {
        return -1;
    }
    errno = 0;
    val = strtol(arg, &end, 10);
    if (errno != 0 || end == arg || *end != '\0' || val < min || val > max) {
        return -1;
    }
    *result = (int)val;
    return 0;
}

/*
 * A directory can be opened for reading, but the read fails: the tools
 * would continue with an empty pattern or subject.
 */
static inline int is_directory(const char *path) {
    struct stat st;

    return (path != NULL && stat(path, &st) == 0 && S_ISDIR(st.st_mode)) ? 1 : 0;
}

/* accepts only a positive, finite value */
static inline int parse_positive_float_arg(const char *arg, float *result) {
    char *end = NULL;
    double val;

    if (arg == NULL || *arg == '\0') {
        return -1;
    }
    errno = 0;
    val = strtod(arg, &end);
    if (errno != 0 || end == arg || *end != '\0' || !(val > 0.0) || val > 1.0e9) {
        return -1;
    }
    *result = (float)val;
    if (!(*result > 0.0f)) {
        return -1;
    }
    return 0;
}

#define RESET       "\033[0m"
#define GREEN       "\033[32m"          /* Green */
#define BOLDGREEN   "\033[1m\033[32m"   /* Bold Green */

// https://gist.github.com/diabloneo/9619917#gistcomment-3364033
static inline void timespec_diff(const struct timespec *a, const struct timespec *b, struct timespec *result) {
    result->tv_sec  = a->tv_sec  - b->tv_sec;
    result->tv_nsec = a->tv_nsec - b->tv_nsec;
    if (result->tv_nsec < 0) {
        --result->tv_sec;
        result->tv_nsec += 1000000000L;
    }
}

#endif
