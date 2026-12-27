# "Run Tests" looks stuck while cnativeapi is compiled

**Date:** 2026-12-27

## Question

Right click on the `test` folder in VS Code, then "Run Tests": nothing seems to start. Is it because the folders inside `test` do not match those of `lib`?

## Answer (summary)

- The folders are not the cause. "Run Tests" accepts every file inside `test/` whose name ends with `_test.dart`.
- The tests wait for a build. `window_manager` 0.7 depends on `cnativeapi`, whose build hook compiles its C++ code before the first test. It takes almost 3 minutes and shows no message.
- The result is cached in `.dart_tool/hooks_runner`, so the next runs take a few seconds.
- The build starts again from zero when one of these changes:
  - **`PATH`**: it differs between Git Bash (43 entries here) and PowerShell (33).
  - **The path of Flutter**: with FVM, `flutter.bat` in a Windows terminal is in `default`, while VS Code uses `versions\stable`. It is the same SDK, but the path is written in `package_config.json`, which the hook depends on.
- What to do: wait about 3 minutes the first time, then always run the tests from the same place. While it builds, `cl.exe` is in the Task Manager.

## Things learned

- Tests started by Claude use Git Bash, so the next "Run Tests" in VS Code is probably slow again.
- A time limit shorter than the build stops it halfway, and the error is `Building native assets failed`. It looks like a broken toolchain, but it is not.
- `flutter test -v` prints why the build starts again: look for `Rerunning build` and `Recompiling`.
- The command that does need matching folders is "Go to Tests" (setting `dart.testFileMappings`). By default `lib/src/cubit/pwm_cubit.dart` corresponds to `test/cubit/pwm_cubit_test.dart`, without `src`.
- "No tests found in the selected file or folder" can appear if the command is used as soon as VS Code opens, probably because the Dart extension is not ready yet.

## Verified

- Two temporary copies of the project, one with the current `test` folder and one with the folders of `lib` → 61 passed in both. First run 168 s and 167 s, second run 7 s in both.
- The command of "Run Tests" in a separate VS Code 1.151.1 with Dart 3.150.0 → it finds and starts the 5 test files in both copies. Those runs were stopped before the end of the build.
- Only `PATH` changed → `Environment variable changed: PATH`, and the build starts again.
- Only the path of Flutter changed → `File contents changed: package_config.json`, and the build starts again.
- This project → the build of `cnativeapi` lasted from 11:49:15 to 11:51:59.
- The user tried "Run Tests" again → it works.
- Not verified: "Go to Tests", read only in the code of the extension; Linux and macOS.

## Next steps

- None.
