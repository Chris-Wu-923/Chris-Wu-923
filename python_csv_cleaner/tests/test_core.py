import unittest

from csv_cleaner.core import CleanOptions, clean_rows, normalize_date, normalize_header, normalize_number


class TestNormalizeHeader(unittest.TestCase):
    def test_snake_case(self):
        self.assertEqual(normalize_header(" Order  Date (UTC) "), "order_date_utc")

    def test_empty(self):
        self.assertEqual(normalize_header("  ***  "), "column")


class TestNormalizeNumber(unittest.TestCase):
    def test_cases(self):
        cases = {
            "$1,250.00": "1250",
            "(45.50)": "-45.5",
            "12.5%": "0.125",
            " 3.0 ": "3",
            "1e3": "1000",
            "-0.25": "-0.25",
            "€ 7": "7",
        }
        for raw, expected in cases.items():
            with self.subTest(raw=raw):
                self.assertEqual(normalize_number(raw), expected)

    def test_invalid(self):
        for raw in ("abc", "", "1.2.3", "12-34", "1,23", "1,,200", "1 2"):
            with self.subTest(raw=raw):
                self.assertIsNone(normalize_number(raw))

    def test_no_rounding(self):
        # The first positive integer that binary64 cannot represent exactly.
        amount = 2**53 + 1
        self.assertEqual(normalize_number(f"{amount:,}"), str(amount))
        self.assertEqual(normalize_number("28.7%"), "0.287")


class TestNormalizeDate(unittest.TestCase):
    def test_formats(self):
        for raw in ("2024-03-07", "2024/03/07", "03/07/2024", "Mar 7, 2024", "7 March 2024", "20240307"):
            with self.subTest(raw=raw):
                self.assertEqual(normalize_date(raw), "2024-03-07")

    def test_dayfirst(self):
        self.assertEqual(normalize_date("03/07/2024", dayfirst=True), "2024-07-03")

    def test_invalid(self):
        self.assertIsNone(normalize_date("not a date"))


class TestCleanRows(unittest.TestCase):
    def setUp(self):
        self.rows = [
            [" Name ", "Amount", "Date"],
            [" Alice ", "$1,000", "2024/01/02"],
            ["", "", ""],
            ["Alice", "1000", "2024-01-02"],
            ["Bob", "N/A", "Jan 5 2024"],
            ["Carol", "oops", "2024-13-40"],
        ]

    def test_full_pipeline(self):
        opts = CleanOptions(numeric_columns=["amount"], date_columns=["date"])
        header, rows, report = clean_rows(self.rows, opts)
        self.assertEqual(header, ["name", "amount", "date"])
        self.assertEqual(rows, [
            ["Alice", "1000", "2024-01-02"],
            ["Bob", "", "2024-01-05"],
            ["Carol", "oops", "2024-13-40"],
        ])
        self.assertEqual(report.rows_in, 5)
        self.assertEqual(report.rows_out, 3)
        self.assertEqual(report.empty_rows_dropped, 1)
        self.assertEqual(report.duplicates_dropped, 1)
        self.assertEqual(report.invalid_numbers, 1)
        self.assertEqual(report.invalid_dates, 1)

    def test_required_and_fill(self):
        opts = CleanOptions(required_columns=["amount"], fill_value="")
        _, rows, report = clean_rows(self.rows, opts)
        self.assertEqual([r[0] for r in rows], ["Alice", "Alice", "Carol"])
        self.assertEqual(report.missing_required_dropped, 1)

    def test_ragged_rows_and_duplicate_headers(self):
        header, rows, _ = clean_rows([["a", "A", "b"], ["1"], ["1", "2", "3", "extra"]])
        self.assertEqual(header, ["a", "a_2", "b"])
        self.assertEqual(rows, [["1", "", ""], ["1", "2", "3"]])

    def test_unknown_column(self):
        with self.assertRaises(KeyError):
            clean_rows(self.rows, CleanOptions(numeric_columns=["price"]))

    def test_chinese_column_selection(self):
        opts = CleanOptions(required_columns=["姓名"], numeric_columns=["金額"])
        hdr, rows, report = clean_rows([["金額", "姓名"], ["100", ""], ["$200", "陳"]], opts)
        self.assertEqual(hdr, ["金額", "姓名"])
        self.assertEqual(rows, [["200", "陳"]])
        self.assertEqual(report.missing_required_dropped, 1)

    def test_fill_does_not_hide_real_zeros(self):
        opts = CleanOptions(numeric_columns=["amount"], required_columns=["amount"], fill_value="0")
        _, rows, report = clean_rows([["amount"], ["0"], ["0.00"], ["N/A"]], opts)
        self.assertEqual(rows, [["0"]])
        self.assertEqual(report.empty_rows_dropped, 1)
        self.assertEqual(report.missing_required_dropped, 0)
        self.assertEqual(report.duplicates_dropped, 1)

    def test_existing_header_suffix_is_reserved(self):
        header, rows, _ = clean_rows([["a", "A", "a_2"], ["1", "2", "$3"]],
                                     CleanOptions(numeric_columns=["a_2"]))
        self.assertEqual(header, ["a", "a_3", "a_2"])
        self.assertEqual(rows, [["1", "2", "3"]])

    def test_leading_blank_line_does_not_erase_data(self):
        header, rows, _ = clean_rows([[], ["x"], ["42"]])
        self.assertEqual((header, rows), (["x"], [["42"]]))

    def test_empty_input(self):
        self.assertEqual(clean_rows([]), ([], [], clean_rows([])[2]))

    def test_bom_stripped(self):
        header, _, _ = clean_rows([["﻿id", "x"], ["1", "2"]])
        self.assertEqual(header, ["id", "x"])


if __name__ == "__main__":
    unittest.main()
