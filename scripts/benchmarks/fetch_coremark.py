"""Export only the pinned upstream benchmarks, POSIX reference and notices."""
from pathlib import Path
import subprocess
import tempfile

REVISION = "96a71e474305e2ba177bcc5427a46f5429582bc8"
URL = "https://github.com/eembc/coremark.git"
ROOT = Path(__file__).resolve().parents[2]
CACHE = ROOT / "build/coremark"


def fetch():
    CACHE.mkdir(parents=True, exist_ok=True)
    dest = CACHE / "upstream"
    if dest.exists():
        return
    with tempfile.TemporaryDirectory() as repository, tempfile.TemporaryDirectory(dir=CACHE) as tmp:
        def git(*args, **kwargs):
            return subprocess.run(["git", *args], cwd=repository, check=True, **kwargs)

        git("init", "--quiet", "--bare")
        git("fetch", "--depth=1", URL, REVISION)
        files = ["README.md", "LICENSE.md"]
        for checks in (ROOT / "software/benchmarks/coremark/upstream.sha256",
                       ROOT / "scripts/benchmarks/posix.sha256"):
            files.extend(line.split()[1] for line in checks.read_text().splitlines())
        export = Path(tmp) / "upstream"
        (export / "posix").mkdir(parents=True)
        for path in files:
            with (export / path).open("wb") as stream:
                git("show", REVISION + ":" + path, stdout=stream)
        export.rename(dest)


if __name__ == "__main__":
    fetch()
