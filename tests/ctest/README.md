# cmocka's own test suite in the guest

`run-cmocka.sh <image dir> <work dir> [--fixed]` clones cmocka 2.0.3 (released on 2026-12-01), builds the library and its 90 tests for QNX 8.0 aarch64 with `qnx-hvf cmake`, boots the image if no guest is running, and runs the suite with `qnx-hvf ctest -j4 --output-junit junit.xml`. ctest runs on the Mac; each test program runs in the guest through `qnx-hvf exec`, and the variables cmocka's tests set (`CMOCKA_MESSAGE_OUTPUT` and others) go along through `QNX_HVF_PASS_ENV`. The guest mounts the source and build directories at their Mac paths over NFS (QNX's `fs-nfs3` and `bin/qnx-hvf-nfsd` on the Mac), so the test programs run from the build directory without being copied.

## Result on 2026-12-02

| cmocka | Passed | Failed | ctest time | Whole script | Output |
|---|---|---|---|---|---|
| 2.0.3 as released | 89 of 90 | `test_stop_fail` | 18 s | 60 s: clone, build, boot, tests, shutdown | [`run-released.txt`](results-2026-12-02/run-released.txt), [`junit-released.xml`](results-2026-12-02/junit-released.xml) |
| 2.0.3 + `cmocka-symbolvalue.patch` | 90 of 90 | none | 18 s | 30 s: rebuild of one file, boot, tests, shutdown | [`run-fixed.txt`](results-2026-12-02/run-fixed.txt), [`junit-fixed.xml`](results-2026-12-02/junit-fixed.xml) |

One test, `test_log`, takes 18 to 20 s by itself; the other 89 finish while it runs.

`test_stop_fail` died with SIGSEGV in the guest. cmocka catches the signal itself, so no core was left; `qnx-hvf gdb ./test_stop_fail -batch -ex run -ex bt` stopped at the fault (two frames, shortened, from [`gdb-test_stop_fail.txt`](results-2026-12-02/gdb-test_stop_fail.txt)):

```
#4  vcmocka_print_error (format="%s:%zu: note: remaining item was declared here\n") at cmocka.c:3909
#6  check_for_leftover_values (error_message="Has remaining non-returned values", number_of_symbol_names=1) at cmocka.c:1131
```

`check_for_leftover_values()` reads every leftover value as a `SourceLocation`. The parameter-check events start with their location, but since commit 5ad69f2 (2023-01-29, type checks for `will_return`) a `SymbolValue` starts with the value's type name. The note therefore prints the type name as the file and the location's file pointer as the line. For `will_return()` without a type the name is NULL, and C leaves `%s` of a null pointer undefined; in the guest the test stopped there.

The same test passes on macOS, with a wrong note ([`macos-test_stop_fail.txt`](results-2026-12-02/macos-test_stop_fail.txt)):

```
[  ERROR   ] --- Has remaining non-returned values: mock_test_b_will_return
(null):4342826991: note: remaining item was declared here
```

[`cmocka-symbolvalue.patch`](results-2026-12-02/cmocka-symbolvalue.patch) moves `location` to the front of `SymbolValue`, like the other event structs. With it the note reads `tests/test_stop_fail.c:53` on macOS, and all 90 tests pass in the guest.

## Coverage

`run-cmocka.sh <image dir> <work dir> --fixed --coverage` builds the same tree with gcov counters and runs `qnx-hvf ctest --coverage`: the tests write their counters through the mount straight into the build directory, and gcovr reads them with the SDP's `ntoaarch64-gcov`. On 2026-12-02, 90 of 90 tests passed, and they ran 1,734 of the 1,964 lines of `src/cmocka.c` (88%), 4,500 of 4,809 lines with the tests and examples (94%), and 945 of 1,326 branches (71%). The whole script took 60 s ([`run-fixed-coverage.txt`](results-2026-12-02/run-fixed-coverage.txt), [`coverage-fixed.txt`](results-2026-12-02/coverage-fixed.txt), [`coverage-fixed.xml`](results-2026-12-02/coverage-fixed.xml) in Cobertura format).

## Files

- `run-cmocka.sh`: the run above.
- `results-2026-12-02/run-released.txt`, `run-fixed.txt`: the script's whole output, build and ctest, for both runs.
- `results-2026-12-02/junit-released.xml`, `junit-fixed.xml`: the JUnit reports ctest wrote (90 test cases each; the failing case carries the test's output).
- `results-2026-12-02/gdb-test_stop_fail.txt`, `macos-test_stop_fail.txt`, `cmocka-symbolvalue.patch`.
- `results-2026-12-02/run-fixed-coverage.txt`, `coverage-fixed.txt`, `coverage-fixed.xml`: the coverage run.

Paths under the build machine's scratch directory are shown as `<work>`.

Four tests run at once (`-j4`) and every test program links the library, so they all add to the same `.gcda` files of `src/cmocka.c` through the mount. A run that copied the programs into the guest's `/tmp` and brought the counters back gave the same count on every line, except three lines of a time-difference helper that run only when the nanosecond part of a test's end time is smaller than that of its start time.
