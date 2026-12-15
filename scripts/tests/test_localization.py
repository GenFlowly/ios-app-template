import contextlib
import copy
import io
import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import localization as loc  # noqa: E402

LANGS = ["en", "zh-Hans", "hi", "es", "bn", "fr", "ar", "pt-BR", "ja"]
AGENTS = (Path(__file__).resolve().parents[2] / "agents/translations.md").read_text() + "\n## This app\n- Never translate: Acme, `Pro`\n"


def unit(value, state="translated"):
    return {"stringUnit": {"state": state, "value": value}}


def good_catalog():
    plain = {lang: unit(f"Save {lang}") for lang in LANGS}
    forms = {lang: sorted(loc.PLURALS[lang]) for lang in LANGS}
    plural = {lang: {"variations": {"plural": {form: unit(f"%lld x {lang}") for form in forms[lang]}}} for lang in LANGS}
    return {"sourceLanguage": "en", "version": "1.0", "strings": {
        "Save": {"comment": "[x] Button.", "localizations": plain},
        "%lld items": {"comment": "[x] Count.", "localizations": plural},
        "Acme Pro": {"comment": "[x] Brand.", "localizations": {lang: unit("Acme Pro") for lang in LANGS}},
        "Old": {"extractionState": "stale", "localizations": {}},
        "Ignored": {"shouldTranslate": False, "localizations": {}},
    }}


PROJECT = "knownRegions = (\n\t\t\t\ten,\n\t\t\t\t\"zh-Hans\",\n\t\t\t\thi, es, bn, fr, ar, \"pt-BR\", ja, Base,\n\t\t\t);"


class ParsingTests(unittest.TestCase):
    def test_the_languages_come_from_the_template_block(self):
        self.assertEqual(loc.languages_from(AGENTS), LANGS)

    def test_a_file_without_the_block_or_table_is_refused(self):
        with self.assertRaises(ValueError):
            loc.languages_from("# nothing here")
        with self.assertRaises(ValueError):
            loc.languages_from("<!-- template:translations:start -->no table<!-- template:translations:end -->")

    def test_never_translate_terms(self):
        self.assertEqual(loc.never_translate("- Never translate: Acme, `Pro`, \n"), ["Acme", "Pro"])

    def test_placeholders_are_counted_by_type(self):
        self.assertEqual(loc.placeholders("%1$@ has %2$lld of %lld (100%%)"), {"@": 1, "d": 2})
        self.assertEqual(loc.placeholders("%.1f %s"), {"f": 1, "s": 1})


class CatalogTests(unittest.TestCase):
    def problems(self, catalog):
        return loc.check_catalog(catalog, "C", LANGS, ["Acme", "Pro"])

    def test_a_complete_catalog_passes(self):
        self.assertEqual(self.problems(good_catalog()), [])

    def test_a_missing_language_is_named(self):
        catalog = good_catalog()
        del catalog["strings"]["Save"]["localizations"]["bn"]
        self.assertEqual(self.problems(catalog), ["C: 'Save' has no bn"])

    def test_a_tenth_language_is_named(self):
        catalog = good_catalog()
        catalog["strings"]["Save"]["localizations"]["de"] = unit("Speichern")
        self.assertEqual(self.problems(catalog), ["C: 'Save' has de, which isn't one of the languages"])

    def test_a_dropped_placeholder_is_named(self):
        catalog = good_catalog()
        catalog["strings"]["%lld items"]["localizations"]["fr"]["variations"]["plural"]["other"] = unit("plusieurs")
        [problem] = self.problems(catalog)
        self.assertIn("'%lld items' in fr other changes the placeholders", problem)

    def test_a_missing_arabic_plural_form_is_named(self):
        catalog = good_catalog()
        del catalog["strings"]["%lld items"]["localizations"]["ar"]["variations"]["plural"]["few"]
        self.assertEqual(self.problems(catalog), ["C: '%lld items' in ar lacks the plural forms few"])

    def test_a_singular_form_may_spell_its_number(self):
        catalog = good_catalog()
        catalog["strings"]["%lld items"]["localizations"]["ar"]["variations"]["plural"]["one"] = unit("عنصر واحد")
        self.assertEqual(self.problems(catalog), [])

    def test_no_comment_not_translated_and_empty_are_named(self):
        catalog = good_catalog()
        catalog["strings"]["Save"]["comment"] = " "
        catalog["strings"]["Save"]["localizations"]["ja"] = unit("保存", state="needs_review")
        catalog["strings"]["Save"]["localizations"]["hi"] = unit("  ")
        self.assertEqual(self.problems(catalog), [
            "C: 'Save' has no comment",
            "C: 'Save' in hi is empty",
            "C: 'Save' in ja isn't marked translated",
        ])

    def test_a_translated_brand_name_is_named(self):
        catalog = good_catalog()
        catalog["strings"]["Acme Pro"]["localizations"]["es"] = unit("Acme Profesional")
        self.assertEqual(self.problems(catalog), ["C: 'Acme Pro' in es translates 'Pro', which is never translated"])

    def test_a_string_without_an_english_entry_uses_its_key(self):
        catalog = good_catalog()
        del catalog["strings"]["Save"]["localizations"]["en"]
        self.assertEqual(self.problems(catalog), ["C: 'Save' has no en"])


class ProjectTests(unittest.TestCase):
    def test_the_nine_languages_and_base_pass(self):
        self.assertEqual(loc.check_project(PROJECT, "P", LANGS), [])

    def test_extra_and_missing_regions_are_named(self):
        project = PROJECT.replace("ja, Base", "de, Base")
        self.assertEqual(loc.check_project(project, "P", LANGS), ["P has de, which isn't one of the languages", "P lacks ja"])

    def test_a_project_without_regions(self):
        self.assertEqual(loc.check_project("{}", "P", LANGS), ["P has no knownRegions"])


class CommandTests(unittest.TestCase):
    def setUp(self):
        self.root = Path(tempfile.mkdtemp())
        (self.root / "AGENTS.md").write_text(AGENTS)
        (self.root / "App").mkdir()
        (self.root / "App/Localizable.xcstrings").write_text(json.dumps(good_catalog()))
        (self.root / "App.xcodeproj").mkdir()
        (self.root / "App.xcodeproj/project.pbxproj").write_text(PROJECT)
        (self.root / "build/x").mkdir(parents=True)
        (self.root / "build/x/Other.xcstrings").write_text("not json")

    def run_main(self, *extra):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = loc.main(["check", "--root", str(self.root), *extra])
        return code, out.getvalue(), err.getvalue()

    def test_finds_catalogs_and_projects_and_passes(self):
        summary = self.root / "summary.md"
        code, out, _ = self.run_main("--summary", str(summary))
        self.assertEqual(code, 0)
        self.assertIn("Translations OK: 5 strings in 1 catalogs, 9 languages", out)
        self.assertIn("| en | 0 | 0 |", summary.read_text())
        self.assertIn("| ar | 0 | 0 |", summary.read_text())

    def test_fails_and_counts_what_is_missing(self):
        catalog = good_catalog()
        del catalog["strings"]["Save"]["localizations"]["bn"]
        catalog["strings"]["Save"]["localizations"]["ja"] = unit("保存", state="new")
        (self.root / "App/Localizable.xcstrings").write_text(json.dumps(catalog))
        summary = self.root / "summary.md"
        code, _, err = self.run_main("--summary", str(summary))
        self.assertEqual(code, 1)
        self.assertIn("'Save' has no bn", err)
        report = summary.read_text()
        self.assertIn("| bn | 1 | 0 |", report)
        self.assertIn("| ja | 0 | 1 |", report)

    def test_explicit_paths_and_a_missing_block(self):
        other = self.root / "Other.md"
        other.write_text("no block")
        code, _, err = self.run_main("--agents", str(other))
        self.assertEqual(code, 1)
        self.assertIn("no template translations block", err)
        code, _, _ = self.run_main("--project", str(self.root / "App.xcodeproj/project.pbxproj"), str(self.root / "App/Localizable.xcstrings"))
        self.assertEqual(code, 0)


if __name__ == "__main__":
    unittest.main()
