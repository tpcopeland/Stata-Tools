"""Regression cases for qba's two-process QA summary."""
import unittest
from run_full import results


class LaneResults(unittest.TestCase):
    def test_configurable_shared_slots(self):
        import os
        from pathlib import Path
        import tempfile
        from unittest.mock import patch
        from run_full import slot_directory
        with tempfile.TemporaryDirectory() as work:
            target = Path(work) / "shared-locks"
            with patch.dict(os.environ, QBA_STATA_SLOT_DIR=str(target)):
                self.assertEqual(slot_directory(), target)
                self.assertTrue(target.is_dir())

    def test_partitions_are_disjoint_and_exhaustive(self):
        from run_full import partition
        names = {"test_qba", "test_qba_documentation_examples", "crossval_external_qba",
                 "validation_qba"}
        main, reference = partition(names)
        self.assertEqual(main | reference, names)
        self.assertFalse(main & reference)
        self.assertEqual(reference, {"test_qba_documentation_examples", "crossval_external_qba"})

    def test_consumes_exactly_one_complete_report_per_suite(self):
        suite = "RESULT: test_qba tests=2 pass=2 fail=0"
        end = "RESULT: run_all tests=1 pass=1 fail=0 skip=0"
        log = f"{suite}\nPASSED: test_qba.do\n{end}\n"
        self.assertEqual(results(log, {"test_qba"}), 2)
        self.assertEqual(results("r(198);\n" + log, {"test_qba"}), 2)
        for bad in (
            "FAILED: test_qba.do (error 1)\n" + log,
            "  FAIL: wrong cell\n" + log,
            "  RESULT: test_qba tests=2 pass=1 fail=1\n" + log,
            "  SKIPPED: test_qba.do\n" + log,
            f"PASSED: test_qba.do\n{suite}\n{end}\n",
            f"{suite}\n{end}\nPASSED: test_qba.do\n",
            log + "SKIPPED: test_qba.do (optional dependency)\n",
            log + "r(1);\n",
            "", log.replace(end, ""), log.replace(suite, ""),
            log.replace("pass=2", "pass=1"), log.replace("skip=0", "skip=1"),
            log.replace("test_qba", "test_qba_extra"), suite + "\n" + log,
            log.replace("tests=2 pass=2", "tests=0 pass=0"),
            log.replace("PASSED:", "FAILED:"), log + end + "\n",
        ):
            with self.subTest(log=bad), self.assertRaises(ValueError):
                results(bad, {"test_qba"})


if __name__ == "__main__":
    unittest.main()
