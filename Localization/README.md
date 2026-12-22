# Localizing Kids Countdown Timer

The apps share 57 language and regional tables across iPhone, iPad, Mac and Apple TV. The list combines [Apple’s system languages](https://www.apple.com/ios/feature-availability/) with [App Store localization variants](https://developer.apple.com/help/app-store-connect/reference/app-information/app-store-localizations/). A region can share copy with other regions and still have its own date, numbering and calendar conventions. Foundation formats those values and handles plural forms. For example, English uses `en` for the US with additional Australian, British, Canadian and Indian tables. Norwegian uses `nb`. Chinese uses `zh-Hans`, `zh-Hant` and `zh-Hant-HK`.

## Edit a translation

1. Find the key in [en.txt](en.txt) or [Media/en.txt](Media/en.txt). Feedback copy lives in [Feedback.tsv](Feedback.tsv), one locale per line with a tab before the translated fields. Each main UTF-8 file has one group per line, with fields separated by vertical bars. Keep the same field order across languages. The penultimate line of the main table contains space-separated minute and hour synonyms for quick entry. Keep personal names, identifiers and enum values unchanged.
2. Edit the corresponding local files. The first two main fields supply the app and Top Shelf display names. The final field on the first line supplies the [short bundle name](https://developer.apple.com/documentation/bundleresources/information-property-list/cfbundlename) of up to 15 characters. The media table covers Mac video export, photo transitions, mobile import and permission text. System pickers supply their own interface and show only the access prompts the OS requires.
3. Run `python3 Tools/localize.py`. Commit all six generated catalogs with the source changes. Each app and the Top Shelf extension run `python3 Tools/localize.py --check` before building. Missing translations, extra fields, format tokens and stale catalogs fail the check. Both commands use local files only.

## Test a language

Run `Tools/check-locales` on macOS with Xcode. This offline check compiles the catalogs, compares binary strings with the prepared text and tests name selection, permission strings, voice labels, plural forms, timer input and date labels with the host fonts.

Check the editor, library and playback in Arabic, Hebrew and Urdu. Navigation and date groups follow the reading direction. Clock fields retain hours, minutes and seconds in order. Check that a named timer keeps its spelling across language changes and that a Mac export uses the chosen language and numerals. On a dedicated Apple TV simulator, `RemoteFlowTests/testLocalizedLibrary` captures the library and editor.
