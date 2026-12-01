# MinimalWorkingExamples changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.2.0] - 2026-12-01

### New features

- Added a `continue_on_error` argument. By default, execution still stops at the first expression that throws; with `continue_on_error = true`, the error is shown as `#> ERROR: ...` and the remaining expressions still run, which is useful for showing a failing and a working variant in one MWE. The stacktrace of every error is included, each headed by its error.
- Added a `copy_to_clipboard` argument. With `copy_to_clipboard = false`, the generated Markdown is printed instead of copied to the clipboard. Like the other defaults, it can be set persistently with `set_defaults!`, which also applies to `mwe_invert()`.

### Bug fixes

- With `newprocess = false`, values are now shown with `show` methods defined by the code itself, rather than Julia's default display. The same applies to `showerror` methods.
- Printing the stacktrace of an error thrown by a function defined in the code no longer makes Julia warn about accessing a binding before its definition.
- Definitions wrapped in an annotation macro, such as `@noinline f(x) = x` or `Base.@kwdef struct ... end`, and definitions with a docstring no longer show their value as `#>` output.

## [1.1.2] - 2026-10-01

### Bug fixes

- A trailing `;` now suppresses a statement's output, as in the REPL. Previously `x = [1 2; 3 4];` or `[1 2; 3 4];` printed the value.
- Fixed output appearing under the wrong line on Julia 1.10 when statements end with `;`.

## [1.1.1] - 2026-08-19

### Other changes

- Improved the wording of the info printed while generating an MWE.
- Improved the docs.

## [1.1.0] - 2026-08-08

### New features

- `mwe()` and `@mwe` now show the value of every expression that is not an assignment or a definition (such as a function), not only the last one. For example, calling `mwe()` on

  ```julia
  a = 1
  a
  f(x) = x
  ```

  now returns

  ```julia
  a = 1
  a
  #> 1
  f(x) = x
  ```

- Added `mwe_invert()`, which strips all `#>` output lines from an MWE. Useful when someone gives you an MWE and you just want the code back.

## [1.0.0] - 2026-08-05

No breaking changes.

### Bug fixes

- Fixed formatting on Windows.

## [0.2.2] - 2026-07-25

### Bug fixes

- Fixed the last expression being written twice if it wrote to stdout.
- Fixed `mwe()` not preserving blank lines.

## [0.2.1] - 2026-07-17

### New features

- Added `mwe_rescue()`, which turns a copy-pasted REPL transcript into an MWE: it strips `julia>` prompts and printed output, then passes the code to `mwe()`. Reads from the clipboard if no transcript is given.

### Bug fixes

- Fixed comments not being preserved after the last expression.

## [0.2.0] - 2026-07-15

### Breaking changes

- Removed the `stacktrace` argument. Stacktraces are now always shown as a collapsible details block for the GitHub venue.

### Bug fixes

- Fixed trailing comment lines appearing before an expression's output.
- Fixed comments not being preserved before the first expression.

### Other changes

- If `julia_args` is given, it now appears in the footer.
- Improved the docs.

## [0.1.3] - 2026-07-05

### New features

- Added plot capture: any plot produced by the code is saved as a PNG in `plot_dir` (default `"MWEPlots"`) and replaced in the generated Markdown with a `**Insert plot here: <path>**` placeholder at the position it was produced.
- Added `preview()` and a `preview` argument, which render the generated Markdown and open it in your editor's viewer panel (or the browser if that is not available).

## [0.1.2] - 2026-07-02

### New features

- Added a `versioninfo` argument, `true` by default for the GitHub venue, which includes the output of `versioninfo()` as a collapsible Environment block.
- Added a `julia_args` argument, which passes command-line flags to the new Julia process, e.g. `"-t 4"`.

### Bug fixes

- Fixed `using`/`import` of `Base`, `Core` or `Main` attempting to install those, and then erroring.

## [0.1.1] - 2026-06-29

### New features

- Added the Discord venue.

## [0.1.0] - 2026-06-24

Initial release.
