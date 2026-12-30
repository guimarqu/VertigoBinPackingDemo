"""Write benchmark/bks.csv from the solutions workbook of BPPLIB.

    python3 -I tools/make_bks.py

Downloads Solutions.xlsx at the pinned commit, checks its sha256 and keeps the sets of
tools/fetch_instances.sh. Standard library only.
"""
import csv
import datetime
import hashlib
import io
import pathlib
import re
import urllib.request
import xml.etree.ElementTree as ElementTree
import zipfile

COMMIT = "fc3aa784a3b14282fc591d710f056abc1b1451c3"
PATH = "Instances/Solutions/Solutions.xlsx"
SHA256 = "e783cd15bb3380766ebe20879eea775acf62ea8f75c25285cd4335fa20a6cbb4"
RAW_URL = f"https://raw.githubusercontent.com/mdelorme2/BPPLIB/{COMMIT}/{PATH}"
PAGE_URL = f"https://github.com/mdelorme2/BPPLIB/blob/{COMMIT}/{PATH}"
SETS = [  # set, file names of its instances
    ("falkenauer_u", r"Falkenauer_u\d+_\d+"),
    ("falkenauer_t", r"Falkenauer_t\d+_\d+"),
    ("scholl_1", r"N\dC\dW\d_\w"),
    ("scholl_2", r"N\dW\dB\dR\d"),
    ("scholl_3", r"HARD\d"),
    ("waescher", r"Waescher_\w+"),
    ("schwerin_1", r"Schwerin1_\w+"),
    ("schwerin_2", r"Schwerin2_\w+"),
    ("hard28", r"Hard28_\w+"),
    ("ai", r"\d+_\d+_DI_\d+"),
    ("ani", r"\d+_\d+_NR_\d+"),
]
NS = {"m": "http://schemas.openxmlformats.org/spreadsheetml/2006/main"}


def read_rows(workbook):
    """Yield (sheet name, cells of a row) for every row of the workbook."""
    strings = [
        "".join(text.text or "" for text in item.iter(f"{{{NS['m']}}}t"))
        for item in ElementTree.fromstring(workbook.read("xl/sharedStrings.xml"))
    ]
    sheets = ElementTree.fromstring(workbook.read("xl/workbook.xml")).find("m:sheets", NS)
    for number, sheet in enumerate(sheets, 1):
        tree = ElementTree.fromstring(workbook.read(f"xl/worksheets/sheet{number}.xml"))
        for row in tree.iterfind(".//m:row", NS):
            cells = []
            for cell in row:
                value = cell.find("m:v", NS)
                if value is None:
                    cells.append("")
                elif cell.get("t") == "s":
                    cells.append(strings[int(value.text)])
                else:
                    cells.append(value.text)
            yield sheet.get("name").strip(), cells


def main():
    data = urllib.request.urlopen(RAW_URL).read()
    if hashlib.sha256(data).hexdigest() != SHA256:
        raise SystemExit("Solutions.xlsx does not match its sha256")
    today = datetime.datetime.now(datetime.timezone.utc).date().isoformat()
    lines = []
    for sheet, cells in read_rows(zipfile.ZipFile(io.BytesIO(data))):
        name = cells[0].removesuffix(".txt") if cells else ""
        for rank, (instance_set, pattern) in enumerate(SETS):
            if re.fullmatch(pattern, name):
                lb, ub, status = int(cells[1]), int(cells[2]), cells[3]
                if (status == "Solved") != (lb == ub):
                    raise SystemExit(f"{name}: status {status} with bounds {lb}, {ub}")
                lines.append((rank, name, [
                    name, instance_set, ub, str(lb == ub).lower(), lb, "number of bins (min)",
                    f"BPPLIB Solutions.xlsx sheet '{sheet}'", PAGE_URL, today,
                ]))
    lines.sort(key=lambda line: line[:2])
    target = pathlib.Path(__file__).parent.parent / "benchmark" / "bks.csv"
    with open(target, "w", newline="") as file:
        writer = csv.writer(file, lineterminator="\n")
        writer.writerow(["instance", "set", "value", "proved", "bound", "objective_convention",
                         "source", "source_url", "retrieved_on"])
        writer.writerows(line[2] for line in lines)
    print(f"{len(lines)} instances in {target}")


if __name__ == "__main__":
    main()
