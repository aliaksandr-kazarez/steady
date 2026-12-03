import unittest

from check_workflows import check_text

GOOD = """on:
  push:
permissions:
  contents: read
jobs:
  a:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@11d5960a326750d5838078e36cf38b85af677262 # v4.4.0
      - uses: ./.github/actions/local
"""


class CheckWorkflowsTest(unittest.TestCase):
    def test_good(self):
        self.assertEqual(check_text("w.yml", GOOD), [])

    def test_tag_is_refused(self):
        bad = GOOD.replace("@11d5960a326750d5838078e36cf38b85af677262", "@v4")
        self.assertEqual(len(check_text("w.yml", bad)), 1)

    def test_short_sha_is_refused(self):
        bad = GOOD.replace("@11d5960a326750d5838078e36cf38b85af677262", "@11d5960")
        self.assertEqual(len(check_text("w.yml", bad)), 1)

    def test_job_permissions_are_enough(self):
        text = GOOD.replace("permissions:\n  contents: read\n", "").replace(
            "    runs-on: ubuntu-latest\n", "    runs-on: ubuntu-latest\n    permissions:\n      contents: read\n")
        self.assertEqual(check_text("w.yml", text), [])

    def test_missing_permissions(self):
        text = GOOD.replace("permissions:\n  contents: read\n", "")
        self.assertIn("job a has no permissions", check_text("w.yml", text)[0])

    def test_pull_request_target(self):
        text = GOOD.replace("  push:\n", "  pull_request_target:\n")
        self.assertIn("pull_request_target", check_text("w.yml", text)[0])


if __name__ == "__main__":
    unittest.main()
