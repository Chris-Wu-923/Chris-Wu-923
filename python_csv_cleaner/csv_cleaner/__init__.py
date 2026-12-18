"""csv_cleaner: a small, dependency-free CSV cleaning toolkit."""

__version__ = "1.0.0"

from .core import CleanOptions, CleanReport, clean_rows, normalize_header

__all__ = ["CleanOptions", "CleanReport", "clean_rows", "normalize_header", "__version__"]
