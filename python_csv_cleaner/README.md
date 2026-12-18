# csv_cleaner

A small, dependency-free command-line tool that turns messy CSV exports into clean, analysis-ready tables.

It is written in plain Python 3 (standard library only), ships with sample data and a full test suite, and is easy to drop into any data pipeline.

## Features

- Normalizes headers to `snake_case` (`" Amount (USD) "` becomes `amount_usd`) and de-duplicates repeated names
- Trims and collapses whitespace in every cell
- Unifies missing values (`N/A`, `null`, `-`, `?`, empty, ...) into one fill value
- Normalizes numbers: `$1,250.00` → `1250`, `(45.50)` → `-45.5`, `12.5%` → `0.125`
- Normalizes dates in many formats (`03/07/2024`, `Mar 9, 2024`, `2024/03/10`, ...) to ISO 8601
- Drops empty rows, duplicate rows, and rows missing required columns
- Auto-detects `,` `;` tab and `|` delimiters, handles UTF-8 BOM and ragged rows
- Prints a cleaning report (text or JSON) to stderr, so stdout stays a clean CSV stream

## Requirements

Python 3.8 or newer. No third-party packages are needed to run the tool. `pytest` is optional for running the tests.

## Quick start

```bash
python -m csv_cleaner sample_data/messy_orders.csv \
    --numeric "Amount (USD)" --dates "Order Date" --require customer_name \
    -o clean_orders.csv
```

### Input (`sample_data/messy_orders.csv`)

```text
 Order ID ,Customer  Name,Order Date, Amount (USD) ,Status,Notes
1001,  Alice   Chen ,2024-03-05,"$1,250.00",shipped,
1002,Bob Martin,03/07/2024,(45.50),REFUND,  customer   called
1003,Carla Diaz,"Mar 9, 2024",980,shipped,N/A
,,,,,
1004,Dan Wu,2024/03/10,12.5%,pending,null
1001,Alice Chen,2024-03-05,1250,shipped,
1005,  ,2024-03-11,300,pending,-
1006,Eve Park,not a date,abc,shipped,check amount
```

### Output (`clean_orders.csv`)

```text
order_id,customer_name,order_date,amount_usd,status,notes
1001,Alice Chen,2024-03-05,1250,shipped,
1002,Bob Martin,2024-03-07,-45.5,REFUND,customer called
1003,Carla Diaz,2024-03-09,980,shipped,
1004,Dan Wu,2024-03-10,0.125,pending,
1006,Eve Park,not a date,abc,shipped,check amount
```

Unparseable values (`not a date`, `abc`) stay in the file and count toward the report. The header sets the table width. Short rows are padded and extra fields beyond that width are discarded. Required columns are checked before filling missing cells, so `--fill 0` preserves genuine zeros.

### Report excerpt (stderr)

```text
[csv_cleaner] rows in               : 8
[csv_cleaner] rows out              : 5
[csv_cleaner] empty rows dropped    : 1
[csv_cleaner] duplicates dropped    : 1
[csv_cleaner] missing required rows : 1
[csv_cleaner] numbers normalized    : 3
[csv_cleaner] dates normalized      : 3
[csv_cleaner] invalid numbers       : 1
[csv_cleaner] invalid dates         : 1
```

Use `--report json` for a machine-readable summary, or `--report none` to silence it.

## When two headers normalize to the same name

An export can contain both `Amount` and `amount_2`. If another column also normalizes to `amount`, assigning it the next suffix immediately would collide with the existing `amount_2`. The cleaner reserves the original names first.

Run this from `python_csv_cleaner/` using Python 3.

```python
from csv_cleaner import clean_rows

header = ["Amount", " amount ", "AMOUNT", "amount_2", "Amount"]
values = ["15", "20", "30", "40", "50"]
names, rows, _ = clean_rows([header, values])

assert names == ["amount", "amount_3", "amount_4", "amount_2", "amount_5"]
assert rows == [values]
assert dict(zip(names, rows[0]))["amount_2"] == "40"
```

The fourth column keeps its original name and value. This matters when a downstream script selects columns by name.

## Command-line options

| Option | Description |
| --- | --- |
| `input` | Input CSV path, or `-` for stdin |
| `-o, --output` | Output path (default: stdout) |
| `--numeric COLS` | Comma-separated columns to normalize as numbers |
| `--dates COLS` | Comma-separated columns to normalize as dates |
| `--date-format FMT` | Output date format (default `%Y-%m-%d`) |
| `--dayfirst` | Read ambiguous dates such as `03/04/2024` as 3 April |
| `--require COLS` | Drop rows where any of these columns is missing |
| `--na-values TOKENS` | Custom comma-separated missing-value tokens |
| `--fill VALUE` | Value written for missing cells (default: empty) |
| `--delimiter`, `--out-delimiter` | Input / output delimiter (input is auto-detected) |
| `--encoding` | Input file encoding (default `utf-8-sig`) |
| `--keep-headers`, `--keep-duplicates`, `--keep-empty` | Turn individual cleaning steps off |
| `--report {text,json,none}` | Summary format on stderr |

Column names can be given either as they appear in the file (`"Amount (USD)"`) or in their normalized form (`amount_usd`).

## Use as a library

```python
import csv
from csv_cleaner import CleanOptions, clean_rows

with open("data.csv", newline="", encoding="utf-8-sig") as fh:
    header, rows, report = clean_rows(csv.reader(fh), CleanOptions(numeric_columns=["price"]))

print(report.rows_out, "clean rows")
```

## Running the tests

```bash
python -m pytest -q          # with pytest installed
python -m unittest discover -s tests -t .   # standard library only
```

Expected result: `25 passed`.

## Project layout

```text
python_csv_cleaner/
├── csv_cleaner/
│   ├── __init__.py
│   ├── __main__.py      # enables `python -m csv_cleaner`
│   ├── cli.py           # argument parsing and file I/O
│   └── core.py          # pure cleaning functions
├── sample_data/
│   └── messy_orders.csv
├── tests/
│   ├── test_core.py
│   └── test_cli.py
├── LICENSE
└── README.md
```

## License

MIT. Author: [Chris-Wu-923](https://github.com/Chris-Wu-923)
