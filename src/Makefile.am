AM_CXXFLAGS = -Wall -g -O0 -std=c++11 -fPIC
AM_CFLAGS = -Wall -g -O0
AM_LDFLAGS= $(PCRE2_LDFLAGS) $(PCRE_OLD_LDFLAGS)

bin_PROGRAMS = pcre4msc2 pcre4msc3

pcre4msc2_SOURCES = msc2.c regexutils.c regexutils.h
pcre4msc2_CFLAGS = $(AM_CFLAGS)

pcre4msc3_SOURCES = msc3.cc regex.cc regex.h regexutils.c regexutils.h
pcre4msc3_CXXFLAGS = $(AM_CXXFLAGS)


