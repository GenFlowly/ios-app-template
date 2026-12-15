<!-- template:translations:start -->
## Translations (from the iOS app template; a template upgrade rewrites this block)

Whoever writes a string translates it, in the same change. You are writing the code, so you know where the string
appears and what it does: translate it now. Nothing translates later, and CI never translates; it only checks.

| Language | Code |
| -- | -- |
| English (the source) | en |
| Chinese, Simplified (Mandarin) | zh-Hans |
| Hindi | hi |
| Spanish | es |
| Bengali | bn |
| French | fr |
| Arabic | ar |
| Portuguese (Brazil) | pt-BR |
| Japanese | ja |

Only these nine. Never add another language, and never use a translation service, script or CI job.

1. Every user-facing string goes through the String Catalog: `Text("…", comment: "…")` in a view, and
   `LocalizedStringResource("…", comment: "…").string(in: locale)` (`locale` from `@Environment(\.locale)`) for text
   a component takes as a `String` and for `.navigationTitle`, so it follows the in-app language. Never hardcoded
   text. The person's own content (names, notes) is shown with `Text(verbatim:)` and an accessibility identifier
   that starts with `user.`.
2. Every string has a comment, written as a literal: `[screen] Element. What it does. What each placeholder is.
   Any length limit.`, such as `[settings.about] Row label: the app's version number.`
3. In the same change, give every language in the table a translation, marked translated. Changing the English
   means changing every language too.
4. Translate from the context you have: the screen, the code, and the app's voice, formality and glossary (the app
   section of this file).
5. Keep every placeholder, with its type. When a language needs another order, use positional placeholders (`%1$@`).
6. Give each language every plural form it has: Arabic zero, one, two, few, many and other; Spanish, French and
   Portuguese one, many and other; English, Hindi and Bengali one and other; Chinese and Japanese other.
7. Where space is tight (buttons, tab titles), stay within the comment's limit with a shorter natural phrase, not an
   abbreviation.
8. Numbers, dates, times and currencies come from formatters, never from text in the string.
9. Before finishing, run `python3 <template>/scripts/localization.py check` and the UI tests' language walks.
<!-- template:translations:end -->
