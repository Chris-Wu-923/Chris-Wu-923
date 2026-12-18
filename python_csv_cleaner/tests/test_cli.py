import csv
import io
import os
import subprocess
import sys
import tempfile
import unittest
from contextlib import redirect_stderr

from csv_cleaner.cli import main

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SAMPLE = os.path.join(ROOT, "sample_data", "messy_orders.csv")


class TestCli(unittest.TestCase):
    def run_cli(self, *args):
        with tempfile.TemporaryDirectory() as tmp:
            out = os.path.join(tmp, "out.csv")
            err = io.StringIO()
            with redirect_stderr(err):
                code = main([*args, "-o", out])
            with open(out, encoding="utf-8", newline="") as fh:
                rows = list(csv.reader(fh))
        return code, rows, err.getvalue()

    def test_sample_file(self):
        code, rows, err = self.run_cli(
            SAMPLE, "--numeric", "Amount (USD)", "--dates", "Order Date", "--require", "customer_name"
        )
        self.assertEqual(code, 0)
        self.assertEqual(rows[0], ["order_id", "customer_name", "order_date", "amount_usd", "status", "notes"])
        self.assertEqual(rows[1], ["1001", "Alice Chen", "2024-03-05", "1250", "shipped", ""])
        self.assertEqual(rows[2], ["1002", "Bob Martin", "2024-03-07", "-45.5", "REFUND", "customer called"])
        self.assertEqual(rows[3], ["1003", "Carla Diaz", "2024-03-09", "980", "shipped", ""])
        self.assertEqual(rows[4], ["1004", "Dan Wu", "2024-03-10", "0.125", "pending", ""])
        self.assertEqual(rows[5], ["1006", "Eve Park", "not a date", "abc", "shipped", "check amount"])
        self.assertEqual(len(rows), 6)
        self.assertIn("duplicates dropped    : 1", err)
        self.assertIn("invalid dates         : 1", err)

    def test_semicolon_autodetect(self):
        with tempfile.TemporaryDirectory() as tmp:
            src = os.path.join(tmp, "in.csv")
            with open(src, "w", encoding="utf-8") as fh:
                fh.write("Name;Value\nx; 1 \ny;2\n")
            code, rows, _ = self.run_cli(src, "--report", "none")
        self.assertEqual(code, 0)
        self.assertEqual(rows, [["name", "value"], ["x", "1"], ["y", "2"]])

    def test_bad_column_returns_2(self):
        err = io.StringIO()
        with redirect_stderr(err):
            code = main([SAMPLE, "--numeric", "nope", "-o", os.devnull])
        self.assertEqual(code, 2)
        self.assertIn("not found", err.getvalue())

    def test_ragged_delimited_input(self):
        with tempfile.TemporaryDirectory() as tmp:
            src = os.path.join(tmp, "input.csv")
            for delimiter in (";", "\t", "|"):
                with self.subTest(delimiter=delimiter):
                    with open(src, "w", encoding="utf-8") as fh:
                        fh.write(f"a{delimiter}b\n1{delimiter}2\n3\n")
                    code, rows, _ = self.run_cli(src, "--report", "none")
                    self.assertEqual(code, 0)
                    self.assertEqual(rows, [["a", "b"], ["1", "2"], ["3", ""]])

    def test_module_entry_point(self):
        proc = subprocess.run(
            [sys.executable, "-m", "csv_cleaner", SAMPLE, "--report", "json"],
            cwd=ROOT, capture_output=True, text=True, check=True,
        )
        self.assertTrue(proc.stdout.startswith("order_id,customer_name"))
        self.assertIn('"rows_in": 8', proc.stderr)

    def test_invalid_options_leave_output_intact(self):
        with tempfile.TemporaryDirectory() as tmp:
            out = os.path.join(tmp, "output.csv")
            with open(out, "w", encoding="utf-8") as fh:
                fh.write("original")
            for flag, value in (("--delimiter", "||"), ("--out-delimiter", ""),
                                ("--encoding", "unknown-codec")):
                with self.subTest(flag=flag), redirect_stderr(io.StringIO()):
                    self.assertEqual(main([SAMPLE, flag, value, "-o", out]), 2)
                    with open(out, encoding="utf-8") as fh:
                        self.assertEqual(fh.read(), "original")

    def test_unwritable_output(self):
        with tempfile.TemporaryDirectory() as tmp, redirect_stderr(io.StringIO()):
            self.assertEqual(main([SAMPLE, "-o", tmp]), 2)


if __name__ == "__main__":
    unittest.main()
