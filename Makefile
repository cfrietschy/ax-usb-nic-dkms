.PHONY: fetch check-upstream unit test package diagnose verify-kernels

fetch:
	bash ./scripts/fetch-upstream.sh

check-upstream:
	bash ./scripts/check-upstream.sh

unit:
	python3 -m unittest discover -s tests -v

test: unit
	bash ./scripts/test-build.sh

package:
	bash ./scripts/build-deb.sh

diagnose:
	bash ./scripts/diagnose.sh

verify-kernels:
	bash ./scripts/verify-kernels.sh
