# ── Unit tests (internal helpers) ─────────────────────────────────────────────

@testitem "_extract_packages" tags=[:unit, :fast] begin
    using MinimalWorkingExamples: _extract_packages

    @test _extract_packages("using Foo") == ["Foo"]
    @test _extract_packages("using Foo, Bar") == ["Foo", "Bar"]
    @test _extract_packages("using Foo: bar, baz") == ["Foo"]
    @test _extract_packages("import Foo") == ["Foo"]
    @test _extract_packages("import Foo.Bar") == ["Foo"]
    @test _extract_packages("import Foo as Bar") == ["Foo"]
    @test _extract_packages("import Foo: bar as b") == ["Foo"]
    @test isempty(_extract_packages("using LinearAlgebra\nusing Statistics"))
    @test _extract_packages("using LinearAlgebra\nusing SomeFakePackage123") ==
          ["SomeFakePackage123"]
    @test isempty(_extract_packages("using Base.Threads"))
    @test isempty(_extract_packages("import Base.Threads: @threads"))
    @test isempty(_extract_packages("using Core"))
end

# ── newprocess=false (fast, in-process) ───────────────────────────────────────

@testitem "last expression value shown as #>" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "2 + 2";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    @test result isa MinimalWorkingExamples.MWEResult
    @test contains(result.md, "2 + 2")
    @test contains(result.md, "#> 4")
    @test !contains(result.md, "julia>")
end

@testitem "intermediate assignment produces no #> for return value" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "x = 42\nx * 2";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    @test contains(result.md, "x = 42")
    @test !contains(result.md, "#> 42")  # assignment, never echoed
    @test contains(result.md, "x * 2")
    @test contains(result.md, "#> 84")
end

@testitem "non-final, non-assignment expressions also show #>" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "1 + 1\n2 + 2";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    @test contains(result.md, "#> 2")  # first expression's value, not just the last
    @test contains(result.md, "#> 4")
end

@testitem "definitions produce no #> even when not the last expression" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "struct MWETestFoo\nx::Int\nend\nfunction mwe_test_f(x)\nx + 1\nend\n1 + 1";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    @test !contains(result.md, "#> MWETestFoo")
    @test !contains(result.md, "#> mwe_test_f")
    @test contains(result.md, "#> 2")
end

@testitem "mid-block expression that already printed is not shown again" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "@show 10\n99";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    @test contains(result.md, "#> 10 = 10")
    @test !contains(result.md, "#> 10\n")  # value not echoed a second time on its own line
    @test contains(result.md, "#> 99")
end

@testitem "final bare literal shown as #> (in-process)" tags=[:unit, :fast] begin
    result = @mwe begin
        x = 5
        42
    end temp=false newprocess=false manifest=false advertise=false
    @test result isa MWEResult
    @test contains(result.md, "#> 42")   # the literal is the displayed value
    @test !contains(result.md, "#> 5")   # not the assignment's value
end

@testitem "stdout prefixed with #> for all expressions" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "println(\"hello\")\n1 + 1";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    @test contains(result.md, "#> hello")  # stdout always shown
    @test contains(result.md, "#> 2")      # last value shown
end

@testitem "raw ANSI escapes in stdout are stripped (in-process)" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "print(\"\\e[48;5;235m ♖ \\e[0m\")";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    @test contains(result.md, "#>  ♖")
    @test !contains(result.md, "\e[")
end

@testitem "raw ANSI escapes in stdout are stripped (new process)" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "print(\"\\e[48;5;235m ♖ \\e[0m\")";
        temp = false,
        newprocess = true,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    @test contains(result.md, "#>  ♖")
    @test !contains(result.md, "\e[")
end

@testitem "last expression that already printed is not shown again" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "x = 5\n@show x";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    @test contains(result.md, "#> x = 5")
    @test !contains(result.md, "#> 5")  # value not shown a second time
end

@testitem "nothing-returning expressions produce no #>" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "x = nothing";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    @test contains(result.md, "x = nothing")
    @test !contains(result.md, "#>")
end

@testitem "multiline expression" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "function f(x)\nx + 1\nend\nf(3)";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    @test contains(result.md, "function f(x)")
    @test !contains(result.md, "#> f (generic function with 1 method)")  # not last
    @test contains(result.md, "f(3)")
    @test contains(result.md, "#> 4")  # last
    @test !contains(result.md, "julia>")
end

@testitem "venue=:gh uses julia language tag" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "1 + 1";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
        venue = :gh,
    )
    @test startswith(result.md, "```julia\n")
end

@testitem "venue=:slack strips language tag" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "1 + 1";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
        venue = :slack,
    )
    @test startswith(result.md, "```\n")
    @test !contains(result.md, "```julia")
end

@testitem "venue=:slack defaults advertise to false" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "1 + 1";
        temp = false,
        newprocess = false,
        manifest = false,
        packagespecs = [],
        venue = :slack,
    )
    @test !contains(result.md, "<sup>")
end

@testitem "venue=:gh defaults advertise to true" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "1 + 1";
        temp = false,
        newprocess = false,
        manifest = false,
        packagespecs = [],
        venue = :gh,
    )
    @test contains(result.md, "<sup>")
end

@testitem "venue=:discord uses julia language tag" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "1 + 1";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
        venue = :discord,
    )
    @test startswith(result.md, "```julia\n")
end

@testitem "venue=:discord uses -# subtext for advertise note" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "1 + 1";
        temp = false,
        newprocess = false,
        manifest = false,
        packagespecs = [],
        venue = :discord,
    )
    @test contains(result.md, "\n-# Created on")
    @test !contains(result.md, "<sup>")
end

@testitem "footer note: in-process when newprocess=false" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "1 + 1";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = true,
        packagespecs = [],
    )
    @test contains(result.md, "in-process")
end

@testitem "footer note: pinned packages" tags=[:unit, :fast] begin
    using Pkg
    result = MinimalWorkingExamples._run_mwe(
        "1 + 1";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = true,
        packagespecs = [PackageSpec(name = "Example", version = "0.5.3")],
    )
    @test contains(result.md, "pinned:")
    @test contains(result.md, "Example v0.5.3")
end

@testitem "footer note: from existing Manifest.toml" tags=[:unit, :fast] begin
    manifest_file = tempname() * ".toml"
    write(manifest_file, "# placeholder")
    try
        result = MinimalWorkingExamples._run_mwe(
            "1 + 1";
            temp = false,
            newprocess = false,
            manifest = false,
            advertise = true,
            packagespecs = [],
            manifest_path = manifest_file,
        )
        @test contains(result.md, "from existing Manifest.toml")
    finally
        rm(manifest_file; force = true)
    end
end

@testitem "advertise=true appends footer" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "1 + 1";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = true,
        packagespecs = [],
    )
    @test contains(result.md, "MinimalWorkingExamples.jl")
    @test contains(result.md, "v" * string(pkgversion(MinimalWorkingExamples)))
    @test contains(result.md, string(VERSION))
    @test contains(result.md, "<sup>")
end

@testitem "advertise=false omits footer" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "1 + 1";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    @test !contains(result.md, "<sup>")
end

@testitem "versioninfo=true appends environment block" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "1 + 1";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
        versioninfo = true,
    )
    @test contains(result.md, "<details>")
    @test contains(result.md, "Environment")
    @test contains(result.md, "Julia Version")
    @test contains(result.md, string(VERSION))
end

@testitem "venue=:gh defaults versioninfo to true" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "1 + 1";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
        venue = :gh,
    )
    @test contains(result.md, "<details>\n<summary>Environment</summary>")
end

@testitem "venue=:discord defaults versioninfo to false" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "1 + 1";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
        venue = :discord,
    )
    @test !contains(result.md, "Environment")
end

@testitem "venue=:slack defaults versioninfo to false" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "1 + 1";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
        venue = :slack,
    )
    @test !contains(result.md, "Environment")
end

@testitem "versioninfo=true overrides false default for :slack" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "1 + 1";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
        venue = :slack,
        versioninfo = true,
    )
    @test contains(result.md, "Environment")
end

@testitem "julia_args passes flags through to the subprocess" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "Base.JLOptions().check_bounds";
        temp = false,
        newprocess = true,
        manifest = false,
        advertise = false,
        packagespecs = [],
        julia_args = "--check-bounds=no",
    )
    @test contains(result.md, "#> 2")  # 2 == "no", 0 would be the default
end

@testitem "footer note: julia_args" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "1 + 1";
        temp = false,
        newprocess = true,
        manifest = false,
        advertise = true,
        packagespecs = [],
        julia_args = "--check-bounds=no",
    )
    @test contains(result.md, "julia_args: --check-bounds=no")
end

@testitem "julia_args requires newprocess=true" tags=[:unit, :fast] begin
    @test_throws ErrorException MinimalWorkingExamples._run_mwe(
        "1 + 1";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
        julia_args = "--check-bounds=no",
    )
end

@testitem "temp=true with newprocess=false work with pkgs" tags=[:integration, :slow] begin
    result = MinimalWorkingExamples._run_mwe(
        "using Example\nExample.hello(\"World\")";
        temp = true,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    @test contains(result.md, "using Example")
    @test contains(result.md, "Example.hello(\"World\")")
    @test contains(result.md, "#> ")
    @test contains(result.md, "Hello, World")
end

# ── error handling ────────────────────────────────────────────────────────────

@testitem "parse error shown cleanly as #> ERROR:" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "1 +* 2";   # invalid syntax → Meta.parseall returns an :error node
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    @test contains(result.md, "#> ERROR:")
    @test !contains(result.md, "Expr(:error")   # no raw Expr repr in output
end

@testitem "error shown as #> ERROR:" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        """error("something went wrong")""";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    @test contains(result.md, "#> ERROR:")
    @test contains(result.md, "something went wrong")
end

@testitem "@warn captured as #>" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "@warn \"something fishy\"";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    @test contains(result.md, "#> ")
    @test contains(result.md, "Warning")
    @test contains(result.md, "something fishy")
end

@testitem "@info captured as #>" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "@info \"all good\"";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    @test contains(result.md, "#> ")
    @test contains(result.md, "Info")
    @test contains(result.md, "all good")
end

@testitem "@warn in function body: no #= ... =# in output" tags=[:unit, :fast] begin
    code = """
    function my_warn_function()
        @warn "This is a warning"
    end
    my_warn_function()
    1 + 1
    my_warn_function()
    2 + 2
    """
    result = MinimalWorkingExamples._run_mwe(
        code;
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    @test !contains(result.md, "#=")          # no LineNumberNode annotations
    @test contains(result.md, "@warn \"This is a warning\"")
    @test count("#> ┌ Warning: This is a warning", result.md) == 2  # fires twice
    @test contains(result.md, "#> 4")          # last expression value shown
end

@testitem "error stops execution of subsequent expressions" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "error(\"oops\")\n1 + 1";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    @test contains(result.md, "#> ERROR:")
    @test !contains(result.md, "#> 2")
end

@testitem "continue_on_error=true runs expressions after an error" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "error(\"first\")\n1 + 1\nerror(\"second\")\n2 + 2";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
        continue_on_error = true,
    )
    @test contains(result.md, "#> ERROR: first")
    @test contains(result.md, "#> 2")
    @test contains(result.md, "#> ERROR: second")
    @test contains(result.md, "#> 4")
end

@testitem "continue_on_error=true keeps every error's stacktrace" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "f_first() = error(\"first\")\ng_second() = error(\"second\")\nf_first()\ng_second()";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
        continue_on_error = true,
    )
    st = result.md[findfirst("<summary>Stacktraces</summary>", result.md)[1]:end]
    first_at = findfirst("ERROR: first\nStacktrace:", st)[1]
    second_at = findfirst("ERROR: second\nStacktrace:", st)[1]
    @test first_at < findfirst("f_first", st)[1] < second_at < findfirst("g_second", st)[1]
end

@testitem "a single error's stacktrace has no error header" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "f_first() = error(\"first\")\nf_first()";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    st = result.md[findfirst("<summary>Stacktrace</summary>", result.md)[1]:end]
    @test contains(st, "```julia\nStacktrace:")
    @test !contains(st, "ERROR:")
end

@testitem "_parse_stacktraces / _format_stacktraces" tags=[:unit, :fast] begin
    using MinimalWorkingExamples:
        _STACKTRACE_MARKER, _parse_stacktraces, _format_stacktraces

    str = "$(_STACKTRACE_MARKER)boom\nStacktrace:\n [1] f()\n\n$(_STACKTRACE_MARKER)bang\n\n"
    errors = _parse_stacktraces(str)
    @test errors == ["boom" => "Stacktrace:\n [1] f()", "bang" => ""]
    # An error without frames is left out but still makes the others headed.
    @test _format_stacktraces(errors) == "ERROR: boom\nStacktrace:\n [1] f()"
    @test _format_stacktraces(errors[1:1]) == "Stacktrace:\n [1] f()"
    @test _format_stacktraces(Pair{String,String}[]) == ""
    @test isempty(_parse_stacktraces(""))
end

@testitem "continue_on_error=true still stops at a parse error" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "1 + 1\n1 +* 2\n3 + 3";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
        continue_on_error = true,
    )
    @test contains(result.md, "#> 2")
    @test contains(result.md, "#> ERROR:")
    @test !contains(result.md, "#> 6")
end

@testitem "copy_to_clipboard=false prints the Markdown instead" tags=[:unit, :fast] begin
    using Logging

    out = mktemp() do path, io
        # No "copied to clipboard" (or "could not copy") message.
        @test_logs min_level = Logging.Info redirect_stdout(io) do
            MinimalWorkingExamples._run_mwe(
                "1 + 1";
                temp = false,
                newprocess = false,
                advertise = false,
                preview = false,
                copy_to_clipboard = false,
            )
        end
        close(io)
        read(path, String)
    end
    @test contains(out, "#> 2")
end

# ── methods defined by the code ───────────────────────────────────────────────

@testitem "show method defined by the code is used" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "struct MWEShowT end\nBase.show(io::IO, ::MIME\"text/plain\", ::MWEShowT) = print(io, \"custom show\")\nMWEShowT()";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    @test contains(result.md, "#> custom show")
end

@testitem "showerror method defined by the code is used" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "struct MWEErrT <: Exception end\nBase.showerror(io::IO, ::MWEErrT) = print(io, \"custom showerror\")\nthrow(MWEErrT())";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    @test contains(result.md, "#> ERROR: custom showerror")
end

@testitem "definitions wrapped in annotation macros produce no #>" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "@noinline mwe_noinline_f(x) = x\n\"docs\"\nmwe_doc_f(x) = x\nBase.@kwdef struct MWEKwT\na::Int = 1\nend\n1 + 1";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    @test !contains(result.md, "#> mwe_noinline_f")
    @test !contains(result.md, "#> mwe_doc_f")
    @test !contains(result.md, "#> MWEKwT")
    @test contains(result.md, "#> 2")
end

# ── mwe() function form ───────────────────────────────────────────────────────

@testitem "manifest_path and packagespecs are mutually exclusive" tags=[:unit, :fast] begin
    using Pkg
    @test_throws "mutually exclusive" mwe(
        "1 + 1";
        manifest_path = "/nonexistent/Manifest.toml",
        packagespecs = [PackageSpec(name = "Example")],
    )
end

@testitem "mwe() with explicit string" tags=[:unit, :fast] begin
    result = mwe("x = 7\nx * 3"; temp = false, newprocess = false, advertise = false)
    @test result isa MWEResult
    @test contains(result.md, "x = 7")
    @test contains(result.md, "#> 21")
end

@testitem "mwe() with comments are preserved" tags=[:unit, :fast] begin
    result = mwe("x = 7 # Set x to 7\nx * 3 # Multiply x by 3"; advertise = false)
    @test result isa MWEResult
    @test contains(result.md, "x = 7")
    @test contains(result.md, "Set x to 7")
    @test contains(result.md, "x * 3")
    @test contains(result.md, "Multiply x by 3")
    @test contains(result.md, "#> 21")
end

@testitem "mwe() comments before any expressions are preserved" tags=[:unit, :fast] begin
    result = mwe("# comment\n1 + 1"; advertise = false)
    @test result isa MWEResult
    @test contains(result.md, "# comment")
    @test contains(result.md, "#> 2")
end

@testitem "comment between two expressions attaches to the following expression" tags=[
    :unit,
    :fast,
] begin
    result = mwe(
        "1 + 1\n# comment\nprintln(2)";
        temp = false,
        newprocess = false,
        advertise = false,
    )
    @test result isa MWEResult
    lines = split(result.md, '\n')
    idx = findfirst(l -> contains(l, "# comment"), lines)
    @test !isnothing(idx)
    @test contains(lines[idx+1], "println(2)")
end

@testitem "trailing comment after the final expression is preserved" tags=[:unit, :fast] begin
    result =
        mwe("1 + 1\n2 + 2\n# comment"; temp = false, newprocess = false, advertise = false)
    @test result isa MWEResult
    lines = split(result.md, '\n')
    idx = findfirst(l -> contains(l, "2 + 2"), lines)
    @test !isnothing(idx)
    @test contains(lines[idx+1], "# comment")
end

@testitem "mwe_rescue() preserves a trailing comment after the last expression" tags=[
    :unit,
    :fast,
] begin
    transcript = """
    julia> 1 + 1
    2

    julia> 2 + 2
    4

    julia> # trailing comment
    """
    result = mwe_rescue(transcript; temp = false, newprocess = false, advertise = false)
    @test result isa MWEResult
    @test contains(result.md, "# trailing comment")
    @test !contains(result.md, "julia>")
end

@testitem "mwe_rescue() strips prompts and output from a REPL transcript" tags=[
    :unit,
    :fast,
] begin
    transcript = """
    julia> 1 + 1
    2

    julia> # comment

    julia> 1 + 3
    4
    """
    result = mwe_rescue(transcript; temp = false, newprocess = false, advertise = false)
    @test result isa MWEResult
    @test contains(result.md, "1 + 1")
    @test contains(result.md, "# comment")
    @test contains(result.md, "1 + 3")
    @test !contains(result.md, "julia>")
    @test contains(result.md, "#> 2")  # value of the first expression, now echoed too
    @test contains(result.md, "#> 4")
end

@testitem "mwe_rescue() dedents multiline continuation prompts" tags=[:unit, :fast] begin
    transcript = """
    julia> function f(x)
               x + 1
           end
    f (generic function with 1 method)

    julia> f(1)
    2
    """
    result = mwe_rescue(transcript; temp = false, newprocess = false, advertise = false)
    @test result isa MWEResult
    @test contains(result.md, "function f(x)")
    @test contains(result.md, "    x + 1")
    @test contains(result.md, "end")
    @test !contains(result.md, "julia>")
    @test contains(result.md, "#> 2")
end

@testitem "mwe_invert() strips #> output lines" tags=[:unit, :fast] begin
    rendered = """
    1 + 1
    #> 2

    println("hi")
    #> hi
    """
    code = mwe_invert(rendered)
    @test code isa String
    @test contains(code, "1 + 1")
    @test contains(code, "println(\"hi\")")
    @test !contains(code, "#>")
end

@testitem "mwe_invert() strips blank #> lines and unicode output" tags=[:unit, :fast] begin
    rendered = """
    show(stdout, MIME("text/plain"), @benchmark f1(10.0)); println()
    #> BenchmarkTools.Trial: 10000 samples with 1 evaluation per sample.
    #>
    #>       █▇▄▃▁  ▁
    #>  Memory estimate: 32 bytes, allocs estimate: 2.
    show(stdout, MIME("text/plain"), @benchmark f2(10.0)); println()
    """
    code = mwe_invert(rendered)
    @test !contains(code, "#>")
    @test contains(code, "@benchmark f1(10.0)")
    @test contains(code, "@benchmark f2(10.0)")
    @test count("@benchmark", code) == 2
end

@testitem "mwe_invert() round-trips mwe() output" tags=[:unit, :fast] begin
    result = mwe("2 + 2"; temp = false, newprocess = false, advertise = false)
    fence_lines = split(result.md, '\n')[2:(end-1)]  # drop ```julia / ``` fence
    code = mwe_invert(join(fence_lines, "\n"))
    @test contains(code, "2 + 2")
    @test !contains(code, "#>")
end

@testitem "blank line between two expressions is preserved" tags=[:unit, :fast] begin
    result = mwe("1+1\n\n2+2"; temp = false, newprocess = false, advertise = false)
    @test result isa MWEResult
    lines = split(result.md, '\n')
    idx = findfirst(==("1+1"), lines)
    @test !isnothing(idx)
    @test lines[idx+1] == "#> 2"  # first expression's value is now echoed too
    @test isempty(lines[idx+2])
    @test lines[idx+3] == "2+2"
end

@testitem "trailing comment-only lines are not included in expression output" tags=[
    :unit,
    :fast,
] begin
    result = mwe(
        "1+1\n# comment\nprintln(1+1)\n# comment\n1+1\n# comment\n1+2";
        temp = false,
        newprocess = false,
        advertise = false,
    )
    @test result isa MWEResult
    # Output should not have comments appearing in the middle of expressions
    lines = split(result.md, '\n')
    # Find the line with the first output
    idx = findfirst(l -> contains(l, "println(1+1)"), lines)
    @test !isnothing(idx)
    # The next non-empty line should be the output, not a comment
    next_idx = findnext(l -> !isempty(strip(l)), lines, idx + 1)
    @test !isnothing(next_idx)
    @test startswith(lines[next_idx], "#> 2")
end

# ── _describe_packagespec ──────────────────────────────────────────────────────

@testitem "_describe_packagespec" tags=[:unit, :fast] begin
    using Pkg
    using MinimalWorkingExamples: _describe_packagespec

    @test _describe_packagespec(PackageSpec(name = "Foo", version = "1.2.3")) ==
          "Foo v1.2.3"
    @test _describe_packagespec(PackageSpec(name = "Foo")) == "Foo"
    @test _describe_packagespec(PackageSpec(name = "Foo", rev = "main")) == "Foo#main"
end

# ── _format_error ──────────────────────────────────────────────────────────────

@testitem "_format_error: without stacktrace omits frames" tags=[:unit, :fast] begin
    using MinimalWorkingExamples: _format_error, CapturedError

    ce = try
        error("boom")
    catch e
        CapturedError(e, catch_backtrace())
    end

    msg = _format_error(ce)
    @test contains(msg, "boom")
    @test !contains(msg, "Stacktrace")
end

@testitem "_format_error: with stacktrace appends user frames" tags=[:unit, :fast] begin
    using MinimalWorkingExamples: _format_error, CapturedError

    ce = try
        error("boom")
    catch e
        CapturedError(e, catch_backtrace())
    end

    msg = _format_error(ce; stacktrace = true)
    @test contains(msg, "boom")
    @test contains(msg, "Stacktrace")
end

@testitem "_format_error: with stacktrace but empty backtrace omits frames" tags=[
    :unit,
    :fast,
] begin
    using MinimalWorkingExamples: _format_error, CapturedError

    ce = CapturedError(ErrorException("empty backtrace"), Ptr{Nothing}[])
    msg = _format_error(ce; stacktrace = true)
    @test msg == sprint(showerror, ErrorException("empty backtrace"))
    @test !contains(msg, "Stacktrace")
end

# ── _suppresses_display ─────────────────────────────────────────────────────────

@testitem "_suppresses_display: recognizes suppressed heads directly" tags=[:unit, :fast] begin
    using MinimalWorkingExamples: _suppresses_display

    @test _suppresses_display(:(x = 1))
    @test _suppresses_display(:(function f() end))
    @test _suppresses_display(:(struct S end))
    @test !_suppresses_display(:(x + 1))
    @test !_suppresses_display(:(println(x)))
end

@testitem "_suppresses_display: unwraps local/global/const wrappers" tags=[:unit, :fast] begin
    using MinimalWorkingExamples: _suppresses_display

    @test _suppresses_display(:(local x = 1))
    @test _suppresses_display(:(global x = 1))
    @test _suppresses_display(:(const x = 1))
    @test _suppresses_display(:(local function f() end))
    @test !_suppresses_display(Expr(:local, :(x + 1)))
end

@testitem "_suppresses_display: unwraps multiple nested wrappers" tags=[:unit, :fast] begin
    using MinimalWorkingExamples: _suppresses_display

    nested = Expr(:local, Expr(:global, Expr(:const, :(x = 1))))
    @test _suppresses_display(nested)
end

@testitem "_suppresses_display: unwraps semicolon-separated toplevel" tags=[:unit, :fast] begin
    using MinimalWorkingExamples: _suppresses_display

    @test _suppresses_display(Expr(:toplevel, :(x = 1)))
    @test _suppresses_display(Expr(:toplevel, :(x + 1), :(y = 2)))
    @test !_suppresses_display(Expr(:toplevel, :(x = 1), :(y + 2)))
end

@testitem "_parse_items: start lines after `;`-terminated statements" tags=[:unit, :fast] begin
    using MinimalWorkingExamples: _parse_items

    code = "# lead\n1 + 1;\ny = 2; 3 + 4\n\n# c\n#= block\n=# z = 5;\nw"
    @test first.(_parse_items(code)) == [1, 3, 7, 8]
end

@testitem "_ends_with_semicolon" tags=[:unit, :fast] begin
    using MinimalWorkingExamples: _ends_with_semicolon

    @test _ends_with_semicolon("x = [\n  1 2;\n  3 4\n];")
    @test _ends_with_semicolon("1 + 1;  ")
    @test _ends_with_semicolon("1 + 1; # comment")
    @test _ends_with_semicolon("1 + 1;\n# trailing comment\n")
    @test !_ends_with_semicolon("1 + 1")
    @test !_ends_with_semicolon("a; b")
    @test !_ends_with_semicolon("x = \"a;\" # comment")
end

@testitem "trailing semicolon suppresses value in both backends" tags=[:integration, :slow] begin
    for newprocess in (false, true)
        result = MinimalWorkingExamples._run_mwe(
            "data = [\n    946 2;\n    1740 4\n];\n1 + 1;\ny = 2; 3 + 4\nz = 5; w = 6";
            temp = false,
            newprocess,
            manifest = false,
            advertise = false,
            versioninfo = false,
            packagespecs = [],
        )
        @test !contains(result.md, "Matrix")
        @test !contains(result.md, "#> 2")
        @test contains(result.md, "#> 7")
        @test !contains(result.md, "#> 6")
    end
end

@testitem "_suppresses_display: unwraps definition macros" tags=[:unit, :fast] begin
    using MinimalWorkingExamples: _suppresses_display

    @test _suppresses_display(:(@noinline f(x) = x))
    @test _suppresses_display(:(@inline function f(x)
        x
    end))
    @test _suppresses_display(:(Base.@kwdef struct S
        a::Int = 1
    end))
    @test _suppresses_display(Meta.parse("\"docs\"\nf(x) = x"))
end

@testitem "_suppresses_display: other macros are not unwrapped" tags=[:unit, :fast] begin
    using MinimalWorkingExamples: _suppresses_display

    @test !_suppresses_display(:(@macroexpand f(x) = x))
    @test !_suppresses_display(:(@time 1 + 1))
end

# ── sandbox isolation ─────────────────────────────────────────────────────────

@testitem "sandbox: subprocess LOAD_PATH excludes global environment" tags=[
    :integration,
    :slow,
] begin
    result = MinimalWorkingExamples._run_mwe(
        "println(Base.LOAD_PATH)";
        temp = true,
        newprocess = true,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    @test !contains(result.md, "@v")
end

# ── newprocess=true (subprocess) ──────────────────────────────────────────────

@testitem "newprocess=true: error shown as #> ERROR:" tags=[:integration, :slow] begin
    result = MinimalWorkingExamples._run_mwe(
        """error("subprocess error")""";
        temp = false,
        newprocess = true,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    @test contains(result.md, "#> ERROR:")
    @test contains(result.md, "subprocess error")
end

@testitem "newprocess=true: error stops execution by default" tags=[:integration, :slow] begin
    result = MinimalWorkingExamples._run_mwe(
        "error(\"oops\")\n1 + 1";
        temp = false,
        newprocess = true,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    @test contains(result.md, "#> ERROR: oops")
    @test !contains(result.md, "#> 2")
end

@testitem "newprocess=true: continue_on_error=true" tags=[:integration, :slow] begin
    result = MinimalWorkingExamples._run_mwe(
        "f_first() = error(\"first\")\ng_second() = error(\"second\")\nf_first()\n1 + 1\ng_second()\n2 + 2";
        temp = false,
        newprocess = true,
        manifest = false,
        advertise = false,
        packagespecs = [],
        continue_on_error = true,
    )
    @test contains(result.md, "#> ERROR: first")
    @test contains(result.md, "#> 2")
    @test contains(result.md, "#> ERROR: second")
    @test contains(result.md, "#> 4")
    st = result.md[findfirst("<summary>Stacktraces</summary>", result.md)[1]:end]
    first_at = findfirst("ERROR: first\nStacktrace:", st)[1]
    second_at = findfirst("ERROR: second\nStacktrace:", st)[1]
    @test first_at < findfirst("f_first", st)[1] < second_at < findfirst("g_second", st)[1]
end

@testitem "newprocess=true: a single error's stacktrace has no error header" tags=[
    :integration,
    :slow,
] begin
    result = MinimalWorkingExamples._run_mwe(
        "f_first() = error(\"first\")\nf_first()";
        temp = false,
        newprocess = true,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    st = result.md[findfirst("<summary>Stacktrace</summary>", result.md)[1]:end]
    @test contains(st, "```julia\nStacktrace:")
    @test !contains(st, "ERROR:")
end

@testitem "newprocess=true: basic output" tags=[:integration, :slow] begin
    result = MinimalWorkingExamples._run_mwe(
        "x = 42\nx * 2";
        temp = false,
        newprocess = true,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    @test result isa MinimalWorkingExamples.MWEResult
    @test contains(result.md, "x = 42")
    @test !contains(result.md, "#> 42")
    @test contains(result.md, "x * 2")
    @test contains(result.md, "#> 84")
    @test startswith(result.md, "```julia")
end

@testitem "newprocess=true: non-final, non-assignment expressions also show #>" tags=[
    :integration,
    :slow,
] begin
    result = MinimalWorkingExamples._run_mwe(
        "1 + 1\n2 + 2";
        temp = false,
        newprocess = true,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    @test contains(result.md, "#> 2")
    @test contains(result.md, "#> 4")
end

@testitem "newprocess=true: definitions produce no #> even when not the last expression" tags=[
    :integration,
    :slow,
] begin
    result = MinimalWorkingExamples._run_mwe(
        "struct MWETestFoo\nx::Int\nend\nfunction mwe_test_f(x)\nx + 1\nend\n1 + 1";
        temp = false,
        newprocess = true,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    @test !contains(result.md, "#> MWETestFoo")
    @test !contains(result.md, "#> mwe_test_f")
    @test contains(result.md, "#> 2")
end

@testitem "newprocess=true: methods defined by the code are used" tags=[:integration, :slow] begin
    result = MinimalWorkingExamples._run_mwe(
        "struct MWEShowT end\nBase.show(io::IO, ::MIME\"text/plain\", ::MWEShowT) = print(io, \"custom show\")\nMWEShowT()\nstruct MWEErrT <: Exception end\nBase.showerror(io::IO, ::MWEErrT) = print(io, \"custom showerror\")\nthrow(MWEErrT())";
        temp = false,
        newprocess = true,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    @test contains(result.md, "#> custom show")
    @test contains(result.md, "#> ERROR: custom showerror")
end

@testitem "newprocess=true: definitions wrapped in annotation macros produce no #>" tags=[
    :integration,
    :slow,
] begin
    result = MinimalWorkingExamples._run_mwe(
        "@noinline mwe_noinline_f(x) = x\n\"docs\"\nmwe_doc_f(x) = x\n1 + 1";
        temp = false,
        newprocess = true,
        manifest = false,
        advertise = false,
        packagespecs = [],
    )
    @test !contains(result.md, "#> mwe_noinline_f")
    @test !contains(result.md, "#> mwe_doc_f")
    @test contains(result.md, "#> 2")
end

# ── @mwe macro tests ──────────────────────────────────────────────────────────

@testitem "@mwe: basic reprex output" tags=[:integration, :slow] begin
    result = @mwe begin
        x = 6
        x ^ 2
    end temp=false newprocess=true manifest=false advertise=false
    @test result isa MWEResult
    @test contains(result.md, "x = 6")
    @test !contains(result.md, "#> 6")
    @test contains(result.md, "x ^ 2")
    @test contains(result.md, "#> 36")
    @test !contains(result.md, "julia>")
end

@testitem "@mwe: final bare literal shown as #> (newprocess)" tags=[:integration, :slow] begin
    result = @mwe begin
        x = 5
        42
    end temp=false newprocess=true manifest=false advertise=false
    @test result isa MWEResult
    @test contains(result.md, "#> 42")
    @test !contains(result.md, "#> 5")
end

@testitem "@mwe: last expression that already printed is not shown again (newprocess)" tags=[
    :integration,
    :slow,
] begin
    result = @mwe begin
        x = 5
        @show x
    end temp=false newprocess=true manifest=false advertise=false
    @test contains(result.md, "#> x = 5")
    @test !contains(result.md, "#> 5")  # value not shown a second time
end

@testitem "@mwe: manifest=false omits details block" tags=[:integration, :slow] begin
    result = @mwe begin
        1 + 1
    end temp=false newprocess=true manifest=false advertise=false versioninfo=false
    @test !contains(result.md, "<details>")
    @test !contains(result.md, "Manifest.toml")
end

@testitem "@mwe: manifest=true includes details block" tags=[:integration, :slow] begin
    result = @mwe begin
        using Statistics
        mean([1, 2, 3, 4, 5])
    end temp=true newprocess=true manifest=true advertise=false
    @test contains(result.md, "using Statistics")
    @test contains(result.md, "#> 3.0")
    @test contains(result.md, "<details>")
    @test contains(result.md, "Manifest.toml")
    @test contains(result.md, "julia_version")
end

@testitem "@mwe: external package (Example.jl)" tags=[:integration, :slow] begin
    result = @mwe begin
        using Example
        Example.hello("World")
    end temp=true newprocess=true manifest=true advertise=false
    @test result isa MWEResult
    @test contains(result.md, "using Example")
    @test contains(result.md, """Example.hello("World")""")
    @test contains(result.md, "#> ")
    @test contains(result.md, "Hello, World")
    @test contains(result.md, "<details>")
    @test contains(result.md, "Example")
end

@testitem "@mwe: packagespecs pins a specific version" tags=[:integration, :slow] begin
    using Pkg
    result = @mwe begin
        using Example
        Example.hello("World")
    end temp=true newprocess=true manifest=true advertise=false packagespecs=[
        PackageSpec(name = "Example", version = "0.5.3"),
    ]
    @test result isa MWEResult
    @test contains(result.md, "Hello, World")
    @test contains(result.md, "0.5.3")   # pinned version appears in Manifest
end

@testitem "@mwe: packagespecs works with url" tags=[:integration, :slow] begin
    using Pkg
    url = "https://github.com/JuliaLang/Example.jl"
    result = @mwe begin
        using Example
        Example.hello("World")
    end packagespecs=[PackageSpec(url = url)]
    @test result isa MWEResult
    @test contains(result.md, "Hello, World")
    @test contains(result.md, url)
end

@testitem "@mwe: manifest_path reproduces exact environment" tags=[:integration, :slow] begin
    using Pkg
    ref_dir = mktempdir()
    old_project = Base.active_project()
    try
        Pkg.activate(ref_dir; io = devnull)
        Pkg.add(PackageSpec(name = "Example", version = "0.5.3"); io = devnull)
        manifest_file = joinpath(ref_dir, "Manifest.toml")
        # Switch back before running, so the test project's preferences (no clipboard or
        # preview) apply.
        Pkg.activate(old_project; io = devnull)
        result = @mwe begin
            using Example
            Example.hello("World")
        end temp=true newprocess=true manifest=true advertise=false manifest_path=manifest_file
        @test result isa MWEResult
        @test contains(result.md, "Hello, World")
        @test contains(result.md, "0.5.3")   # exact version from the manifest
    finally
        Pkg.activate(old_project; io = devnull)
        rm(ref_dir; recursive = true)
    end
end

@testitem "@mwe: imported package with alias" tags=[:integration, :slow] begin
    result = @mwe begin
        import Statistics: mean as my_mean
        x = [1, 2, 3]
        my_mean(x)
    end
    @test result isa MWEResult
    @test contains(result.md, "import Statistics: mean as my_mean")
    @test contains(result.md, "my_mean(x)")
    @test contains(result.md, "#> 2.0")

    result = @mwe begin
        import Statistics as Stats
        x = [1, 2, 3]
        Stats.mean(x)
    end
    @test result isa MWEResult
    @test contains(result.md, "import Statistics as Stats")
    @test contains(result.md, "Stats.mean(x)")
    @test contains(result.md, "#> 2.0")
end

@testitem "MWEResult: String conversion" tags=[:unit, :fast] begin
    using MinimalWorkingExamples: MWEResult
    result = MWEResult("test markdown content")
    @test String(result) == "test markdown content"
end

@testitem "MWEResult: show method for text/plain" tags=[:unit, :fast] begin
    using MinimalWorkingExamples: MWEResult
    result = MWEResult("test content")
    buf = IOBuffer()
    show(buf, MIME"text/plain"(), result)
    # The show method returns nothing, so buffer should be empty
    @test String(take!(buf)) == ""
end

@testitem "MWEResult: show method outputs markdown" tags=[:unit, :fast] begin
    using MinimalWorkingExamples: MWEResult
    result = MWEResult("```julia\n1 + 1\n#> 2\n```")
    buf = IOBuffer()
    show(buf, result)
    @test contains(String(take!(buf)), "1 + 1")
end

@testitem "_describe_packagespec: version pinning" tags=[:unit, :fast] begin
    using Pkg
    using MinimalWorkingExamples: _describe_packagespec
    spec = Pkg.PackageSpec(name = "Example", version = "0.5.3")
    desc = _describe_packagespec(spec)
    @test desc == "Example v0.5.3"
end

@testitem "_describe_packagespec: git revision" tags=[:unit, :fast] begin
    using Pkg
    using MinimalWorkingExamples: _describe_packagespec
    spec = Pkg.PackageSpec(name = "Example", rev = "master")
    desc = _describe_packagespec(spec)
    @test desc == "Example#master"
end

@testitem "_describe_packagespec: URL" tags=[:unit, :fast] begin
    using Pkg
    using MinimalWorkingExamples: _describe_packagespec
    spec = Pkg.PackageSpec(url = "https://github.com/JuliaLang/Example.jl")
    desc = _describe_packagespec(spec)
    @test contains(desc, "Example")
    @test contains(desc, "github.com")
end

@testitem "_describe_packagespec: local path" tags=[:unit, :fast] begin
    using Pkg
    using MinimalWorkingExamples: _describe_packagespec
    spec = Pkg.PackageSpec(path = "/path/to/Example.jl")
    desc = _describe_packagespec(spec)
    @test desc == "Example (local)"
end

@testitem "_spec_name: from name field" tags=[:unit, :fast] begin
    using Pkg
    using MinimalWorkingExamples: _spec_name
    spec = Pkg.PackageSpec(name = "Example")
    @test _spec_name(spec) == "Example"
end

@testitem "_spec_name: from URL" tags=[:unit, :fast] begin
    using Pkg
    using MinimalWorkingExamples: _spec_name
    spec = Pkg.PackageSpec(url = "https://github.com/JuliaLang/Example.jl")
    @test _spec_name(spec) == "Example"
end

@testitem "_spec_name: from path" tags=[:unit, :fast] begin
    using Pkg
    using MinimalWorkingExamples: _spec_name
    spec = Pkg.PackageSpec(path = "/path/to/Example.jl")
    @test _spec_name(spec) == "Example"
end

@testitem "_spec_name: falls through to nothing when name/url/path are all unset" tags=[
    :unit,
    :fast,
] begin
    using Pkg
    using MinimalWorkingExamples: _spec_name
    @test isnothing(_spec_name(Pkg.PackageSpec()))
end

@testitem "_repr_packagespec: round-trips all fields" tags=[:unit, :fast] begin
    using Pkg
    using MinimalWorkingExamples: _repr_packagespec
    spec = Pkg.PackageSpec(name = "Example", version = "0.5.3")
    s = _repr_packagespec(spec)
    @test contains(s, "Pkg.PackageSpec(")
    @test contains(s, "name=\"Example\"")
    @test contains(s, "version=\"0.5.3\"")
end

@testitem "_repr_packagespec: url and rev" tags=[:unit, :fast] begin
    using Pkg
    using MinimalWorkingExamples: _repr_packagespec
    spec = Pkg.PackageSpec(url = "https://github.com/JuliaLang/Example.jl", rev = "main")
    s = _repr_packagespec(spec)
    @test contains(s, "url=\"https://github.com/JuliaLang/Example.jl\"")
    @test contains(s, "rev=\"main\"")
end

@testitem "_repr_packagespec: path and subdir" tags=[:unit, :fast] begin
    using Pkg
    using MinimalWorkingExamples: _repr_packagespec
    spec = Pkg.PackageSpec(path = "/path/to/Example.jl", subdir = "sub")
    s = _repr_packagespec(spec)
    @test contains(s, "path=\"/path/to/Example.jl\"")
    @test contains(s, "subdir=\"sub\"")
end

@testitem "_repr_packagespec: no fields set yields empty argument list" tags=[:unit, :fast] begin
    using Pkg
    using MinimalWorkingExamples: _repr_packagespec
    @test _repr_packagespec(Pkg.PackageSpec()) == "Pkg.PackageSpec()"
end

@testitem "_describe_packagespec: no identifying fields falls back to '?'" tags=[
    :unit,
    :fast,
] begin
    using Pkg
    using MinimalWorkingExamples: _describe_packagespec
    @test _describe_packagespec(Pkg.PackageSpec()) == "?"
end

@testitem "footer includes 'current environment' note when temp=false" tags=[:unit, :fast] begin
    result = MinimalWorkingExamples._run_mwe(
        "1 + 1";
        temp = false,
        newprocess = false,
        manifest = false,
        advertise = true,
    )
    @test contains(result.md, "current environment")
end

# ── preview target resolution ─────────────────────────────────────────────────

@testitem "_resolve_preview_target: validates and resolves the preview kwarg" tags=[
    :unit,
    :fast,
] begin
    using MinimalWorkingExamples: _resolve_preview_target

    @test _resolve_preview_target(false) == false
    @test _resolve_preview_target(:editor) == :editor
    @test _resolve_preview_target(:browser) == :browser
    @test_throws ArgumentError _resolve_preview_target(:bogus)

    @test !isdefined(Main, :VSCodeServer)
    old = Base.is_interactive
    try
        Base.is_interactive = false
        @test _resolve_preview_target(nothing) == false
        Base.is_interactive = true
        @test _resolve_preview_target(nothing) == :browser
    finally
        Base.is_interactive = old
    end
end

# ── Configurable defaults ──────────────────────────────────────────────────────

@testitem "defaults reflects built-in fallbacks" tags=[:unit, :fast] begin
    using MinimalWorkingExamples: _DEFAULTS, _defaults
    d = _defaults()
    @test keys(d) == keys(_DEFAULTS)
end

@testitem "set_defaults! validates keys and values" tags=[:unit, :fast] begin
    @test_throws ArgumentError set_defaults!()
    @test_throws ArgumentError set_defaults!(bogus = 1)
    @test_throws ArgumentError set_defaults!(venue = :nope)
end

@testitem "set_defaults! overrides defaults and clears back" tags=[:unit, :fast] begin
    using Pkg

    # Preferences are written to a throwaway project. Restore the test project afterwards,
    # since its preferences keep the remaining tests from touching the clipboard or
    # opening previews.
    old_project = Base.active_project()
    try
        mktempdir() do dir
            Pkg.activate(dir; io = devnull)

            set_defaults!(venue = :slack, temp = false)
            @test MinimalWorkingExamples._defaults().venue == :slack
            @test MinimalWorkingExamples._defaults().temp == false

            r = MinimalWorkingExamples._run_mwe(
                "1 + 1";
                newprocess = false,
                advertise = false,
                preview = false,
                copy_to_clipboard = false,
            )
            @test !contains(r.md, "```julia")

            r2 = mwe(
                "1 + 1";
                venue = :gh,
                newprocess = false,
                temp = false,
                advertise = false,
                preview = false,
                copy_to_clipboard = false,
            )
            @test contains(r2.md, "```julia")

            set_defaults!(venue = nothing, temp = nothing)
            @test MinimalWorkingExamples._defaults().venue == :gh
            @test MinimalWorkingExamples._defaults().temp == true
        end
    finally
        Pkg.activate(old_project; io = devnull)
    end
end

@testitem "set_defaults! validates and persists preview" tags=[:unit, :fast] begin
    using Pkg

    # See "set_defaults! overrides defaults and clears back" for why the project is restored.
    old_project = Base.active_project()
    try
        mktempdir() do dir
            Pkg.activate(dir; io = devnull)

            @test_throws ArgumentError set_defaults!(preview = :bogus)

            set_defaults!(preview = :editor)
            @test MinimalWorkingExamples._defaults().preview == :editor

            set_defaults!(preview = false)
            @test MinimalWorkingExamples._defaults().preview == false

            set_defaults!(preview = nothing)
            @test MinimalWorkingExamples._defaults().preview === nothing
        end
    finally
        Pkg.activate(old_project; io = devnull)
    end
end
