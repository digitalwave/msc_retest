SUBDIRS = src
dist_doc_DATA = README
EXTRA_DIST = tests/run-tests.sh

# regression tests: compare the tools with the behavior of the @rx operator
check-local:
	$(SHELL) $(top_srcdir)/tests/run-tests.sh $(top_builddir)/src

cppcheck:
	@cppcheck \
		--inline-suppr \
		--enable=warning,style,performance,portability \
		--inconclusive --check-level=exhaustive \
		--template="warning: {file},{line},{severity},{id},{message}" \
		-I . -I src \
		--error-exitcode=1 \
		--std=c++17 \
		--force \
		--verbose .

check-static: cppcheck

