module MinimalWorkingExamples

using Base64: base64encode
using Dates: today
using Logging
using Pkg
using InteractiveUtils: clipboard, versioninfo as interactive_versioninfo
using Preferences: load_preference, set_preferences!

export @mwe, MWEResult, mwe, mwe_rescue, mwe_invert, preview, set_defaults!

const _DEFAULTS = (
    venue = :gh,
    temp = true,
    newprocess = true,
    manifest = false,
    advertise = nothing,
    verbose = false,
    versioninfo = nothing,
    julia_args = "",
    plot_dir = "MWEPlots",
    preview = nothing,
    continue_on_error = false,
    copy_to_clipboard = true,
)

function _default(key::Symbol)
    haskey(_DEFAULTS, key) || error("unknown default $(repr(key))")
    stored = load_preference(MinimalWorkingExamples, String(key))
    isnothing(stored) && return _DEFAULTS[key]
    key === :venue && return Symbol(stored)
    key === :preview && stored isa AbstractString && return Symbol(stored)
    return stored
end

function _validate_preview(v)
    (v === false || v === nothing || v === :editor || v === :browser) || throw(
        ArgumentError(
            "preview must be :editor, :browser, false, or nothing, got $(repr(v))",
        ),
    )
end

# `nothing` auto-detects: off when non-interactive, otherwise the editor viewer panel
# (see `_display_in_editor_panel`) if one is available, else the browser.
function _resolve_preview_target(preview::Union{Bool,Symbol,Nothing})
    _validate_preview(preview)
    preview === false && return false
    preview isa Symbol && return preview
    isinteractive() || return false
    return isdefined(Main, :VSCodeServer) ? :editor : :browser
end

_defaults() = (; (k => _default(k) for k in keys(_DEFAULTS))...)

"""
    set_defaults!(; kwargs...)

Persistently override the default keyword arguments of [`mwe`](@ref) and
[`@mwe`](@ref) using [Preferences.jl](https://github.com/JuliaPackaging/Preferences.jl).

Any of `venue`, `temp`, `newprocess`, `manifest`, `advertise`, `verbose`,
`versioninfo`, `julia_args`, `plot_dir`, `preview`, `continue_on_error`, and
`copy_to_clipboard` may be set.
Passing `nothing` for a key clears it, reverting to the built-in default.

# Examples

```julia
# Always format for Slack and skip the isolated environment:
set_defaults!(venue=:slack, temp=false)

# Go back to the built-in venue default:
set_defaults!(venue=nothing)
```
"""
function set_defaults!(; kwargs...)
    isempty(kwargs) && throw(
        ArgumentError(
            "Provide at least one default to set, e.g. `set_defaults!(venue=:slack)`",
        ),
    )

    prefs = Pair{String,Any}[]

    for (k, v) in kwargs
        haskey(_DEFAULTS, k) || throw(
            ArgumentError(
                "`$k` is not a configurable default; choose from: $(join(keys(_DEFAULTS), ", "))",
            ),
        )

        if isnothing(v)
            push!(prefs, String(k) => nothing)  # delete -> revert to built-in

        elseif k === :venue
            (v === :gh || v === :discord || v === :slack) || throw(
                ArgumentError("venue must be :gh, :discord or :slack, got $(repr(v))"),
            )

            push!(prefs, String(k) => String(v))

        elseif k === :preview
            _validate_preview(v)
            push!(prefs, String(k) => v isa Symbol ? String(v) : v)

        else
            push!(prefs, String(k) => v)
        end
    end

    set_preferences!(MinimalWorkingExamples, prefs...; force = true)

    @info "Defaults updated."
    return nothing
end

"""
    @mwe begin
        code
    end [kwargs...]

Macro form of [`mwe`](@ref). Takes the code as a `begin...end` block instead of a string,
which is convenient for writing an MWE inline.

# Keyword arguments

Accepts the same keyword arguments (with the same defaults) as [`mwe`](@ref), written
after the block as `key=value` (no commas).

!!! note
    The code block is rebuilt from its parsed AST, so comments and exact formatting are not
    preserved in the output. Use [`mwe`](@ref) if you need to preserve your code's formatting
    and comments.

# Examples

```julia
@mwe begin
    using Statistics
    x = [1, 2, 3, 4, 5]
    mean(x)
end versioninfo=false
```

Produces (copied to clipboard):
````markdown
```julia
using Statistics
x = [1, 2, 3, 4, 5]
mean(x)
#> 3.0
```

<sup>Created on <date> with [MinimalWorkingExamples v<pkg-version>](https://github.com/BjarkeHautop/MinimalWorkingExamples.jl) using Julia <version></sup>
````
Pin a package to a specific version:

```julia
using Pkg
@mwe begin
    using Example
    Example.hello("World")
end packagespecs=[PackageSpec(name="Example", version="0.5.3")]
```
"""
macro mwe(ex, kwargs...)
    code_str = _block_to_code_string(ex)

    # Forward only the keyword arguments the user actually wrote; `_run_mwe`
    # supplies the rest from the (possibly user-configured) defaults.
    params = Expr(:parameters)
    for kwarg in kwargs
        if kwarg isa Expr && kwarg.head == :(=)
            push!(params.args, Expr(:kw, kwarg.args[1], esc(kwarg.args[2])))
        end
    end

    return Expr(:call, :(MinimalWorkingExamples._run_mwe), params, code_str)
end

"""
    mwe([code]; venue=:gh, temp=true, newprocess=true, manifest=false,
        advertise=nothing, versioninfo=nothing, preview=nothing,
        packagespecs=PackageSpec[], manifest_path=nothing, verbose=false,
        julia_args="", plot_dir="MWEPlots", continue_on_error=false,
        copy_to_clipboard=true)

Generate a Minimal Working Example (MWE) formatted as Markdown, then copy it to the clipboard.

`code` is Julia source as a plain string; if omitted, it is read from the clipboard.
The code is rendered as a copy-pasteable Julia script with the value of each statement
shown as a `#>` comment, alongside any `print`/logging output. Assignments and definitions
(`function`, `struct`, `module`, etc.) are not echoed. Comments and formatting are
preserved as written.

# Keyword arguments
- `venue=:gh`: output format — `:gh` for GitHub-Flavored Markdown (default), `:discord` for Discord
  (same as `:gh` but the advertisement note uses Discord's `-# ` subtext syntax instead of `<sup>`),
  `:slack` for Slack (strips the language identifier from the code fence).
- `temp=true`: create a temporary isolated environment and auto-add packages from `using`/`import`.
  When `false`, code runs in the current environment without auto-adding packages (to avoid
  polluting the user's project).
- `newprocess=true`: run the MWE in a fresh Julia process; startup files are disabled to ensure
  reproducibility. If `newprocess=false`, the MWE runs in the current session. If also `temp=true`,
  a temporary project is activated for the execution and then restored.
- `manifest=false`: append the `Manifest.toml` in a collapsible `<details>` block.
- `advertise=nothing`: append a footer noting the date, this package, and Julia version used.
  If `nothing` (the default), this is `false` for `:slack` and `true` otherwise.
- `versioninfo=nothing`: whether to append a collapsible "Environment" block showing the output
  of `versioninfo()`. If `nothing` (the default), this is `true` for `:gh` and `false` otherwise.
- `preview=nothing`: which viewer shows the rendered result (see [`preview`](@ref)) —
  `:editor` (the host editor's viewer panel), `:browser`, or `false` (don't preview). If
  `nothing` (the default), this is `false` in non-interactive sessions, otherwise `:editor`
  when an editor viewer panel is available and `:browser` otherwise.
- `packagespecs=PackageSpec[]`: vector of [`Pkg.PackageSpec`](https://pkgdocs.julialang.org/v1/api/#Pkg.PackageSpec)s for packages that need a specific
  version, git revision, URL, or local path.
- `manifest_path=nothing`: path to an existing `Manifest.toml` to use as-is.
  Mutually exclusive with `packagespecs`.
- `verbose=false`: if `true`, show Pkg output (downloads, resolver messages) during environment
  setup.
- `julia_args=""`: extra command-line flags passed through to the isolated Julia process, e.g.
  `"-t 4"` or `"--check-bounds=no"`. Only valid when `newprocess=true`.
- `plot_dir="MWEPlots"`: directory in which plots produced by the code are saved as PNGs.
  A visible `**Insert plot here: ...**` placeholder marks each plot's position in the Markdown.
  End a line with `;` to suppress capture for that expression.
- `continue_on_error=false`: by default, execution stops at the first expression that throws.
  If `true`, the error is shown as `#> ERROR: ...` and the remaining expressions still run,
  which is useful for contrasting failing and working variants in one MWE. The collapsible
  stacktrace section (`:gh` only) then holds every error's stacktrace, each headed by its
  error. A syntax error always stops execution.
- `copy_to_clipboard=true`: copy the generated Markdown to the clipboard. If `false` (or if
  copying fails), the Markdown is printed instead. Either way, it is also returned as an
  [`MWEResult`](@ref).

!!! tip
    The defaults above (except `packagespecs` and `manifest_path`) can be changed
    persistently with [`set_defaults!`](@ref).

# Examples

```julia
# Run code already copied to the clipboard:
mwe()

# Format for Slack:
mwe(; venue=:slack)

# Run an explicit string:
mwe(\"""
using Statistics
mean([1, 2, 3])
\""")

# Comments are preserved:
mwe(\"""
1+1 # This comment is preserved
\""")
```

Pin a package to a specific version:

```julia
using Pkg
mwe(\"""
using Example
Example.hello("World")
\"""; packagespecs=[PackageSpec(name="Example", version="0.5.3")])
```
"""
function mwe(
    code::AbstractString = clipboard();
    venue::Symbol = _default(:venue),
    temp::Bool = _default(:temp),
    newprocess::Bool = _default(:newprocess),
    manifest::Bool = _default(:manifest),
    advertise::Union{Bool,Nothing} = _default(:advertise),
    packagespecs::Vector = Pkg.PackageSpec[],
    manifest_path::Union{AbstractString,Nothing} = nothing,
    verbose::Bool = _default(:verbose),
    versioninfo::Union{Bool,Nothing} = _default(:versioninfo),
    julia_args::AbstractString = _default(:julia_args),
    plot_dir::AbstractString = _default(:plot_dir),
    preview::Union{Bool,Symbol,Nothing} = _default(:preview),
    continue_on_error::Bool = _default(:continue_on_error),
    copy_to_clipboard::Bool = _default(:copy_to_clipboard),
)
    _run_mwe(
        code;
        venue,
        temp,
        newprocess,
        manifest,
        advertise,
        packagespecs,
        manifest_path,
        verbose,
        versioninfo,
        julia_args,
        plot_dir,
        preview,
        continue_on_error,
        copy_to_clipboard,
    )
end

# Strip a copy-pasted `julia> ` REPL transcript down to runnable code: drop the
# `julia> ` prompt, dedent continuation lines (the REPL indents them to align
# under the prompt), and discard anything else (printed output, blank lines).
const _RESCUE_PROMPT_RE = r"^julia> ?"
const _RESCUE_CONTINUATION_RE = r"^ {7}"

function _rescue_transcript(text::AbstractString)
    lines = split(replace(text, "\r\n" => "\n"), '\n')
    code_lines = String[]
    for line in lines
        if occursin(_RESCUE_PROMPT_RE, line)
            push!(code_lines, replace(line, _RESCUE_PROMPT_RE => ""; count = 1))
        elseif occursin(_RESCUE_CONTINUATION_RE, line) && !isempty(strip(line))
            push!(code_lines, replace(line, _RESCUE_CONTINUATION_RE => ""; count = 1))
        end
        # else: blank line or printed output -- discard
    end
    return join(code_lines, "\n")
end

"""
    mwe_rescue([transcript]; kwargs...)

Rescue a copy-pasted Julia REPL transcript into an MWE: strips the `julia> `
prompt, dedents continuation lines, discards printed output, then runs the
remaining code through [`mwe`](@ref).

If `transcript` is omitted, it is read from the clipboard.

# Keyword arguments

Accepts the same keyword arguments (with the same defaults) as [`mwe`](@ref).

# Examples

```julia
mwe_rescue(\"""
julia> x = 1 + 1
2

julia> x * 2
4
\"""; advertise=false)
```
Produces the same MWE as `mwe("x = 1 + 1\\nx * 2"; advertise=false)`.

!!! note
    Only the plain `julia> ` prompt is recognized.
"""
function mwe_rescue(
    transcript::AbstractString = clipboard();
    venue::Symbol = _default(:venue),
    temp::Bool = _default(:temp),
    newprocess::Bool = _default(:newprocess),
    manifest::Bool = _default(:manifest),
    advertise::Union{Bool,Nothing} = _default(:advertise),
    packagespecs::Vector = Pkg.PackageSpec[],
    manifest_path::Union{AbstractString,Nothing} = nothing,
    verbose::Bool = _default(:verbose),
    versioninfo::Union{Bool,Nothing} = _default(:versioninfo),
    julia_args::AbstractString = _default(:julia_args),
    plot_dir::AbstractString = _default(:plot_dir),
    preview::Union{Bool,Symbol,Nothing} = _default(:preview),
    continue_on_error::Bool = _default(:continue_on_error),
    copy_to_clipboard::Bool = _default(:copy_to_clipboard),
)
    _run_mwe(
        _rescue_transcript(transcript);
        venue,
        temp,
        newprocess,
        manifest,
        advertise,
        packagespecs,
        manifest_path,
        verbose,
        versioninfo,
        julia_args,
        plot_dir,
        preview,
        continue_on_error,
        copy_to_clipboard,
    )
end

"""
    mwe_invert([text])

Invert a rendered MWE back into plain code: drop every line that starts with
`#>` (the output lines emitted by [`mwe`](@ref)/[`@mwe`](@ref)) and return
what's left, unexecuted.

If `text` is omitted, it is read from the clipboard — e.g. paste in the code
block copied from a GitHub issue. The inverted code is copied back to the
clipboard when possible, unless disabled with
`set_defaults!(copy_to_clipboard=false)`.

# Examples

```julia
mwe_invert(\"""
1 + 1
#> 2
\""")
```
Returns `"1 + 1"`.
"""
function mwe_invert(text::AbstractString = clipboard())
    lines = split(replace(text, "\r\n" => "\n"), '\n')
    code = join((line for line in lines if !startswith(line, "#>")), "\n")

    copy_to_clipboard = _default(:copy_to_clipboard)
    clipboard_ok = copy_to_clipboard && _try_clipboard(code)
    if clipboard_ok
        @info "Inverted code copied to clipboard!"
    elseif copy_to_clipboard
        @info "Could not copy to clipboard — printing below."
    end
    (clipboard_ok && isinteractive()) || println(code)
    return code
end

"""
    MWEResult

Wraps the Markdown string produced by `mwe`. Displays silently in the REPL —
access the Markdown string via `.md`.
"""
struct MWEResult
    md::String
end

# Copy `str` to the clipboard, returning whether that worked (e.g. it fails on a headless
# machine without a clipboard tool).
function _try_clipboard(str::AbstractString)
    try
        clipboard(str)
        return true
    catch
        return false
    end
end

Base.show(::IO, ::MIME"text/plain", ::MWEResult) = nothing
Base.show(io::IO, r::MWEResult) = print(io, r.md)
Base.String(r::MWEResult) = r.md

# ── Macro helpers ──────────────────────────────────────────────────────────────

# Base.remove_linenums! strips LineNumberNodes from :block/:quote but leaves
# them in macrocall arg lists.
# string() then prints them as ` #= file:line =#` annotations. Strip those.
# Top-level nodes can also be bare literals or symbols (e.g. a final `42`),
# which are not `Expr`; render those directly.
function _expr_to_display_string(node)
    node isa Expr || return string(node)
    s = string(Base.remove_linenums!(deepcopy(node)))
    return replace(s, r"#= [^\n=]*:\d+ =# ?" => "")
end

function _block_to_code_string(ex::Expr)
    ex.head == :block || error("@mwe expects a begin...end block")
    lines = String[]
    for arg in ex.args
        arg isa LineNumberNode && continue
        push!(lines, _expr_to_display_string(arg))
    end
    return join(lines, "\n")
end

# ── Package helpers ────────────────────────────────────────────────────────────

function _is_stdlib(name::AbstractString)
    name in ("Base", "Core", "Main") && return true
    return isdir(joinpath(Sys.STDLIB, name))
end

function _extract_packages(code_str::AbstractString)
    packages = String[]
    toplevel = Meta.parseall(code_str)
    for node in toplevel.args
        node isa LineNumberNode && continue
        node isa Expr || continue
        node.head in (:using, :import) || continue
        for item in node.args
            item isa Expr || continue
            # `import Foo as Bar` wraps the module path in an `:as` node.
            inner = item.head == :as ? item.args[1] : item
            inner isa Expr || continue
            top = if inner.head == :.
                string(first(inner.args))
            elseif inner.head == :(:)
                src = inner.args[1]
                src isa Expr && src.head == :. ? string(first(src.args)) : nothing
            else
                nothing
            end
            isnothing(top) && continue
            push!(packages, top)
        end
    end
    return filter(!_is_stdlib, unique(packages))
end

function _spec_name(spec::Pkg.PackageSpec)
    n = try
        spec.name
    catch
        nothing
    end
    !isnothing(n) && !isempty(n) && return n
    src = try
        spec.url
    catch
        nothing
    end
    if isnothing(src)
        src = try
            spec.path
        catch
            nothing
        end
    end
    isnothing(src) && return nothing
    base = basename(rstrip(src, '/'))
    return endswith(base, ".jl") ? base[1:(end-3)] : base
end

function _repr_packagespec(spec::Pkg.PackageSpec)
    parts = String[]
    _get(f) =
        try
            f()
        catch
            nothing
        end

    (n = _get(() -> spec.name); !isnothing(n) && !isempty(n)) &&
        push!(parts, "name=$(repr(n))")
    (u = _get(() -> spec.uuid); !isnothing(u)) && push!(parts, "uuid=$(repr(string(u)))")

    let v = _get(() -> spec.version)
        if !isnothing(v)
            v_str = string(v)
            (!isempty(v_str) && v_str != "*") && push!(parts, "version=$(repr(v_str))")
        end
    end

    url = _get(() -> spec.repo.source)
    isnothing(url) && (url = _get(() -> spec.url))
    (!isnothing(url) && !isempty(url)) && push!(parts, "url=$(repr(url))")

    rev = _get(() -> spec.repo.rev)
    isnothing(rev) && (rev = _get(() -> spec.rev))
    (!isnothing(rev) && !isempty(rev)) && push!(parts, "rev=$(repr(rev))")

    (p = _get(() -> spec.path); !isnothing(p) && !isempty(p)) &&
        push!(parts, "path=$(repr(p))")
    (s = _get(() -> spec.subdir); !isnothing(s) && !isempty(s)) &&
        push!(parts, "subdir=$(repr(s))")

    return "Pkg.PackageSpec($(join(parts, ", ")))"
end

function _describe_packagespec(spec::Pkg.PackageSpec)
    _get(f) =
        try
            f()
        catch
            nothing
        end

    name = let n = _spec_name(spec)
        isnothing(n) ? "?" : n
    end

    v = _get(() -> spec.version)
    v_str = if !isnothing(v)
        s = string(v)
        (isempty(s) || s == "*") ? nothing : s
    end

    url = _get(() -> spec.repo.source)
    isnothing(url) && (url = _get(() -> spec.url))

    rev = _get(() -> spec.repo.rev)
    isnothing(rev) && (rev = _get(() -> spec.rev))

    path = _get(() -> spec.path)

    if !isnothing(v_str)
        "$name v$v_str"
    elseif !isnothing(rev)
        "$name#$rev"
    elseif !isnothing(url)
        "$name ($url)"
    elseif !isnothing(path) && !isempty(path)
        "$name (local)"
    else
        name
    end
end

# ── Plot capture ───────────────────────────────────────────────────────────────

const _PLOT_MARKER = "__MWE_PLOT__:"

struct _PlotSink <: Base.AbstractDisplay
    save::Function
end
Base.displayable(::_PlotSink, ::MIME"image/png") = true
function Base.display(d::_PlotSink, x)
    showable(MIME("image/png"), x) || throw(MethodError(Base.display, (d, x)))
    d.save(x)
    return nothing
end
Base.display(d::_PlotSink, ::MIME"image/png", x) = (d.save(x); nothing)

_plot_placeholder(path::AbstractString) = "**Insert plot here: $path**"
const _PLOT_PLACEHOLDER_RE = r"^\*\*Insert plot here: (.+)\*\*$"

# Flush the current run of non-plot output lines into `blocks` as a fenced code
# block, then clear `seg_lines` for the next run. Hoisted out of `_assemble_body`
# (rather than a nested closure) since jetls's inference gets confused by
# `rstrip(join(...))` chains inside locally-defined functions.
function _flush_segment!(
    blocks::Vector{String},
    seg_lines::Vector{String},
    lang::AbstractString,
)
    seg = rstrip(join(seg_lines, '\n'))
    isempty(seg) || push!(blocks, "```$lang\n$seg\n```")
    empty!(seg_lines)
    return nothing
end

# Split the captured output at plot markers so each plot becomes a visible
# placeholder between code fences, at the position where it was produced.
function _assemble_body(repl_output::AbstractString, lang::AbstractString)
    blocks = String[]
    plot_paths = String[]
    seg_lines = String[]
    for line in eachsplit(repl_output, '\n')
        if startswith(line, _PLOT_MARKER)
            path = String(chopprefix(line, _PLOT_MARKER))
            push!(plot_paths, path)
            _flush_segment!(blocks, seg_lines, lang)
            push!(blocks, _plot_placeholder(replace(path, '\\' => '/')))
        else
            push!(seg_lines, String(line))
        end
    end
    _flush_segment!(blocks, seg_lines, lang)
    isempty(blocks) && return "```$lang\n$repl_output\n```", plot_paths
    return join(blocks, "\n\n"), plot_paths
end

include("preview.jl")

# ── Driver script ──────────────────────────────────────────────────────────────

function _build_driver_script(
    code_str::AbstractString;
    stacktrace_path::Union{AbstractString,Nothing} = nothing,
    versioninfo_path::Union{AbstractString,Nothing} = nothing,
    plot_dir::Union{AbstractString,Nothing} = nothing,
    continue_on_error::Bool = false,
)
    versioninfo_stmt = isnothing(versioninfo_path) ? "" : """
    using InteractiveUtils
    open($(repr(versioninfo_path)), "w") do _mwe_vio
        InteractiveUtils.versioninfo(_mwe_vio)
    end
    """
    plot_setup = isnothing(plot_dir) ? "" : """
    const _mwe_plot_count = Ref(0)
    const _mwe_pending_plots = String[]
    function _mwe_save_plot(x)
        mkpath($(repr(String(plot_dir))))
        _mwe_plot_count[] += 1
        _mwe_path = joinpath(
            $(repr(String(plot_dir))),
            string("plot-", _mwe_plot_count[], ".png"),
        )
        open(_io -> Base.invokelatest(show, _io, MIME"image/png"(), x), _mwe_path, "w")
        push!(_mwe_pending_plots, _mwe_path)
        return nothing
    end
    struct _MWEPlotDisplay <: Base.AbstractDisplay end
    Base.displayable(::_MWEPlotDisplay, ::MIME"image/png") = true
    function Base.display(_d::_MWEPlotDisplay, x)
        showable(MIME("image/png"), x) || throw(MethodError(Base.display, (_d, x)))
        _mwe_save_plot(x)
    end
    Base.display(::_MWEPlotDisplay, ::MIME"image/png", x) = _mwe_save_plot(x)
    pushdisplay(_MWEPlotDisplay())
    """
    # Runs after each expression: saves a png-showable value (unless suppressed with a
    # trailing `;`) and emits one marker line per captured plot at that position.
    plot_capture = isnothing(plot_dir) ? "" : """
            if _mwe_err === nothing && _mwe_val !== nothing &&
               Base.invokelatest(showable, MIME("image/png"), _mwe_val) &&
               !_mwe_ends_with_semicolon(_mwe_chunk)
                try
                    _mwe_save_plot(_mwe_val)
                    _mwe_val = nothing
                catch _mwe_save_err
                    _mwe_prefix_output(
                        "ERROR: failed to save plot: " * sprint(showerror, _mwe_save_err),
                    )
                end
            end
            for _mwe_plot_path in _mwe_pending_plots
                println($(repr(_PLOT_MARKER)), _mwe_plot_path)
            end
            empty!(_mwe_pending_plots)
    """
    return """
    using Logging

    const _mwe_ansi_re = r"\\e\\[[0-9;]*[A-Za-z]"
    function _mwe_prefix_output(str)
        isempty(str) && return
        str = replace(str, _mwe_ansi_re => "")
        for line in split(rstrip(str, '\\n'), '\\n')
            println("#> ", line)
        end
    end
    function _mwe_is_comment_or_blank(line)
        stripped = lstrip(line)
        return isempty(stripped) || startswith(stripped, '#')
    end
    function _mwe_find_expr_end_line(_mwe_src_lines, _mwe_start_line, _mwe_nominal_end)
        _mwe_end = _mwe_nominal_end
        while _mwe_end >= _mwe_start_line && _mwe_is_comment_or_blank(_mwe_src_lines[_mwe_end])
            _mwe_end -= 1
        end
        return max(_mwe_end, _mwe_start_line)
    end
    # End line of the *last* expression: trims trailing blank lines only (unlike
    # `_mwe_find_expr_end_line`, comments are kept -- there is no following
    # expression to reclaim them).
    function _mwe_find_final_end_line(_mwe_src_lines, _mwe_start_line, _mwe_nominal_end)
        _mwe_end = _mwe_nominal_end
        while _mwe_end >= _mwe_start_line && isempty(strip(_mwe_src_lines[_mwe_end]))
            _mwe_end -= 1
        end
        return max(_mwe_end, _mwe_start_line)
    end
    const _MWE_SUPPRESSED_HEADS =
        (:(=), :function, :struct, :abstract, :primitive, :module, :macro)
    const _MWE_DEFINITION_MACROS = $(repr(_DEFINITION_MACROS))
    _mwe_macro_name(name::Symbol) = name
    _mwe_macro_name(name::GlobalRef) = name.name
    _mwe_macro_name(name::QuoteNode) = _mwe_macro_name(name.value)
    _mwe_macro_name(name::Expr) =
        name.head === :. ? _mwe_macro_name(name.args[end]) : nothing
    _mwe_macro_name(_) = nothing
    function _mwe_suppresses_display(ex)
        while ex isa Expr && !isempty(ex.args)
            if ex.head in (:local, :global, :const, :toplevel)
                ex = ex.args[end]
            elseif ex.head === :macrocall &&
                   _mwe_macro_name(ex.args[1]) in _MWE_DEFINITION_MACROS
                ex = ex.args[end]
            else
                break
            end
        end
        return ex isa Expr && ex.head in _MWE_SUPPRESSED_HEADS
    end
    function _mwe_ends_with_semicolon(str)
        for line in Iterators.reverse(split(str, '\\n'))
            _mwe_is_comment_or_blank(line) && continue
            return endswith(rstrip(replace(line, r"\\s#[^\\"]*\$" => "")), ';')
        end
        return false
    end
    $plot_setup
    const _mwe_code = $(repr(code_str))
    const _mwe_src_lines = split(_mwe_code, '\\n')

    # Pair each expression with the line its code starts on. The first item
    # always starts at line 1 so that comments preceding it are not dropped.
    # Start lines come from parsing one statement at a time, since
    # `Meta.parseall`'s LineNumberNodes are wrong on Julia 1.10 after
    # `;`-terminated statements.
    function _mwe_skip_trivia(code, pos)
        while pos <= ncodeunits(code)
            if isspace(code[pos])
                pos = nextind(code, pos)
            elseif startswith(SubString(code, pos), "#=")
                block_end = findnext("=#", code, pos + 2)
                pos = isnothing(block_end) ? ncodeunits(code) + 1 : last(block_end) + 1
            elseif code[pos] == '#'
                newline = findnext('\\n', code, pos)
                pos = isnothing(newline) ? ncodeunits(code) + 1 : newline
            else
                break
            end
        end
        return pos
    end
    _mwe_items = Tuple{Int,Any}[]
    let _pos = 1
        for _n in Meta.parseall(_mwe_code).args
            _n isa LineNumberNode && continue
            _line = if isempty(_mwe_items)
                1
            else
                _start = _mwe_skip_trivia(_mwe_code, _pos)
                count(==('\\n'), SubString(_mwe_code, 1, prevind(_mwe_code, _start))) + 1
            end
            push!(_mwe_items, (_line, _n))
            _pos = Meta.parse(_mwe_code, _pos; raise = false)[2]
        end
    end

    # Precompute each expression's trimmed end line, then derive its display
    # start: the first item keeps the whole leading region; later items start
    # right after the previous item's end, so anything left in the gap
    # (comments and/or blank lines) is preserved.
    _mwe_end_lines = Int[]
    for (i, (_mwe_start, _)) in enumerate(_mwe_items)
        if i < length(_mwe_items)
            _mwe_nominal_end = _mwe_items[i + 1][1] - 1
            push!(_mwe_end_lines, _mwe_find_expr_end_line(_mwe_src_lines, _mwe_start, _mwe_nominal_end))
        else
            push!(
                _mwe_end_lines,
                _mwe_find_final_end_line(_mwe_src_lines, _mwe_start, length(_mwe_src_lines)),
            )
        end
    end
    _mwe_display_starts =
        [i == 1 ? 1 : _mwe_end_lines[i - 1] + 1 for i in eachindex(_mwe_items)]

    for (i, (_mwe_start, _mwe_node)) in enumerate(_mwe_items)
        if _mwe_node isa Expr && _mwe_node.head === :error
            _mwe_prefix_output("ERROR: " * sprint(showerror, _mwe_node.args[1]))
            break
        end
        _mwe_end = _mwe_end_lines[i]
        _mwe_chunk = rstrip(join(_mwe_src_lines[_mwe_display_starts[i]:_mwe_end], '\\n'))
        println(_mwe_chunk)

        _mwe_original_out = Base.stdout
        _mwe_original_err = Base.stderr
        _mwe_rd_out, _mwe_wr_out = redirect_stdout()
        _mwe_rd_err, _mwe_wr_err = redirect_stderr()
        local _mwe_val = nothing
        local _mwe_err = nothing
        local _mwe_bt = nothing
        try
            _mwe_val = with_logger(ConsoleLogger(_mwe_wr_err, Logging.Info)) do
                Base.invokelatest(Core.eval, Main, _mwe_node)
            end
        catch _e
            _mwe_err = _e
            _mwe_bt = catch_backtrace()
        finally
            redirect_stdout(_mwe_original_out)
            redirect_stderr(_mwe_original_err)
            close(_mwe_wr_out)
            close(_mwe_wr_err)
        end
        _mwe_captured_out = read(_mwe_rd_out, String)
        _mwe_captured_err = read(_mwe_rd_err, String)
        close(_mwe_rd_out)
        close(_mwe_rd_err)

        _mwe_prefix_output(_mwe_captured_out)
        _mwe_prefix_output(_mwe_captured_err)
    $plot_capture
        if !isnothing(_mwe_err)
            _mwe_err_str = Base.invokelatest(sprint, showerror, _mwe_err)
            _mwe_prefix_output("ERROR: " * _mwe_err_str)
            if $(isnothing(stacktrace_path) ? "false" : "true")
                _mwe_frames = Base.stacktrace(_mwe_bt)
                _mwe_cutoff = findfirst(
                    f -> f.func === :eval && endswith(String(f.file), "boot.jl"),
                    _mwe_frames,
                )
                _mwe_frames = isnothing(_mwe_cutoff) ? _mwe_frames : _mwe_frames[1:_mwe_cutoff-1]
                # Each error is appended under a marker line naming it (even without
                # frames, so the host knows how many errors there were).
                open($(repr(stacktrace_path)), "a") do _mwe_st_io
                    println(
                        _mwe_st_io,
                        $(repr(_STACKTRACE_MARKER)),
                        first(split(_mwe_err_str, '\\n')),
                    )
                    isempty(_mwe_frames) ||
                        Base.invokelatest(Base.show_backtrace, _mwe_st_io, _mwe_frames)
                    println(_mwe_st_io)
                end
            end
            $(continue_on_error ? "continue" : "break")
        end
        if !_mwe_suppresses_display(_mwe_node) &&
           !_mwe_ends_with_semicolon(_mwe_chunk) &&
           _mwe_val !== nothing &&
           isempty(_mwe_captured_out)
            _mwe_buf = IOBuffer()
            Base.invokelatest(
                show,
                IOContext(_mwe_buf, :limit => true, :color => false),
                MIME"text/plain"(),
                _mwe_val,
            )
            _mwe_prefix_output(String(take!(_mwe_buf)))
        end
    end
    $versioninfo_stmt
    """
end

# ── Environment setup ──────────────────────────────────────────────────────────

function _setup_temp_env!(
    tmpdir::AbstractString,
    code_str::AbstractString,
    packagespecs::Vector,
    manifest_path::Union{AbstractString,Nothing} = nothing;
    verbose::Bool = false,
)
    install_names = String[]

    if !isnothing(manifest_path)
        cp(manifest_path, joinpath(tmpdir, "Manifest.toml"))
        setup_script = "using Pkg\nPkg.instantiate()\n"
    else
        packages = _extract_packages(code_str)

        spec_names = Set(filter(!isnothing, _spec_name.(packagespecs)))
        packages = filter(p -> p ∉ spec_names, packages)

        append!(install_names, packages)
        append!(install_names, filter(!isnothing, _spec_name.(packagespecs)))

        add_stmts = String[]
        isempty(packages) || push!(add_stmts, "Pkg.add([$(join(repr.(packages), ", "))])")
        for spec in packagespecs
            push!(add_stmts, "Pkg.add($(_repr_packagespec(spec)))")
        end
        push!(add_stmts, "Pkg.instantiate()")

        setup_script = "using Pkg\n$(join(add_stmts, "\n"))\n"
    end

    julia_exe = joinpath(Sys.BINDIR, Base.julia_exename())
    cmd = addenv(
        `$julia_exe --project=$tmpdir --startup-file=no -e $setup_script`,
        "JULIA_LOAD_PATH" => join(["@", "@stdlib"], Sys.iswindows() ? ";" : ":"),
    )
    if isempty(install_names)
        @info "Setting up environment..."
    else
        @info "Setting up environment: $(join(install_names, ", "))..."
    end
    verbose ? run(cmd) : run(pipeline(cmd; stdout = devnull, stderr = devnull))
    @info "Running code..."
end

# ── Execution backends ─────────────────────────────────────────────────────────

function _run_in_new_process(
    code_str::AbstractString;
    temp::Bool = true,
    manifest::Bool = true,
    packagespecs::Vector = Pkg.PackageSpec[],
    manifest_path::Union{AbstractString,Nothing} = nothing,
    verbose::Bool = false,
    versioninfo::Bool = false,
    julia_args::AbstractString = "",
    plot_dir::Union{AbstractString,Nothing} = nothing,
    continue_on_error::Bool = false,
)
    mktempdir() do tmpdir
        temp && _setup_temp_env!(tmpdir, code_str, packagespecs, manifest_path; verbose)

        stacktrace_path = joinpath(tmpdir, "mwe_stacktrace.txt")
        versioninfo_path = versioninfo ? joinpath(tmpdir, "mwe_versioninfo.txt") : nothing
        script_path = joinpath(tmpdir, "mwe_driver.jl")
        write(
            script_path,
            _build_driver_script(
                code_str;
                stacktrace_path,
                versioninfo_path,
                plot_dir,
                continue_on_error,
            ),
        )

        julia_exe = joinpath(Sys.BINDIR, Base.julia_exename())
        project_flag = temp ? "--project=$tmpdir" : "--project=@."
        extra_flags = Cmd(Base.shell_split(julia_args))
        cmd = `$julia_exe $project_flag --startup-file=no $extra_flags -q $script_path`
        temp && (
            cmd = addenv(
                cmd,
                "JULIA_LOAD_PATH" =>
                    join(["@", "@stdlib"], Sys.iswindows() ? ";" : ":"),
            )
        )
        # Let GR (Plots.jl's default backend) render PNGs headless in the subprocess.
        isnothing(plot_dir) ||
            (cmd = addenv(cmd, "GKSwstype" => get(ENV, "GKSwstype", "100")))

        repl_output = try
            readchomp(cmd)
        catch e
            error("MWE execution failed:\n$(sprint(showerror, e))")
        end

        manifest_str = ""
        if manifest && temp
            mp = joinpath(tmpdir, "Manifest.toml")
            isfile(mp) && (manifest_str = read(mp, String))
        end

        env_str = ""
        if !isnothing(versioninfo_path) && isfile(versioninfo_path)
            env_str = rstrip(read(versioninfo_path, String), '\n')
        end

        errors =
            isfile(stacktrace_path) ? _parse_stacktraces(read(stacktrace_path, String)) :
            Pair{String,String}[]

        return repl_output, manifest_str, env_str, errors
    end
end

struct CapturedError{E,B<:Vector}
    exception::E
    backtrace::B
end

struct EvalResult{V,E<:Union{Nothing,CapturedError}}
    value::V
    stdout::String
    stderr::String
    error::E
end

function _capture_eval(ex)
    original_out = Base.stdout
    original_err = Base.stderr
    rd_out, wr_out = redirect_stdout()
    rd_err, wr_err = redirect_stderr()
    local val = nothing
    local captured_error = nothing
    try
        val = Logging.with_logger(Logging.ConsoleLogger(wr_err, Logging.Info)) do
            Base.invokelatest(Core.eval, Main, ex)
        end
    catch e
        captured_error = CapturedError(e, catch_backtrace())
    finally
        redirect_stdout(original_out)
        redirect_stderr(original_err)
        close(wr_out)
        close(wr_err)
    end
    captured_out = read(rd_out, String)
    captured_err = read(rd_err, String)
    close(rd_out)
    close(rd_err)
    return EvalResult(val, captured_out, captured_err, captured_error)
end

# Packages sometimes print raw ANSI escapes (e.g. terminal color codes) straight to
# stdout, bypassing Julia's own color system entirely — so the `:color => false`
# IOContext used for `show`n values can't suppress them. Strip them here instead,
# since the rendered `#>` line is plain text (Markdown code fence / preview HTML).
const _ANSI_RE = r"\e\[[0-9;]*[A-Za-z]"
_strip_ansi(s::AbstractString) = replace(s, _ANSI_RE => "")

function _prefix_lines(io::IO, str::AbstractString, prefix::AbstractString)
    isempty(str) && return
    for line in split(rstrip(_strip_ansi(str), '\n'), '\n')
        println(io, prefix, line)
    end
end

# Keep only frames above the Core.eval boundary — everything below is driver
# or REPL infrastructure irrelevant to the user's code.
function _user_frames(bt::Vector)
    frames = Base.stacktrace(bt)
    cutoff = findfirst(f -> f.func === :eval && endswith(String(f.file), "boot.jl"), frames)
    return isnothing(cutoff) ? frames : frames[1:(cutoff-1)]
end

# ── Stacktraces ────────────────────────────────────────────────────────────────

# Both backends record each error thrown as `first line of message => stacktrace`
# (empty when there are no user frames). The driver script writes them to a file,
# each under a line starting with this marker.
const _STACKTRACE_MARKER = "__MWE_STACKTRACE__:"

function _parse_stacktraces(str::AbstractString)
    msgs = String[]
    trace_lines = Vector{String}[]
    for line in eachsplit(str, '\n')
        if startswith(line, _STACKTRACE_MARKER)
            push!(msgs, String(chopprefix(line, _STACKTRACE_MARKER)))
            push!(trace_lines, String[])
        elseif !isempty(trace_lines)
            push!(trace_lines[end], String(line))
        end
    end
    return Pair{String,String}[
        msg => String(strip(join(lines, '\n'), '\n')) for
        (msg, lines) in zip(msgs, trace_lines)
    ]
end

# A lone stacktrace is shown as is; with several errors, each stacktrace is headed by
# its error, as in the REPL, so the reader can tell which belongs to which.
function _format_stacktraces(errors::Vector{Pair{String,String}})
    traces = filter(!isempty ∘ last, errors)
    length(errors) == 1 && return join(last.(traces))
    return join(("ERROR: $msg\n$trace" for (msg, trace) in traces), "\n\n")
end

# Check if a source line contains only whitespace or a comment.
function _is_comment_or_blank(line::AbstractString)
    stripped = lstrip(line)
    return isempty(stripped) || startswith(stripped, '#')
end

# Find the actual end line of an expression, excluding trailing comment/blank lines.
function _find_expr_end_line(
    src_lines::Vector{<:AbstractString},
    start_line::Int,
    nominal_end_line::Int,
)
    end_line = nominal_end_line
    # Walk backward from nominal_end_line, skipping comment-only and blank lines.
    while end_line >= start_line && _is_comment_or_blank(src_lines[end_line])
        end_line -= 1
    end
    # If we walked past the start line, use the start line.
    return max(end_line, start_line)
end

# Find the end line of the *last* expression in the source: trims trailing
# blank lines only (unlike `_find_expr_end_line`, comment lines are kept, since
# there is no following expression to reclaim them).
function _find_final_end_line(
    src_lines::Vector{<:AbstractString},
    start_line::Int,
    nominal_end_line::Int,
)
    end_line = nominal_end_line
    while end_line >= start_line && isempty(strip(src_lines[end_line]))
        end_line -= 1
    end
    return max(end_line, start_line)
end

# Index of the first character at or after `pos` that is not whitespace or a comment.
function _skip_trivia(code::AbstractString, pos::Int)
    while pos <= ncodeunits(code)
        if isspace(code[pos])
            pos = nextind(code, pos)
        elseif startswith(SubString(code, pos), "#=")
            block_end = findnext("=#", code, pos + 2)
            pos = isnothing(block_end) ? ncodeunits(code) + 1 : last(block_end) + 1
        elseif code[pos] == '#'
            newline = findnext('\n', code, pos)
            pos = isnothing(newline) ? ncodeunits(code) + 1 : newline
        else
            break
        end
    end
    return pos
end

# Pair each top-level expression with the line its code starts on. The first item
# always starts at line 1 so that comments preceding it are not dropped. Start lines
# come from parsing one statement at a time, since `Meta.parseall`'s LineNumberNodes
# are wrong on Julia 1.10 after `;`-terminated statements.
function _parse_items(code::AbstractString)
    items = Tuple{Int,Any}[]
    pos = 1
    for node in Meta.parseall(code).args
        node isa LineNumberNode && continue
        line = if isempty(items)
            1
        else
            start = _skip_trivia(code, pos)
            count(==('\n'), SubString(code, 1, prevind(code, start))) + 1
        end
        push!(items, (line, node))
        pos = Meta.parse(code, pos; raise = false)[2]
    end
    return items
end

function _format_error(ce::CapturedError; stacktrace::Bool = false)
    msg = Base.invokelatest(sprint, showerror, ce.exception)
    stacktrace || return msg
    frames = _user_frames(ce.backtrace)
    st =
        isempty(frames) ? "" : "\n" * Base.invokelatest(sprint, Base.show_backtrace, frames)
    return msg * st
end

# Expression heads whose value is a byproduct of binding a name (assignment) or
# declaring something (function/type/module), not a value the user asked to see.
# Short-form function definitions (`f(x) = x + 1`) also parse to `:(=)`.
const _MWE_SUPPRESSED_HEADS =
    (:(=), :function, :struct, :abstract, :primitive, :module, :macro)

# Macros that only annotate the definition they wrap, so that definition is not echoed
# either (e.g. `@noinline f(x) = x`, or a docstring, which parses as a `Core.@doc` call).
# Other macros are left alone, since they may return a value worth showing (e.g.
# `@macroexpand f(x) = x`).
const _DEFINITION_MACROS = (
    Symbol("@doc"),
    Symbol("@inline"),
    Symbol("@noinline"),
    Symbol("@kwdef"),
    Symbol("@generated"),
    Symbol("@nospecialize"),
    Symbol("@propagate_inbounds"),
    Symbol("@assume_effects"),
)

# The name of a macro as written, e.g. `@inline`, `Base.@kwdef` or `Core.@doc`.
_macro_name(name::Symbol) = name
_macro_name(name::GlobalRef) = name.name
_macro_name(name::QuoteNode) = _macro_name(name.value)
_macro_name(name::Expr) = name.head === :. ? _macro_name(name.args[end]) : nothing
_macro_name(_) = nothing

function _suppresses_display(ex)
    # `a; b` (and `a;`) parse as `Expr(:toplevel, ...)`; judge by the last statement.
    while ex isa Expr && !isempty(ex.args)
        if ex.head in (:local, :global, :const, :toplevel)
            ex = ex.args[end]
        elseif ex.head === :macrocall && _macro_name(ex.args[1]) in _DEFINITION_MACROS
            ex = ex.args[end]
        else
            break
        end
    end
    return ex isa Expr && ex.head in _MWE_SUPPRESSED_HEADS
end

# Whether the last line of code in `str` ends with `;` (ignoring blank lines and
# trailing comments), which suppresses the value like in the REPL.
function _ends_with_semicolon(str::AbstractString)
    for line in Iterators.reverse(split(str, '\n'))
        _is_comment_or_blank(line) && continue
        return endswith(rstrip(replace(line, r"\s#[^\"]*$" => "")), ';')
    end
    return false
end

function _execute_code_in_current_process(
    code_str::AbstractString;
    plot_dir::Union{AbstractString,Nothing} = nothing,
    continue_on_error::Bool = false,
)
    buf = IOBuffer()
    errors = Pair{String,String}[]
    src_lines = split(String(code_str)::String, '\n')
    items = _parse_items(code_str)
    # Precompute each expression's trimmed end line (independent of evaluation),
    # then derive its *display* start: the first item keeps the whole leading
    # region (so comments before it are preserved, as before); later items start
    # right after the previous item's end, so anything left in the gap (comments
    # and/or blank lines) is preserved instead of being dropped.
    end_lines = Int[]
    for (i, (start_line, _)) in enumerate(items)
        if i < length(items)
            nominal_end = items[i+1][1] - 1
            push!(end_lines, _find_expr_end_line(src_lines, start_line, nominal_end))
        else
            push!(end_lines, _find_final_end_line(src_lines, start_line, length(src_lines)))
        end
    end
    display_starts = [i == 1 ? 1 : end_lines[i-1] + 1 for i in eachindex(items)]
    plot_count = Ref(0)
    pending_plots = String[]
    save_plot = function (x)
        pdir = something(plot_dir)
        mkpath(pdir)
        plot_count[] += 1
        path = joinpath(pdir, string("plot-", plot_count[], ".png"))
        open(io -> Base.invokelatest(show, io, MIME"image/png"(), x), path, "w")
        push!(pending_plots, path)
        return nothing
    end
    sink = isnothing(plot_dir) ? nothing : _PlotSink(save_plot)
    isnothing(sink) || pushdisplay(sink)
    try
        for (i, (_, node)) in enumerate(items)
            if node isa Expr && node.head === :error
                _prefix_lines(buf, "ERROR: " * sprint(showerror, node.args[1]), "#> ")
                break
            end
            end_line = end_lines[i]
            ex_str = rstrip(join(src_lines[display_starts[i]:end_line], '\n'))
            result = _capture_eval(node)
            println(buf, ex_str)
            _prefix_lines(buf, result.stdout, "#> ")
            _prefix_lines(buf, result.stderr, "#> ")
            value_to_show = result.value
            if !isnothing(sink)
                if isnothing(result.error) &&
                   value_to_show !== nothing &&
                   Base.invokelatest(showable, MIME("image/png"), value_to_show) &&
                   !_ends_with_semicolon(ex_str)
                    try
                        save_plot(value_to_show)
                        value_to_show = nothing
                    catch save_err
                        _prefix_lines(
                            buf,
                            "ERROR: failed to save plot: " * sprint(showerror, save_err),
                            "#> ",
                        )
                    end
                end
                for p in pending_plots
                    println(buf, _PLOT_MARKER, p)
                end
                empty!(pending_plots)
            end
            err = result.error
            if !isnothing(err)
                err_str = Base.invokelatest(sprint, showerror, err.exception)
                _prefix_lines(buf, "ERROR: " * err_str, "#> ")
                frames = _user_frames(err.backtrace)
                trace =
                    isempty(frames) ? "" :
                    strip(Base.invokelatest(sprint, Base.show_backtrace, frames), '\n')
                push!(errors, String(first(eachsplit(err_str, '\n'))) => String(trace))
                continue_on_error ? continue : break
            end
            if !_suppresses_display(node) &&
               !_ends_with_semicolon(ex_str) &&
               value_to_show !== nothing &&
               isempty(result.stdout)
                val_buf = IOBuffer()
                Base.invokelatest(
                    show,
                    IOContext(val_buf, :limit => true, :color => false),
                    MIME"text/plain"(),
                    value_to_show,
                )
                _prefix_lines(buf, String(take!(val_buf)), "#> ")
            end
        end
    finally
        if !isnothing(sink)
            try
                popdisplay(sink)
            catch
            end
        end
    end
    return rstrip(String(take!(buf)), '\n'), errors
end

function _run_in_current_process(
    code_str::AbstractString;
    temp::Bool = false,
    packagespecs::Vector = Pkg.PackageSpec[],
    manifest_path::Union{AbstractString,Nothing} = nothing,
    verbose::Bool = false,
    versioninfo::Bool = false,
    plot_dir::Union{AbstractString,Nothing} = nothing,
    continue_on_error::Bool = false,
)
    env_str() = versioninfo ? rstrip(sprint(interactive_versioninfo), '\n') : ""
    if temp
        mktempdir() do tmpdir
            _setup_temp_env!(tmpdir, code_str, packagespecs, manifest_path; verbose)
            original_project = Base.active_project()
            try
                Pkg.activate(tmpdir)
                temp_output, temp_errors =
                    _execute_code_in_current_process(code_str; plot_dir, continue_on_error)
                return temp_output, "", env_str(), temp_errors
            finally
                if isnothing(original_project)
                    Pkg.activate()
                else
                    Pkg.activate(original_project)
                end
            end
        end
    else
        output, errors =
            _execute_code_in_current_process(code_str; plot_dir, continue_on_error)
        return output, "", env_str(), errors
    end
end

# ── Public entry point ─────────────────────────────────────────────────────────

function _run_mwe(
    code_str::AbstractString;
    venue::Symbol = _default(:venue),
    temp::Bool = _default(:temp),
    newprocess::Bool = _default(:newprocess),
    manifest::Bool = _default(:manifest),
    advertise::Union{Bool,Nothing} = _default(:advertise),
    packagespecs::Vector = Pkg.PackageSpec[],
    manifest_path::Union{AbstractString,Nothing} = nothing,
    verbose::Bool = _default(:verbose),
    versioninfo::Union{Bool,Nothing} = _default(:versioninfo),
    julia_args::AbstractString = _default(:julia_args),
    plot_dir::AbstractString = _default(:plot_dir),
    preview::Union{Bool,Symbol,Nothing} = _default(:preview),
    continue_on_error::Bool = _default(:continue_on_error),
    copy_to_clipboard::Bool = _default(:copy_to_clipboard),
)
    venue in (:gh, :discord, :slack) ||
        error("venue must be :gh, :discord or :slack, got $(repr(venue))")
    if !isnothing(manifest_path) && !isempty(packagespecs)
        error("`manifest_path` and `packagespecs` are mutually exclusive; pass only one")
    end
    if !isempty(julia_args) && !newprocess
        error(
            "`julia_args` requires `newprocess=true`; there is no subprocess to pass flags to",
        )
    end
    _advertise = isnothing(advertise) ? (venue !== :slack) : advertise
    _versioninfo = isnothing(versioninfo) ? (venue === :gh) : versioninfo
    _preview_target = _resolve_preview_target(preview)
    _plot_dir = String(plot_dir)

    repl_output, manifest_str, env_str, errors = if newprocess
        _run_in_new_process(
            code_str;
            temp,
            manifest,
            packagespecs,
            manifest_path,
            verbose,
            versioninfo = _versioninfo,
            julia_args,
            plot_dir = _plot_dir,
            continue_on_error,
        )
    else
        _run_in_current_process(
            code_str;
            temp,
            packagespecs,
            manifest_path,
            verbose,
            versioninfo = _versioninfo,
            plot_dir = _plot_dir,
            continue_on_error,
        )
    end

    lang = venue === :slack ? "" : "julia"
    md, plot_paths = _assemble_body(repl_output, lang)
    if _advertise
        notes = String[]
        !newprocess && push!(notes, "in-process")
        !temp && push!(notes, "current environment")
        if !isnothing(manifest_path)
            push!(notes, "from existing Manifest.toml")
        elseif !isempty(packagespecs)
            push!(notes, "pinned: " * join(_describe_packagespec.(packagespecs), ", "))
        end
        isempty(julia_args) || push!(notes, "julia_args: $julia_args")
        extra = isempty(notes) ? "" : " · " * join(notes, " · ")
        note = "Created on $(today()) with [MinimalWorkingExamples v$(pkgversion(MinimalWorkingExamples))](https://github.com/BjarkeHautop/MinimalWorkingExamples.jl) using Julia $VERSION$extra"
        md *= venue === :discord ? "\n\n-# $note" : "\n\n<sup>$note</sup>"
    end
    stacktrace_str = _format_stacktraces(errors)
    if !isempty(stacktrace_str) && venue === :gh
        summary = count(!isempty ∘ last, errors) > 1 ? "Stacktraces" : "Stacktrace"
        md *= "\n\n<details>\n<summary>$summary</summary>\n\n```julia\n$stacktrace_str\n```\n\n</details>"
    end
    if _versioninfo && !isempty(env_str)
        md *= "\n\n<details>\n<summary>Environment</summary>\n\n```text\n$env_str\n```\n\n</details>"
    end
    if manifest && !isempty(manifest_str)
        md *= "\n\n<details>\n<summary>Manifest.toml</summary>\n\n```toml\n$manifest_str\n```\n\n</details>"
    end

    if !isempty(plot_paths)
        @info "Saved $(length(plot_paths)) plot file(s) to $(_plot_dir). Upload them to " *
              "your post to replace the placeholder(s)."
    end

    clipboard_ok = copy_to_clipboard && _try_clipboard(md)
    if clipboard_ok
        @info "MWE copied to clipboard!"
    elseif copy_to_clipboard
        @info "Could not copy to clipboard — printing below."
    end
    # Skip the console dump when interactive and clipboard succeeded: the user already
    # has the Markdown on their clipboard and (by default) a preview about to open.
    (clipboard_ok && isinteractive()) || println(md)
    result = MWEResult(md)
    # The `preview` kwarg shadows the function of the same name, so qualify.
    if _preview_target isa Symbol
        MinimalWorkingExamples.preview(result; target = _preview_target)
    end
    return result
end

end # module
