using MinimalWorkingExamples
using Documenter
using Dates: today
using InteractiveUtils: versioninfo
using Plots
using RDatasets
using StatsPlots

# Copy the root CHANGELOG.md into the docs, linking each release header to its
# GitHub release tag (e.g. `## [1.2.0] - 2026-12-01` -> a link to the v1.2.0 release).
const _repo_url = "https://github.com/BjarkeHautop/MinimalWorkingExamples.jl"

function _add_release_links(line::AbstractString)
    m = match(r"^## \[([0-9]+\.[0-9]+\.[0-9]+)\] (.*)$", line)
    m === nothing && return line
    tag, rest = m.captures
    return "## [$tag]($_repo_url/releases/tag/v$tag) $rest"
end

let changelog_path = joinpath(@__DIR__, "src", "85-changelog.md")
    open(changelog_path, "w") do io
        println(
            io,
            """
            ```@meta
            EditURL = "$_repo_url/blob/main/CHANGELOG.md"
            ```
            """,
        )
        for line in eachline(joinpath(dirname(@__DIR__), "CHANGELOG.md"))
            println(io, _add_release_links(line))
        end
    end
end

DocMeta.setdocmeta!(
    MinimalWorkingExamples,
    :DocTestSetup,
    :(using MinimalWorkingExamples);
    recursive = true,
)

function generate_footer_html(; pinned_note = "")
    date = today()
    version = pkgversion(MinimalWorkingExamples)
    julia_version = VERSION
    extra = isempty(pinned_note) ? "" : " · $pinned_note"
    return """<small>Created on $date with <a href="https://github.com/BjarkeHautop/MinimalWorkingExamples.jl">MinimalWorkingExamples v$version</a> using Julia $julia_version$extra</small>"""
end

function escape_html(s::AbstractString)
    return replace(s, "&" => "&amp;", "<" => "&lt;", ">" => "&gt;")
end

function generate_environment_html()
    env_text = rstrip(sprint() do io
        versioninfo(io)
    end, '\n')
    return "<pre>" * escape_html(env_text) * "</pre>"
end

# Kept in sync with the "Plots" section of index.md: same code, so the placeholder
# `generate_plot_example_png` swaps out below is the one this example actually produces.
const PLOT_EXAMPLE_CODE = """
using Plots
using RDatasets
using StatsPlots  # loads the `@df` recipe for DataFrames

iris = dataset("datasets", "iris")

@df iris scatter(
    :SepalLength,
    :SepalWidth,
    group = :Species,
    title = "My awesome plot",
    xlabel = "Length",
    ylabel = "Width",
    m = (0.5, [:cross :hex :star7], 12),
    bg = RGB(0.2, 0.2, 0.2),
)
"""

# Actually runs the Plots example and saves the resulting PNG into the build's assets
# directory, so `postprocess_html` can swap it in for the `MWEPLOTPLACEHOLDER` marker
# in index.md.
function generate_plot_example_png()
    dest = joinpath(@__DIR__, "build", "assets", "plot-example.png")
    mktempdir() do tmpdir
        mwe(
            PLOT_EXAMPLE_CODE;
            newprocess = false,
            temp = false,
            versioninfo = false,
            plot_dir = tmpdir,
            preview = false,
        )
        cp(joinpath(tmpdir, "plot-1.png"), dest; force = true)
    end
    return nothing
end

function postprocess_html()
    build_dir = joinpath(@__DIR__, "build")

    generate_plot_example_png()

    # Update all HTML files in the build directory
    for (root, dirs, files) in walkdir(build_dir)
        for file in files
            if endswith(file, ".html")
                html_path = joinpath(root, file)
                content = read(html_path, String)

                # Handle the pinned version case first (more specific)
                footer_pinned =
                    generate_footer_html(; pinned_note = "pinned: Example v0.5.3")
                content = replace(
                    content,
                    r"<small>Created on <date> with <a href=\"https://github\.com/BjarkeHautop/MinimalWorkingExamples\.jl\">MinimalWorkingExamples v<version></a> using Julia <julia-version> · pinned: Example v0\.5\.3</small>" =>
                        footer_pinned,
                )

                # Then handle the general case (no pinned note)
                footer = generate_footer_html()
                content = replace(
                    content,
                    r"<small>Created on <date> with <a href=\"https://github\.com/BjarkeHautop/MinimalWorkingExamples\.jl\">MinimalWorkingExamples v<version></a> using Julia <julia-version></small>" =>
                        footer,
                )

                content = replace(
                    content,
                    "<pre><mwe-versioninfo></pre>" => generate_environment_html(),
                )

                content = replace(
                    content,
                    "<p>MWEPLOTPLACEHOLDER</p>" => "<p><img src=\"assets/plot-example.png\" alt=\"plot\" style=\"max-width: 100%;\"></p>",
                )

                write(html_path, content)
            end
        end
    end
end

# Add titles of sections and overrides page titles
const titles = Dict(
    "10-writing-mwes.md" => "Writing MWEs",
    "20-advanced-settings.md" => "Advanced Settings",
    "85-changelog.md" => "Changelog",
    "91-developer.md" => "Developer docs",
)

function recursively_list_pages(folder; path_prefix = "")
    pages_list = Any[]
    for file in readdir(folder)
        if file == "index.md"
            # We add index.md separately to make sure it is the first in the list
            continue
        end
        # this is the relative path according to our prefix, not @__DIR__, i.e., relative to `src`
        relpath = joinpath(path_prefix, file)
        # full path of the file
        fullpath = joinpath(folder, relpath)

        if isdir(fullpath)
            # If this is a folder, enter the recursion case
            subsection = recursively_list_pages(fullpath; path_prefix = relpath)

            # Ignore empty folders
            if length(subsection) > 0
                title = if haskey(titles, relpath)
                    titles[relpath]
                else
                    @error "Bad usage: '$relpath' does not have a title set. Fix in 'docs/make.jl'"
                    relpath
                end
                push!(pages_list, title => subsection)
            end

            continue
        end

        if splitext(file)[2] != ".md" # non .md files are ignored
            continue
        elseif haskey(titles, relpath) # case 'title => path'
            push!(pages_list, titles[relpath] => relpath)
        else # case 'title'
            push!(pages_list, relpath)
        end
    end

    return pages_list
end

function list_pages()
    root_dir = joinpath(@__DIR__, "src")
    pages_list = recursively_list_pages(root_dir)

    return ["index.md"; pages_list]
end

makedocs(;
    modules = [MinimalWorkingExamples],
    authors = "Bjarke Hautop Kristensen <bjarke.hautop@gmail.com>",
    repo = "https://github.com/BjarkeHautop/MinimalWorkingExamples.jl/blob/{commit}{path}#{line}",
    sitename = "MinimalWorkingExamples.jl",
    format = Documenter.HTML(;
        canonical = "https://BjarkeHautop.github.io/MinimalWorkingExamples.jl",
        assets = ["assets/gh-output.css"],
        repolink = "https://github.com/BjarkeHautop/MinimalWorkingExamples.jl",
    ),
    pages = list_pages(),
)

postprocess_html()

deploydocs(; repo = "github.com/BjarkeHautop/MinimalWorkingExamples.jl")
