# Shosetsu Custom Sources

Experimental starter repository for Shosetsu 5.x. It contains a separate Sky Demon Order extension (0.1.0), a configurable Lua template, and an index validation script. No novel text is stored in this repository.

## Publish on GitHub (free)
1. Create a public repository named `shosetsu-custom` at https://github.com/new, with branch `main`.
2. Extract this ZIP. Upload the contents of the `shosetsu-custom` folder, preserving the folder structure. `index.json` must be at the repository root, not in an additional nested folder. On a PC, use GitHub's Add file > Upload files or Git.
3. Commit the files. Replace YOUR_USERNAME in this URL with your actual GitHub username:
   `https://raw.githubusercontent.com/YOUR_USERNAME/shosetsu-custom/main/`
4. Open that URL with `index.json` appended in a browser to verify that the JSON is publicly reachable.
5. In Shosetsu: More > Repositories > +, name it `My Custom Sources`, paste the base URL including the final slash, refresh, then install `Sky Demon Order (Custom)` from Browse.

The custom source uses its own ID to avoid replacing Aegyo's existing source. Existing library entries from the old extension will not automatically migrate.

## Test on Android
- Open Projects (first page). Check whether the catalogue shows titles and covers.
- Search for Frontier Lord. The experimental search filters the first catalogue page, not the entire website. You can also try pasting a complete Sky Demon Order project URL into the source search.
- Open a novel and refresh the chapter list, then try a publicly available chapter.
- If a step fails, capture the exact error and the novel URL. If the website works in a browser but not in the extension, it may require JavaScript or revised HTML selectors.
- The extension uses public site URLs and does not unlock premium chapters. Read restricted chapters through the publisher's supported access methods. Observe the site's terms and limits.

## Add another website
1. Copy `templates/Website.lua` to `src/en/NewSource.lua`.
2. Replace the base URL, name, catalogue route, CSS selectors, and both ID values with a new unique integer. Adapt chapter ordering and any site-specific pagination/search.
3. Add an entry to `index.json` using the existing entry as a model; match the filename (without `.lua`), language, ID, version, and library version. Change imageURL as appropriate.
4. On your PC, run `python tools/update_index.py` from the repository root (or `python3` on systems that require it). Commit the changes and refresh the repository in Shosetsu.
5. When updating a source, bump its version in both the Lua header and index before recomputing the hash.

The template is not installed as an extension and is not a universal reader; every site needs selectors and sometimes custom code. Sites with client-rendered pages, sign-in or APIs require additional work.

## Verification and limitations
Repository schema matches the existing Shosetsu en/ format. Public website routes `/projects`, `/projects/<slug>` and `/projects/<slug>/<number>-...` were observed through web browsing. Live HTML selectors, pagination, chapter extraction and the Shosetsu runtime have NOT been tested. The initial release is a beta, not a confirmed working replacement. It may show only the first page of the catalogue or a partial chapter list. No hosting or GitHub account changes have been performed.

References:
- https://shosetsu.app/help/guides/repositories/
- https://shosetsu.app/help/guides/creating-extensions/
- https://github.com/Aegyo/shosetsu-extensions
- https://skydemonorder.com/projects
