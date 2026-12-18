"""Command-line interface: python -m csv_cleaner input.csv -o clean.csv"""

from __future__ import annotations

import argparse
import csv
import io
import json
import sys
from contextlib import nullcontext
from typing import List, Optional

from . import __version__
from .core import DEFAULT_NA_VALUES, CleanOptions, clean_rows


def _split(value: Optional[str]) -> List[str]:
    return [v.strip() for v in value.split(",") if v.strip()] if value else []


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(
        prog="csv_cleaner",
        description="Clean messy CSV files: trim cells, normalize headers, "
        "unify missing values, numbers and dates, drop empty and duplicate rows.",
    )
    p.add_argument("input", help="input CSV file, or '-' for stdin")
    p.add_argument("-o", "--output", default="-", help="output CSV file (default: stdout)")
    p.add_argument("--delimiter", default=None, help="input delimiter (default: auto-detect)")
    p.add_argument("--out-delimiter", default=",", help="output delimiter (default: ',')")
    p.add_argument("--encoding", default="utf-8-sig", help="input encoding (default: utf-8-sig)")
    p.add_argument("--keep-headers", action="store_true", help="do not convert headers to snake_case")
    p.add_argument("--keep-duplicates", action="store_true", help="do not drop duplicate rows")
    p.add_argument("--keep-empty", action="store_true", help="do not drop empty rows")
    p.add_argument("--na-values", default=None,
                   help="comma-separated tokens treated as missing "
                        f"(default: {','.join(repr(v) for v in DEFAULT_NA_VALUES)})")
    p.add_argument("--fill", default="", help="value written for missing cells (default: empty)")
    p.add_argument("--numeric", default=None, help="comma-separated columns to normalize as numbers")
    p.add_argument("--dates", default=None, help="comma-separated columns to normalize as dates")
    p.add_argument("--date-format", default="%Y-%m-%d", help="output date format (default: ISO 8601)")
    p.add_argument("--dayfirst", action="store_true", help="read ambiguous dates like 03/04/2024 as 3 April")
    p.add_argument("--require", default=None, help="comma-separated columns; drop rows where any is missing")
    p.add_argument("--report", choices=["text", "json", "none"], default="text",
                   help="cleaning summary written to stderr (default: text)")
    p.add_argument("--version", action="version", version=f"%(prog)s {__version__}")
    return p


def _read_text(path: str, encoding: str) -> str:
    if path == "-":
        return sys.stdin.read()
    with open(path, "r", encoding=encoding, newline="") as fh:
        return fh.read()


def _detect_delimiter(sample: str) -> str:
    sample = sample[:4096].lstrip("\ufeff\r\n")
    # Ragged data rows can defeat Sniffer's consistency check. Retry the header.
    for candidate in (sample, sample.partition("\n")[0]):
        try:
            return csv.Sniffer().sniff(candidate, delimiters=",;\t|").delimiter
        except csv.Error:
            continue
    return ","


def main(argv: Optional[List[str]] = None) -> int:
    args = build_parser().parse_args(argv)

    for sep in (args.delimiter, args.out_delimiter):
        if sep is not None and (len(sep) != 1 or sep in '\r\n"\0'):
            print("error: expected a single delimiter other than a quote or newline", file=sys.stderr)
            return 2

    try:
        text = _read_text(args.input, args.encoding)
    except (OSError, UnicodeError, LookupError) as exc:
        print(f"error: cannot read {args.input}: {exc}", file=sys.stderr)
        return 2

    delimiter = args.delimiter or _detect_delimiter(text)
    reader = csv.reader(io.StringIO(text, newline=""), delimiter=delimiter)

    opts = CleanOptions(
        normalize_headers=not args.keep_headers,
        drop_duplicates=not args.keep_duplicates,
        drop_empty_rows=not args.keep_empty,
        fill_value=args.fill,
        numeric_columns=_split(args.numeric),
        date_columns=_split(args.dates),
        date_output_format=args.date_format,
        dayfirst=args.dayfirst,
        required_columns=_split(args.require),
    )
    if args.na_values is not None:
        opts.na_values = tuple(_split(args.na_values)) + ("",)

    try:
        header, rows, report = clean_rows(reader, opts)
    except (KeyError, csv.Error) as exc:
        print(f"error: {exc.args[0]}", file=sys.stderr)
        return 2

    try:
        destination = nullcontext(sys.stdout) if args.output == "-" else open(
            args.output, "w", encoding="utf-8", newline=""
        )
        with destination as out_fh:
            writer = csv.writer(out_fh, delimiter=args.out_delimiter, lineterminator="\n")
            if header:
                writer.writerow(header)
            writer.writerows(rows)
    except (OSError, UnicodeError, csv.Error) as exc:
        print(f"error: cannot write {args.output}: {exc}", file=sys.stderr)
        return 2

    if args.report == "text":
        print(f"[csv_cleaner] delimiter detected: {delimiter!r}", file=sys.stderr)
        for line in report.as_lines():
            print(f"[csv_cleaner] {line}", file=sys.stderr)
    elif args.report == "json":
        print(json.dumps(report.__dict__, indent=2, ensure_ascii=False), file=sys.stderr)
    return 0


if __name__ == "__main__":  # pragma: no cover
    sys.exit(main())
