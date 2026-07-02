# Zed rst

reST (reStructuredText) syntax highlighting for [Zed](https://github.com/zed-industries/zed).

## Installation

To install the Zed plugin, open the Zed command palette (Cmd-shift-p) and select
`zed: extensions`. This plugin is named `ReST` there, though it may not be at
the top of the list when you search. Find it and install it.

This plugin has an external dependency on the Esbonio language server, which you
can get with `pipx install esbonio`.

## Troubleshooting

### Stale diagnostics (e.g. `Unknown target name: "..." [docutils]`)

Diagnostics are produced by the Esbonio language server, not by this extension.
Esbonio builds your docs with Sphinx and stores the result — including
diagnostics — in a **persistent build cache**. It only refreshes that cache on a
rebuild, so a diagnostic that you have already fixed (for example, in `conf.py`
or in the source) can keep showing in Zed until the affected file is rebuilt.

Note that restarting the language server alone does **not** clear this: Esbonio
reuses the same cache directory, so the old diagnostics survive the restart.

Two ways to work around it:

1. **Clear the Esbonio cache** to force a full rebuild. The cache lives at
   `<user-cache-dir>/esbonio` (via `platformdirs`):

   - Windows: `%LOCALAPPDATA%\swyddfa\esbonio\Cache`
   - macOS: `~/Library/Caches/esbonio`
   - Linux: `~/.cache/esbonio`

   Delete that directory (or the `<hash>/dirhtml` subfolder for your project),
   then reopen a reST file so Esbonio rebuilds from scratch.

2. **Disable incremental builds** so every build reads all files fresh and never
   goes stale. Append `-E` to Esbonio's `buildCommand` in your project's
   `.zed/settings.json`:

   ```json
   {
     "lsp": {
       "esbonio": {
         "settings": {
           "esbonio": {
             "sphinx": {
               "buildCommand": [
                 "sphinx-build", "-M", "dirhtml",
                 "docs", "${defaultBuildDir}", "-E"
               ]
             }
           }
         }
       }
     }
   }
   ```

   Setting `buildCommand` explicitly disables Esbonio's auto-discovery, so make
   sure the source dir (`docs` above) is correct for your project. Full rebuilds
   are slower than incremental ones.

## Precise document links (`:ref:`, hyperlink references)

Out of the box, Esbonio only exposes `:doc:` / `:download:` / intersphinx
targets as LSP document links; `:ref:` and reST hyperlink references are not
clickable. Zed, however, can jump to `file:///...#L<line>` fragments, so this
repo ships two optional Python modules under [`lsp/`](lsp/) that close the
gap:

- **`esbonio_zed_links`** — an Esbonio server module (loaded with
  `--include`) that emits document links for `:ref:`-style roles (resolved
  through Esbonio's objects database) and for hyperlink references (`name_`,
  `` `phrase`_ ``, `` `text <path-or-url>`__ ``, `.. _name:` targets in the
  same file).
- **`esbonio_object_locations`** — a Sphinx extension that records the exact
  source line of `std:label` / `std:term` objects (autosectionlabel labels,
  glossary terms) into Esbonio's database after each build. Without it the
  links above still work but land at the top of the target document; it also
  makes Esbonio's go-to-definition line-precise for those objects. Outside of
  an Esbonio-driven build (plain `sphinx-build`) it does nothing.

Setup, assuming Esbonio and Sphinx run from your project venv:

1. Install the modules into that venv:

   ```
   uv pip install -e <path-to-zed-rst>/lsp
   ```

   (If the Esbonio server and the Sphinx build use different Python
   environments, install into both.)

2. In your project's `.zed/settings.json`, add the `--include` argument:

   ```json
   {
     "lsp": {
       "esbonio": {
         "binary": {
           "path": ".venv/Scripts/esbonio.exe",
           "arguments": ["server", "--include", "esbonio_zed_links"]
         }
       }
     }
   }
   ```

   This extension itself honors `lsp.esbonio.binary` (`path`, `arguments`,
   `env`) since version 0.0.4, so the override works regardless of how Zed
   core treats binary settings for extension-provided servers. A `path` opts out of the
   extension's esbonio auto-install.

3. In your `conf.py`:

   ```python
   extensions = [
       # ...
       "esbonio_object_locations",
   ]
   ```

Caveats: like Esbonio's built-in features, link detection is a line-based
regex scan, so examples inside literal blocks may be linkified (false
positives). Links reflect the last build — new labels appear after a rebuild
(see the stale-cache notes above). Whether a link opens at the exact line
depends on the client understanding URI fragments; Zed does, other editors
may silently ignore them.

To verify the modules against a real Sphinx + Esbonio environment, run
`lsp/tests/run_tests.sh <python-with-esbonio> <scratch-dir>`.

## Tree-Sitter

- https://github.com/stsewd/tree-sitter-rst
