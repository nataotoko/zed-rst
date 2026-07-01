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

## Tree-Sitter

- https://github.com/stsewd/tree-sitter-rst
