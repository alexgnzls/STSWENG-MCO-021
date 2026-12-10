import os
import sys
from collections import Counter
from html import escape
from pathlib import Path
from xml.etree import ElementTree


def write_summary(results_dir, summary):
    # Each suite writes output.xml into its own results folder.
    reports = sorted(results_dir.glob("*/output.xml"))
    if not reports:
        print(
            "Robot produced no test results. See the setup and suite steps for details.",
            file=summary,
        )
        return

    for report in reports:
        suite = ElementTree.parse(report).getroot().find("suite")

        # Read test names and outcomes from Robot's XML report.
        tests = [
            (test.attrib["name"], test.find("status").attrib["status"])
            for test in suite.iter("test")
        ]
        totals = Counter(status for _, status in tests)

        print(f"### {escape(suite.attrib['name'])}\n", file=summary)
        print(
            f"{totals['PASS']} passed · {totals['FAIL']} failed · {totals['SKIP']} skipped\n",
            file=summary,
        )
        print("| Test case | Result |\n| --- | --- |", file=summary)
        for name, status in tests:
            # Escape any pipe in a test name so it stays in one table column.
            title = escape(name).replace("|", "&#124;")
            print(f"| {title} | **{status}** |", file=summary)
        print(file=summary)


if __name__ == "__main__":
    # GitHub renders the contents of this file on the Actions Summary page.
    with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as summary:
        write_summary(Path(sys.argv[1]), summary)