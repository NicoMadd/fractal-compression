import json
import shutil
import sys
from pathlib import Path
from tempfile import NamedTemporaryFile

directory = Path.cwd()
groups = [[]]
for argument in sys.argv[1:]:
    if argument == "--":
        groups.append([])
    else:
        groups[-1].append(argument)
c_flags, cpp_flags, c_sources, cpp_sources = groups

commands = []
for driver, flags, sources in (("gcc", c_flags, c_sources), ("g++", cpp_flags, cpp_sources)):
    compiler = shutil.which(driver)
    if compiler is None:
        raise SystemExit(f"{driver}: compiler not found on PATH")
    for source in sources:
        commands.append({
            "directory": str(directory),
            "file": source,
            "arguments": [str(Path(compiler).absolute()), *flags, "-c", source],
        })

handle = NamedTemporaryFile(
    mode="w", encoding="utf-8", dir=directory, prefix=".compile_commands-",
    suffix=".tmp", delete=False,
)
temporary = Path(handle.name)
try:
    with handle:
        json.dump(commands, handle, indent=2)
        handle.write("\n")
    temporary.replace(directory / "compile_commands.json")
finally:
    temporary.unlink(missing_ok=True)
