# tvOS localization

The 41 tables correspond to the language resources in TVSettings on the tvOS 26.4 simulator (23L243a). Norwegian uses nb. The Chinese resources use zh-Hans, zh-Hant-HK and zh-Hant. Region and calendar preferences are handled separately by Foundation.

Each UTF-8 file follows the same line and field order as en.txt. Fields are separated by vertical bars. The lines cover library actions, editor, playback, starters and time units, guidance, privacy, worlds, scenery, illustrations, coaster and fuse materials, and finally the minute and hour words recognized by the quick-entry parser. On that final line each field contains space-separated alternatives. Keep user names, stored identifiers and enum raw values out of translation.

Edit the prepared files locally. Run `python3 Tools/localize.py` and commit the four generated catalogs with the source changes. Both targets run `python3 Tools/localize.py --check` before building. This check only reads local files. Missing translations, changed row lengths, unexpected formatting tokens and stale catalogs fail validation. The app uses Foundation to format quantities and plural forms.

Run `Tools/check-locales` on macOS with Xcode for an offline catalog round trip, locale selection, quick entry, voice labels, theme coverage, minute forms and date-unit width checks. This uses the host fonts. Run RemoteFlowTests/testLocalizedLibrary in the dedicated tvOS lane when available to capture library and editor layouts.
