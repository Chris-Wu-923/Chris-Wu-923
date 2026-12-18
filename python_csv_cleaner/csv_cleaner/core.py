"""Core cleaning logic. Pure functions, standard library only."""

from __future__ import annotations

import re
from dataclasses import dataclass, field
from datetime import datetime
from decimal import Decimal, InvalidOperation
from typing import Dict, Iterable, List, Optional, Sequence, Tuple

# Values treated as "missing" (compared case-insensitively after stripping).
DEFAULT_NA_VALUES = ("", "na", "n/a", "nan", "null", "none", "-", "--", "?")

# Date formats tried, in order, when --date-columns is used.
DATE_FORMATS = (
    "%Y-%m-%d",
    "%Y/%m/%d",
    "%Y.%m.%d",
    "%d/%m/%Y",
    "%m/%d/%Y",
    "%d-%m-%Y",
    "%b %d %Y",
    "%d %b %Y",
    "%B %d %Y",
    "%d %B %Y",
    "%Y%m%d",
)

_NUMBER_RE = re.compile(
    r"[+-]?(?:(?:\d+|\d{1,3}([, _])\d{3}(?:\1\d{3})*)(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?"
)


@dataclass
class CleanOptions:
    """Options that control how rows are cleaned."""

    normalize_headers: bool = True
    strip_whitespace: bool = True
    collapse_spaces: bool = True
    drop_empty_rows: bool = True
    drop_duplicates: bool = True
    na_values: Sequence[str] = DEFAULT_NA_VALUES
    fill_value: str = ""
    numeric_columns: Sequence[str] = ()
    date_columns: Sequence[str] = ()
    date_output_format: str = "%Y-%m-%d"
    dayfirst: bool = False
    required_columns: Sequence[str] = ()


@dataclass
class CleanReport:
    """Summary of what the cleaner changed."""

    rows_in: int = 0
    rows_out: int = 0
    empty_rows_dropped: int = 0
    duplicates_dropped: int = 0
    missing_required_dropped: int = 0
    cells_trimmed: int = 0
    na_cells_filled: int = 0
    numbers_normalized: int = 0
    dates_normalized: int = 0
    invalid_numbers: int = 0
    invalid_dates: int = 0
    header_map: Dict[str, str] = field(default_factory=dict)

    def as_lines(self) -> List[str]:
        lines = [
            f"rows in               : {self.rows_in}",
            f"rows out              : {self.rows_out}",
            f"empty rows dropped    : {self.empty_rows_dropped}",
            f"duplicates dropped    : {self.duplicates_dropped}",
            f"missing required rows : {self.missing_required_dropped}",
            f"cells trimmed         : {self.cells_trimmed}",
            f"missing cells filled  : {self.na_cells_filled}",
            f"numbers normalized    : {self.numbers_normalized}",
            f"dates normalized      : {self.dates_normalized}",
            f"invalid numbers       : {self.invalid_numbers}",
            f"invalid dates         : {self.invalid_dates}",
        ]
        renamed = {k: v for k, v in self.header_map.items() if k != v}
        if renamed:
            lines.append("renamed headers       :")
            lines.extend(f"  {k!r} -> {v!r}" for k, v in renamed.items())
        return lines


def normalize_header(name: str) -> str:
    """Turn ' Order  Date (UTC) ' into 'order_date_utc'."""
    s = name.strip().lower()
    # Keep Unicode letters and digits so distinct headers keep their identity.
    s = re.sub(r"[\W_]+", "_", s)
    s = s.strip("_")
    return s or "column"


def _dedupe_headers(headers: List[str]) -> List[str]:
    reserved = set(headers)
    seen: Dict[str, int] = {}
    out = []
    for h in headers:
        if h in seen:
            seen[h] += 1
            while f"{h}_{seen[h]}" in reserved:
                seen[h] += 1
            out.append(f"{h}_{seen[h]}")
        else:
            seen[h] = 1
            out.append(h)
    return out


def normalize_number(value: str) -> Optional[str]:
    """Return a canonical number string, or None if value is not numeric.

    Handles thousands separators, currency symbols, percentages and
    accounting-style negatives, e.g. '$1,234.50' -> '1234.5',
    '(42)' -> '-42', '12.5%' -> '0.125'.
    """
    s = value.strip()
    if not s:
        return None
    negative = False
    if s.startswith("(") and s.endswith(")"):
        negative, s = True, s[1:-1].strip()
    percent = s.endswith("%")
    if percent:
        s = s[:-1].strip()
    s = re.sub(r"^[$€£¥]|[$€£¥]$", "", s).strip()
    if not _NUMBER_RE.fullmatch(s) or (negative and s.startswith(("-", "+"))):
        return None
    s = s.replace(",", "").replace("_", "").replace(" ", "")
    try:
        num = Decimal(s)
        if negative:
            num = num.copy_negate()
        if percent:
            # Shift the decimal point without rounding long amounts.
            sign, digits, exponent = num.as_tuple()
            num = Decimal((sign, digits, exponent - 2))
    except (InvalidOperation, OverflowError):
        return None
    if not num:
        return "0"
    if abs(num.adjusted()) > 1000:
        return str(num)
    result = format(num, "f")
    return result.rstrip("0").rstrip(".") if "." in result else result


def normalize_date(value: str, output_format: str = "%Y-%m-%d", dayfirst: bool = False) -> Optional[str]:
    """Parse a date in one of the common formats and re-format it."""
    s = re.sub(r"\s+", " ", value.strip().replace(",", " "))
    if not s:
        return None
    formats = list(DATE_FORMATS)
    if dayfirst:
        formats.remove("%m/%d/%Y")
        formats.insert(formats.index("%d/%m/%Y") + 1, "%m/%d/%Y")
    else:
        formats.remove("%d/%m/%Y")
        formats.insert(formats.index("%m/%d/%Y") + 1, "%d/%m/%Y")
    for fmt in formats:
        try:
            return datetime.strptime(s, fmt).strftime(output_format)
        except ValueError:
            continue
    return None


def _clean_cell(value: str, opts: CleanOptions, na: set, report: CleanReport) -> str:
    original = value
    if opts.strip_whitespace:
        value = value.strip()
    if opts.collapse_spaces:
        value = re.sub(r"\s{2,}", " ", value)
    if value != original:
        report.cells_trimmed += 1
    if value.lower() in na:
        report.na_cells_filled += 1
        return ""
    return value


def clean_rows(rows: Iterable[Sequence[str]], opts: Optional[CleanOptions] = None) -> Tuple[List[str], List[List[str]], CleanReport]:
    """Clean a table given as an iterable of rows (first row = header).

    Returns (header, rows, report).
    """
    opts = opts or CleanOptions()
    report = CleanReport()
    it = iter(rows)
    try:
        raw_header = list(next(row for row in it if row))
    except StopIteration:
        return [], [], report

    if raw_header and raw_header[0].startswith("﻿"):
        raw_header[0] = raw_header[0][1:]

    if opts.normalize_headers:
        header = _dedupe_headers([normalize_header(h) for h in raw_header])
    else:
        header = _dedupe_headers([h.strip() for h in raw_header])
    report.header_map = dict(zip(raw_header, header))

    def resolve(names: Sequence[str]) -> List[int]:
        idx = []
        for n in names:
            key = normalize_header(n) if opts.normalize_headers else n.strip()
            if key not in header:
                raise KeyError(f"column {n!r} not found; available: {', '.join(header)}")
            idx.append(header.index(key))
        return idx

    num_idx = resolve(opts.numeric_columns)
    date_idx = resolve(opts.date_columns)
    req_idx = resolve(opts.required_columns)

    na = {v.strip().lower() for v in opts.na_values}
    width = len(header)
    seen = set()
    out: List[List[str]] = []

    for raw in it:
        report.rows_in += 1
        row = list(raw[:width]) + [""] * max(0, width - len(raw))
        row = [_clean_cell(c, opts, na, report) for c in row]

        if opts.drop_empty_rows and not any(row):
            report.empty_rows_dropped += 1
            continue

        for i in num_idx:
            if not row[i]:
                continue
            norm = normalize_number(row[i])
            if norm is None:
                report.invalid_numbers += 1
            elif norm != row[i]:
                row[i] = norm
                report.numbers_normalized += 1

        for i in date_idx:
            if not row[i]:
                continue
            norm = normalize_date(row[i], opts.date_output_format, opts.dayfirst)
            if norm is None:
                report.invalid_dates += 1
            elif norm != row[i]:
                row[i] = norm
                report.dates_normalized += 1

        if any(not row[i] for i in req_idx):
            report.missing_required_dropped += 1
            continue

        # Only fill after checking required fields. A real zero is not missing.
        if opts.fill_value:
            row = [value or opts.fill_value for value in row]

        if opts.drop_duplicates:
            key = tuple(row)
            if key in seen:
                report.duplicates_dropped += 1
                continue
            seen.add(key)

        out.append(row)

    report.rows_out = len(out)
    return header, out, report
